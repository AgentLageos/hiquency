import 'dart:math' as math;
import 'dart:ui';

import '../../rf/rf.dart';

/// A part placed in the editor. Positions are in grid units; [rotation] counts quarter turns
/// clockwise. Only the fields of its [kind] are used:
/// - resistor, inductor, capacitor: [value] in Ω, H or F
/// - line: [length], [z0], [velocityFactor]
/// - load: [impedance]; source: [impedance], null for Z_s = Z_ref
class EditorPart {
  const EditorPart({
    required this.id,
    required this.kind,
    required this.position,
    this.rotation = 0,
    this.value = 0,
    this.length,
    this.z0 = 50,
    this.velocityFactor = 1,
    this.impedance,
  });

  final String id;
  final PartKind kind;
  final Offset position;
  final int rotation;
  final double value;
  final LineLength? length;
  final double z0;
  final double velocityFactor;
  final Complex? impedance;

  bool get isElement => kind.index <= PartKind.line.index;

  /// The terminals and their positions relative to the part, unrotated, in grid units.
  Map<String, Offset> get localTerminals => switch (kind) {
    PartKind.resistor ||
    PartKind.inductor ||
    PartKind.capacitor ||
    PartKind.line => const {'a': Offset(-2, 0), 'b': Offset(2, 0)},
    PartKind.load || PartKind.source => const {'a': Offset(0, -2)},
    PartKind.ground => const {'a': Offset(0, -1)},
  };

  /// The body's box relative to the part, unrotated, in grid units (for hits and highlights).
  Rect get localBounds => switch (kind) {
    PartKind.resistor ||
    PartKind.inductor ||
    PartKind.capacitor => const Rect.fromLTRB(-1.4, -0.8, 1.4, 0.8),
    PartKind.line => const Rect.fromLTRB(-1.5, -0.7, 1.5, 0.7),
    PartKind.load || PartKind.source => const Rect.fromLTRB(-1, -1.4, 1, 2.4),
    PartKind.ground => const Rect.fromLTRB(-0.9, -0.6, 0.9, 0.6),
  };

  /// [local] turned by the part's rotation and moved to its position.
  Offset place(Offset local) => position + rotate(local, rotation);

  /// The position of [terminal] in grid units.
  Offset terminal(String terminal) => place(localTerminals[terminal]!);

  /// The body's box in grid units.
  Rect get bounds {
    final r = localBounds;
    final corners = [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight].map(place);
    return Rect.fromPoints(
      Offset(corners.map((c) => c.dx).reduce(math.min), corners.map((c) => c.dy).reduce(math.min)),
      Offset(corners.map((c) => c.dx).reduce(math.max), corners.map((c) => c.dy).reduce(math.max)),
    );
  }

  EditorPart copyWith({
    Offset? position,
    int? rotation,
    double? value,
    LineLength? length,
    double? z0,
    double? velocityFactor,
    Complex? impedance,
    bool clearImpedance = false,
  }) => EditorPart(
    id: id,
    kind: kind,
    position: position ?? this.position,
    rotation: rotation ?? this.rotation,
    value: value ?? this.value,
    length: length ?? this.length,
    z0: z0 ?? this.z0,
    velocityFactor: velocityFactor ?? this.velocityFactor,
    impedance: clearImpedance ? null : impedance ?? this.impedance,
  );

  /// The rf part for the ladder derivation.
  Part toRf() => switch (kind) {
    PartKind.resistor => LumpedPart(id, Resistor(value)),
    PartKind.inductor => LumpedPart(id, Inductor(value)),
    PartKind.capacitor => LumpedPart(id, Capacitor(value)),
    PartKind.line => LinePart(
      id,
      TransmissionLine(length: length!, z0: z0, velocityFactor: velocityFactor),
    ),
    PartKind.load => LoadPart(id, impedance!),
    PartKind.source => SourcePart(id, impedance),
    PartKind.ground => GroundPart(id),
  };
}

