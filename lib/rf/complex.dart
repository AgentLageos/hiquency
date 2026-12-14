import 'dart:math' as math;

/// An immutable complex number `re + j·im`.
///
/// Arithmetic follows IEEE doubles: dividing by zero gives infinite or NaN parts. Code that
/// needs open circuits (infinite impedance) works with reflection coefficients instead, see
/// `figures.dart`.
class Complex {
  const Complex(this.re, [this.im = 0]);

  /// The number with magnitude [magnitude] and angle [angle] in radians.
  factory Complex.polar(double magnitude, double angle) =>
      Complex(magnitude * math.cos(angle), magnitude * math.sin(angle));

  static const zero = Complex(0);
  static const one = Complex(1);
  static const j = Complex(0, 1);

  /// An open circuit: infinite real part, zero imaginary part.
  static const infinity = Complex(double.infinity);

  final double re;
  final double im;

  Complex operator +(Complex other) => Complex(re + other.re, im + other.im);

  Complex operator -(Complex other) => Complex(re - other.re, im - other.im);

  Complex operator -() => Complex(-re, -im);

  Complex operator *(Complex other) =>
      Complex(re * other.re - im * other.im, re * other.im + im * other.re);

  Complex operator /(Complex other) {
    // Smith's algorithm: avoids overflow in the denominator for large parts.
    if (other.re.abs() >= other.im.abs()) {
      final r = other.im / other.re;
      final d = other.re + other.im * r;
      return Complex((re + im * r) / d, (im - re * r) / d);
    }
    final r = other.re / other.im;
    final d = other.re * r + other.im;
    return Complex((re * r + im) / d, (im * r - re) / d);
  }

  /// This number multiplied by the real factor [factor].
  Complex scale(double factor) => Complex(re * factor, im * factor);

  /// `1 / this`.
  Complex get reciprocal => Complex.one / this;

  Complex get conjugate => Complex(re, -im);

  /// The magnitude `|this|`.
  double get abs => _hypot(re, im);

  /// The angle in radians, in `(-π, π]`.
  double get arg => math.atan2(im, re);

  bool get isFinite => re.isFinite && im.isFinite;

  bool get isNaN => re.isNaN || im.isNaN;

  /// Whether this number is within [tolerance] of [other] (by distance in the plane).
  bool closeTo(Complex other, [double tolerance = 1e-9]) => (this - other).abs <= tolerance;

  @override
  bool operator ==(Object other) => other is Complex && other.re == re && other.im == im;

  @override
  int get hashCode => Object.hash(re, im);

  @override
  String toString() {
    final sign = im < 0 || (im == 0 && im.isNegative) ? '-' : '+';
    return '$re ${sign}j${im.abs()}';
  }
}

double _hypot(double a, double b) {
  final x = a.abs();
  final y = b.abs();
  if (x.isInfinite || y.isInfinite) return double.infinity;
  final big = math.max(x, y);
  if (big == 0) return 0;
  final small = math.min(x, y) / big;
  return big * math.sqrt(1 + small * small);
}
