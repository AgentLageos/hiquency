import 'complex.dart';
import 'elements.dart';
import 'figures.dart';
import 'line_length.dart';

// All transforms work on the reflection coefficient Γ normalised to Z_ref instead of on Z.
// Γ stays finite for every passive impedance, including the open circuit (Γ = 1), so a chain
// can start at an open or a short without special cases. The formulas are the Z-domain ones
// from PLAN 4.2, rewritten with z = (1 + Γ) / (1 − Γ).

/// Γ after adding the normalised series impedance [z] (`Z_in = Z + Z_el`).
Complex seriesTransform(Complex gamma, Complex z) {
  // z' = (1 + Γ)/(1 − Γ) + z  ⇒  Γ' = (2Γ + z(1 − Γ)) / (2 + z(1 − Γ))
  final zTerm = z * (Complex.one - gamma);
  return (gamma.scale(2) + zTerm) / (const Complex(2) + zTerm);
}

/// Γ after adding the normalised shunt admittance [y] (`Y_in = Y + 1/Z_el`).
Complex shuntTransform(Complex gamma, Complex y) {
  // y' = (1 − Γ)/(1 + Γ) + y  ⇒  Γ' = (2Γ − y(1 + Γ)) / (2 + y(1 + Γ))
  final yTerm = y * (Complex.one + gamma);
  return (gamma.scale(2) - yTerm) / (const Complex(2) + yTerm);
}

/// Γ after a lossless line with normalised characteristic impedance [z0] (`Z₀ / Z_ref`) and
/// electrical length [electricalLength] βl in radians:
/// `Z_in = Z₀ (Z + jZ₀ tan βl) / (Z₀ + jZ tan βl)`.
Complex lineTransform(Complex gamma, double z0, double electricalLength) {
  if (!z0.isFinite || z0 <= 0) {
    throw ArgumentError.value(z0, 'z0', 'must be finite and > 0');
  }
  // Γ against Z₀, turned by −2βl, and back to Z_ref.
  final a = Complex.one + gamma;
  final b = Complex.one - gamma;
  final gammaLine = (a - b.scale(z0)) / (a + b.scale(z0));
  final turned = gammaLine * Complex.polar(1, -2 * electricalLength);
  final c = (Complex.one + turned).scale(z0);
  final d = Complex.one - turned;
  return (c - d) / (c + d);
}

/// One step of a ladder network, applied from the load towards the input.
sealed class Stage {
  const Stage();

  /// Γ (normalised to [zRef]) after this stage, at [frequency].
  ///
  /// [fraction] in [0, 1] applies only part of the stage: the series impedance, the shunt
  /// admittance or the line length is scaled by it. 0 leaves Γ unchanged, 1 is the full stage.
  /// The sampling of segments uses it.
  Complex apply(Complex gamma, double frequency, double zRef, {double fraction = 1});
}

/// An element in series with the chain.
final class SeriesStage extends Stage {
  const SeriesStage(this.element);

  final LumpedElement element;

  @override
  Complex apply(Complex gamma, double frequency, double zRef, {double fraction = 1}) {
    _checkFraction(fraction);
    final z = normalise(element.impedance(frequency), zRef).scale(fraction);
    return seriesTransform(gamma, z);
  }

  @override
  String toString() => 'SeriesStage($element)';
}

/// An element from the chain to ground.
final class ShuntStage extends Stage {
  const ShuntStage(this.element);

  final LumpedElement element;

  @override
  Complex apply(Complex gamma, double frequency, double zRef, {double fraction = 1}) {
    _checkFraction(fraction);
    final y = normalise(element.impedance(frequency), zRef).reciprocal.scale(fraction);
    return shuntTransform(gamma, y);
  }

  @override
  String toString() => 'ShuntStage($element)';
}

/// A transmission line in the chain.
final class LineStage extends Stage {
  const LineStage(this.line);

  final TransmissionLine line;

  @override
  Complex apply(Complex gamma, double frequency, double zRef, {double fraction = 1}) {
    _checkFraction(fraction);
    checkFrequency(frequency);
    checkZRef(zRef);
    return lineTransform(gamma, line.z0 / zRef, line.electricalLength(frequency) * fraction);
  }

  @override
  String toString() => 'LineStage($line)';
}

void _checkFraction(double fraction) {
  if (!(fraction >= 0 && fraction <= 1)) {
    throw ArgumentError.value(fraction, 'fraction', 'must be in [0, 1]');
  }
}
