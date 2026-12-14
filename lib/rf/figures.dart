import 'dart:math' as math;

import 'complex.dart';

/// Throws an [ArgumentError] unless the reference resistance [zRef] is finite and > 0.
void checkZRef(double zRef) {
  if (!zRef.isFinite || zRef <= 0) {
    throw ArgumentError.value(zRef, 'zRef', 'must be finite and > 0');
  }
}

/// [z] normalised to [zRef]: `z / zRef`.
Complex normalise(Complex z, double zRef) {
  checkZRef(zRef);
  return z.scale(1 / zRef);
}

/// The reflection coefficient `Γ = (Z − Z_ref) / (Z + Z_ref)`. An infinite [z] (open circuit)
/// gives Γ = 1.
Complex gammaFromZ(Complex z, double zRef) {
  checkZRef(zRef);
  if (z.isNaN) throw ArgumentError.value(z, 'z', 'must not be NaN');
  if (!z.isFinite) return Complex.one;
  final zn = z.scale(1 / zRef);
  return (zn - Complex.one) / (zn + Complex.one);
}

/// The impedance for the reflection coefficient [gamma]: `Z_ref (1 + Γ) / (1 − Γ)`. Γ = 1 gives
/// [Complex.infinity].
Complex zFromGamma(Complex gamma, double zRef) {
  checkZRef(zRef);
  final denominator = Complex.one - gamma;
  if (denominator == Complex.zero) return Complex.infinity;
  return ((Complex.one + gamma) / denominator).scale(zRef);
}

/// The admittance `1 / z`, with a short (0) giving [Complex.infinity] and an open giving 0.
Complex admittance(Complex z) {
  if (!z.isFinite) return Complex.zero;
  if (z == Complex.zero) return Complex.infinity;
  return z.reciprocal;
}

/// The point of [gamma] on the inverted (admittance) chart: the normalised admittance
/// `y = 1/z` plotted like an impedance, `(y − 1) / (y + 1) = −Γ`. The chart is mirrored through
/// the centre.
Complex admittanceGamma(Complex gamma) => -gamma;

/// The standing wave ratio for a reflection magnitude [gammaMagnitude]. Infinite at |Γ| ≥ 1.
double swr(double gammaMagnitude) {
  _checkMagnitude(gammaMagnitude);
  if (gammaMagnitude >= 1) return double.infinity;
  return (1 + gammaMagnitude) / (1 - gammaMagnitude);
}

/// The return loss `−20 log10 |Γ|` in dB, positive for a passive load. Infinite at |Γ| = 0.
double returnLossDb(double gammaMagnitude) {
  _checkMagnitude(gammaMagnitude);
  if (gammaMagnitude == 0) return double.infinity;
  return -20 * math.log(gammaMagnitude) / math.ln10;
}

/// The mismatch loss `−10 log10 (1 − |Γ|²)` in dB: the power that does not reach the load
/// compared with a conjugate match. Infinite at |Γ| ≥ 1.
double mismatchLossDb(double gammaMagnitude) {
  _checkMagnitude(gammaMagnitude);
  if (gammaMagnitude >= 1) return double.infinity;
  return -10 * math.log(1 - gammaMagnitude * gammaMagnitude) / math.ln10;
}

/// The power wave reflection coefficient `(Z_in − Z_s*) / (Z_in + Z_s)` of [zIn] seen from a
/// source with impedance [zSource]. It is 0 for a conjugate match and equals Γ when Z_s is real.
Complex sourceGamma(Complex zIn, Complex zSource) {
  if (!zSource.isFinite || zSource.re <= 0) {
    throw ArgumentError.value(zSource, 'zSource', 'must be finite with a real part > 0');
  }
  if (zIn.isNaN) throw ArgumentError.value(zIn, 'zIn', 'must not be NaN');
  if (!zIn.isFinite) return Complex.one;
  return (zIn - zSource.conjugate) / (zIn + zSource);
}

/// The figures of the input panel (PLAN 2.3) for an input impedance [zIn].
class InputFigures {
  InputFigures._({
    required this.zIn,
    required this.gamma,
    required this.matchGamma,
    required this.swr,
    required this.returnLossDb,
    required this.mismatchLossDb,
  });

  /// Computes the figures of [zIn] against [zRef] and, if given, a complex source [zSource].
  /// Without a source, Z_s = Z_ref.
  factory InputFigures.compute(Complex zIn, double zRef, {Complex? zSource}) =>
      _computeInputFigures(zIn, zRef, zSource);

  final Complex zIn;

  /// Γ against Z_ref: the point on the chart.
  final Complex gamma;

  /// Γ against the source (equal to [gamma] when Z_s = Z_ref). SWR and losses come from it.
  final Complex matchGamma;
  final double swr;
  final double returnLossDb;

  /// Only set when a complex source impedance was given.
  final double? mismatchLossDb;

  /// Whether the return loss is at least [thresholdDb] (default 20 dB).
  bool isMatched([double thresholdDb = 20]) => returnLossDb >= thresholdDb;
}

InputFigures _computeInputFigures(Complex zIn, double zRef, Complex? zSource) {
  final gamma = gammaFromZ(zIn, zRef);
  final match = sourceGamma(zIn, zSource ?? Complex(zRef));
  // Lossless reactances land on |Γ| = 1 only up to rounding.
  final magnitude = match.abs > 1 - _unitTolerance ? 1.0 : match.abs;
  return InputFigures._(
    zIn: zIn,
    gamma: gamma,
    matchGamma: match,
    swr: swr(magnitude),
    returnLossDb: returnLossDb(magnitude),
    mismatchLossDb: zSource == null ? null : mismatchLossDb(magnitude),
  );
}

const double _unitTolerance = 1e-12;

void _checkMagnitude(double gammaMagnitude) {
  if (gammaMagnitude.isNaN || gammaMagnitude < 0) {
    throw ArgumentError.value(gammaMagnitude, 'gammaMagnitude', 'must be ≥ 0');
  }
}
