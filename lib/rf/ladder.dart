import 'chain.dart';
import 'complex.dart';
import 'elements.dart';
import 'transforms.dart';

// Drawing → ladder (PLAN 4.2): the circuit is drawn freely; which elements are in series or
// shunt, and their order, is derived from the connections every time the drawing changes.

/// The kinds of parts in a drawing.
enum PartKind { resistor, inductor, capacitor, line, load, source, ground }

/// A part of a drawing. Two-terminal parts (R, L, C and the line) have the terminals `a` and
/// `b`; the load, the source and the ground symbol only `a`. The load and the source have an
/// implicit ground terminal; a line is a two-port that shares the ground (coax model).
sealed class Part {
  const Part(this.id);

  final String id;

  PartKind get kind;

  /// The terminal names of this part.
  List<String> get terminals => const ['a'];
}

/// A resistor, inductor or capacitor.
final class LumpedPart extends Part {
  const LumpedPart(super.id, this.element);

  final LumpedElement element;

  @override
  PartKind get kind => switch (element) {
    Resistor() => PartKind.resistor,
    Inductor() => PartKind.inductor,
    Capacitor() => PartKind.capacitor,
  };

  @override
  List<String> get terminals => const ['a', 'b'];
}

/// A transmission line.
final class LinePart extends Part {
  const LinePart(super.id, this.line);

  final TransmissionLine line;

  @override
  PartKind get kind => PartKind.line;

  @override
  List<String> get terminals => const ['a', 'b'];
}

/// The load with impedance [z] in Ω.
final class LoadPart extends Part {
  const LoadPart(super.id, this.z);

  final Complex z;

  @override
  PartKind get kind => PartKind.load;
}

/// The source; [z] null means Z_s = Z_ref.
final class SourcePart extends Part {
  const SourcePart(super.id, [this.z]);

  final Complex? z;

  @override
  PartKind get kind => PartKind.source;
}

/// A ground symbol.
final class GroundPart extends Part {
  const GroundPart(super.id);

  @override
  PartKind get kind => PartKind.ground;
}

/// A wire between two endpoints: a terminal `<part id>.<terminal>` or a junction id.
class Wire {
  const Wire(this.from, this.to);

  final String from;
  final String to;
}

/// The connections of a drawing: parts, junctions and wires. Positions do not matter here.
class Netlist {
  Netlist({required List<Part> parts, List<String> junctions = const [], required List<Wire> wires})
    : parts = List.unmodifiable(parts),
      junctions = List.unmodifiable(junctions),
      wires = List.unmodifiable(wires);

  final List<Part> parts;
  final List<String> junctions;
  final List<Wire> wires;
}

/// What can be wrong with a drawing.
enum LadderErrorKind {
  /// No load in the drawing.
  missingLoad,

  /// No source in the drawing.
  missingSource,

  /// More than one load or more than one source.
  duplicatePart,

  /// Two parts or junctions with the same id.
  duplicateId,

  /// A wire names a terminal or junction that does not exist.
  unknownEndpoint,

  /// A terminal without a wire.
  unconnectedTerminal,

  /// A terminal that is wired, but to nothing else: the element ends in the open.
  openEnd,

  /// Both terminals of an element are on the same node.
  shortedElement,

  /// The load or the source, or a node between them, is wired to ground.
  shortToGround,

  /// Load and source are not connected.
  noPath,

  /// Two parallel paths between nodes: a loop or a bridge.
  loop,

  /// More than one element in a branch to ground, such as a series LC to ground. Version 1
  /// only takes single elements as shunts.
  shuntBranch,

  /// A line from a node to ground (a stub); stubs come later.
  lineToGround,

  /// An element that is not on the path from the load to the source nor a shunt on it.
  notOnPath,
}

/// A problem in a drawing, with the parts involved (for highlighting in the editor).
class LadderError {
  const LadderError(this.kind, this.partIds, this.message);

  final LadderErrorKind kind;
  final List<String> partIds;
  final String message;

  @override
  String toString() => 'LadderError(${kind.name}, $partIds: $message)';
}

/// A stage of a derived ladder and the part it came from.
class LadderStage {
  const LadderStage(this.partId, this.stage);

