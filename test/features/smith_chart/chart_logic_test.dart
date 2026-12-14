import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/features/settings/chart_settings.dart';
import 'package:hiquency/features/smith_chart/chart_painters.dart';
import 'package:hiquency/features/smith_chart/chart_state.dart';
import 'package:hiquency/features/smith_chart/demo_circuit.dart';
import 'package:hiquency/features/smith_chart/input_panel.dart';
import 'package:hiquency/features/smith_chart/view_transform.dart';
import 'package:hiquency/rf/rf.dart';

void main() {
  test('chart settings', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(chartSettingsProvider.notifier);
    expect(container.read(chartSettingsProvider).zRef, 50);
    notifier.setZRef(75);
    notifier.setInverted(true);
    expect(container.read(chartSettingsProvider).zRef, 75);
    expect(container.read(chartSettingsProvider).inverted, isTrue);
    expect(() => notifier.setZRef(0), throwsArgumentError);
    expect(() => notifier.setZRef(double.nan), throwsArgumentError);
  });

  test('the demo circuit is matched, and follows Z_ref', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final result = container.read(chainResultProvider);
    expect(result.figures().returnLossDb, greaterThan(50));
    expect(container.read(chartSegmentsProvider), hasLength(3));
    container.read(chartSettingsProvider.notifier).setZRef(75);
    final at75 = container.read(chainResultProvider);
    expect(at75.zRef, 75);
    expect(at75.zIn.closeTo(result.zIn, 1e-9), isTrue);
    expect(at75.figures().returnLossDb, lessThan(20));
  });

  test('selection toggles', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(selectedStageProvider.notifier);
    notifier.toggle(1);
    expect(container.read(selectedStageProvider), 1);
    notifier.toggle(1);
    expect(container.read(selectedStageProvider), isNull);
    notifier.toggle(2);
    notifier.toggle(null);
    expect(container.read(selectedStageProvider), isNull);
  });

  test('describeStage', () {
    expect(describeStage(SeriesStage(Inductor(1.63e-9))), 'series L 1.63 nH');
    expect(describeStage(ShuntStage(Capacitor(1.47e-12))), 'shunt C 1.47 pF');
    expect(describeStage(SeriesStage(Resistor(2200))), 'series R 2.2 kΩ');
    expect(
      describeStage(LineStage(TransmissionLine(length: LineLength.lambda(0.06)))),
      'line 0.06 λ · 50 Ω',
    );
    expect(
      describeStage(LineStage(TransmissionLine(length: LineLength.degrees(90), z0: 75))),
      'line 90 ° · 75 Ω',
    );
    expect(
      describeStage(LineStage(TransmissionLine(length: LineLength.mm(12.5)))),
      'line 12.5 mm · 50 Ω',
    );
    expect(DemoCircuit.standard().chain.stages, hasLength(3));
  });

  test('geometry and nearest segment', () {
    final geometry = ChartGeometry.fit(const Size(800, 600));
    expect(geometry.radius, greaterThan(0));
    expect(geometry.gammaToLayout(Complex.zero), geometry.center);
    expect(
      geometry.gammaToLayout(Complex.one).dx,
      closeTo(geometry.center.dx + geometry.radius, 1e-9),
    );
    final segments = [
      [Complex.zero, const Complex(0.5)],
      [const Complex(0.5), const Complex(0.5, 0.5)],
    ];
    const t = ViewTransform.identity;
    final onSecond = t.toScreen(geometry.gammaToLayout(const Complex(0.5, 0.25)));
    final hit = nearestSegment(onSecond, segments, geometry, t)!;
    expect(hit.$1, 1);
    expect(hit.$2, closeTo(0, 1e-9));
    expect(nearestSegment(Offset.zero, const [], geometry, t), isNull);
    // A degenerate segment of one repeated point.
    final dot = nearestSegment(
      geometry.center,
      [
        [Complex.zero, Complex.zero],
      ],
      geometry,
      t,
    )!;
    expect(dot.$2, 0);
  });
}
