import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

void main() {
  group('parseSi', () {
    test('prefixes', () {
      expect(parseSi('4.7n'), closeTo(4.7e-9, 1e-24));
      expect(parseSi('2.2k'), closeTo(2200, 1e-9));
      expect(parseSi('100'), 100);
      expect(parseSi('1f'), closeTo(1e-15, 1e-30));
      expect(parseSi('3p'), closeTo(3e-12, 1e-27));
      expect(parseSi('10u'), closeTo(1e-5, 1e-20));
      expect(parseSi('10µ'), closeTo(1e-5, 1e-20));
      expect(parseSi('10μ'), closeTo(1e-5, 1e-20));
      expect(parseSi('5m'), closeTo(5e-3, 1e-18));
      expect(parseSi('5M'), closeTo(5e6, 1e-6));
      expect(parseSi('2.4G'), closeTo(2.4e9, 1e-3));
      expect(parseSi('1T'), closeTo(1e12, 1e-3));
    });

    test('numbers, signs, exponents, whitespace, units', () {
      expect(parseSi('  .5k '), 500);
      expect(parseSi('-3.3'), -3.3);
      expect(parseSi('+7.'), 7);
      expect(parseSi('1e-9'), 1e-9);
      expect(parseSi('1.5E3k'), closeTo(1.5e6, 1e-6));
      expect(parseSi('4.7 n'), closeTo(4.7e-9, 1e-24));
      expect(parseSi('4.7nH', unit: 'H'), closeTo(4.7e-9, 1e-24));
      expect(parseSi('50 Ω', unit: 'Ω'), 50);
      expect(parseSi('2.2 kΩ', unit: 'Ω'), closeTo(2200, 1e-9));
    });

    test('invalid input gives null', () {
      for (final input in [
        '',
        ' ',
        'abc',
        'k',
        '4.7x',
        '1..2',
        '4.7nH',
        '1e',
        'n4.7',
        '1e400',
        'NaN',
        'Infinity',
        '--1',
      ]) {
        expect(parseSi(input), isNull, reason: input);
      }
    });
  });

  group('formatSi', () {
    test('prefixes and trimming', () {
      expect(formatSi(4.7e-9), '4.7n');
      expect(formatSi(2200), '2.2k');
      expect(formatSi(100), '100');
      expect(formatSi(1), '1');
      expect(formatSi(0.001), '1m');
      expect(formatSi(1e-15), '1f');
      expect(formatSi(2.4e9, unit: 'Hz'), '2.4 GHz');
      expect(formatSi(1.23456e-6, unit: 'F'), '1.23 µF');
      expect(formatSi(-47e3), '-47k');
      expect(formatSi(0, unit: 'Ω'), '0 Ω');
      expect(formatSi(12.5), '12.5');
      expect(formatSi(2e-3, unit: 'S'), '2 mS');
      expect(formatSi(1e-18, unit: 'F'), '1e-18 F');
    });

    test('significant digits and rounding across a prefix', () {
      expect(formatSi(1.23456e3, significantDigits: 5), '1.2346k');
      expect(formatSi(999.95), '1k');
      expect(formatSi(999.4), '999');
      expect(formatSi(0.99999), '1');
      expect(() => formatSi(1, significantDigits: 0), throwsArgumentError);
    });

    test('out of range and special values', () {
      expect(formatSi(1e-18), '1e-18');
      expect(formatSi(2.5e16), '2.5e+16');
      expect(formatSi(double.infinity, unit: 'Ω'), '∞ Ω');
      expect(formatSi(double.negativeInfinity), '-∞');
      expect(formatSi(double.nan), 'NaN');
    });

    test('round trips', () {
      for (final value in [4.7e-9, 2.2e3, 100.0, 1e-15, 3.3e12, 0.47, 68e-12, 0.0, -1.5e6]) {
        expect(parseSi(formatSi(value)), closeTo(value, value.abs() * 1e-12), reason: '$value');
      }
      for (final text in ['4.7n', '2.2k', '100', '1f', '330µ', '1.5G', '-47m']) {
        expect(formatSi(parseSi(text)!), text);
      }
      expect(parseSi(formatSi(4.7e-9, unit: 'H'), unit: 'H'), closeTo(4.7e-9, 1e-24));
    });
  });
}
