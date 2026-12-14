import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/app.dart';
import 'package:hiquency/features/smith_chart/chart_painters.dart';
import 'package:hiquency/features/smith_chart/smith_chart_view.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpApp(WidgetTester tester, {Size size = const Size(1280, 800)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ProviderScope(child: HiquencyApp()));
}

GridPainter gridPainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(
      find.descendant(of: find.byType(SmithChartView), matching: find.byType(CustomPaint)),
    )
    .map((p) => p.painter)
    .whereType<GridPainter>()
    .single;

void main() {
  testWidgets('shows the chart and the input panel', (tester) async {
    await pumpApp(tester);
    expect(find.text('Hiquency'), findsOneWidget);
    expect(find.byType(SmithChartView), findsOneWidget);
    expect(find.text('Z_in'), findsOneWidget);
    expect(find.text('Matched'), findsOneWidget);
    expect(find.text('series L 1.63 nH'), findsOneWidget);
  });

  testWidgets('narrow screens put the panel over the chart', (tester) async {
    await pumpApp(tester, size: const Size(600, 900));
    expect(find.byType(SmithChartView), findsOneWidget);
    expect(find.text('Z_in'), findsOneWidget);
  });

  testWidgets('follows the system brightness', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(tester);
    final context = tester.element(find.byType(Scaffold));
    expect(Theme.of(context).brightness, Brightness.dark);
  });

  testWidgets('Y shows the admittance', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Y'));
    await tester.pump();
    expect(find.text('Y_in'), findsOneWidget);
    expect(find.text('Z_in'), findsNothing);
  });

  testWidgets('Z_ref dialog', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('zRefButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(find.textContaining('Enter a resistance'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '75 Ω');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Z₀ = 75 Ω'), findsOneWidget);
    expect(find.text('Not matched'), findsOneWidget);
    // Cancel keeps the value.
    await tester.tap(find.byKey(const Key('zRefButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Z₀ = 75 Ω'), findsOneWidget);
  });

  testWidgets('wheel and pinch zoom; the grid is redrawn when the zoom settles', (tester) async {
    await pumpApp(tester);
    final center = tester.getCenter(find.byType(SmithChartView));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(center));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -400)));
    await tester.pump();
    expect(gridPainter(tester).transform.scale, greaterThan(2));
    expect(gridPainter(tester).pictureZoom, 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(gridPainter(tester).pictureZoom, gridPainter(tester).transform.scale);

    // Pinch out with two fingers.
    final before = gridPainter(tester).transform.scale;
    final a = await tester.startGesture(center - const Offset(20, 0));
    final b = await tester.startGesture(center + const Offset(20, 0));
    for (var i = 1; i <= 5; i++) {
      await a.moveTo(center - Offset(20.0 + 10 * i, 0));
      await b.moveTo(center + Offset(20.0 + 10 * i, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 200));
    expect(gridPainter(tester).transform.scale, greaterThan(before));

    // Double tap resets.
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(gridPainter(tester).transform.scale, 1);
  });

  testWidgets('tapping an element in the panel highlights its segment', (tester) async {
    await pumpApp(tester);
    PathPainter path() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<PathPainter>()
        .single;
    expect(path().highlighted, isNull);
    await tester.tap(find.text('L1'));
    await tester.pump();
    expect(path().highlighted, 1);
    // Tapping the chart far from any segment clears it.
    final view = tester.getRect(find.byType(SmithChartView));
    await tester.tapAt(view.topLeft + const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 400));
    expect(path().highlighted, isNull);
  });
}
