import 'dart:math' as math;

import 'complex.dart';
import 'line_length.dart';

/// A lumped element (R, L or C) with an impedance at a frequency.
sealed class LumpedElement {
  const LumpedElement();

  /// The impedance in Ω at [frequency] in Hz.
  Complex impedance(double frequency);
}

/// A resistor of [resistance] Ω.
final class Resistor extends LumpedElement {
  Resistor(this.resistance) {
    _checkPositive(resistance, 'resistance');
  }

  final double resistance;

  @override
  Complex impedance(double frequency) {
    checkFrequency(frequency);
    return Complex(resistance);
  }

  @override
  String toString() => 'Resistor($resistance Ω)';
}

/// An inductor of [inductance] H: `Z = jωL`.
final class Inductor extends LumpedElement {
  Inductor(this.inductance) {
    _checkPositive(inductance, 'inductance');
  }

  final double inductance;

  @override
  Complex impedance(double frequency) {
    checkFrequency(frequency);
    return Complex(0, 2 * math.pi * frequency * inductance);
  }

  @override
  String toString() => 'Inductor($inductance H)';
}

/// A capacitor of [capacitance] F: `Z = 1 / (jωC)`.
final class Capacitor extends LumpedElement {
  Capacitor(this.capacitance) {
    _checkPositive(capacitance, 'capacitance');
  }

  final double capacitance;

  @override
  Complex impedance(double frequency) {
    checkFrequency(frequency);
    return Complex(0, -1 / (2 * math.pi * frequency * capacitance));
  }

  @override
  String toString() => 'Capacitor($capacitance F)';
}

/// A lossless transmission line with [length], characteristic impedance [z0] in Ω and
/// [velocityFactor].
final class TransmissionLine {
  TransmissionLine({required this.length, this.z0 = 50, this.velocityFactor = 1}) {
    _checkPositive(z0, 'z0');
    checkVelocityFactor(velocityFactor);
  }

  final LineLength length;
  final double z0;
  final double velocityFactor;

  /// The electrical length βl in radians at [frequency].
  double electricalLength(double frequency) {
    checkFrequency(frequency);
    return length.electricalLength(frequency, velocityFactor);
  }

  /// The same line with its length multiplied by [factor].
  TransmissionLine withLengthScaled(double factor) =>
      TransmissionLine(length: length.scale(factor), z0: z0, velocityFactor: velocityFactor);

  @override
  String toString() => 'TransmissionLine($length, z0: $z0 Ω, vf: $velocityFactor)';
}

void _checkPositive(double value, String name) {
  if (!value.isFinite || value <= 0) {
    throw ArgumentError.value(value, name, 'must be finite and > 0');
  }
}
