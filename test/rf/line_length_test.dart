import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

void main() {
  test('wavelength', () {
    expect(wavelength(1e9, 1), closeTo(0.299792458, 1e-15));
    expect(wavelength(1e9, 0.66), closeTo(0.66 * 0.299792458, 1e-15));
    expect(() => wavelength(0, 1), throwsArgumentError);
    expect(() => wavelength(1e9, 0), throwsArgumentError);
    expect(() => wavelength(1e9, 1.1), throwsArgumentError);
  });

  test('conversions between λ, ° and mm', () {
    // At 1 GHz and vf 0.5, λ = 149.896229 mm.
    const f = 1e9, vf = 0.5;
    const lambdaMm = 149.896229;
    final quarter = LineLength.lambda(0.25);
    expect(quarter.inLambda(f, vf), 0.25);
    expect(quarter.inDegrees(f, vf), 90);
    expect(quarter.inMm(f, vf), closeTo(lambdaMm / 4, 1e-9));
    expect(quarter.electricalLength(f, vf), closeTo(math.pi / 2, 1e-15));

    final deg = LineLength.degrees(45);
    expect(deg.inLambda(f, vf), 0.125);
    expect(deg.inDegrees(f, vf), 45);
    expect(deg.inMm(f, vf), closeTo(lambdaMm / 8, 1e-9));

    final mm = LineLength.mm(lambdaMm / 2);
    expect(mm.inLambda(f, vf), closeTo(0.5, 1e-12));
    expect(mm.inDegrees(f, vf), closeTo(180, 1e-9));
    expect(mm.inMm(f, vf), lambdaMm / 2);

    for (final unit in LengthUnit.values) {
      final converted = quarter.convertTo(unit, f, vf);
      expect(converted.unit, unit);
      expect(converted.inLambda(f, vf), closeTo(0.25, 1e-12));
      expect(quarter.inUnit(unit, f, vf), converted.value);
    }
  });

  test('the stored unit stays fixed when f changes', () {
    const vf = 0.66;
    final electrical = LineLength.lambda(0.25);
    final physical = electrical.convertTo(LengthUnit.mm, 1e9, vf);
    // Double the frequency: λ keeps its value, the mm value halves its electrical length... the
    // other way round: the same mm are now half a wavelength.
    expect(electrical.inLambda(2e9, vf), 0.25);
    expect(electrical.inMm(2e9, vf), closeTo(physical.value / 2, 1e-9));
    expect(physical.inMm(2e9, vf), physical.value);
    expect(physical.inLambda(2e9, vf), closeTo(0.5, 1e-12));
    expect(LineLength.degrees(90).inDegrees(5e9, vf), 90);
  });

  test('velocity factor only matters for mm', () {
    final l = LineLength.lambda(0.25);
    expect(l.inDegrees(1e9, 0.5), l.inDegrees(1e9, 1));
    expect(l.inMm(1e9, 0.5), closeTo(l.inMm(1e9, 1) / 2, 1e-12));
  });

  test('scale, equality and validation', () {
    expect(LineLength.lambda(0.25).scale(2), LineLength.lambda(0.5));
    expect(LineLength.lambda(0.25) == LineLength.degrees(0.25), isFalse);
    expect(LineLength.mm(3).hashCode, LineLength.mm(3).hashCode);
    expect(LineLength.mm(3).toString(), 'LineLength(3.0 mm)');
    expect(LineLength.lambda(0).value, 0);
    expect(() => LineLength.lambda(-0.1), throwsArgumentError);
    expect(() => LineLength.lambda(double.nan), throwsArgumentError);
    expect(() => LineLength.mm(double.infinity), throwsArgumentError);
    expect(() => LineLength.mm(1).inLambda(0, 1), throwsArgumentError);
    expect(() => checkFrequency(double.nan), throwsArgumentError);
    expect(() => checkVelocityFactor(double.nan), throwsArgumentError);
  });
}
