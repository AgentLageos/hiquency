import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/features/circuit_editor/circuit_model.dart';
import 'package:hiquency/features/circuit_editor/circuit_notifier.dart';
import 'package:hiquency/rf/rf.dart';

void main() {
  group('model', () {
    test('rotation and terminals', () {
      expect(rotate(const Offset(2, 1), 0), const Offset(2, 1));
      expect(rotate(const Offset(2, 1), 1), const Offset(-1, 2));
      expect(rotate(const Offset(2, 1), 2), const Offset(-2, -1));
      expect(rotate(const Offset(2, 1), 3), const Offset(1, -2));
      expect(rotate(const Offset(2, 1), 5), const Offset(-1, 2));
      final c = CircuitDoc.example().part('C1')!;
      expect(c.terminal('a'), const Offset(16, 6));
      expect(c.terminal('b'), const Offset(16, 10));
      expect(c.bounds.contains(const Offset(16, 8)), isTrue);
      expect(c.bounds.width, lessThan(c.bounds.height));
    });

    test('the example is the matched ladder', () {
      final doc = CircuitDoc.example();
      final result = deriveLadder(doc.toNetlist());
      expect(result, isA<LadderOk>());
      final ladder = (result as LadderOk).ladder;
      expect([for (final s in ladder.stages) s.partId], ['TL1', 'L1', 'C1']);
      expect(ladder.chain.solve(doc.frequency).figures().returnLossDb, greaterThan(50));
      for (final (endpoint, _) in doc.terminals) {
        expect(doc.isConnected(endpoint), isTrue, reason: endpoint);
      }
    });

    test('endpoints and ids', () {
      final doc = CircuitDoc.example();
      expect(doc.endpointPosition('j1'), const Offset(16, 4));
      expect(doc.endpointPosition('load.a'), const Offset(2, 4));
      expect(doc.endpointPosition('nope'), isNull);
      expect(doc.endpointPosition('L1.c'), isNull);
      expect(doc.endpointPosition('X9.a'), isNull);
      expect(doc.freshId('L'), 'L2');
      expect(doc.freshId('R'), 'R1');
      expect(doc.freshId('w'), 'w7');
      expect(doc.junction('j9'), isNull);
    });

    test('new parts and their rf parts', () {
      for (final kind in PartKind.values) {
        final part = newPart(kind, '${idPrefix(kind)}1', const Offset(1, 2));
        expect(part.kind, kind);
        expect(part.isElement, kind.index <= PartKind.line.index);
        final rf = part.toRf();
        expect(rf.kind, kind);
        expect(rf.terminals.length, part.localTerminals.length);
        expect(part.bounds.isEmpty, isFalse);
      }
      final source = newPart(PartKind.source, 'src', Offset.zero);
      final complex = source.copyWith(impedance: const Complex(20, 5));
      expect((complex.toRf() as SourcePart).z, const Complex(20, 5));
      expect(complex.copyWith(clearImpedance: true).impedance, isNull);
    });

    test('hit test', () {
      final doc = CircuitDoc.example();
      expect((hitTest(doc, const Offset(10.1, 4), 0.5) as TerminalHit).endpoint, 'L1.a');
      expect((hitTest(doc, const Offset(16, 4.1), 0.5) as JunctionHit).id, 'j1');
      expect((hitTest(doc, const Offset(12, 4.3), 0.5) as PartHit).id, 'L1');
      final wire = hitTest(doc, const Offset(19, 4.2), 0.5) as WireHit;
      expect(wire.id, 'w6');
      expect(wire.point, const Offset(19, 4));
      expect(hitTest(doc, const Offset(30, 30), 0.5), isNull);
      // Ignoring a part: its terminals, body and wires.
      expect(hitTest(doc, const Offset(12, 4.3), 0.5, exceptPart: 'L1'), isNull);
      expect(hitTest(doc, const Offset(10.1, 4), 0.5, exceptPart: 'L1'), isNull);
    });

    test('wires run at right angles', () {
      const right = Offset(1, 0), left = Offset(-1, 0), up = Offset(0, -1), down = Offset(0, 1);
      // Aligned: straight, also from a lead pointing across (the load's lead up, wire sideways).
      expect(routeWire(Offset.zero, right, const Offset(5, 0), left), [
        Offset.zero,
        const Offset(5, 0),
      ]);
      expect(routeWire(Offset.zero, up, const Offset(5, 0), left), [
        Offset.zero,
        const Offset(5, 0),
      ]);
      // A horizontal and a vertical lead: one corner, leaving each along its lead.
      expect(routeWire(Offset.zero, right, const Offset(4, 3), up), [
        Offset.zero,
        const Offset(4, 0),
        const Offset(4, 3),
      ]);
      expect(routeWire(Offset.zero, down, const Offset(4, 3), left), [
        Offset.zero,
        const Offset(0, 3),
        const Offset(4, 3),
      ]);
      // Both horizontal: a Z turning halfway, on the grid.
      expect(routeWire(Offset.zero, right, const Offset(5, 3), left), [
        Offset.zero,
        const Offset(3, 0),
        const Offset(3, 3),
        const Offset(5, 3),
      ]);
      expect(routeWire(Offset.zero, down, const Offset(3, 4), up), [
        Offset.zero,
        const Offset(0, 2),
        const Offset(3, 2),
        const Offset(3, 4),
      ]);
      // A Z whose middle lands on an end loses the zero-length leg.
      expect(routeWire(Offset.zero, right, const Offset(1, 3), left), [
        Offset.zero,
        const Offset(1, 0),
        const Offset(1, 3),
      ]);
      // Junctions take the other direction; two junctions: horizontal first.
      expect(routeWire(Offset.zero, right, const Offset(4, 3), null), [
        Offset.zero,
        const Offset(4, 0),
        const Offset(4, 3),
      ]);
      expect(routeWire(Offset.zero, null, const Offset(4, 3), left), [
        Offset.zero,
        const Offset(0, 3),
        const Offset(4, 3),
      ]);
      expect(routeWire(Offset.zero, null, const Offset(4, 3), null), [
        Offset.zero,
        const Offset(4, 0),
        const Offset(4, 3),
      ]);
      // The other end behind the terminal: out along the lead first, then turn.
      expect(routeWire(Offset.zero, left, const Offset(4, -3), null), [
        Offset.zero,
        const Offset(-1, 0),
        const Offset(-1, -3),
        const Offset(4, -3),
      ]);
      expect(routeWire(const Offset(4, -3), null, Offset.zero, left), [
        const Offset(4, -3),
        const Offset(-1, -3),
        const Offset(-1, 0),
        Offset.zero,
      ]);
      // Straight behind: around (U).
      expect(routeWire(Offset.zero, left, const Offset(5, 0), null), [
        Offset.zero,
        const Offset(-1, 0),
        const Offset(-1, 2),
        const Offset(5, 2),
        const Offset(5, 0),
      ]);
      // Every leg of every wire is horizontal or vertical, also after moving a part.
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(circuitProvider.notifier).movePart('L1', const Offset(12, 7));
      final doc = container.read(circuitProvider);
      for (final w in doc.wires) {
        final route = doc.wireRoute(w)!;
        for (var i = 1; i < route.length; i++) {
          final d = route[i] - route[i - 1];
          expect(d.dx == 0 || d.dy == 0, isTrue, reason: '${w.id}: $route');
        }
      }
      expect(doc.endpointDirection('C1.a'), const Offset(0, -1));
      expect(doc.endpointDirection('j1'), isNull);
      expect(doc.endpointDirection('X.a'), isNull);
      expect(doc.wireRoute(const EditorWire('x', 'X.a', 'j1')), isNull);
      // Wires are hit along their corners.
      final wire = hitTest(doc, const Offset(9.1, 5.5), 0.3) as WireHit;
      expect(wire.id, 'w2');
      expect((wire.point - const Offset(9, 5.5)).distance, lessThan(1e-9));
      expect(
        nearestOnPolyline(const Offset(9, 9), [Offset.zero, const Offset(0, 4)]),
        const Offset(0, 4),
      );
    });

    test('nearest point and snapping', () {
      expect(
        nearestOnSegment(const Offset(1, 5), Offset.zero, const Offset(4, 0)),
        const Offset(1, 0),
      );
      expect(
        nearestOnSegment(const Offset(9, 5), Offset.zero, const Offset(4, 0)),
        const Offset(4, 0),
      );
      expect(nearestOnSegment(const Offset(9, 5), Offset.zero, Offset.zero), Offset.zero);
      expect(snap(const Offset(1.4, -2.6)), const Offset(1, -3));
    });
  });

  group('notifier', () {
    late ProviderContainer container;
    late CircuitNotifier notifier;
    CircuitDoc doc() => container.read(circuitProvider);

    setUp(() {
      container = ProviderContainer();
      notifier = container.read(circuitProvider.notifier);
    });
    tearDown(() => container.dispose());

    test('add, move, rotate, update', () {
      final id = notifier.addPart(PartKind.resistor, const Offset(3.4, 7.6));
      expect(id, 'R1');
      expect(doc().part('R1')!.position, const Offset(3, 8));
      notifier.movePart('R1', const Offset(5.2, 1.9));
      expect(doc().part('R1')!.position, const Offset(5, 2));
      notifier.rotatePart('R1');
      notifier.rotatePart('R1');
      notifier.rotatePart('R1');
      notifier.rotatePart('R1');
      expect(doc().part('R1')!.rotation, 0);
      notifier.updatePart('R1', (p) => p.copyWith(value: 75));
      expect(doc().part('R1')!.value, 75);
      notifier.moveJunction('j1', const Offset(16.2, 3.8));
      expect(doc().junction('j1')!.position, const Offset(16, 4));
      expect(container.read(ladderProvider), isA<LadderFailed>());
    });

    test('delete parts and wires; junctions with two wires are joined', () {
      notifier.delete('C1');
      expect(doc().part('C1'), isNull);
      expect(doc().wires.any((w) => w.touches('C1.a') || w.touches('C1.b')), isFalse);
      // j1 is left with two wires: joined into one, L1.b straight to the source.
      expect(doc().junction('j1'), isNull);
      expect(doc().wires.any((w) => w.touches('L1.b') && w.touches('src.a')), isTrue);
      notifier.delete('j9');
      expect(doc().parts, hasLength(5));
    });

    test('connect', () {
      notifier.addPart(PartKind.resistor, const Offset(30, 30));
      expect(notifier.connect('R1.a', 'R1.a'), isFalse);
      expect(notifier.connect('R1.a', 'nowhere'), isFalse);
      expect(notifier.connect('R1.a', 'R1.b'), isTrue);
      expect(notifier.connect('R1.b', 'R1.a'), isFalse);
      // Already connected through other wires: nothing.
      expect(notifier.connect('L1.b', 'C1.a'), isFalse);
      expect(notifier.connect('L1.b', 'j1'), isFalse);
      expect(doc().wires.last.id, 'w7');
    });

    test('connect to a wire splits it with a junction', () {
      notifier.addPart(PartKind.ground, const Offset(19, 9));
      notifier.connectToWire('GND2.a', 'w6', const Offset(19, 4));
      final j = doc().junction('j2')!;
      expect(j.position, const Offset(19, 4));
      expect(doc().wires.any((w) => w.touches('j1') && w.touches('src.a')), isFalse);
      expect(doc().wires.where((w) => w.touches('j2')), hasLength(3));
      // Unknown wire or a wire that already ends there: nothing happens.
      final before = doc();
      notifier.connectToWire('GND2.a', 'w99', Offset.zero);
      notifier.connectToWire('j1', 'w4', Offset.zero);
      expect(doc(), same(before));
      expect(container.read(ladderProvider), isA<LadderFailed>());
    });

    test('frequency, replace and selection', () {
      notifier.setFrequency(1e9);
      expect(doc().frequency, 1e9);
      expect(() => notifier.setFrequency(0), throwsArgumentError);
      notifier.replace(CircuitDoc(frequency: 5, parts: const []));
      expect(doc().parts, isEmpty);
      final selection = container.read(selectionProvider.notifier);
      selection.toggle('L1');
      expect(container.read(selectionProvider), 'L1');
      selection.toggle('L1');
      expect(container.read(selectionProvider), isNull);
      selection.select('C1');
      expect(container.read(selectionProvider), 'C1');
    });
  });
}
