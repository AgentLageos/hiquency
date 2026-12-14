import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

import 'helpers.dart';

void main() {
  const a = Complex(3, 4);
  const b = Complex(1, -2);

  test('arithmetic', () {
    expect(a + b, const Complex(4, 2));
    expect(a - b, const Complex(2, 6));
    expect(-a, const Complex(-3, -4));
    expect(a * b, const Complex(11, -2));
    expect(a / b, complexCloseTo(const Complex(-1, 2)));
    expect(b / a, complexCloseTo(const Complex(-0.2, -0.4)));
    expect(a.scale(2), const Complex(6, 8));
    expect(Complex.j * Complex.j, const Complex(-1, 0));
  });

  test('division avoids overflow for large parts', () {
    const big = Complex(1e200, 1e200);
    expect(big / big, complexCloseTo(Complex.one));
    expect(
      Complex.one / const Complex(1e-200, 1e200),
      complexCloseTo(const Complex(0, -1e-200), 1e-210),
    );
  });

  test('division by zero is not finite', () {
    expect((a / Complex.zero).isFinite, isFalse);
  });

  test('reciprocal, conjugate, magnitude and angle', () {
    expect(a.reciprocal, complexCloseTo(const Complex(0.12, -0.16)));
    expect(a.conjugate, const Complex(3, -4));
    expect(a.abs, 5);
    expect(const Complex(1e300, 1e300).abs, closeTo(math.sqrt2 * 1e300, 1e286));
    expect(Complex.zero.abs, 0);
    expect(Complex.infinity.abs, double.infinity);
    expect(Complex.j.arg, closeTo(math.pi / 2, 1e-15));
    expect(const Complex(-1).arg, closeTo(math.pi, 1e-15));
  });

  test('polar', () {
    expect(Complex.polar(2, math.pi / 2), complexCloseTo(const Complex(0, 2)));
    expect(Complex.polar(5, a.arg), complexCloseTo(a));
  });

  test('isFinite, isNaN, closeTo, equality, toString', () {
    expect(a.isFinite, isTrue);
    expect(Complex.infinity.isFinite, isFalse);
    expect(const Complex(double.nan).isNaN, isTrue);
    expect(a.isNaN, isFalse);
    expect(a.closeTo(const Complex(3, 4.0000001), 1e-6), isTrue);
    expect(a.closeTo(const Complex(3, 4.1)), isFalse);
    expect(a == const Complex(3, 4), isTrue);
    expect(a.hashCode, const Complex(3, 4).hashCode);
    expect(a == b, isFalse);
    expect(a.toString(), '3.0 +j4.0');
    expect(b.toString(), '1.0 -j2.0');
  });
}
