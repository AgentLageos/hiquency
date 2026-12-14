import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/app.dart';
import 'package:hiquency/features/circuit_editor/circuit_editor_view.dart';
import 'package:hiquency/features/circuit_editor/circuit_model.dart';
import 'package:hiquency/features/circuit_editor/circuit_notifier.dart';
import 'package:hiquency/features/circuit_editor/editor_painter.dart';
import 'package:hiquency/rf/rf.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('notifier', () {
    late ProviderContainer container;
    late CircuitNotifier notifier;
    CircuitDoc doc() => container.read(circuitProvider);
    List<String> order() => switch (container.read(ladderProvider)) {
      LadderOk(:final ladder) => [for (final s in ladder.stages) s.partId],
      LadderFailed(:final errors) => ['failed: $errors'],
    };

    setUp(() {
      container = ProviderContainer();
      notifier = container.read(circuitProvider.notifier);
    });
    tearDown(() => container.dispose());

    test('insert a free part into a wire: in series, turned along it', () {
      notifier.addPart(PartKind.resistor, const Offset(19, 7));
      expect(notifier.insertIntoWire('R1', 'w6'), isTrue);
      final r = doc().part('R1')!;
      expect(r.position, const Offset(19, 4));
      expect(r.rotation, 0);
      expect(order(), ['TL1', 'L1', 'C1', 'R1']);
      // A vertical wire: the part turns; a = toward the wire's start (j1 above).
      notifier.addPart(PartKind.inductor, const Offset(17, 5));
      expect(notifier.insertIntoWire('L2', 'w4'), isTrue);
      expect(doc().part('L2')!.rotation, 1);
      expect(doc().wires.any((w) => w.touches('j1') && w.touches('L2.a')), isTrue);
      // Connected parts, non-elements, unknown wires: no.
      expect(notifier.insertIntoWire('L1', 'w1'), isFalse);
      notifier.addPart(PartKind.ground, const Offset(3, 9));
      expect(notifier.insertIntoWire('GND2', 'w1'), isFalse);
      expect(notifier.insertIntoWire('R1', 'nope'), isFalse);
    });

    test('add a new part into a wire', () {
      final id = notifier.addPartIntoWire(PartKind.capacitor, 'w6');
      expect(id, 'C2');
      expect(order(), ['TL1', 'L1', 'C1', 'C2']);
      expect(notifier.addPartIntoWire(PartKind.ground, 'w1'), isNull);
      expect(notifier.addPartIntoWire(PartKind.resistor, 'nope'), isNull);
    });

    test('reconnect a wire end', () {
      // Move the j1 end of w6 (j1 → src) to L1.b: same node. j1 keeps two wires and is joined.
      expect(notifier.reconnect('w6', atStart: true, endpoint: 'L1.b'), isTrue);
      expect(doc().wires.firstWhere((w) => w.id == 'w6').from, 'L1.b');
      expect(doc().junction('j1'), isNull);
      expect(order(), ['TL1', 'L1', 'C1']);
      // Not onto its own other end, not onto an unknown endpoint, not where it is already.
      expect(notifier.reconnect('w6', atStart: true, endpoint: 'src.a'), isFalse);
      expect(notifier.reconnect('w6', atStart: true, endpoint: 'nope'), isFalse);
      expect(notifier.reconnect('w6', atStart: true, endpoint: 'L1.b'), isFalse);
      final toC1 = doc().wires.firstWhere((w) => w.touches('C1.a'));
      // Not onto something the other end reaches anyway: w6's source end onto C1.a, which
      // L1.b already reaches through the wire to C1 (a loop).
      expect(notifier.reconnect('w6', atStart: false, endpoint: 'C1.a'), isFalse);
      // Moving the L1 end of the wire to C1 over to TL1.b: C1 becomes a shunt before L1.
      expect(notifier.reconnect(toC1.id, atStart: toC1.to == 'C1.a', endpoint: 'TL1.b'), isTrue);
      expect(order(), ['TL1', 'C1', 'L1']);
    });

    test('disconnect a part', () {
      expect(notifier.disconnect('C1'), isTrue);
      expect(doc().isConnected('C1.a'), isFalse);
      expect(doc().isConnected('C1.b'), isFalse);
      expect(doc().junction('j1'), isNull);
      expect(doc().isConnected('GND1.a'), isFalse);
      expect(notifier.disconnect('C1'), isFalse);
    });

    test('tidying: loops, dangling junctions, self wires', () {
      final messy = doc().copyWith(
        junctions: [
          ...doc().junctions,
          const Junction('j7', Offset(30, 30)),
          const Junction('j8', Offset(31, 30)),
        ],
        wires: [
          ...doc().wires,
          const EditorWire('x1', 'L1.b', 'src.a'), // closes a loop through j1
          const EditorWire('x2', 'j7', 'j7'), // to itself
          const EditorWire('x3', 'j7', 'j8'), // dangling pair
          const EditorWire('x4', 'TL1.a', 'nope'), // missing end
        ],
      );
      notifier.replace(messy);
      expect(doc().wires.map((w) => w.id), ['w1', 'w2', 'w3', 'w4', 'w5', 'w6']);
      expect(doc().junctions.map((j) => j.id), ['j1']);
      final clean = CircuitDoc.example();
      expect(clean.normalized(), same(clean));
    });

    test('reconnect onto a wire splits it', () {
      expect(
        notifier.reconnectToWire('w5', atStart: false, targetId: 'w1', point: const Offset(3, 4)),
        isTrue,
      );
      expect(doc().junctions.map((j) => j.id), contains('j2'));
      expect(doc().wires.firstWhere((w) => w.id == 'w5').to, 'j2');
      expect(
        notifier.reconnectToWire('w5', atStart: false, targetId: 'w5', point: Offset.zero),
        isFalse,
      );
      expect(
        notifier.reconnectToWire('w5', atStart: false, targetId: 'nope', point: Offset.zero),
        isFalse,
      );
    });

    test('undo and redo, one step per operation and per gesture', () {
      HistoryState history() => container.read(historyProvider);
      expect(history().canUndo, isFalse);
      final original = doc();
      notifier.addPart(PartKind.resistor, const Offset(30, 30));
      notifier.rotatePart('R1');
      expect(history().canUndo, isTrue);
      notifier.undo();
      expect(doc().part('R1')!.rotation, 0);
      expect(history().canRedo, isTrue);
      notifier.redo();
      expect(doc().part('R1')!.rotation, 1);
      notifier.undo();
      notifier.undo();
      expect(doc(), same(original));
      expect(history().canUndo, isFalse);
      notifier.undo(); // nothing left
      // A drag of many moves is one step; a drag that ends where it began is none.
      notifier.beginGesture();
      for (var x = 13; x <= 18; x++) {
        notifier.movePart('L1', Offset(x.toDouble(), 4));
      }
      notifier.endGesture();
      notifier.beginGesture();
      notifier.movePart('L1', const Offset(18, 4));
      notifier.endGesture();
      notifier.undo();
      expect(doc().part('L1')!.position, const Offset(12, 4));
      expect(history().canUndo, isFalse);
      // A new change clears redo.
      notifier.setFrequency(1e9);
      expect(history().canRedo, isFalse);
      // Moving a junction onto its own grid point changes nothing.
      final before = doc();
      notifier.moveJunction('j1', const Offset(16.2, 4));
      notifier.moveJunction('nope', Offset.zero);
      notifier.movePart('nope', Offset.zero);
      notifier.delete('nope');
      expect(doc(), same(before));
    });
  });

  group('editor', () {
    late ProviderContainer container;
    CircuitDoc doc() => container.read(circuitProvider);

    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const HiquencyApp()),
      );
      await tester.pump();
    }

    Finder editorPaint() => find.descendant(
      of: find.byType(CircuitEditorView),
      matching: find.byWidgetPredicate((w) => w is CustomPaint && w.painter is EditorPainter),
    );
    EditorPainter painter(WidgetTester tester) =>
        tester.widget<CustomPaint>(editorPaint()).painter! as EditorPainter;
    Offset screen(WidgetTester tester, Offset g) =>
        tester.getTopLeft(editorPaint()) + painter(tester).transform.toScreen(g * gridPx);

    testWidgets('drag a new part onto a wire: inserted, one undo step', (tester) async {
      await pumpApp(tester);
      container.read(circuitProvider.notifier).addPart(PartKind.resistor, const Offset(19, 8));
      await tester.pump();
      final from = screen(tester, const Offset(19, 8.3));
      final to = screen(tester, const Offset(19, 4.3));
      final gesture = await tester.startGesture(from);
      for (var i = 1; i <= 8; i++) {
        await gesture.moveTo(Offset.lerp(from, to, i / 8)!);
        await tester.pump();
      }
      expect(painter(tester).insertTarget, 'w6');
      await gesture.up();
      await tester.pump();
      expect(doc().wires.any((w) => w.touches('R1.a') && w.touches('j1')), isTrue);
      expect(doc().wires.any((w) => w.touches('R1.b') && w.touches('src.a')), isTrue);
      expect(painter(tester).insertTarget, isNull);
      await tester.tap(find.byKey(const Key('undo')));
      await tester.pump();
      expect(doc().part('R1')!.position, const Offset(19, 8));
      expect(doc().isConnected('R1.a'), isFalse);
      await tester.tap(find.byKey(const Key('redo')));
      await tester.pump();
      expect(doc().isConnected('R1.a'), isTrue);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    });

    testWidgets('with a wire selected, the palette inserts into it', (tester) async {
      await pumpApp(tester);
      await tester.tapAt(screen(tester, const Offset(19, 4)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(container.read(selectionProvider), 'w6');
      expect(find.text('R, L, C and TL go into w6'), findsOneWidget);
      await tester.tap(find.byKey(const Key('add-inductor')));
      await tester.pump();
      expect(container.read(selectionProvider), 'L2');
      expect(doc().wires.any((w) => w.touches('L2.a') && w.touches('j1')), isTrue);
      expect(find.text('series L 10 nH'), findsOneWidget);
    });

    testWidgets('drag the end of a selected wire to another terminal', (tester) async {
      await pumpApp(tester);
      container.read(selectionProvider.notifier).select('w4');
      await tester.pump();
      // w4 runs from j1 (16, 4) to C1.a (16, 6): move its j1 end to TL1.b (8, 4).
      final from = screen(tester, const Offset(16, 4));
      final to = screen(tester, const Offset(8, 4));
      await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 300));
      await tester.pump();
      expect(doc().wires.firstWhere((w) => w.id == 'w4').from, 'TL1.b');
      expect(find.text('shunt C 1.47 pF'), findsOneWidget);
      // And onto a wire: the C1 end of w4 onto w6 makes a junction there.
      final c1 = screen(tester, const Offset(16, 6));
      final onW6 = screen(tester, const Offset(20, 4));
      await tester.timedDragFrom(c1, onW6 - c1, const Duration(milliseconds: 300));
      await tester.pump();
      final w4 = doc().wires.firstWhere((w) => w.id == 'w4');
      expect(doc().junction(w4.to)!.position, const Offset(20, 4));
    });

    testWidgets('keyboard: Ctrl+Z, Ctrl+Y, Delete', (tester) async {
      await pumpApp(tester);
      container.read(selectionProvider.notifier).select('C1');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(doc().part('C1'), isNull);
      expect(container.read(selectionProvider), isNull);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(doc().part('C1'), isNotNull);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(doc().part('C1'), isNull);
      // Backspace with nothing selected does nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(doc().parts, hasLength(5));
    });
  });
}