  final String partId;
  final Stage stage;

  @override
  String toString() => 'LadderStage($partId, $stage)';
}

/// A drawing derived into a ladder: the load, the source and the stages from the load towards
/// the source.
class Ladder {
  Ladder({
    required this.loadId,
    required this.load,
    required this.sourceId,
    required this.source,
    required List<LadderStage> stages,
  }) : stages = List.unmodifiable(stages);

  final String loadId;
  final Complex load;
  final String sourceId;

  /// The source impedance; null means Z_s = Z_ref.
  final Complex? source;
  final List<LadderStage> stages;

  Chain get chain => Chain(load: load, stages: [for (final s in stages) s.stage]);
}

/// The result of [deriveLadder]: a ladder, or the errors that prevent one.
sealed class LadderResult {
  const LadderResult();
}

final class LadderOk extends LadderResult {
  const LadderOk(this.ladder);

  final Ladder ladder;
}

final class LadderFailed extends LadderResult {
  LadderFailed(List<LadderError> errors) : errors = List.unmodifiable(errors);

  final List<LadderError> errors;
}

/// Derives the ladder from the connections of [netlist], or reports why it is not a ladder.
LadderResult deriveLadder(Netlist netlist) => _Deriver(netlist).run();

/// The ground node's key in the union-find.
const String _ground = '\u0000ground';

class _Edge {
  _Edge(this.part, this.a, this.b);

  final Part part;
  final String a;
  final String b;

  bool touches(String node) => a == node || b == node;

  String other(String node) => a == node ? b : a;
}

class _Deriver {
  _Deriver(this.netlist);

  final Netlist netlist;
  final errors = <LadderError>[];
  final _parent = <String, String>{};

  void _error(LadderErrorKind kind, Iterable<String> ids, String message) =>
      errors.add(LadderError(kind, List.unmodifiable(ids.toSet()), message));

  String _find(String x) {
    var root = x;
    while (_parent[root] != root) {
      root = _parent[root]!;
    }
    while (_parent[x] != root) {
      final next = _parent[x]!;
      _parent[x] = root;
      x = next;
    }
    return root;
  }

  void _union(String x, String y) {
    final a = _find(x), b = _find(y);
    if (a != b) _parent[a] = b;
  }

