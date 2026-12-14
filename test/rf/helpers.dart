import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

/// Matches a [Complex] within [tolerance] of [expected].
Matcher complexCloseTo(Complex expected, [double tolerance = 1e-9]) => predicate<Complex>(
  (actual) => actual.closeTo(expected, tolerance),
  'within $tolerance of $expected',
);
