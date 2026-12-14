import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

import 'helpers.dart';

void main() {
  test('normalise and Γ ↔ Z', () {
    expect(normalise(const Complex(100, -50), 50), const Complex(2, -1));
    expect(gammaFromZ(const Complex(50), 50), Complex.zero);
    expect(gammaFromZ(Complex.zero, 50), const Complex(-1));
    expect(gammaFromZ(Complex.infinity, 50), Complex.one);
    expect(gammaFromZ(const Complex(100), 50), complexCloseTo(const Complex(1 / 3)));
    expect(gammaFromZ(const Complex(0, 50), 50), complexCloseTo(Complex.j));
    expect(zFromGamma(Complex.one, 50), Complex.infinity);
    expect(zFromGamma(const Complex(-1), 50), complexCloseTo(Complex.zero));
    for (final z in [const Complex(25, -15), const Complex(200, 100), const Complex(3, 0)]) {
      expect(zFromGamma(gammaFromZ(z, 50), 50), complexCloseTo(z, 1e-9));
    }
  });

  test('invalid zRef and NaN are rejected', () {
    for (final zRef in [0.0, -50.0, double.nan, double.infinity]) {
      expect(() => normalise(Complex.one, zRef), throwsArgumentError);
      expect(() => gammaFromZ(Complex.one, zRef), throwsArgumentError);
      expect(() => zFromGamma(Complex.zero, zRef), throwsArgumentError);
    }
    expect(() => gammaFromZ(const Complex(double.nan), 50), throwsArgumentError);
  });

  test('admittance', () {
    expect(admittance(const Complex(50)), complexCloseTo(const Complex(0.02)));
    expect(admittance(Complex.zero), Complex.infinity);
    expect(admittance(Complex.infinity), Complex.zero);
    expect(admittanceGamma(const Complex(0.3, -0.2)), const Complex(-0.3, 0.2));
    // The normalised admittance plotted like an impedance.
    const z = Complex(30, 40);
    final y = admittance(z).scale(50);
    final gammaY = (y - Complex.one) / (y + Complex.one);
    expect(admittanceGamma(gammaFromZ(z, 50)), complexCloseTo(gammaY));
  });

  test('SWR, return loss and mismatch loss', () {
    expect(swr(0), 1);
    expect(swr(1 / 3), closeTo(2, 1e-12));
    expect(swr(1), double.infinity);
    expect(returnLossDb(0), double.infinity);
    expect(returnLossDb(0.1), closeTo(20, 1e-12));
    expect(returnLossDb(1), 0);
    expect(mismatchLossDb(0), 0);
    expect(mismatchLossDb(math.sqrt(0.5)), closeTo(3.0103, 1e-4));
    expect(mismatchLossDb(1), double.infinity);
    for (final f in [swr, returnLossDb, mismatchLossDb]) {
      expect(() => f(-0.1), throwsArgumentError);
      expect(() => f(double.nan), throwsArgumentError);
    }
  });

  test('sourceGamma', () {
    // Real source: equal to Γ.
    const z = Complex(30, 40);
    expect(sourceGamma(z, const Complex(50)), complexCloseTo(gammaFromZ(z, 50)));
    // Conjugate match.
    expect(
      sourceGamma(const Complex(20, -30), const Complex(20, 30)),
      complexCloseTo(Complex.zero),
    );
    expect(sourceGamma(Complex.infinity, const Complex(50)), Complex.one);
    expect(() => sourceGamma(z, Complex.zero), throwsArgumentError);
    expect(() => sourceGamma(z, Complex.infinity), throwsArgumentError);
    expect(() => sourceGamma(const Complex(double.nan), const Complex(50)), throwsArgumentError);
  });

  group('InputFigures', () {
    test('without source: against Z_ref', () {
      final figures = InputFigures.compute(const Complex(100), 50);
      expect(figures.zIn, const Complex(100));
      expect(figures.gamma, complexCloseTo(const Complex(1 / 3)));
      expect(figures.matchGamma, complexCloseTo(figures.gamma));
      expect(figures.swr, closeTo(2, 1e-12));
      expect(figures.returnLossDb, closeTo(9.542, 1e-3));
      expect(figures.mismatchLossDb, isNull);
      expect(figures.isMatched(), isFalse);
      expect(figures.isMatched(9), isTrue);
    });

    test('matched load', () {
      final figures = InputFigures.compute(const Complex(50), 50);
      expect(figures.gamma, Complex.zero);
      expect(figures.swr, 1);
      expect(figures.returnLossDb, double.infinity);
      expect(figures.isMatched(), isTrue);
    });

    test('short and open: |Γ| = 1', () {
      for (final z in [Complex.zero, Complex.infinity, const Complex(0, 30)]) {
        final figures = InputFigures.compute(z, 50);
        expect(figures.gamma.abs, closeTo(1, 1e-12), reason: '$z');
        expect(figures.swr, double.infinity, reason: '$z');
        expect(figures.returnLossDb, closeTo(0, 1e-9), reason: '$z');
      }
    });

    test('complex source', () {
      const zs = Complex(20, 30);
      final matched = InputFigures.compute(const Complex(20, -30), 50, zSource: zs);
      expect(matched.mismatchLossDb, closeTo(0, 1e-12));
      expect(matched.isMatched(), isTrue);
      // The chart point is still against Z_ref.
      expect(matched.gamma, complexCloseTo(gammaFromZ(const Complex(20, -30), 50)));
      final off = InputFigures.compute(const Complex(50), 50, zSource: zs);
      expect(off.mismatchLossDb, greaterThan(0));
      expect(off.matchGamma, complexCloseTo(sourceGamma(const Complex(50), zs)));
    });
  });
}
