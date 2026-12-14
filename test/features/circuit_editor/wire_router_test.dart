import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/features/circuit_editor/circuit_model.dart';
import 'package:hiquency/rf/rf.dart';

/// All grid points of a route, ends included.
List<Offset> gridPoints(List<Offset> route) {
  final points = <Offset>[route.first];
  for (var k = 1; k < route.length; k++) {
    final a = route[k - 1], b = route[k];
    final steps = (b - a).distance.round();
    for (var s = 1; s <= steps; s++) {
      points.add(a + (b - a) * (s / steps));
    }
  }
  return points;
}

/// Checks the routes of [doc]: right angles on the grid, ends at the endpoints, no point inside
/// a part body or on another connection point, and no stretch shared by two wires.
void expectCleanRoutes(CircuitDoc doc) {
  final edges = <String, String>{};
  final connections = {
    for (final (_, at) in doc.terminals) at,
    for (final j in doc.junctions) j.position,
  };
  for (final w in doc.wires) {
    final route = doc.wireRoute(w)!;
    expect(route.first, doc.endpointPosition(w.from), reason: w.id);
    expect(route.last, doc.endpointPosition(w.to), reason: w.id);
    for (var k = 1; k < route.length; k++) {
      final d = route[k] - route[k - 1];
      expect(d.dx == 0 || d.dy == 0, isTrue, reason: '${w.id}: $route');
    }
    final points = gridPoints(route);
    for (final p in points.sublist(1, points.length - 1)) {
      expect(connections.contains(p), isFalse, reason: '${w.id} passes the connection $p');
      for (final part in doc.parts) {
        expect(part.bounds.contains(p), isFalse, reason: '${w.id} passes through ${part.id} at $p');
      }
    }
    for (var k = 1; k < points.length; k++) {
      final a = points[k - 1], b = points[k];
      final key = a.dx + a.dy < b.dx + b.dy ? '$a$b' : '$b$a';
      expect(edges[key], isNull, reason: '${w.id} runs along ${edges[key]} at $key');
      edges[key] = w.id;
    }
  }
}

void main() {
  test('the example: straight wires along the leads', () {
    final doc = CircuitDoc.example();
    expect(doc.routes['w1'], [const Offset(2, 4), const Offset(4, 4)]);
    expect(doc.routes['w6'], [const Offset(16, 4), const Offset(22, 4)]);
    expectCleanRoutes(doc);
  });

  test('around a part in the way, and past no other terminal', () {
    final doc = CircuitDoc(
      frequency: 1e9,
      parts: const [EditorPart(id: 'R1', kind: PartKind.resistor, position: Offset(5, 0))],
      junctions: const [Junction('a', Offset.zero), Junction('b', Offset(10, 0))],
      wires: const [EditorWire('w1', 'a', 'b')],
    );
    final route = doc.routes['w1']!;
    expect(route.length, greaterThan(2));
    expectCleanRoutes(doc);
  });

  test('a part moved onto a wire: the wire goes around it (the tablet case)', () {
    var doc = CircuitDoc.example();
    // R1 upright on the wire from TL1 to L1, wired from the TL1 side to j1 and to ground.
    doc = doc.copyWith(
      parts: [
        ...doc.parts,
        const EditorPart(id: 'R1', kind: PartKind.resistor, position: Offset(9, 4), rotation: 1),
      ],
      wires: [
        ...doc.wires,
        const EditorWire('w7', 'R1.a', 'TL1.b'),
        const EditorWire('w8', 'R1.b', 'GND1.a'),
      ],
    );
    expectCleanRoutes(doc);
    // Three branches at TL1.b (lead, w2, w7): a dot there; the example's j1 has three wires.
    expect(doc.connectionDots, containsAll([const Offset(8, 4), const Offset(16, 4)]));
  });

  test('wires do not run along each other', () {
    // Two wires between neighbouring junction pairs on one line.
    final doc = CircuitDoc(
      frequency: 1e9,
      parts: const [],
      junctions: const [
        Junction('a', Offset.zero),
        Junction('b', Offset(8, 0)),
        Junction('c', Offset(0, 1)),
        Junction('d', Offset(8, 1)),
        Junction('e', Offset(4, -3)),
        Junction('f', Offset(4, 4)),
      ],
      wires: const [
        EditorWire('w1', 'a', 'b'),
        EditorWire('w2', 'c', 'd'),
        EditorWire('w3', 'e', 'f'), // crosses both, does not run along them
      ],
    );
    expectCleanRoutes(doc);
    // Three nets crossing: no dots.
    expect(doc.connectionDots, isEmpty);
    expect(doc.nets['a'], isNot(doc.nets['c']));
  });

  test('falls back to the simple route when boxed in', () {
    // A junction inside a part body cannot leave it.
    final doc = CircuitDoc(
      frequency: 1e9,
      parts: const [EditorPart(id: 'load', kind: PartKind.load, position: Offset.zero)],
      junctions: const [Junction('a', Offset(0, 1)), Junction('b', Offset(6, 1))],
      wires: const [EditorWire('w1', 'a', 'b')],
    );
    expect(doc.routes['w1'], routeWire(const Offset(0, 1), null, const Offset(6, 1), null));
    // An empty document and a wire to itself.
    expect(CircuitDoc(frequency: 1, parts: const []).routes, isEmpty);
    final self = CircuitDoc(
      frequency: 1,
      parts: const [],
      junctions: const [Junction('a', Offset.zero)],
      wires: const [EditorWire('w1', 'a', 'a')],
    );
    expect(self.routes['w1'], [Offset.zero, Offset.zero]);
  });

  test('dots and open ends', () {
    final doc = CircuitDoc.example();
    expect(doc.connectionDots, [const Offset(16, 4)]);
    expect(doc.openEnds, isEmpty);
    final open = doc.copyWith(
      junctions: [...doc.junctions, const Junction('j9', Offset(30, 30))],
      wires: [
        for (final w in doc.wires)
          if (w.id != 'w6') w,
      ],
    );
    // j1 is now a bend (two wires), src.a and j9 are open.
    expect(open.connectionDots, isEmpty);
    expect(open.openEnds, containsAll([const Offset(30, 30), const Offset(22, 4)]));
  });
}
