// The Smith chart grid, rings and scales: copied from FrogNotes
// (lib/features/editor/figures/smith_chart.dart at 417c36a) and adapted. Hiquency owns this copy.
// Changes: no FigureKind/parameter plumbing, the chart is placed by centre and radius (so it can
// be redrawn at any zoom with the same geometry), and circles get more points for large zooms.
import 'dart:math' as math;
import 'dart:ui';

/// How strong a grid line is drawn.
enum GridWeight { minor, major, axis }

/// A polyline of the grid, in mm.
class GridLine {
  const GridLine(this.points, this.weight);

  final List<Offset> points;
  final GridWeight weight;
}

/// A text of the grid: [text] placed so that the point [anchor] of its box (-1..1 on each axis,
/// like Alignment) lies at [at], turned by [rotation] (radians, clockwise) about that point.
/// [size] is the font size in mm.
class GridLabel {
  const GridLabel(
    this.at,
    this.text, [
    this.anchor = Offset.zero,
    this.rotation = 0,
    this.size = 1.5,
  ]);

  final Offset at;
  final String text;
  final Offset anchor;
  final double rotation;
  final double size;
}

/// What the grid draws: lines and labels, in mm.
class GridDrawing {
  const GridDrawing(this.lines, this.labels);

  final List<GridLine> lines;
  final List<GridLabel> labels;
}

/// [v] with up to four decimals and no trailing zeros.
String formatGridNumber(double v) {
  if (v.abs() < 1e-12) return '0';
  var s = v.toStringAsFixed(4);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s == '-0' ? '0' : s;
}

/// Where the chart sits in a box: centre and radius of the unit circle |Γ| = 1, in mm, and
/// whether the rings and scales fit.
class GridLayout {
  const GridLayout(this.center, this.radius, {required this.rings, required this.scales});

  final Offset center;
  final double radius;
  final bool rings;
  final bool scales;
}

/// Smith chart (impedance), or inverted (admittance: the impedance chart turned by 180°).
///
/// The grid gets finer where there is room: a resistance circle or reactance arc is drawn as far
/// as the lines of its spacing stay at least [minSpacing] mm apart, and ends on a longer line of
/// the other family (as on printed charts). Around the chart (`rings`): the angle of the
/// transmission and of the reflection coefficient, and wavelengths toward the load and toward the
/// generator. Below it (`scales`): the radially scaled parameters (SWR, return loss, ...), at the
/// chart's radius so they can be taken over with a compass.
abstract final class SmithGrid {
  /// Smallest distance (mm) between neighbouring grid lines.
  static const double minSpacing = 1.4;

  /// Values of the resistance circles and reactance arcs: (from, to, step).
  static const List<(double, double, double)> zones = [
    (0, 0.2, 0.01),
    (0.2, 0.5, 0.02),
    (0.5, 1, 0.05),
    (1, 2, 0.1),
    (2, 5, 0.2),
    (5, 10, 1),
    (10, 20, 2),
    (20, 50, 10),
  ];

  /// Spacings a line can belong to (the largest that divides its value counts).
  static const List<double> _steps = [0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 50];

  /// Lines drawn completely (stronger); other lines end on one of [_ends].
  static const List<double> fullLines = [0.2, 0.5, 1, 2, 5, 10, 20, 50];
  static const List<double> _ends = [0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 50];

  /// Values labelled on the real axis and at the rim.
  static const List<double> _labelled = [
    0.1,
    0.2,
    0.3,
    0.4,
    0.5,
    0.6,
    0.7,
    0.8,
    0.9,
    1,
    1.2,
    1.4,
    1.6,
    1.8,
    2,
    3,
    4,
    5,
    10,
    20,
    50,
  ];

  static const double _ringWidth = 3.2;
  static const double _ringText = 1.3;
  static const double _scalesHeight = 37;
  static const double _scalesGap = 2.5;

  /// Width of the four rings around the chart, in mm.
  static const double ringsWidth = 4 * _ringWidth;

