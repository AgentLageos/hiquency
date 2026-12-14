import 'dart:math' as math;

import '../rf/rf.dart';

/// A complex value as `25 − j15 Ω`, with SI prefixes on both parts.
String formatComplex(Complex z, {String unit = 'Ω', int significantDigits = 3}) {
  if (z.isNaN) return '—';
  if (!z.isFinite) return '∞ $unit'.trimRight();
  final re = formatPlain(z.re, significantDigits: significantDigits);
  final im = formatPlain(z.im.abs(), significantDigits: significantDigits);
  final sign = z.im < 0 ? '−' : '+';
  return '$re $sign j$im $unit'.trimRight();
}

/// [value] as a plain decimal with [significantDigits] (at most 3 decimals, trailing zeros
/// dropped): `0.068`, `50.1`, `25`. From 1000 on, or below 0.001, with an SI prefix (`2.2k`).
String formatPlain(double value, {int significantDigits = 3}) {
  final magnitude = value.abs();
  if (!value.isFinite || magnitude >= 1000 || (magnitude > 0 && magnitude < 0.001)) {
    return formatSi(value, significantDigits: significantDigits);
  }
  if (magnitude == 0) return '0';
  final rounded = double.parse(value.toStringAsPrecision(significantDigits));
  var text = rounded.toStringAsFixed(3);
  text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return text == '-0' ? '0' : text;
}

/// An angle in radians as degrees with one decimal: `−32.5°`.
String formatDegrees(double radians) {
  final text = (radians * 180 / math.pi).toStringAsFixed(1);
  return '${text.replaceFirst('-', '−')}°';
}

/// A value in dB with one decimal, or `∞ dB`.
String formatDb(double db) => db.isInfinite ? '∞ dB' : '${db.toStringAsFixed(1)} dB';

/// A ratio with two decimals, or `∞`.
String formatRatio(double value) => value.isInfinite ? '∞' : value.toStringAsFixed(2);
