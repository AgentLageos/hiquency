import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../rf/rf.dart';
import 'smith_grid.dart';
import 'view_transform.dart';

/// Logical pixels per mm of the grid drawing (160 dpi, Flutter's logical pixel).
const double pxPerMm = 160 / 25.4;

/// The smallest chart radius (mm) that keeps the rings: below it they are left out. Lower
/// than FrogNotes' 25 mm, so a chart beside the editor on a tablet keeps them.
const double minChartRadiusMm = 12;

/// Where the chart sits in a viewport at zoom 1, in logical pixels.
class ChartGeometry {
  ChartGeometry._(this.size, this.center, this.radius, this.rings);

  /// Places the chart in a viewport of [size] logical pixels, with the rings if they fit.
  factory ChartGeometry.fit(Size size) {
    final layout = SmithGrid.layout(size / pxPerMm, scales: false, minRadius: minChartRadiusMm);
    return ChartGeometry._(size, layout.center * pxPerMm, layout.radius * pxPerMm, layout.rings);
  }

  final Size size;
  final Offset center;

  /// Radius of the unit circle |Γ| = 1. ≤ 0 if the viewport is too small.
  final double radius;
  final bool rings;

  /// The layout point of the reflection coefficient [gamma]. The grid turns when inverted, the
  /// points do not: Γ is the same, the grid under it reads the admittance.
  Offset gammaToLayout(Complex gamma) => center + Offset(gamma.re, -gamma.im) * radius;

  /// The reflection coefficient at the layout point [p].
  Complex layoutToGamma(Offset p) {
    final d = (p - center) / radius;
    return Complex(d.dx, -d.dy);
  }
}

/// Colours and line widths of the grid.
class GridStyle {
  const GridStyle(this.color);

  factory GridStyle.of(ThemeData theme) => GridStyle(theme.colorScheme.onSurface);

  final Color color;

  /// Width in mm and opacity per weight.
  static const Map<GridWeight, (double, double)> _strokes = {
    GridWeight.minor: (0.08, 0.28),
    GridWeight.major: (0.12, 0.5),
    GridWeight.axis: (0.18, 0.8),
  };

  @override
  bool operator ==(Object other) => other is GridStyle && other.color == color;

  @override
  int get hashCode => color.hashCode;
}

/// Records the grid at [zoom] in a picture, in logical pixels: a layout point p lies at
/// `p · zoom` in it. Rebuilt when the zoom settles, so lines and text keep their size on the
/// screen and more grid lines appear when zooming in.
ui.Picture recordGrid(ChartGeometry geometry, double zoom, bool inverted, GridStyle style) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final drawing = SmithGrid.draw(
    geometry.center * zoom / pxPerMm,
    geometry.radius * zoom / pxPerMm,
    inverted: inverted,
    rings: geometry.rings,
  );
  canvas.scale(pxPerMm);
  for (final weight in GridWeight.values) {
    final (width, opacity) = GridStyle._strokes[weight]!;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = true
      ..color = style.color.withValues(alpha: opacity);
    final path = Path();
    for (final line in drawing.lines) {
      if (line.weight == weight && line.points.length >= 2) path.addPolygon(line.points, false);
    }
    canvas.drawPath(path, paint);
  }
  final textColor = style.color.withValues(alpha: 0.85);
  for (final label in drawing.labels) {
    final painter = TextPainter(
      text: TextSpan(
        text: label.text,
        style: TextStyle(inherit: false, fontSize: label.size, color: textColor, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final s = painter.size;
    final offset = Offset(
      (label.anchor.dx + 1) / 2 * s.width,
      (label.anchor.dy + 1) / 2 * s.height,
    );
    canvas.save();
    canvas.translate(label.at.dx, label.at.dy);
    if (label.rotation != 0) canvas.rotate(label.rotation);
    painter.paint(canvas, -offset);
    canvas.restore();
    painter.dispose();
  }
  return recorder.endRecording();
}

/// Paints a grid picture recorded at [pictureZoom] under the current [transform].
class GridPainter extends CustomPainter {
  GridPainter(this.picture, this.pictureZoom, this.transform);

  final ui.Picture picture;
  final double pictureZoom;
  final ViewTransform transform;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(transform.offset.dx, transform.offset.dy);
    canvas.scale(transform.scale / pictureZoom);
    canvas.drawPicture(picture);
    canvas.restore();
  }

  @override
  bool shouldRepaint(GridPainter old) =>
      old.picture != picture || old.pictureZoom != pictureZoom || old.transform != transform;
}

/// The impedance path of a circuit: one coloured segment per element, on top of the grid.
class PathPainter extends CustomPainter {
  PathPainter({
    required this.geometry,
    required this.transform,
    required this.segments,
    required this.colors,
    required this.markerColor,
    this.highlighted,
  });

  final ChartGeometry geometry;
  final ViewTransform transform;

  /// Points (Γ) of each segment, in chain order from the load.
  final List<List<Complex>> segments;
  final List<Color> colors;

  /// Colour of the load, input and target markers.
  final Color markerColor;

  /// Index of a segment drawn wider.
  final int? highlighted;

  Offset _screen(Complex gamma) => transform.toScreen(geometry.gammaToLayout(gamma));

  @override
  void paint(Canvas canvas, Size size) {
    if (geometry.radius <= 0) return;
    final marker = Paint()
      ..color = markerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    // Target: the chart centre (Z_s = Z_ref).
    final c = _screen(Complex.zero);
    canvas.drawLine(c - const Offset(6, 0), c + const Offset(6, 0), marker);
    canvas.drawLine(c - const Offset(0, 6), c + const Offset(0, 6), marker);

    for (var i = 0; i < segments.length; i++) {
      final points = [for (final g in segments[i]) _screen(g)];
      if (points.length < 2) continue;
      final paint = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = i == highlighted ? 5 : 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(Path()..addPolygon(points, false), paint);
    }
    // Points between the elements.
    final dot = Paint()..color = markerColor;
    for (var i = 1; i < segments.length; i++) {
      canvas.drawCircle(_screen(segments[i].first), 3.5, dot);
    }
    if (segments.isEmpty) return;
    // Load: a square; input: a ring.
    final load = _screen(segments.first.first);
    canvas.drawRect(Rect.fromCenter(center: load, width: 9, height: 9), dot);
    final input = _screen(segments.last.last);
    canvas.drawCircle(input, 6, marker..strokeWidth = 2.5);
  }

  @override
  bool shouldRepaint(PathPainter old) =>
      old.geometry != geometry ||
      old.transform != transform ||
      old.segments != segments ||
      old.colors != colors ||
      old.markerColor != markerColor ||
      old.highlighted != highlighted;
}

/// Distance from the screen point [p] to the nearest segment, and its index; for tapping.
(int, double)? nearestSegment(
  Offset p,
  List<List<Complex>> segments,
  ChartGeometry geometry,
  ViewTransform transform,
) {
  (int, double)? best;
  for (var i = 0; i < segments.length; i++) {
    final points = [for (final g in segments[i]) transform.toScreen(geometry.gammaToLayout(g))];
    for (var k = 1; k < points.length; k++) {
      final d = _distanceToSegment(p, points[k - 1], points[k]);
      if (best == null || d < best.$2) best = (i, d);
    }
  }
  return best;
}

double _distanceToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final length2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (length2 == 0) return (p - a).distance;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / length2).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}
