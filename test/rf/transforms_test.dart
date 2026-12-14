import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

import 'helpers.dart';

const f = 100e6;
final w = 2 * math.pi * f;

/// The inductor and capacitor with reactance ±[x] Ω at [f].
Inductor inductorFor(double x) => Inductor(x / w);
Capacitor capacitorFor(double x) => Capacitor(1 / (w * x));

/// Z after [stage] on a load [z], against Z_ref = 50 Ω.
Complex zAfter(Stage stage, Complex z, {double zRef = 50}) =>
    zFromGamma(stage.apply(gammaFromZ(z, zRef), f, zRef), zRef);

void main() {
  const load = Complex(50);

  group('series and shunt elements against hand-calculated values', () {
    test('series L and C: Z + jX', () {
      expect(
        zAfter(SeriesStage(inductorFor(50)), load),
        complexCloseTo(const Complex(50, 50), 1e-9),
      );
      expect(
        zAfter(SeriesStage(capacitorFor(50)), load),
        complexCloseTo(const Complex(50, -50), 1e-9),
      );
    });

    test('shunt L and C: 1 / (1/Z + 1/jX)', () {
      // Y = 0.02 ∓ j0.02 ⇒ Z = 25 ± j25.
      expect(
        zAfter(ShuntStage(inductorFor(50)), load),
        complexCloseTo(const Complex(25, 25), 1e-9),
      );
      expect(
        zAfter(ShuntStage(capacitorFor(50)), load),
        complexCloseTo(const Complex(25, -25), 1e-9),
      );
    });

    test('series and shunt R', () {
      expect(zAfter(SeriesStage(Resistor(25)), load), complexCloseTo(const Complex(75), 1e-9));
      expect(zAfter(ShuntStage(Resistor(50)), load), complexCloseTo(const Complex(25), 1e-9));
      // A complex load and another Z_ref.
      expect(
        zAfter(SeriesStage(Resistor(10)), const Complex(20, -30), zRef: 75),
        complexCloseTo(const Complex(30, -30), 1e-9),
      );
    });

    test('agree with the Z-domain formulas for many values', () {
      final random = math.Random(1);
      for (var i = 0; i < 200; i++) {
        final z = Complex(random.nextDouble() * 200, (random.nextDouble() - 0.5) * 400);
        final element = switch (i % 3) {
          0 => Resistor(1 + random.nextDouble() * 200) as LumpedElement,
          1 => Inductor(1e-9 + random.nextDouble() * 200e-9),
          _ => Capacitor(1e-12 + random.nextDouble() * 50e-12),
        };
        final ze = element.impedance(f);
        expect(zAfter(SeriesStage(element), z), complexCloseTo(z + ze, 1e-6));
        expect(
          zAfter(ShuntStage(element), z),
          complexCloseTo((z.reciprocal + ze.reciprocal).reciprocal, 1e-6),
        );
      }
    });

    test('open and short loads', () {
      // A series element on an open stays open; a shunt element on a short stays shorted.
      expect(SeriesStage(Resistor(10)).apply(Complex.one, f, 50), complexCloseTo(Complex.one));
      expect(
        ShuntStage(Resistor(10)).apply(const Complex(-1), f, 50),
        complexCloseTo(const Complex(-1)),
      );
      // A series element on a short, a shunt element on an open: only the element is left.
      expect(
        zAfter(SeriesStage(inductorFor(30)), Complex.zero),
        complexCloseTo(const Complex(0, 30), 1e-9),
      );
      expect(
        zAfter(ShuntStage(capacitorFor(30)), Complex.infinity),
        complexCloseTo(const Complex(0, -30), 1e-9),
      );
    });
  });

  group('lines', () {
    TransmissionLine line(double lambdas, {double z0 = 50}) =>
        TransmissionLine(length: LineLength.lambda(lambdas), z0: z0);

    test('λ/4 transformer: 100 Ω through 70.7 Ω gives 50 Ω', () {
      final stage = LineStage(line(0.25, z0: math.sqrt(50 * 100)));
      expect(zAfter(stage, const Complex(100)), complexCloseTo(const Complex(50), 1e-9));
    });

    test('λ/2 line leaves the load unchanged', () {
      const z = Complex(30, -20);
      expect(zAfter(LineStage(line(0.5)), z), complexCloseTo(z, 1e-9));
      expect(zAfter(LineStage(line(0.5, z0: 75)), z), complexCloseTo(z, 1e-9));
    });

    test('shorted and open lines are pure reactances', () {
      // λ/8: Z = jZ₀ tan 45° for a short, −jZ₀ cot 45° for an open.
      expect(
        zAfter(LineStage(line(0.125)), Complex.zero),
        complexCloseTo(const Complex(0, 50), 1e-9),
      );
      expect(
        zAfter(LineStage(line(0.125)), Complex.infinity),
        complexCloseTo(const Complex(0, -50), 1e-9),
      );
      expect(
        zAfter(LineStage(line(0.125, z0: 75)), Complex.zero),
        complexCloseTo(const Complex(0, 75), 1e-9),
      );
      // λ/4 turns a short into an open.
      expect(
        LineStage(line(0.25)).apply(const Complex(-1), f, 50),
        complexCloseTo(Complex.one, 1e-12),
      );
      for (final l in [0.03, 0.1, 0.2, 0.33, 0.41]) {
        final z = zAfter(LineStage(line(l, z0: 60)), Complex.zero);
        expect(z.re, closeTo(0, 1e-9));
        expect(z.im, closeTo(60 * math.tan(2 * math.pi * l), 1e-6));
      }
    });

    test('agrees with the Z-domain formula, in mm and with a velocity factor', () {
      const z0 = 75.0, vf = 0.66, z = Complex(20, 35);
      final stage = LineStage(
        TransmissionLine(length: LineLength.mm(123), z0: z0, velocityFactor: vf),
      );
      final t = math.tan(2 * math.pi * f / (vf * speedOfLight) * 0.123);
      final expected = (z + Complex(0, z0 * t)) / (const Complex(z0) + z * Complex(0, t));
      expect(zAfter(stage, z), complexCloseTo(expected.scale(z0), 1e-9));
    });

    test('Z₀ = Z_ref turns around the centre at constant |Γ|', () {
      const g = Complex(0.3, -0.4);
      final turned = lineTransform(g, 1, 0.7);
      expect(turned.abs, closeTo(0.5, 1e-12));
      expect(turned, complexCloseTo(g * Complex.polar(1, -1.4)));
    });

    test('invalid Z₀ is rejected', () {
      expect(() => lineTransform(Complex.zero, 0, 1), throwsArgumentError);
      expect(() => lineTransform(Complex.zero, double.nan, 1), throwsArgumentError);
    });
  });

  test('fraction scales the stage and is checked', () {
    const g = Complex(0.2, 0.1);
    final stages = <Stage>[
      SeriesStage(inductorFor(50)),
      ShuntStage(capacitorFor(80)),
      LineStage(TransmissionLine(length: LineLength.lambda(0.2))),
    ];
    for (final stage in stages) {
      expect(stage.apply(g, f, 50, fraction: 0), complexCloseTo(g));
      expect(() => stage.apply(g, f, 50, fraction: -0.1), throwsArgumentError);
      expect(() => stage.apply(g, f, 50, fraction: 1.1), throwsArgumentError);
      expect(() => stage.apply(g, f, 50, fraction: double.nan), throwsArgumentError);
      expect(() => stage.apply(g, 0, 50), throwsArgumentError);
      expect(() => stage.apply(g, f, 0), throwsArgumentError);
      expect(stage.toString(), contains('Stage('));
    }
    expect(
      zAfter(SeriesStage(inductorFor(50)), const Complex(50)),
      complexCloseTo(
        zFromGamma(SeriesStage(inductorFor(100)).apply(Complex.zero, f, 50, fraction: 0.5), 50),
        1e-9,
      ),
    );
  });

  test('seriesTransform and shuntTransform directly', () {
    expect(seriesTransform(Complex.zero, const Complex(1)), complexCloseTo(const Complex(1 / 3)));
    expect(shuntTransform(Complex.zero, const Complex(1)), complexCloseTo(const Complex(-1 / 3)));
  });
}
