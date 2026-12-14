import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/features/smith_chart/chart_painters.dart';
import 'package:hiquency/features/smith_chart/smith_grid.dart';
import 'package:hiquency/rf/rf.dart';

void main() {
  group('layout', () {
    test('rings and scales fit in a large box', () {
      final layout = SmithGrid.layout(const Size(200, 300));
      expect(layout.rings, isTrue);
      expect(layout.scales, isTrue);
      expect(layout.radius, closeTo(100 - 0.5 - SmithGrid.ringsWidth, 1e-9));
    });

    test('small boxes drop the scales, then the rings', () {
      final noScales = SmithGrid.layout(const Size(100, 100));
      expect(noScales.scales, isFalse);
      expect(noScales.rings, isTrue);
      final bare = SmithGrid.layout(const Size(60, 60));
      expect(bare.rings, isFalse);
      expect(bare.radius, closeTo(29.5, 1e-9));
      expect(SmithGrid.layout(const Size(0.5, 0.5)).radius, lessThanOrEqualTo(0));
      // A lower minimum keeps the rings in a smaller box (the app's chart beside the editor).
      final small = SmithGrid.layout(const Size(75, 100), scales: false, minRadius: 12);
      expect(small.rings, isTrue);
      expect(small.radius, closeTo(37 - SmithGrid.ringsWidth, 1e-9));
    });

    test('centred in the box', () {
      final layout = SmithGrid.layout(const Size(200, 100), scales: false);
      expect(layout.center, const Offset(100, 50));
    });
  });

  group('draw', () {
    test('nothing for a radius ≤ 0', () {
      final drawing = SmithGrid.draw(Offset.zero, 0);
      expect(drawing.lines, isEmpty);
      expect(drawing.labels, isEmpty);
    });

    test('more grid lines on a larger chart (zoom), labels and rings optional', () {
      final small = SmithGrid.draw(const Offset(50, 50), 40, rings: false);
      final large = SmithGrid.draw(const Offset(400, 400), 320, rings: false);
      expect(large.lines.length, greaterThan(small.lines.length));
      expect(small.labels, isNotEmpty);
      expect(SmithGrid.draw(const Offset(50, 50), 40, labels: false).labels, isEmpty);
      final withRings = SmithGrid.draw(const Offset(50, 50), 40);
      expect(withRings.lines.length, greaterThan(small.lines.length));
      final withScales = SmithGrid.draw(const Offset(50, 50), 40, scales: true);
      expect(withScales.labels.any((l) => l.text == 'SWR'), isTrue);
    });

    test('the grid agrees with the reflection coefficient of the path', () {
      // Every grid line is a circle or arc of constant r or x; points of the full r = 1 circle
      // lie on |Γ − ½| = ½. Inverted, the same grid line is the g = 1 circle |Γ + ½| = ½.
      const center = Offset(100, 100);
      const radius = 80.0;
      final geometry = ChartGeometry.fit(const Size(200, 200) * pxPerMm);
      for (final (inverted, middle) in [(false, 0.5), (true, -0.5)]) {
        final drawing = SmithGrid.draw(center, radius, inverted: inverted, rings: false);
        final unitCircles = drawing.lines.where((line) {
          if (line.weight != GridWeight.major) return false;
          final gammas = [for (final p in line.points) _gamma(p, center, radius)];
          return gammas.every((g) => ((g - Complex(middle)).abs - 0.5).abs() < 1e-6);
        });
        expect(unitCircles, isNotEmpty, reason: 'inverted: $inverted');
      }
      // The geometry maps Γ the same way.
      final p = geometry.gammaToLayout(const Complex(0.5, 0.5));
      expect(geometry.layoutToGamma(p).closeTo(const Complex(0.5, 0.5)), isTrue);
    });

    test('a shunt element from the centre follows the inverted chart’s g = 1 circle', () {
      final points = sampleStage(ShuntStage(Capacitor(2e-12)), Complex.zero, 1e9, 50);
      for (final g in points) {
        expect(((g - const Complex(-0.5)).abs - 0.5).abs(), lessThan(1e-9));
      }
    });
  });

  test('formatGridNumber', () {
    expect(formatGridNumber(0.5), '0.5');
    expect(formatGridNumber(2), '2');
    expect(formatGridNumber(1e-13), '0');
    expect(formatGridNumber(-0.00001), '0');
    expect(formatGridNumber(0.12345), '0.1235');
  });
}

Complex _gamma(Offset p, Offset center, double radius) {
  final d = (p - center) / radius;
  return Complex(d.dx, -d.dy);
}
