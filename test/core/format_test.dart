import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/core/format.dart';
import 'package:hiquency/rf/rf.dart';

void main() {
  test('formatPlain', () {
    expect(formatPlain(0.06), '0.06');
    expect(formatPlain(50.0847), '50.1');
    expect(formatPlain(25), '25');
    expect(formatPlain(-15), '-15');
    expect(formatPlain(0.0681), '0.068');
    expect(formatPlain(0), '0');
    expect(formatPlain(250), '250');
    expect(formatPlain(2200), '2.2k');
    expect(formatPlain(0.0004), '400µ');
  });

  test('formatComplex', () {
    expect(formatComplex(const Complex(25, -15)), '25 − j15 Ω');
    expect(formatComplex(const Complex(50.08, 0.068)), '50.1 + j0.068 Ω');
    expect(formatComplex(const Complex(20, 10), unit: 'mS'), '20 + j10 mS');
    expect(formatComplex(const Complex(1, 1), unit: ''), '1 + j1');
    expect(formatComplex(Complex.infinity), '∞ Ω');
    expect(formatComplex(const Complex(double.nan)), '—');
  });

  test('degrees, dB and ratios', () {
    expect(formatDegrees(-math.pi / 4), '−45.0°');
    expect(formatDegrees(math.pi), '180.0°');
    expect(formatDb(20), '20.0 dB');
    expect(formatDb(double.infinity), '∞ dB');
    expect(formatRatio(1.5), '1.50');
    expect(formatRatio(double.infinity), '∞');
  });
}