  LadderResult run() {
    // Ids and endpoints.
    final ids = <String>{};
    for (final id in [for (final p in netlist.parts) p.id, ...netlist.junctions]) {
      if (!ids.add(id)) _error(LadderErrorKind.duplicateId, [id], 'The id "$id" is used twice.');
    }
    final partOf = <String, Part>{};
    _parent[_ground] = _ground;
    for (final part in netlist.parts) {
      for (final t in part.terminals) {
        final key = '${part.id}.$t';
        partOf[key] = part;
        _parent[key] = key;
      }
    }
    for (final j in netlist.junctions) {
      _parent[j] = j;
    }

    final loads = netlist.parts.whereType<LoadPart>().toList();
    final sources = netlist.parts.whereType<SourcePart>().toList();
    if (loads.isEmpty) _error(LadderErrorKind.missingLoad, const [], 'The circuit has no load.');
    if (sources.isEmpty) {
      _error(LadderErrorKind.missingSource, const [], 'The circuit has no source.');
    }
    if (loads.length > 1) {
      _error(LadderErrorKind.duplicatePart, loads.map((p) => p.id), 'Only one load is allowed.');
    }
    if (sources.length > 1) {
      _error(
        LadderErrorKind.duplicatePart,
        sources.map((p) => p.id),
        'Only one source is allowed.',
      );
    }

    // Wires.
    final wired = <String>{};
    for (final wire in netlist.wires) {
      final unknown = [wire.from, wire.to].where((e) => !_parent.containsKey(e) || e == _ground);
      if (unknown.isNotEmpty) {
        _error(LadderErrorKind.unknownEndpoint, [
          for (final e in unknown) e.split('.').first,
        ], 'A wire ends at "${unknown.first}", which does not exist.');
        continue;
      }
      wired
        ..add(wire.from)
        ..add(wire.to);
      _union(wire.from, wire.to);
    }
    for (final part in netlist.parts.whereType<GroundPart>()) {
      _union('${part.id}.a', _ground);
    }
    for (final entry in partOf.entries) {
      if (!wired.contains(entry.key)) {
        _error(LadderErrorKind.unconnectedTerminal, [
          entry.value.id,
        ], 'Terminal ${entry.key} is not connected.');
      }
    }
    if (errors.isNotEmpty) return LadderFailed(errors);

    final ground = _find(_ground);
    String node(Part part, String terminal) => _find('${part.id}.$terminal');

    // Open ends: a node (not ground) that only one terminal of all parts reaches.
    final terminalsAt = <String, List<String>>{};
    for (final key in partOf.keys) {
      terminalsAt.putIfAbsent(_find(key), () => []).add(key);
    }
    for (final MapEntry(key: n, value: keys) in terminalsAt.entries) {
      if (n != ground && keys.length == 1) {
        final part = partOf[keys.single]!;
        if (part is LoadPart || part is SourcePart) continue; // reported as no path below
        _error(LadderErrorKind.openEnd, [part.id], 'Terminal ${keys.single} leads nowhere.');
      }
    }

    // Elements as edges between nodes.
    final edges = <_Edge>[];
    for (final part in netlist.parts) {
      if (part is LumpedPart || part is LinePart) {
        final edge = _Edge(part, node(part, 'a'), node(part, 'b'));
        if (edge.a == edge.b) {
          _error(LadderErrorKind.shortedElement, [
            part.id,
          ], '${part.id} is shorted: both terminals are on the same node.');
        } else if (part is LinePart && edge.touches(ground)) {
          _error(LadderErrorKind.lineToGround, [
            part.id,
          ], 'Line ${part.id} goes to ground. Stubs are not supported yet.');
        } else {
          edges.add(edge);
        }
      }
    }
    if (errors.isNotEmpty || loads.length != 1 || sources.length != 1) {
      return LadderFailed(errors);
    }

    final load = loads.single, source = sources.single;
    final loadNode = node(load, 'a'), sourceNode = node(source, 'a');
    final shortened = [if (loadNode == ground) load.id, if (sourceNode == ground) source.id];
    if (shortened.isNotEmpty) {
      _error(
        LadderErrorKind.shortToGround,
        shortened,
        'The ${loadNode == ground ? 'load' : 'source'} is shorted to ground.',
      );
      return LadderFailed(errors);
    }

    final series = [
      for (final e in edges)
        if (!e.touches(ground)) e,
    ];
    final shunts = [
      for (final e in edges)
        if (e.touches(ground)) e,
    ];

    // Loops: a series edge whose ends stay connected without it lies on a cycle.
    final looped = <_Edge>[
      for (final e in series)
        if (_connected(e.a, e.b, [
          for (final o in series)
            if (o != e) o,
        ]))
          e,
    ];
    if (looped.isNotEmpty) {
      _error(
        LadderErrorKind.loop,
        looped.map((e) => e.part.id),
        'Parallel paths (a loop or a bridge) through ${_names(looped)}.',
      );
      return LadderFailed(errors);
    }

    // The main path: the series edges are a forest now, so the path is unique if it exists.
    final path = _path(loadNode, sourceNode, series);
    if (path == null) {
      // Joined only through ground: a node that should be on the path is wired to ground.
      if (_connected(loadNode, sourceNode, edges)) {
        final sides = {
          for (final e in series) ...[e.a, e.b],
          loadNode,
          sourceNode,
        }.where((n) => _connected(n, loadNode, series) || _connected(n, sourceNode, series));
        final grounded = [
          for (final e in shunts)
            if (sides.contains(e.other(ground))) e,
        ];
        _error(LadderErrorKind.shortToGround, [
          load.id,
          source.id,
          ...grounded.map((e) => e.part.id),
        ], 'The path from the load to the source is shorted to ground.');
      } else {
        _error(LadderErrorKind.noPath, [
          load.id,
          source.id,
        ], 'The load is not connected to the source.');
      }
      return LadderFailed(errors);
    }
    final (pathNodes, pathEdges) = path;
    final onPath = pathNodes.toSet();

    // Everything else must be a single shunt at a node of the path.
    final usedSeries = pathEdges.toSet();
    final branchEdges = [
      for (final e in series)
        if (!usedSeries.contains(e)) e,
    ];
    final strayShunts = [
      for (final e in shunts)
        if (!onPath.contains(e.other(ground))) e,
    ];
    if (branchEdges.isNotEmpty) {
      // A branch is attached to the path and reaches ground through more than one element.
      final branchNodes = {
        for (final e in branchEdges) ...[e.a, e.b],
      };
      final toGround = [
        for (final e in strayShunts)
          if (branchNodes.contains(e.other(ground))) e,
      ];
      final attached = branchEdges.any((e) => onPath.contains(e.a) || onPath.contains(e.b));
      if (attached && toGround.isNotEmpty) {
        final involved = [...branchEdges, ...toGround];
        _error(
          LadderErrorKind.shuntBranch,
          involved.map((e) => e.part.id),
          'More than one element in a branch to ground (${_names(involved)}). '
          'Only single elements are supported as shunts.',
        );
      } else {
        final involved = [...branchEdges, ...toGround];
        _error(
          LadderErrorKind.notOnPath,
          involved.map((e) => e.part.id),
          '${_names(involved)} ${involved.length == 1 ? 'is' : 'are'} not on the path '
          'from the load to the source.',
        );
      }
      strayShunts.removeWhere(toGround.contains);
    }
    if (strayShunts.isNotEmpty) {
      _error(
        LadderErrorKind.notOnPath,
        strayShunts.map((e) => e.part.id),
        '${_names(strayShunts)} ${strayShunts.length == 1 ? 'is' : 'are'} not connected to '
        'the path from the load to the source.',
      );
    }
    if (errors.isNotEmpty) return LadderFailed(errors);

    // Order: from the load, the shunts at each node, then the series element to the next.
    final stages = <LadderStage>[];
    for (var i = 0; i < pathNodes.length; i++) {
      for (final e in shunts) {
        if (e.other(ground) == pathNodes[i]) {
          stages.add(LadderStage(e.part.id, ShuntStage((e.part as LumpedPart).element)));
        }
      }
      if (i < pathEdges.length) {
        final part = pathEdges[i].part;
        stages.add(
          LadderStage(part.id, switch (part) {
            LumpedPart(:final element) => SeriesStage(element),
            LinePart(:final line) => LineStage(line),
            _ => throw StateError('not an element: ${part.id}'),
          }),
        );
      }
    }
    return LadderOk(
      Ladder(loadId: load.id, load: load.z, sourceId: source.id, source: source.z, stages: stages),
    );
  }

