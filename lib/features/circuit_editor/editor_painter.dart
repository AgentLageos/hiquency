import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../rf/rf.dart';
import '../smith_chart/view_transform.dart';
import 'circuit_model.dart';

/// Layout pixels per grid unit at zoom 1.
const double gridPx = 20;

/// The colours the editor paints with.
class EditorColors {
  const EditorColors({
    required this.ink,
    required this.grid,
    required this.selection,
    required this.error,
    required this.text,
  });

  factory EditorColors.of(ThemeData theme) => EditorColors(
    ink: theme.colorScheme.onSurface,
    grid: theme.colorScheme.onSurface.withValues(alpha: 0.18),
    selection: theme.colorScheme.primary,
    error: theme.colorScheme.error,
    text: theme.colorScheme.onSurfaceVariant,
  );

  final Color ink;
  final Color grid;
  final Color selection;
  final Color error;
  final Color text;

  @override
  bool operator ==(Object other) =>
      other is EditorColors &&
      other.ink == ink &&
      other.grid == grid &&
      other.selection == selection &&
      other.error == error &&
      other.text == text;

  @override
  int get hashCode => Object.hash(ink, grid, selection, error, text);
}

/// A wire being dragged from a terminal: from [from] (leaving in [direction]) to [to], both
/// in grid units.
class DragWire {
  const DragWire(this.from, this.to, {this.direction, this.valid = false});

  final Offset from;
  final Offset to;
  final Offset? direction;

  /// Whether it would connect if dropped now.
  final bool valid;
}

/// Paints the circuit: grid dots, wires, part symbols with their values, terminals, the
/// selection and the parts that make the drawing invalid.
class EditorPainter extends CustomPainter {
  EditorPainter({
    required this.doc,
    required this.transform,
    required this.colors,
    required this.partColors,
    this.selection,
    this.errorParts = const {},
    this.dragWire,
    this.insertTarget,
  });

  final CircuitDoc doc;
  final ViewTransform transform;
  final EditorColors colors;
  final Map<String, Color> partColors;
  final String? selection;
  final Set<String> errorParts;
  final DragWire? dragWire;

  /// The wire a dragged part would be inserted into.
  final String? insertTarget;

  static const double _stroke = 0.1;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(transform.offset.dx, transform.offset.dy);
    canvas.scale(transform.scale * gridPx);
    _grid(canvas, size);

