import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/app.dart';
import 'package:hiquency/features/circuit_editor/circuit_editor_view.dart';
import 'package:hiquency/features/circuit_editor/circuit_model.dart';
import 'package:hiquency/features/circuit_editor/circuit_notifier.dart';
import 'package:hiquency/features/circuit_editor/editor_painter.dart';
import 'package:hiquency/rf/rf.dart';
import 'package:material_ui/material_ui.dart';

late ProviderContainer container;

Future<void> pumpApp(WidgetTester tester, {Size size = const Size(1280, 800)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const HiquencyApp()),
  );
  await tester.pump();
}

CircuitDoc doc() => container.read(circuitProvider);

Finder get editorPaint => find.descendant(
  of: find.byType(CircuitEditorView),
  matching: find.byWidgetPredicate((w) => w is CustomPaint && w.painter is EditorPainter),
);

/// The screen position of the grid point [g].
Offset screen(WidgetTester tester, Offset g) {
  final painter = tester.widget<CustomPaint>(editorPaint).painter! as EditorPainter;
  return tester.getTopLeft(editorPaint) + painter.transform.toScreen(g * gridPx);
}

void main() {
  testWidgets('add a part from the palette', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('add-resistor')));
    await tester.pump();
    expect(doc().part('R1'), isNotNull);
    expect(container.read(selectionProvider), 'R1');
    expect(find.text('R1 · Resistor'), findsOneWidget);
    expect(find.text('Not a ladder network'), findsOneWidget);
    expect(find.textContaining('R1.a is not connected'), findsOneWidget);
  });

  testWidgets('drag a part: hits where the finger went down', (tester) async {
    await pumpApp(tester);
    final before = doc().part('L1')!.position;
    // Grab the inductor just above its centre and drag down by 5 grid units.
    final from = screen(tester, before + const Offset(0, -0.4));
    final to = screen(tester, before + const Offset(0, 4.6));
    await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 300));
    await tester.pump();
    expect(doc().part('L1')!.position, before + const Offset(0, 5));
    expect(container.read(selectionProvider), 'L1');
  });

  testWidgets('wire a terminal to a terminal, then to a wire', (tester) async {
    await pumpApp(tester);
    container.read(circuitProvider.notifier).addPart(PartKind.capacitor, const Offset(8, 10));
    await tester.pump();
    final c2 = doc().part('C2')!;
    // C2.a onto L1.a.
    var from = screen(tester, c2.terminal('a'));
    var to = screen(tester, doc().part('L1')!.terminal('a'));
    await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 300));
    await tester.pump();
    expect(doc().wires.any((w) => w.touches('C2.a') && w.touches('L1.a')), isTrue);
    // C2.b onto the wire from j1 to the source, between grid points: a junction on the grid.
    from = screen(tester, c2.terminal('b'));
    to = screen(tester, const Offset(19.2, 4.1));
    await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 300));
    await tester.pump();
    final junction = doc().junctions.firstWhere((j) => j.id != 'j1');
    expect(junction.position, const Offset(19, 4));
    expect(doc().wires.any((w) => w.touches('C2.b') && w.touches(junction.id)), isTrue);
    // Dropping in the open does nothing.
    final wires = doc().wires.length;
    from = screen(tester, doc().part('C2')!.terminal('a'));
    to = screen(tester, const Offset(0, 20));
    await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 300));
    await tester.pump();
    expect(doc().wires.length, wires);
  });

  testWidgets('drag a junction', (tester) async {
    await pumpApp(tester);
    final from = screen(tester, const Offset(16, 4));
    final to = screen(tester, const Offset(16, 2));
    await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 300));
    await tester.pump();
    expect(doc().junction('j1')!.position, const Offset(16, 2));
  });

  testWidgets('drag the empty canvas pans; the wheel zooms; double tap fits', (tester) async {
    await pumpApp(tester);
    EditorPainter painter() => tester.widget<CustomPaint>(editorPaint).painter! as EditorPainter;
    final start = painter().transform;
    final from = screen(tester, const Offset(4, 14));
    await tester.timedDragFrom(from, const Offset(60, 30), const Duration(milliseconds: 300));
    await tester.pump();
    final moved = painter().transform.offset - start.offset;
    expect(moved.dx, closeTo(60, 1e-6));
    expect(moved.dy, closeTo(30, 1e-6));
    expect(doc().part('L1')!.position, const Offset(12, 4));
    await tester.tapAt(from);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(from);
    await tester.pumpAndSettle();
    expect(painter().transform, start);
  });

  testWidgets('tap selects parts and wires; delete from the inspector', (tester) async {
    await pumpApp(tester);
    await tester.tapAt(screen(tester, const Offset(19, 4)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(selectionProvider), 'w6');
    expect(find.text('Wire w6'), findsOneWidget);
    await tester.tap(find.byKey(const Key('delete')));
    await tester.pump();
    expect(doc().wires.any((w) => w.id == 'w6'), isFalse);
    expect(find.text('Not a ladder network'), findsOneWidget);

    await tester.tapAt(screen(tester, const Offset(12, 4.3)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(selectionProvider), 'L1');
    await tester.tap(find.byKey(const Key('rotate')));
    await tester.pump();
    expect(doc().part('L1')!.rotation, 1);

    await tester.tapAt(screen(tester, const Offset(4, 16)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(selectionProvider), isNull);
  });

  testWidgets('edit values in the inspector', (tester) async {
    await pumpApp(tester);
    container.read(selectionProvider.notifier).select('L1');
    await tester.pump();
    final field = find.widgetWithText(TextField, 'Inductance');
    await tester.enterText(field, 'abc');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Not a number'), findsOneWidget);
    await tester.enterText(field, '-1n');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Must be > 0'), findsOneWidget);
    await tester.enterText(field, '2.2nH');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(doc().part('L1')!.value, closeTo(2.2e-9, 1e-21));
    expect(find.text('series L 2.2 nH'), findsOneWidget);

    // Frequency.
    await tester.enterText(find.widgetWithText(TextField, 'Frequency f'), '1G');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(doc().frequency, 1e9);
  });

  testWidgets('line: unit switch converts, other units shown, velocity factor checked', (
    tester,
  ) async {
    await pumpApp(tester);
    container.read(selectionProvider.notifier).select('TL1');
    await tester.pump();
    expect(find.textContaining('21.6 °'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('TL1.unit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('°').last);
    await tester.pumpAndSettle();
    final length = doc().part('TL1')!.length!;
    expect(length.unit, LengthUnit.degrees);
    expect(length.value, closeTo(21.6, 1e-9));
    await tester.enterText(find.widgetWithText(TextField, 'Velocity factor'), '1.5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Must be in (0, 1]'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Velocity factor'), '0.66');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(doc().part('TL1')!.velocityFactor, 0.66);
    await tester.enterText(find.widgetWithText(TextField, 'Characteristic impedance Z₀'), '75');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(doc().part('TL1')!.z0, 75);
    await tester.enterText(find.widgetWithText(TextField, 'Length'), '90');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(doc().part('TL1')!.length, LineLength.degrees(90));
  });

  testWidgets('load and complex source', (tester) async {
    await pumpApp(tester);
    container.read(selectionProvider.notifier).select('load');
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Reactance Im Z'), '-20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(doc().part('load')!.impedance, const Complex(25, -20));
    await tester.enterText(find.widgetWithText(TextField, 'Resistance Re Z'), '-5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Must be ≥ 0'), findsOneWidget);

    container.read(selectionProvider.notifier).select('src');
    await tester.pump();
    expect(find.text('Target'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('src.complex')));
    await tester.pump();
    expect(doc().part('src')!.impedance, const Complex(50));
    expect(find.text('Target'), findsOneWidget);
    expect(find.text('ML'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Resistance Re Z'), '0');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Must be > 0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('src.complex')));
    await tester.pump();
    expect(doc().part('src')!.impedance, isNull);
  });

  testWidgets('errors in the panel select the part', (tester) async {
    await pumpApp(tester);
    container.read(circuitProvider.notifier).addPart(PartKind.resistor, const Offset(30, 30));
    container.read(selectionProvider.notifier).select(null);
    await tester.pump();
    await tester.tap(find.textContaining('R1.a is not connected'));
    await tester.pump();
    expect(container.read(selectionProvider), 'R1');
  });

  testWidgets('narrow screens: editor, chart and details in tabs', (tester) async {
    await pumpApp(tester, size: const Size(500, 900));
    expect(find.byType(CircuitEditorView), findsOneWidget);
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(find.text('Z_in'), findsOneWidget);
    await tester.tap(find.text('Chart'));
    await tester.pumpAndSettle();
    expect(find.text('Z_in'), findsNothing);
  });
}