  static List<double> get values {
    final result = <double>[];
    for (final (from, to, step) in zones) {
      for (var k = 1; from + k * step <= to + 1e-9; k++) {
        result.add(((from + k * step) * 1000).round() / 1000);
      }
    }
    return result;
  }

  static double _largestStep(double v) {
    var best = _steps.first;
    for (final s in _steps) {
      final q = v / s;
      if ((q - q.roundToDouble()).abs() < 1e-6) best = s;
    }
    return best;
  }

  /// Places the chart in a box of [size] mm. If the chart's radius would drop below
  /// [minRadius] mm, the rings and scales are left out (first the scales). The radius is ≤ 0 if
  /// not even the bare chart fits.
  static GridLayout layout(
    Size size, {
    bool rings = true,
    bool scales = true,
    double minRadius = 25,
  }) {
    double outerOf() =>
        math.min(size.width / 2, (size.height - (scales ? _scalesHeight + _scalesGap : 0)) / 2) -
        0.5;
    double chartOf() => outerOf() - (rings ? ringsWidth : 0);
    if (scales && chartOf() < minRadius) scales = false;
    if (rings && chartOf() < minRadius) rings = false;
    final outer = outerOf();
    final blockHeight = 2 * (outer + 0.5) + (scales ? _scalesGap + _scalesHeight : 0);
    final center = Offset(size.width / 2, (size.height - blockHeight) / 2 + outer + 0.5);
    return GridLayout(center, chartOf(), rings: rings, scales: scales);
  }

  /// The chart with its unit circle at [center] with [radius] (mm). Rings and scales keep their
  /// size in mm, so a larger radius (zoom) shows more grid lines at the same text size.
  static GridDrawing draw(
    Offset center,
    double radius, {
    bool inverted = false,
    bool labels = true,
    bool rings = true,
    bool scales = false,
  }) {
    if (radius <= 0) return const GridDrawing([], []);
    final outer = radius + (rings ? ringsWidth : 0);
    return _SmithDrawing(
      center,
      radius,
      inverted,
      labels,
    ).build(rings: rings, scales: scales, scalesTop: center.dy + outer + _scalesGap);
  }
}

/// Most points of one circle or arc.
const int _maxSteps = 6000;

class _SmithDrawing {
  _SmithDrawing(this.center, this.radius, bool inverted, this.labels) : sign = inverted ? -1 : 1;

  final Offset center;
  final double radius;
  final double sign;
  final bool labels;
  final lines = <GridLine>[];
  final texts = <GridLabel>[];

  /// Reflection coefficient Γ = u + jv (|Γ| <= 1) in figure coordinates; turned by 180° when inverted.
  Offset at(double u, double v, [double scale = 1]) =>
      center + Offset(sign * u, -sign * v) * (radius * scale);

  /// Γ of the normalised impedance a + jb.
  static (double, double) gamma(double a, double b) {
    final d = (a + 1) * (a + 1) + b * b;
    return ((a * a - 1 + b * b) / d, 2 * b / d);
  }

  GridDrawing build({
    required bool rings,
    required bool scales,
    required double scalesTop,
    double scalesFactor = 1,
  }) {
    _grid();
    if (labels) _gridLabels();
    if (rings) _rings();
    if (scales) _scales(scalesTop, scalesFactor);
    return GridDrawing(lines, texts);
  }

  // ------------------------------------------------------------------------------------- grid