    // Halos under the parts: errors, then the selection.
    for (final part in doc.parts) {
      final halo = errorParts.contains(part.id)
          ? colors.error
          : part.id == selection
          ? colors.selection
          : null;
      if (halo == null) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(part.bounds.inflate(0.35), const Radius.circular(0.4)),
        Paint()..color = halo.withValues(alpha: 0.22),
      );
    }

    final wirePaint = Paint()
      ..color = colors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final w in doc.wires) {
      final route = doc.wireRoute(w);
      if (route == null) continue;
      final path = Path()..addPolygon(route, false);
      if (w.id == insertTarget) {
        canvas.drawPath(
          path,
          Paint()
            ..color = colors.selection.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.6
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      if (w.id == selection) {
        canvas.drawPath(
          path,
          Paint()
            ..color = colors.selection.withValues(alpha: 0.4)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.45
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      canvas.drawPath(path, wirePaint);
    }

    for (final part in doc.parts) {
      _part(canvas, part, partColors[part.id] ?? colors.ink);
    }

    // Connection dots where three or more branches meet: the wires at a junction, or the
    // wires plus the lead at a terminal. Open ends get a ring in the error colour.
    final dot = Paint()..color = colors.ink;
    final ring = Paint()
      ..color = colors.error
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    for (final p in doc.connectionDots) {
      canvas.drawCircle(p, 0.22, dot);
    }
    for (final p in doc.openEnds) {
      canvas.drawCircle(p, 0.28, ring);
    }
    // Handles at the ends of the selected wire: drag one to move that end.
    for (final w in doc.wires) {
      if (w.id != selection) continue;
      final route = doc.wireRoute(w);
      if (route == null) continue;
      for (final end in [route.first, route.last]) {
        final handle = Rect.fromCenter(center: end, width: 0.6, height: 0.6);
        canvas.drawRect(handle, Paint()..color = colors.selection);
      }
    }
    for (final j in doc.junctions) {
      if (j.id == selection) {
        canvas.drawCircle(
          j.position,
          0.45,
          Paint()
            ..color = colors.selection
            ..style = PaintingStyle.stroke
            ..strokeWidth = _stroke,
        );
      }
    }

    final drag = dragWire;
    if (drag != null) {
      final paint = Paint()
        ..color = drag.valid ? colors.selection : colors.ink.withValues(alpha: 0.6)
        ..strokeWidth = _stroke * 1.5
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
        Path()..addPolygon(routeWire(drag.from, drag.direction, snap(drag.to), null), false),
        Paint()
          ..color = paint.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = paint.strokeWidth
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawCircle(drag.to, drag.valid ? 0.35 : 0.2, paint);
    }
    canvas.restore();
  }

  void _grid(Canvas canvas, Size size) {
    final unit = transform.scale * gridPx;
    if (unit < 6) return; // too dense to help
    final topLeft = transform.toLayout(Offset.zero) / gridPx;
    final bottomRight = transform.toLayout(Offset(size.width, size.height)) / gridPx;
    final points = <Offset>[];
    for (var x = topLeft.dx.floorToDouble(); x <= bottomRight.dx; x++) {
      for (var y = topLeft.dy.floorToDouble(); y <= bottomRight.dy; y++) {
        points.add(Offset(x, y));
      }
    }
    canvas.drawPoints(
      ui.PointMode.points,
      points,
      Paint()
        ..color = colors.grid
        ..strokeWidth = 0.12
        ..strokeCap = StrokeCap.round,
    );
  }

  void _part(Canvas canvas, EditorPart part, Color color) {
    canvas.save();
    canvas.translate(part.position.dx, part.position.dy);
    canvas.rotate(part.rotation * math.pi / 2);
    final lead = Paint()
      ..color = colors.ink
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final body = Paint()
      ..color = color
      ..strokeWidth = _stroke * 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    switch (part.kind) {
      case PartKind.resistor:
        _leads(canvas, lead, 1.2);
        canvas.drawRect(const Rect.fromLTRB(-1.2, -0.45, 1.2, 0.45), body);
      case PartKind.inductor:
        _leads(canvas, lead, 1.2);
        final path = Path()..moveTo(-1.2, 0);
        for (var i = 0; i < 4; i++) {
          path.arcTo(Rect.fromLTWH(-1.2 + i * 0.6, -0.3, 0.6, 0.6), math.pi, math.pi, false);
        }
        canvas.drawPath(path, body);
      case PartKind.capacitor:
        _leads(canvas, lead, 0.25);
        final plate = Paint()
          ..color = color
          ..strokeWidth = _stroke * 2
          ..strokeCap = StrokeCap.butt;
        canvas.drawLine(const Offset(-0.25, -0.7), const Offset(-0.25, 0.7), plate);
        canvas.drawLine(const Offset(0.25, -0.7), const Offset(0.25, 0.7), plate);
      case PartKind.line:
        _leads(canvas, lead, 1.4);
        canvas.drawRect(const Rect.fromLTRB(-1.4, -0.45, 1.4, 0.45), body);
        canvas.drawOval(const Rect.fromLTRB(-1.6, -0.45, -1.2, 0.45), body);
      case PartKind.load:
        canvas.drawLine(const Offset(0, -2), const Offset(0, -1.2), lead);
        canvas.drawRect(const Rect.fromLTRB(-0.55, -1.2, 0.55, 1.2), body);
        canvas.drawLine(const Offset(0, 1.2), const Offset(0, 1.8), lead);
        _groundBars(canvas, lead, 1.8);
      case PartKind.source:
        canvas.drawLine(const Offset(0, -2), const Offset(0, -0.9), lead);
        canvas.drawCircle(Offset.zero, 0.9, body);
        final wave = Path()..moveTo(-0.5, 0);
        for (var i = 1; i <= 20; i++) {
          final x = -0.5 + i / 20;
          wave.lineTo(x, -0.25 * math.sin((x + 0.5) * 2 * math.pi));
        }
        canvas.drawPath(wave, body);
        canvas.drawLine(const Offset(0, 0.9), const Offset(0, 1.8), lead);
        _groundBars(canvas, lead, 1.8);
      case PartKind.ground:
        canvas.drawLine(const Offset(0, -1), Offset.zero, lead);
        _groundBars(canvas, lead, 0);
    }
    canvas.restore();
    _label(canvas, part);
  }

  static void _leads(Canvas canvas, Paint paint, double inner) {
    canvas.drawLine(const Offset(-2, 0), Offset(-inner, 0), paint);
    canvas.drawLine(Offset(inner, 0), const Offset(2, 0), paint);
  }

  static void _groundBars(Canvas canvas, Paint paint, double y) {
    canvas.drawLine(Offset(-0.8, y), Offset(0.8, y), paint);
    canvas.drawLine(Offset(-0.5, y + 0.25), Offset(0.5, y + 0.25), paint);
    canvas.drawLine(Offset(-0.2, y + 0.5), Offset(0.2, y + 0.5), paint);
  }

  void _label(Canvas canvas, EditorPart part) {
    if (part.kind == PartKind.ground) return;
    final horizontal = part.isElement && part.rotation.isEven;
    final text = '${part.id}\n${partValueText(part)}';
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 0.55, height: 1.15, color: colors.text),
      ),
      textDirection: TextDirection.ltr,
      textAlign: horizontal ? TextAlign.center : TextAlign.left,
    )..layout();
    final Offset at;
    if (part.isElement) {
      // Beside the body: above a horizontal element, right of a vertical one.
      final side = part.place(const Offset(0, -0.9));
      at = horizontal
          ? side - Offset(painter.width / 2, painter.height)
          : Offset(math.max(side.dx, part.position.dx) + 0.1, side.dy - painter.height / 2);
    } else {
      at = part.bounds.centerRight + Offset(0.3, -painter.height / 2);
    }
    painter.paint(canvas, at);
    painter.dispose();
  }

  @override
  bool shouldRepaint(EditorPainter old) =>
      old.doc != doc ||
      old.transform != transform ||
      old.colors != colors ||
      old.partColors != partColors ||
      old.selection != selection ||
      old.errorParts != errorParts ||
      old.dragWire != dragWire ||
      old.insertTarget != insertTarget;
}

/// The value of a part as shown next to its symbol.
String partValueText(EditorPart part) => switch (part.kind) {
  PartKind.resistor => formatSi(part.value, unit: 'Ω'),
  PartKind.inductor => formatSi(part.value, unit: 'H'),
  PartKind.capacitor => formatSi(part.value, unit: 'F'),
  PartKind.line => '${formatPlain(part.length!.value)} ${lengthUnitSymbol(part.length!.unit)}',
  PartKind.load => formatComplex(part.impedance!),
  PartKind.source => part.impedance == null ? 'Z_ref' : formatComplex(part.impedance!),
  PartKind.ground => '',
};

/// The symbol of a line length unit.
String lengthUnitSymbol(LengthUnit unit) => switch (unit) {
  LengthUnit.lambda => 'λ',
  LengthUnit.degrees => '°',
  LengthUnit.mm => 'mm',
};
