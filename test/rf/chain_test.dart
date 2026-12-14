import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

import 'helpers.dart';

void main() {
  group('textbook matching networks end at the chart centre', () {
    test('L-match, Pozar "Microwave Engineering" example 5.1, both solutions', () {
      // Z_L = 200 − j100 Ω to 100 Ω at 500 MHz. Element values are rounded in the book.
      const load = Complex(200, -100);
      final first = Chain(
        load: load,
        stages: [ShuntStage(Capacitor(0.92e-12)), SeriesStage(Inductor(38.8e-9))],
      );
      final second = Chain(
        load: load,
        stages: [ShuntStage(Inductor(46.1e-9)), SeriesStage(Capacitor(2.61e-12))],
      );
      for (final chain in [first, second]) {
        final result = chain.solve(500e6, zRef: 100);
        expect(result.gammaIn.abs, lessThan(0.005));
        expect(result.figures().isMatched(40), isTrue);
      }
    });

    test('Pi network: 100 Ω to 50 Ω through a virtual 10 Ω', () {
      // Q-method: load side Q = 3 (B = 30 mS, X = 30 Ω), source side Q = 2 (X = 20 Ω,
      // B = 40 mS), the two series inductors combined. At 100 MHz:
      final w = 2 * math.pi * 100e6;
      final chain = Chain(
        load: const Complex(100),
        stages: [
          ShuntStage(Capacitor(0.03 / w)),
          SeriesStage(Inductor(50 / w)),
          ShuntStage(Capacitor(0.04 / w)),
        ],
      );
      final result = chain.solve(100e6);
      expect(result.impedances[1], complexCloseTo(const Complex(10, -30), 1e-9));
      expect(result.impedances[2], complexCloseTo(const Complex(10, 20), 1e-9));
      expect(result.zIn, complexCloseTo(const Complex(50), 1e-9));
    });

    test('T network: 20 Ω to 50 Ω through a virtual 100 Ω', () {
      // Q-method: load side Q = 2 (X = 40 Ω, B = 20 mS), source side Q = 1 (B = 10 mS,
      // X = 50 Ω), the two shunt capacitors combined.
      final w = 2 * math.pi * 100e6;
      final chain = Chain(
        load: const Complex(20),
        stages: [
          SeriesStage(Inductor(40 / w)),
          ShuntStage(Capacitor(0.03 / w)),
          SeriesStage(Inductor(50 / w)),
        ],
      );
      final result = chain.solve(100e6);
      expect(result.impedances[2], complexCloseTo(const Complex(50, -50), 1e-9));
      expect(result.zIn, complexCloseTo(const Complex(50), 1e-9));
    });

    test('single-stub match: Z_L = 60 − j80 Ω on 50 Ω, both solutions', () {
      // The standard procedure (series line to the 1 + jb circle, then a shunt open stub that
      // cancels jb), worked out numerically to four digits. The stub is modelled by its shunt
      // admittance at f: Y = jY₀ tan βl, a capacitor for positive and an inductor for negative
      // tan. Open and shorted stubs as their own elements come later (PLAN 4.2).
      const f = 2e9, z0 = 50.0;
      final w = 2 * math.pi * f;
      LumpedElement openStub(double lambdas) {
        final b = math.tan(2 * math.pi * lambdas) / z0;
        return b > 0 ? Capacitor(b / w) : Inductor(-1 / (w * b));
      }

      for (final (d, l) in [(0.1104, 0.3450), (0.2594, 0.1550)]) {
        final chain = Chain(
          load: const Complex(60, -80),
          stages: [
            LineStage(TransmissionLine(length: LineLength.lambda(d), z0: z0)),
            ShuntStage(openStub(l)),
          ],
        );
        final result = chain.solve(f, zRef: z0);
        // On the unit conductance circle after the line.
        expect(admittance(result.impedances[1]).re * z0, closeTo(1, 0.02));
        expect(result.gammaIn.abs, lessThan(0.01), reason: 'd = $d λ');
      }
    });

    test('λ/4 transformer with the line in mm and a velocity factor', () {
      const f = 1e9, vf = 0.66;
      final quarterMm = LineLength.lambda(0.25).inMm(f, vf);
      final chain = Chain(
        load: const Complex(100),
        stages: [
          LineStage(
            TransmissionLine(
              length: LineLength.mm(quarterMm),
              z0: math.sqrt(5000),
              velocityFactor: vf,
            ),
          ),
        ],
      );
      expect(chain.solve(f).zIn, complexCloseTo(const Complex(50), 1e-9));
      // The mm stay fixed: at 2 GHz the same line is λ/2 and leaves the load unchanged.
      expect(chain.solve(2e9).zIn, complexCloseTo(const Complex(100), 1e-9));
    });
  });

  group('ChainResult', () {
    test('points, impedances and figures', () {
      final chain = Chain(load: const Complex(50), stages: [SeriesStage(Resistor(50))]);
      final result = chain.solve(1e9);
      expect(result.gammas, hasLength(2));
      expect(result.gammas.first, Complex.zero);
      expect(result.zRef, 50);
      expect(result.impedances.last, complexCloseTo(const Complex(100), 1e-9));
      expect(result.figures().swr, closeTo(2, 1e-12));
      expect(result.figures(zSource: const Complex(100)).isMatched(), isTrue);
      expect(() => result.gammas.add(Complex.zero), throwsUnsupportedError);
    });

    test('empty chain: Z_in is the load', () {
      final result = Chain(load: const Complex(25, -15), stages: const []).solve(1e9);
      expect(result.zIn, complexCloseTo(const Complex(25, -15), 1e-9));
    });

    test('matched, short and open loads', () {
      final matched = Chain(load: const Complex(50), stages: const []).solve(1e9);
      expect(matched.gammaIn, Complex.zero);
      final open = Chain(load: Complex.infinity, stages: [SeriesStage(Inductor(1e-9))]).solve(1e9);
      expect(open.gammaIn.abs, closeTo(1, 1e-12));
      expect(open.zIn, Complex.infinity);
      final short = Chain(load: Complex.zero, stages: [ShuntStage(Capacitor(1e-12))]).solve(1e9);
      expect(short.gammaIn.abs, closeTo(1, 1e-12));
    });

    test('invalid input is rejected', () {
      final chain = Chain(load: const Complex(50), stages: [SeriesStage(Resistor(1))]);
      expect(() => chain.solve(0), throwsArgumentError);
      expect(() => chain.solve(double.nan), throwsArgumentError);
      expect(() => chain.solve(1e9, zRef: 0), throwsArgumentError);
      expect(() => Chain(load: const Complex(double.nan), stages: const []), throwsArgumentError);
      expect(() => chain.stages.add(SeriesStage(Resistor(1))), throwsUnsupportedError);
    });
  });
}