/// [p] turned by [quarterTurns] × 90° clockwise (on the screen, y down).
Offset rotate(Offset p, int quarterTurns) => switch (quarterTurns % 4) {
  0 => p,
  1 => Offset(-p.dy, p.dx),
  2 => Offset(-p.dx, -p.dy),
  _ => Offset(p.dy, -p.dx),
};

/// A junction: a point where wires meet.
class Junction {
  const Junction(this.id, this.position);

  final String id;
  final Offset position;
}

/// A wire between two endpoints: `<part id>.<terminal>` or a junction id.
class EditorWire {
  const EditorWire(this.id, this.from, this.to);

  final String id;
  final String from;
  final String to;

  bool touches(String endpoint) => from == endpoint || to == endpoint;
}

/// The circuit as drawn: parts, junctions, wires and the frequency.
class CircuitDoc {
  CircuitDoc({
    required this.frequency,
    required List<EditorPart> parts,
    List<Junction> junctions = const [],
    List<EditorWire> wires = const [],
  }) : parts = List.unmodifiable(parts),
       junctions = List.unmodifiable(junctions),
       wires = List.unmodifiable(wires);

  final double frequency;
  final List<EditorPart> parts;
  final List<Junction> junctions;
  final List<EditorWire> wires;

  EditorPart? part(String id) => parts.where((p) => p.id == id).firstOrNull;

  Junction? junction(String id) => junctions.where((j) => j.id == id).firstOrNull;

  /// The position of an endpoint (terminal or junction), or null if it does not exist.
  Offset? endpointPosition(String endpoint) {
    final dot = endpoint.indexOf('.');
    if (dot < 0) return junction(endpoint)?.position;
    final part = this.part(endpoint.substring(0, dot));
    final terminal = endpoint.substring(dot + 1);
    if (part == null || !part.localTerminals.containsKey(terminal)) return null;
    return part.terminal(terminal);
  }

  /// All terminal endpoints with their positions.
  Iterable<(String, Offset)> get terminals sync* {
    for (final p in parts) {
      for (final t in p.localTerminals.keys) {
        yield ('${p.id}.$t', p.terminal(t));
      }
    }
  }

  /// Whether [endpoint] has a wire.
  bool isConnected(String endpoint) => wires.any((w) => w.touches(endpoint));

  CircuitDoc copyWith({
    double? frequency,
    List<EditorPart>? parts,
    List<Junction>? junctions,
    List<EditorWire>? wires,
  }) => CircuitDoc(
    frequency: frequency ?? this.frequency,
    parts: parts ?? this.parts,
    junctions: junctions ?? this.junctions,
    wires: wires ?? this.wires,
  );

  /// The connections, for [deriveLadder].
  Netlist toNetlist() => Netlist(
    parts: [for (final p in parts) p.toRf()],
    junctions: [for (final j in junctions) j.id],
    wires: [for (final w in wires) Wire(w.from, w.to)],
  );

  /// A new id with [prefix] that no part, junction or wire uses yet: `R1`, `R2`, ...
  String freshId(String prefix) {
    final used = {
      ...parts.map((p) => p.id),
      ...junctions.map((j) => j.id),
      ...wires.map((w) => w.id),
    };
    var n = 1;
    while (used.contains('$prefix$n')) {
      n++;
    }
    return '$prefix$n';
  }

  /// The circuit a new document starts with: the matching example of milestone 2 (25 − j15 Ω
  /// at 2.4 GHz through a line, a series L and a shunt C).
  factory CircuitDoc.example() => CircuitDoc(
    frequency: 2.4e9,
    parts: [
      const EditorPart(
        id: 'load',
        kind: PartKind.load,
        position: Offset(2, 6),
        impedance: Complex(25, -15),
      ),
      EditorPart(
        id: 'TL1',
        kind: PartKind.line,
        position: const Offset(6, 4),
        length: LineLength.lambda(0.06),
      ),
      const EditorPart(id: 'L1', kind: PartKind.inductor, position: Offset(12, 4), value: 1.63e-9),
      const EditorPart(
        id: 'C1',
        kind: PartKind.capacitor,
        position: Offset(16, 8),
        rotation: 1,
        value: 1.47e-12,
      ),
      const EditorPart(id: 'GND1', kind: PartKind.ground, position: Offset(16, 12)),
      const EditorPart(id: 'src', kind: PartKind.source, position: Offset(22, 6)),
    ],
    junctions: const [Junction('j1', Offset(16, 4))],
    wires: const [
      EditorWire('w1', 'load.a', 'TL1.a'),
      EditorWire('w2', 'TL1.b', 'L1.a'),
      EditorWire('w3', 'L1.b', 'j1'),
      EditorWire('w4', 'j1', 'C1.a'),
      EditorWire('w5', 'C1.b', 'GND1.a'),
      EditorWire('w6', 'j1', 'src.a'),
    ],
  );
}

