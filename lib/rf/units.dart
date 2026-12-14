import 'dart:math' as math;

/// SI prefixes from femto to tera, by their power of ten.
const Map<String, int> siPrefixes = {
  'f': -15,
  'p': -12,
  'n': -9,
  'u': -6,
  'µ': -6, // micro sign U+00B5
  'μ': -6, // Greek mu U+03BC
  'm': -3,
  '': 0,
  'k': 3,
  'M': 6,
  'G': 9,
  'T': 12,
};

/// The prefix used for formatting each power of ten.
const Map<int, String> _formatPrefixes = {
  -15: 'f',
  -12: 'p',
  -9: 'n',
  -6: 'µ',
  -3: 'm',
  0: '',
  3: 'k',
  6: 'M',
  9: 'G',
  12: 'T',
};

final RegExp _siPattern = RegExp(
  r'^([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)\s*([fpnuµμmkMGT]?)$',
);

/// Parses a value with an optional SI prefix, such as `4.7n`, `2.2k`, `100` or `1e-9`.
///
/// If [unit] is given, a trailing unit symbol is accepted and ignored (`4.7nH` with unit `H`).
/// Whitespace around the value and between number and prefix is allowed. Returns `null` for
/// anything that is not a finite number.
double? parseSi(String input, {String unit = ''}) {
  var text = input.trim();
  if (unit.isNotEmpty && text.endsWith(unit)) {
    text = text.substring(0, text.length - unit.length).trimRight();
  }
  final match = _siPattern.firstMatch(text);
  if (match == null) return null;
  final number = double.tryParse(match.group(1)!);
  if (number == null) return null;
  final exponent = siPrefixes[match.group(2)!]!;
  final value = number * math.pow(10, exponent);
  return value.isFinite ? value : null;
}

/// Formats [value] with an SI prefix and [significantDigits] significant digits, followed by
/// [unit] after a space: `4.7e-9` → `4.7n`, `2200` → `2.2k`, with unit H `4.7 nH`. Trailing
/// zeros are dropped.
///
/// Values outside the prefix range (below 1 f or from 1000 T) use exponent notation.
String formatSi(double value, {int significantDigits = 3, String unit = ''}) {
  if (significantDigits < 1) {
    throw ArgumentError.value(significantDigits, 'significantDigits', 'must be ≥ 1');
  }
  if (value.isNaN) return 'NaN';
  if (value.isInfinite) return '${value < 0 ? '-' : ''}∞${_suffix('', unit)}';
  if (value == 0) return '0${_suffix('', unit)}';

  final sign = value < 0 ? '-' : '';
  final magnitude = value.abs();
  // Round first, so 999.95 with 3 digits becomes 1.00k and not 1000.
  final rounded = double.parse(magnitude.toStringAsPrecision(significantDigits));
  final power = (math.log(rounded) / math.ln10 + 1e-12).floor();
  final engineering = (power / 3).floor() * 3;
  final prefix = _formatPrefixes[engineering];
  if (prefix == null) {
    return '$sign${_trimZeros(rounded.toStringAsExponential(significantDigits - 1))}${_suffix('', unit)}';
  }
  final mantissa = rounded / math.pow(10, engineering);
  final decimals = math.max(0, significantDigits - 1 - (power - engineering));
  return '$sign${_trimZeros(mantissa.toStringAsFixed(decimals))}${_suffix(prefix, unit)}';
}

/// Prefix and unit; with a unit they are set apart from the number by a space (`2.4 GHz`).
String _suffix(String prefix, String unit) => unit.isEmpty ? prefix : ' $prefix$unit';

String _trimZeros(String number) {
  final exponentAt = number.indexOf('e');
  final head = exponentAt < 0 ? number : number.substring(0, exponentAt);
  final tail = exponentAt < 0 ? '' : number.substring(exponentAt);
  if (!head.contains('.')) return number;
  var trimmed = head.replaceFirst(RegExp(r'0+$'), '');
  if (trimmed.endsWith('.')) trimmed = trimmed.substring(0, trimmed.length - 1);
  return '$trimmed$tail';
}
