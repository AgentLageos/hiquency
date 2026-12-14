import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/app.dart';

void main() {
  testWidgets('shell shows the title and the placeholder', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: HiquencyApp()));
    expect(find.text('Hiquency'), findsOneWidget);
    expect(find.textContaining('Smith chart'), findsOneWidget);
  });

  testWidgets('follows the system brightness', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(const ProviderScope(child: HiquencyApp()));
    final context = tester.element(find.byType(Scaffold));
    expect(Theme.of(context).brightness, Brightness.dark);
  });
}