  void _grid() {
    lines.add(GridLine(_circle(center, radius), GridWeight.axis));
    lines.add(GridLine([at(-1, 0), at(1, 0)], GridWeight.axis));

    final values = SmithGrid.values;
    // Where lines of a spacing are at least minSpacing apart: |z + 1|² <= k (the chart is conformal,
    // neighbours of spacing s at z are s·2R/|z + 1|² apart, in both directions).
    double k(double v) => 2 * SmithGrid._largestStep(v) * radius / SmithGrid.minSpacing;
    bool full(double v) => SmithGrid.fullLines.any((f) => (f - v).abs() < 1e-9);
    // Raw extents: a resistance circle r as far as |x| <= .., a reactance arc x as far as r <= ..
    double rawR(double r) =>
        full(r) ? double.infinity : math.sqrt(math.max(0, k(r) - (1 + r) * (1 + r)));
    double rawX(double x) =>
        full(x) ? double.infinity : math.max(0, math.sqrt(math.max(0, k(x) - x * x)) - 1);
    // A line ends on the farthest end line within its extent that reaches it.
    double snap(double raw, double value, double Function(double) other) {
      if (raw == double.infinity || raw >= 50) return double.infinity;
      var best = 0.0;
      for (final e in SmithGrid._ends) {
        if (e <= raw + 1e-9 && other(e) >= value - 1e-9) best = e;
      }
      return best;
    }

    var extR = {for (final v in values) v: snap(rawR(v), v, rawX)};
    var extX = {for (final v in values) v: snap(rawX(v), v, rawR)};
    // once more against the snapped extents, so no line ends in the open
    final r2 = {for (final v in values) v: snap(extR[v]!, v, (e) => extX[e] ?? rawX(e))};
    final x2 = {for (final v in values) v: snap(extX[v]!, v, (e) => extR[e] ?? rawR(e))};
    extR = r2;
    extX = x2;

    for (final v in values) {
      final weight = full(v) ? GridWeight.major : GridWeight.minor;
      final xMax = extR[v]!;
      if (xMax > 0) lines.add(GridLine(_resistance(v, xMax), weight));
      final rMax = extX[v]!;
      if (rMax > 0) {
        lines.add(GridLine(_reactance(v, rMax), weight));
        lines.add(GridLine(_reactance(-v, rMax), weight));
      }
    }
  }

  /// The circle r for |x| <= [xMax].
  List<Offset> _resistance(double r, double xMax) {
    final c = r / (1 + r), rr = 1 / (1 + r);
    var from = 0.0;
    if (xMax != double.infinity) {
      final (u, v) = gamma(r, xMax);
      from = math.atan2(v, u - c);
    }
    final to = 2 * math.pi - from;
    final steps = math.max(12, ((to - from) * rr * radius / 0.5).ceil()).clamp(12, _maxSteps);
    return [
      for (var i = 0; i <= steps; i++)
        at(
          c + rr * math.cos(from + (to - from) * i / steps),
          rr * math.sin(from + (to - from) * i / steps),
        ),
    ];
  }

  /// The arc x (signed) for 0 <= r <= [rMax].
  List<Offset> _reactance(double x, double rMax) {
    final cv = 1 / x, rr = 1 / x.abs();
    double angle(double u, double v) => math.atan2(v - cv, u - 1);
    double norm(double a) {
      while (a > math.pi) {
        a -= 2 * math.pi;
      }
      while (a < -math.pi) {
        a += 2 * math.pi;
      }
      return a;
    }

    final (u0, v0) = gamma(0, x);
    final start = angle(u0, v0);
    final toEnd = norm(angle(1, 0) - start);
    var sweep = toEnd;
    if (rMax != double.infinity) {
      final (u1, v1) = gamma(rMax, x);
      sweep = norm(angle(u1, v1) - start);
      if (sweep.sign != toEnd.sign) sweep += toEnd.sign * 2 * math.pi;
    }
    final steps = math.max(8, (sweep.abs() * rr * radius / 0.5).ceil()).clamp(8, _maxSteps);
    return [
      for (var i = 0; i <= steps; i++)
        at(
          1 + rr * math.cos(start + sweep * i / steps),
          cv + rr * math.sin(start + sweep * i / steps),
        ),
    ];
  }

  static List<Offset> _circle(Offset c, double r) {
    final steps = math.max(24, (2 * math.pi * r / 0.5).ceil()).clamp(24, _maxSteps);
    return [
      for (var i = 0; i <= steps; i++)
        c + Offset(math.cos(2 * math.pi * i / steps), math.sin(2 * math.pi * i / steps)) * r,
    ];
  }

