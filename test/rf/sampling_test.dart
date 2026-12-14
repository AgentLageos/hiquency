import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

import 'helpers.dart';

void main() {
  const f = 1e9;

  test('a segment runs from the point before to the point after the stage', () {
    final stage = SeriesStage(Inductor(10e-9));
    const start = Complex(0.2, -0.3);
    final points = sampleStage(stage, start, f, 50);
    expect(points, hasLength(defaultSampleSteps + 1));
    expect(points.first, start);
    expect(points.last, stage.apply(start, f, 50));
    expect(sampleStage(stage, start, f, 50, steps: 4), hasLength(5));
    expect(() => sampleStage(stage, start, f, 50, steps: 0), throwsArgumentError);
  });

  test('each element stays on its curve (PLAN 2.6)', () {
    const zRef = 50.0;
    const load = Complex(30, 20);
    final start = gammaFromZ(load, zRef);
    // Series L: constant resistance.
    for (final g in sampleStage(SeriesStage(Inductor(5e-9)), start, f, zRef)) {
      expect(zFromGamma(g, zRef).re, closeTo(30, 1e-9));
    }
    // Shunt C: constant conductance.
    final g0 = admittance(load).re;
    for (final g in sampleStage(ShuntStage(Capacitor(2e-12)), start, f, zRef)) {
      expect(admittance(zFromGamma(g, zRef)).re, closeTo(g0, 1e-12));
    }
    // Series R: constant reactance.
    for (final g in sampleStage(SeriesStage(Resistor(40)), start, f, zRef)) {
      expect(zFromGamma(g, zRef).im, closeTo(20, 1e-9));
    }
    // Line with Z₀ = Z_ref: constant |Γ|.
    final line = LineStage(TransmissionLine(length: LineLength.lambda(0.3)));
    for (final g in sampleStage(line, start, f, zRef)) {
      expect(g.abs, closeTo(start.abs, 1e-12));
    }
  });

  test('sampleChain gives one connected segment per stage', () {
    final chain = Chain(
      load: const Complex(100),
      stages: [
        ShuntStage(Capacitor(0.03 / (2 * math.pi * 100e6))),
        SeriesStage(Inductor(50 / (2 * math.pi * 100e6))),
        LineStage(TransmissionLine(length: LineLength.degrees(30))),
      ],
    );
    final segments = sampleChain(chain, 100e6, steps: 8);
    final result = chain.solve(100e6);
    expect(segments, hasLength(3));
    for (var i = 0; i < segments.length; i++) {
      expect(segments[i], hasLength(9));
      expect(segments[i].first, complexCloseTo(result.gammas[i]));
      expect(segments[i].last, complexCloseTo(result.gammas[i + 1]));
    }
    expect(
      sampleChain(chain, 100e6, zRef: 75).first.first,
      complexCloseTo(gammaFromZ(const Complex(100), 75)),
    );
  });
}