/// Default values and id prefixes of new parts.
EditorPart newPart(PartKind kind, String id, Offset position) => switch (kind) {
  PartKind.resistor => EditorPart(id: id, kind: kind, position: position, value: 50),
  PartKind.inductor => EditorPart(id: id, kind: kind, position: position, value: 10e-9),
  PartKind.capacitor => EditorPart(id: id, kind: kind, position: position, value: 1e-12),
  PartKind.line => EditorPart(
    id: id,
    kind: kind,
    position: position,
    length: LineLength.lambda(0.125),
  ),
  PartKind.load => EditorPart(id: id, kind: kind, position: position, impedance: const Complex(50)),
  PartKind.source || PartKind.ground => EditorPart(id: id, kind: kind, position: position),
};

/// The id prefix of each kind.
String idPrefix(PartKind kind) => switch (kind) {
  PartKind.resistor => 'R',
  PartKind.inductor => 'L',
  PartKind.capacitor => 'C',
  PartKind.line => 'TL',
  PartKind.load => 'load',
  PartKind.source => 'src',
  PartKind.ground => 'GND',
};

/// What lies under a point of the editor.
sealed class EditorHit {
  const EditorHit();
}

final class TerminalHit extends EditorHit {
  const TerminalHit(this.endpoint);
  final String endpoint;
}

final class JunctionHit extends EditorHit {
  const JunctionHit(this.id);
  final String id;
}

final class PartHit extends EditorHit {
  const PartHit(this.id);
  final String id;
}

final class WireHit extends EditorHit {
  const WireHit(this.id, this.point);
  final String id;

  /// The nearest point on the wire, in grid units.
  final Offset point;
}

/// The topmost thing at [p] (grid units) within [tolerance]: terminals and junctions first,
/// then part bodies, then wires.
EditorHit? hitTest(CircuitDoc doc, Offset p, double tolerance, {String? exceptPart}) {
  (String, double)? best;
  for (final (endpoint, at) in doc.terminals) {
    if (exceptPart != null && endpoint.startsWith('$exceptPart.')) continue;
    final d = (at - p).distance;
    if (d <= tolerance && (best == null || d < best.$2)) best = (endpoint, d);
  }
  if (best != null) return TerminalHit(best.$1);
  for (final j in doc.junctions) {
    if ((j.position - p).distance <= tolerance) return JunctionHit(j.id);
  }
  for (final part in doc.parts.reversed) {
    if (part.id != exceptPart && part.bounds.contains(p)) return PartHit(part.id);
  }
  WireHit? wire;
  var wireDistance = tolerance;
  for (final w in doc.wires) {
    final a = doc.endpointPosition(w.from), b = doc.endpointPosition(w.to);
    if (a == null || b == null) continue;
    if (exceptPart != null &&
        (w.from.startsWith('$exceptPart.') || w.to.startsWith('$exceptPart.'))) {
      continue;
    }
    final q = nearestOnSegment(p, a, b);
    final d = (q - p).distance;
    if (d <= wireDistance) {
      wireDistance = d;
      wire = WireHit(w.id, q);
    }
  }
  return wire;
}

/// The point of the segment [a]–[b] nearest to [p].
Offset nearestOnSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final length2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (length2 == 0) return a;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / length2).clamp(0.0, 1.0);
  return a + ab * t;
}

/// [p] on the nearest grid point.
Offset snap(Offset p) => Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