  static String _names(List<_Edge> edges) => edges.map((e) => e.part.id).join(', ');

  /// Whether [from] and [to] are connected by [edges].
  static bool _connected(String from, String to, List<_Edge> edges) {
    final seen = {from};
    final queue = [from];
    while (queue.isNotEmpty) {
      final n = queue.removeLast();
      if (n == to) return true;
      for (final e in edges) {
        if (!e.touches(n)) continue;
        final next = e.other(n);
        if (seen.add(next)) queue.add(next);
      }
    }
    return false;
  }

  /// The nodes and edges from [from] to [to] in the forest [edges], or null.
  static (List<String>, List<_Edge>)? _path(String from, String to, List<_Edge> edges) {
    final previous = <String, _Edge?>{from: null};
    final queue = [from];
    while (queue.isNotEmpty) {
      final n = queue.removeAt(0);
      if (n == to) break;
      for (final e in edges) {
        if (!e.touches(n)) continue;
        final next = e.other(n);
        if (!previous.containsKey(next)) {
          previous[next] = e;
          queue.add(next);
        }
      }
    }
    if (!previous.containsKey(to)) return null;
    final nodes = [to];
    final path = <_Edge>[];
    while (nodes.last != from) {
      final e = previous[nodes.last]!;
      path.add(e);
      nodes.add(e.other(nodes.last));
    }
    return (nodes.reversed.toList(), path.reversed.toList());
  }
}