  // ----------------------------------------------------------------------------------- labels

  static final Map<(String, double), double> _widths = {};

  /// Width of [text] at [size] mm, as the figure paints it (default font, measured once).
  static double textWidth(String text, double size) => _widths[(text, size)] ??= () {
    final builder = ParagraphBuilder(ParagraphStyle(fontSize: size, height: 1))..addText(text);
    final paragraph = builder.build()..layout(const ParagraphConstraints(width: double.infinity));
    final width = paragraph.maxIntrinsicWidth;
    paragraph.dispose();
    return width;
  }();

  /// Rotation of a text along a circle at screen angle [phi] (radians, counter-clockwise from the
  /// right): readable, its top pointing outward in the upper half and inward in the lower half.
  static double tangent(double phi) => math.sin(phi) >= 0 ? math.pi / 2 - phi : -math.pi / 2 - phi;

  /// Screen angle of [p] around the centre.
  double screenAngle(Offset p) => math.atan2(-(p.dy - center.dy), p.dx - center.dx);

  void _gridLabels() {
    const size = 1.5;
    // resistance: upright along the real axis, read from below
    double? last;
    for (final r in SmithGrid._labelled) {
      final (u, _) = gamma(r, 0);
      final p = at(u, 0);
      if (last != null && (p.dx - last).abs() < size * 1.3) continue;
      last = p.dx;
      texts.add(
        GridLabel(
          p + const Offset(0, -0.5),
          formatGridNumber(r),
          const Offset(-1, 0),
          -math.pi / 2,
          size,
        ),
      );
    }
    // reactance: inside the rim
    for (final s in const [1.0, -1.0]) {
      Offset? lastAt;
      for (final x in SmithGrid._labelled) {
        final (u, v) = gamma(0, s * x);
        final rim = at(u, v);
        final text = '${s > 0 ? '+' : '−'}j${formatGridNumber(x)}';
        final width = textWidth(text, size);
        if (lastAt != null && (rim - lastAt).distance < width + 0.8) continue;
        if ((u - 1).abs() < 1e-3) continue;
        lastAt = rim;
        final phi = screenAngle(rim);
        final pos = center + Offset(math.cos(phi), -math.sin(phi)) * (radius - 0.4 - size / 2);
        texts.add(GridLabel(pos, text, Offset.zero, tangent(phi), size));
      }
    }
  }

  // ------------------------------------------------------------------------------------ rings

  void _rings() {
    const w = SmithGrid._ringWidth;
    for (var k = 1; k <= 4; k++) {
      lines.add(
        GridLine(_circle(center, radius + k * w), k == 4 ? GridWeight.axis : GridWeight.major),
      );
    }
    // ring 0: angle of the transmission coefficient (half the angle of Γ), -90..90°
    _ring(0, [
      for (var t = -89; t <= 89; t++)
        (theta: 2 * t * math.pi / 180, level: t % 10 == 0 ? 2 : (t % 5 == 0 ? 1 : 0), text: '$t'),
    ], 'ANGLE OF TRANSMISSION COEFFICIENT IN DEGREES');
    // ring 1: angle of the reflection coefficient, -180..180°
    _ring(1, [
      for (var a = -179; a <= 180; a++)
        (
          theta: a * math.pi / 180,
          level: a % 10 == 0 ? 2 : (a % 5 == 0 ? 1 : 0),
          text: a == 180 ? '±180' : '$a',
        ),
    ], 'ANGLE OF REFLECTION COEFFICIENT IN DEGREES');
    // rings 2 and 3: wavelengths from the short circuit (Γ = -1), toward the load counter-clockwise,
    // toward the generator clockwise
    for (final (ring, dir, title) in const [
      (2, 1.0, 'WAVELENGTHS TOWARD LOAD →'),
      (3, -1.0, '← WAVELENGTHS TOWARD GENERATOR'),
    ]) {
      _ring(ring, [
        for (var i = 0; i < 250; i++)
          (
            theta: math.pi + dir * 4 * math.pi * i / 500,
            level: i % 5 == 0 ? 2 : 0,
            text: (i / 500).toStringAsFixed(2),
          ),
      ], title);
    }
  }

