import 'dart:ui';

/// Zoom and pan of a view: a point `p` of the unzoomed layout is shown at `offset + p · scale`.
class ViewTransform {
  const ViewTransform({this.scale = 1, this.offset = Offset.zero});

  static const identity = ViewTransform();

  final double scale;
  final Offset offset;

  /// Where the layout point [p] is on the screen.
  Offset toScreen(Offset p) => offset + p * scale;

  /// The layout point shown at the screen point [screen].
  Offset toLayout(Offset screen) => (screen - offset) / scale;

  /// Zoomed by [factor] about the screen point [focal], which stays in place. The scale is kept
  /// within [minScale] and [maxScale].
  ViewTransform zoomAt(Offset focal, double factor, {double minScale = 1, double maxScale = 16}) {
    final newScale = (scale * factor).clamp(minScale, maxScale).toDouble();
    final p = toLayout(focal);
    return ViewTransform(scale: newScale, offset: focal - p * newScale);
  }

  ViewTransform panBy(Offset delta) => ViewTransform(scale: scale, offset: offset + delta);

  /// Kept so that the centre of the viewport [size] stays over the zoomed layout: the chart
  /// cannot be pushed out of sight.
  ViewTransform clampedTo(Size size) {
    final min = Offset(size.width / 2 - size.width * scale, size.height / 2 - size.height * scale);
    final max = Offset(size.width / 2, size.height / 2);
    return ViewTransform(
      scale: scale,
      offset: Offset(offset.dx.clamp(min.dx, max.dx), offset.dy.clamp(min.dy, max.dy)),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ViewTransform && other.scale == scale && other.offset == offset;

  @override
  int get hashCode => Object.hash(scale, offset);
}
