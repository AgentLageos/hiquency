import 'dart:math' as math;

/// Speed of light in vacuum in m/s.
const double speedOfLight = 299792458;

/// The units a line length can be entered in (PLAN 2.2).
enum LengthUnit {
  /// Wavelengths. Stays fixed when f changes.
  lambda,

  /// Electrical degrees, 360° = 1 λ. Stays fixed when f changes.
  degrees,

  /// Millimetres of physical length. Stays fixed when f changes, so the electrical length moves.
  mm,
}

/// The wavelength on a line in metres at [frequency] (Hz) and [velocityFactor].
double wavelength(double frequency, double velocityFactor) {
  checkFrequency(frequency);
  checkVelocityFactor(velocityFactor);
  return velocityFactor * speedOfLight / frequency;
}

/// The length of a transmission line, stored in the unit it was entered in.
///
/// That unit decides what stays fixed when the frequency changes: a length in λ or ° keeps its
/// electrical length, a length in mm keeps its physical length. The other units are converted
/// on demand.
class LineLength {
  LineLength(this.value, this.unit) {
    if (!value.isFinite || value < 0) {
      throw ArgumentError.value(value, 'value', 'must be finite and ≥ 0');
    }
  }

  LineLength.lambda(double value) : this(value, LengthUnit.lambda);
  LineLength.degrees(double value) : this(value, LengthUnit.degrees);
  LineLength.mm(double value) : this(value, LengthUnit.mm);

  final double value;
  final LengthUnit unit;

  /// The length in wavelengths at [frequency] (Hz) and [velocityFactor].
  double inLambda(double frequency, double velocityFactor) => switch (unit) {
    LengthUnit.lambda => value,
    LengthUnit.degrees => value / 360,
    LengthUnit.mm => value / 1000 / wavelength(frequency, velocityFactor),
  };

  /// The electrical length in degrees.
  double inDegrees(double frequency, double velocityFactor) =>
      unit == LengthUnit.degrees ? value : inLambda(frequency, velocityFactor) * 360;

  /// The physical length in millimetres.
  double inMm(double frequency, double velocityFactor) => unit == LengthUnit.mm
      ? value
      : inLambda(frequency, velocityFactor) * wavelength(frequency, velocityFactor) * 1000;

  /// The electrical length βl in radians.
  double electricalLength(double frequency, double velocityFactor) =>
      2 * math.pi * inLambda(frequency, velocityFactor);

  /// The length in [unit] at [frequency] and [velocityFactor].
  double inUnit(LengthUnit unit, double frequency, double velocityFactor) => switch (unit) {
    LengthUnit.lambda => inLambda(frequency, velocityFactor),
    LengthUnit.degrees => inDegrees(frequency, velocityFactor),
    LengthUnit.mm => inMm(frequency, velocityFactor),
  };

  /// The same length stored in [unit], converted at [frequency] and [velocityFactor]. Use this
  /// when the user switches the unit that stays fixed.
  LineLength convertTo(LengthUnit unit, double frequency, double velocityFactor) =>
      LineLength(inUnit(unit, frequency, velocityFactor), unit);

  /// This length multiplied by [factor] (≥ 0), in the same unit.
  LineLength scale(double factor) => LineLength(value * factor, unit);

  @override
  bool operator ==(Object other) =>
      other is LineLength && other.value == value && other.unit == unit;

  @override
  int get hashCode => Object.hash(value, unit);

  @override
  String toString() => 'LineLength($value ${unit.name})';
}

/// Throws an [ArgumentError] unless [frequency] is finite and > 0.
void checkFrequency(double frequency) {
  if (!frequency.isFinite || frequency <= 0) {
    throw ArgumentError.value(frequency, 'frequency', 'must be finite and > 0');
  }
}

/// Throws an [ArgumentError] unless [velocityFactor] is in (0, 1].
void checkVelocityFactor(double velocityFactor) {
  if (!(velocityFactor > 0 && velocityFactor <= 1)) {
    throw ArgumentError.value(velocityFactor, 'velocityFactor', 'must be in (0, 1]');
  }
}