  /// Ticks (level 0 short, 1 longer, 2 labelled) at Γ angles theta in ring [ring], and its [title]
  /// along the bottom (in a gap of the numbers).
  void _ring(int ring, List<({double theta, int level, String text})> marks, String title) {
    const w = SmithGrid._ringWidth;
    const size = SmithGrid._ringText;
    final inner = radius + ring * w;
    final textRadius = inner + 1.9;
    final titleWidth = textWidth(title, size);
    final gap = titleWidth / 2 / textRadius + 0.03;
    for (final mark in marks) {
      final p = at(math.cos(mark.theta), math.sin(mark.theta));
      final dir = (p - center) / radius;
      final length = const [0.5, 0.8, 1.1][mark.level];
      lines.add(
        GridLine([center + dir * inner, center + dir * (inner + length)], GridWeight.major),
      );
      if (!labels || mark.level < 2) continue;
      final phi = screenAngle(p);
      if ((phi + math.pi / 2).abs() < gap) continue; //the title's place
      texts.add(GridLabel(center + dir * textRadius, mark.text, Offset.zero, tangent(phi), size));
    }
    if (!labels) return;
    // the title, letter by letter along the bottom, left to right
    var phi = -math.pi / 2 - titleWidth / 2 / textRadius;
    for (final c in title.runes) {
      final ch = String.fromCharCode(c);
      final cw = textWidth(ch, size);
      final mid = phi + cw / 2 / textRadius;
      if (ch != ' ') {
        texts.add(
          GridLabel(
            center + Offset(math.cos(mid), -math.sin(mid)) * textRadius,
            ch,
            Offset.zero,
            tangent(mid),
            size,
          ),
        );
      }
      phi += cw / textRadius;
    }
  }

  // ----------------------------------------------------------------------------------- scales

