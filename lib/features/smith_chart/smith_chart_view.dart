import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../circuit_editor/circuit_notifier.dart';
import '../settings/chart_settings.dart';
import 'chart_painters.dart';
import 'chart_state.dart';
import 'view_transform.dart';

/// The Smith chart with the circuit's path, zoomed and panned with fingers, the mouse wheel or
/// a trackpad. Double tap resets the view; tapping a segment selects its element.
class SmithChartView extends ConsumerStatefulWidget {
  const SmithChartView({super.key});

  @override
  ConsumerState<SmithChartView> createState() => _SmithChartViewState();
}

class _SmithChartViewState extends ConsumerState<SmithChartView> {
  static const double maxZoom = 16;

  /// How long the zoom must rest before the grid is redrawn at it.
  static const Duration settleDelay = Duration(milliseconds: 150);

  ViewTransform _transform = ViewTransform.identity;
  ChartGeometry? _geometry;

  ui.Picture? _picture;
  double _pictureZoom = 1;
  Object? _pictureKey;
  Timer? _settle;

  Offset _lastFocal = Offset.zero;
  double _lastScale = 1;

  @override
  void dispose() {
    _settle?.cancel();
    _picture?.dispose();
    super.dispose();
  }

  void _apply(ViewTransform transform) {
    final geometry = _geometry;
    if (geometry == null) return;
    setState(() => _transform = transform.clampedTo(geometry.size));
    _settle?.cancel();
    _settle = Timer(settleDelay, () {
      if (mounted && _pictureZoom != _transform.scale) setState(() => _pictureKey = null);
    });
  }

  /// The grid picture for the current geometry, style and inversion; recorded again when one of
  /// them or the settled zoom changed.
  ui.Picture _gridPicture(ChartGeometry geometry, bool inverted, GridStyle style) {
    final key = (geometry.size, inverted, style);
    if (_picture == null || _pictureKey != key) {
      final old = _picture;
      if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      _pictureZoom = _transform.scale;
      _picture = recordGrid(geometry, _pictureZoom, inverted, style);
      _pictureKey = key;
    }
    return _picture!;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inverted = ref.watch(chartSettingsProvider.select((s) => s.inverted));
    final segments = ref.watch(chartSegmentsProvider);
    final segmentParts = ref.watch(chartSegmentPartsProvider);
    final partColors = ref.watch(partColorsProvider);
    final selection = ref.watch(selectionProvider);
    final selected = selection == null ? -1 : segmentParts.indexOf(selection);
    final colors = [for (final id in segmentParts) partColors[id] ?? theme.colorScheme.onSurface];

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        var geometry = _geometry;
        if (geometry == null || geometry.size != size) {
          geometry = _geometry = ChartGeometry.fit(size);
          _transform = _transform.clampedTo(size);
        }
        if (geometry.radius <= 0) return const SizedBox.expand();
        final picture = _gridPicture(geometry, inverted, GridStyle.of(theme));

        return Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              final factor = math.exp(-event.scrollDelta.dy / 400);
              _apply(_transform.zoomAt(event.localPosition, factor, maxScale: maxZoom));
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (d) {
              _lastFocal = d.localFocalPoint;
              _lastScale = 1;
            },
            onScaleUpdate: (d) {
              final t = _transform
                  .zoomAt(d.localFocalPoint, d.scale / _lastScale, maxScale: maxZoom)
                  .panBy(d.localFocalPoint - _lastFocal);
              _lastFocal = d.localFocalPoint;
              _lastScale = d.scale;
              _apply(t);
            },
            onDoubleTap: () => _apply(ViewTransform.identity),
            onTapUp: (d) {
              final hit = nearestSegment(d.localPosition, segments, geometry!, _transform);
              ref
                  .read(selectionProvider.notifier)
                  .select(hit != null && hit.$2 < 16 ? segmentParts[hit.$1] : null);
            },
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(painter: GridPainter(picture, _pictureZoom, _transform)),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: PathPainter(
                        geometry: geometry,
                        transform: _transform,
                        segments: segments,
                        colors: colors,
                        markerColor: theme.colorScheme.onSurface,
                        highlighted: selected < 0 ? null : selected,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
