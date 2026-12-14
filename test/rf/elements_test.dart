import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

import 'helpers.dart';

void main() {
  const f = 100e6;
  final w = 2 * math.pi * f;

  test('impedances', () {
    expect(Resistor(50).impedance(f), const Complex(50));
    expect(Inductor(100e-9).impedance(f), complexCloseTo(Complex(0, w * 100e-9)));
    expect(Capacitor(10e-12).impedance(f), complexCloseTo(Complex(0, -1 / (w * 10e-12))));
    // 1 µH at 100 MHz: X = 628.3 Ω; 10 pF: X = −159.15 Ω.
    expect(Inductor(1e-6).impedance(f).im, closeTo(628.3185, 1e-4));
    expect(Capacitor(10e-12).impedance(f).im, closeTo(-159.1549, 1e-4));
  });

  test('values of 0, negative or not finite are rejected', () {
    for (final v in [0.0, -1.0, double.nan, double.infinity]) {
      expect(() => Resistor(v), throwsArgumentError);
      expect(() => Inductor(v), throwsArgumentError);
      expect(() => Capacitor(v), throwsArgumentError);
      expect(() => TransmissionLine(length: LineLength.lambda(0.1), z0: v), throwsArgumentError);
    }
    expect(
      () => TransmissionLine(length: LineLength.lambda(0.1), velocityFactor: 0),
      throwsArgumentError,
    );
  });

  test('f = 0 is rejected', () {
    expect(() => Resistor(50).impedance(0), throwsArgumentError);
    expect(() => Inductor(1e-9).impedance(0), throwsArgumentError);
    expect(() => Capacitor(1e-12).impedance(0), throwsArgumentError);
    expect(
      () => TransmissionLine(length: LineLength.lambda(0.1)).electricalLength(0),
      throwsArgumentError,
    );
  });

  test('transmission line', () {
    final line = TransmissionLine(length: LineLength.mm(100), z0: 75, velocityFactor: 0.66);
    final expected = 2 * math.pi * 0.1 / (0.66 * speedOfLight / 1e9);
    expect(line.electricalLength(1e9), closeTo(expected, 1e-12));
    final half = line.withLengthScaled(0.5);
    expect(half.length, LineLength.mm(50));
    expect(half.z0, 75);
    expect(half.velocityFactor, 0.66);
    expect(TransmissionLine(length: LineLength.lambda(0.1)).z0, 50);
  });

  test('toString', () {
    expect(Resistor(50).toString(), 'Resistor(50.0 Ω)');
    expect(Inductor(1e-9).toString(), contains('H'));
    expect(Capacitor(1e-12).toString(), contains('F'));
    expect(TransmissionLine(length: LineLength.lambda(0.25)).toString(), contains('lambda'));
  });
}