  /// The scales below the chart, [f] times the normal size (rows, ticks and text).
  void _scales(double top, double f) {
    final rowHeight = 6.2 * f;
    final size = 1.2 * f;
    final cx = center.dx;
    if (labels) {
      texts.add(
        GridLabel(Offset(cx, top), 'RADIALLY SCALED PARAMETERS', const Offset(0, -1), 0, 1.5 * f),
      );
    }
    double swr(double s) => s.isInfinite ? 1 : (s - 1) / (s + 1);
    final rows = <(_Scale, _Scale)>[
      (
        _Scale(
          'SWR',
          swr,
          [1.2, 1.4, 1.6, 1.8, 2, 2.5, 3, 4, 5, 10, 20, double.infinity],
          [for (var v = 1.1; v < 3; v += 0.1) v, 3.5, 6, 7, 8, 9, 15, 30, 50],
        ),
        _Scale(
          'RTN. LOSS [dB]',
          (l) => math.pow(10, -l / 20).toDouble(),
          [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 16, 20, 30],
          [for (var v = 0.5; v < 10; v += 1) v, 11, 13, 15, 18, 25, 40],
        ),
      ),
      (
        _Scale(
          'dBS',
          (d) => swr(math.pow(10, d / 20).toDouble()),
          [1, 2, 3, 4, 5, 6, 8, 10, 15, 20, 30],
          [for (var v = 0.5; v < 10; v += 0.5) v, 7, 9, 12, 25, 40],
        ),
        _Scale(
          'RFL. COEFF, P',
          (v) => math.sqrt(v),
          [0.01, 0.05, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1],
          [0.02, 0.03, 0.04, for (var v = 0.15; v < 1; v += 0.1) v],
        ),
      ),
      (
        _Scale(
          'ATTEN. [dB]',
          (a) => math.pow(10, -a / 10).toDouble(),
          [1, 2, 3, 4, 5, 6, 7, 8, 10, 15],
          [for (var v = 0.2; v < 3; v += 0.2) v, 3.5, 4.5, 5.5, 9, 12, 20],
        ),
        _Scale(
          'RFL. LOSS [dB]',
          (l) => math.sqrt(1 - math.pow(10, -l / 10)),
          [0.1, 0.2, 0.5, 1, 2, 3, 4, 5, 6, 10, 15],
          [0.05, 0.3, 0.4, 0.6, 0.8, 1.5, 2.5, 7, 8, 9],
        ),
      ),
      (
        _Scale(
          'S.W. LOSS COEFF',
          (c) => math.sqrt((c - 1) / (c + 1)),
          [1.1, 1.2, 1.4, 1.6, 2, 3, 4, 5, 10, 20],
          [1.01, 1.02, 1.05, 1.3, 1.5, 1.8, 2.5, 6, 8, 15, 40],
        ),
        _Scale(
          'RFL. COEFF, E or I',
          (v) => v,
          [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1],
          [for (var v = 0.02; v < 1; v += 0.02) v],
        ),
      ),
      (
        _Scale(
          'TRANSM. COEFF, P',
          (v) => math.sqrt(1 - v),
          [0.99, 0.95, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1, 0],
          [0.98, 0.97, 0.85, 0.75, 0.65, 0.55, 0.45, 0.35, 0.25, 0.15, 0.05],
        ),
        _Scale(
          'TRANSM. COEFF, E or I',
          (v) => v - 1,
          [1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 2],
          [for (var v = 1.02; v < 2; v += 0.02) v],
        ),
      ),
    ];
    for (var i = 0; i < rows.length; i++) {
      final y = top + (2.5 + 2.6) * f + i * rowHeight;
      lines.add(GridLine([Offset(cx - radius, y), Offset(cx + radius, y)], GridWeight.major));
      lines.add(GridLine([Offset(cx, y - 1.4 * f), Offset(cx, y + 0.6 * f)], GridWeight.axis));
      final (left, right) = rows[i];
      for (final (scale, side) in [(left, -1.0), (right, 1.0)]) {
        Offset place(double rho) => Offset(cx + side * rho.clamp(0, 1) * radius, y);
        for (final v in scale.ticks) {
          final rho = scale.rho(v);
          if (rho.isNaN || rho < 0 || rho > 1) continue;
          final p = place(rho);
          lines.add(GridLine([p, p - Offset(0, 0.5 * f)], GridWeight.major));
        }
        double? lastX;
        for (final v in scale.labels) {
          final rho = scale.rho(v);
          if (rho.isNaN || rho < 0.005 || rho > 1 + 1e-9) continue;
          final p = place(rho);
          lines.add(GridLine([p, p - Offset(0, 0.9 * f)], GridWeight.major));
          if (!labels) continue;
          final text = v.isInfinite ? '∞' : formatGridNumber(v);
          final width = textWidth(text, size);
          if (lastX != null && (p.dx - lastX).abs() < width + 0.5 * f) continue;
          lastX = p.dx;
          texts.add(GridLabel(p - Offset(0, 1.1 * f), text, const Offset(0, 1), 0, size));
        }
        if (labels) {
          texts.add(
            GridLabel(
              Offset(cx + side * radius, y + 0.5 * f),
              scale.name,
              Offset(side, -1),
              0,
              size,
            ),
          );
        }
      }
    }
    if (labels) {
      texts.add(
        GridLabel(
          Offset(cx, top + 2.5 * f + rows.length * rowHeight + 0.3 * f),
          'CENTER',
          const Offset(0, -1),
          0,
          size,
        ),
      );
    }
  }
}

/// A radially scaled parameter: its name, the reflection coefficient magnitude of a value, the
/// labelled values and further ticks.
class _Scale {
  const _Scale(this.name, this.rho, this.labels, this.ticks);

  final String name;
  final double Function(double v) rho;
  final List<double> labels;
  final List<double> ticks;
}
