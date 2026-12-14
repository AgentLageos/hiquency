import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../rf/rf.dart';
import '../smith_chart/chart_state.dart';
import '../smith_chart/view_transform.dart';
import 'circuit_model.dart';
import 'circuit_notifier.dart';
import 'editor_painter.dart';

/// Part ids that make the drawing invalid, for highlighting.
final errorPartsProvider = Provider<Set<String>>((ref) {
  return switch (ref.watch(ladderProvider)) {
    LadderOk() => const {},
    LadderFailed(:final errors) => {for (final e in errors) ...e.partIds},
  };
});

/// The circuit editor (PLAN 2.1): a palette to add parts, and a canvas where parts are moved by
/// dragging, connected by dragging from a terminal onto another terminal, a junction or a wire,
/// and selected by tapping. Two fingers (or dragging empty space) pan and zoom.
class CircuitEditorView extends ConsumerStatefulWidget {
  const CircuitEditorView({super.key});

  @override
  ConsumerState<CircuitEditorView> createState() => _CircuitEditorViewState();
}

enum _Mode { none, pan, part, junction, wire, reconnect }

class _CircuitEditorViewState extends ConsumerState<CircuitEditorView> {
  /// Hit distance on the screen, in logical pixels.
  static const double hitPx = 16;

  ViewTransform? _transform;
  Size _size = Size.zero;

  _Mode _mode = _Mode.none;
  String? _dragId;
  Offset _grab = Offset.zero;
  DragWire? _dragWire;

  /// Reconnecting: whether the dragged end is the wire's `from` end.
  bool _reconnectStart = false;

  /// While dragging a free two-terminal part: the wire it would be inserted into on release.
  String? _insertTarget;

  /// The circuit when the drag started (wires are rerouted around the moving part, so the
  /// insertion target is looked up in the routes from before).
  CircuitDoc? _startDoc;
  Offset _lastFocal = Offset.zero;
  double _lastScale = 1;

  /// Where the last pointer went down. The scale gesture only starts after the pointer moved
  /// past the touch slop, so hits are tested here, not at its start point.
  Offset? _down;
  int _pointers = 0;

  ViewTransform get transform => _transform ?? ViewTransform.identity;

  Offset _toGrid(Offset screen) => transform.toLayout(screen) / gridPx;

  double get _tolerance => hitPx / (gridPx * transform.scale);

  /// Shows all parts, centred, at a scale between 0.5 and 2.
  ViewTransform _fit(CircuitDoc doc, Size size) {
    if (doc.parts.isEmpty) return ViewTransform.identity;
    var bounds = doc.parts.first.bounds;
    for (final p in doc.parts.skip(1)) {
      bounds = bounds.expandToInclude(p.bounds);
    }
    bounds = bounds.inflate(3);
    final px = Rect.fromLTRB(
      bounds.left * gridPx,
      bounds.top * gridPx,
      bounds.right * gridPx,
      bounds.bottom * gridPx,
    );
    final scale = math.min(size.width / px.width, size.height / px.height).clamp(0.5, 2.0);
    return ViewTransform(
      scale: scale,
      offset: Offset(size.width / 2, size.height / 2) - px.center * scale,
    );
  }

  /// Adds a part of [kind] and selects it: into the selected wire if there is one and the
  /// part has two terminals, else in the middle of the view.
  void addPart(PartKind kind) {
    final notifier = ref.read(circuitProvider.notifier);
    final doc = ref.read(circuitProvider);
    final selection = ref.read(selectionProvider);
    String? id;
    if (doc.wires.any((w) => w.id == selection)) id = notifier.addPartIntoWire(kind, selection!);
    id ??= notifier.addPart(kind, _toGrid(Offset(_size.width / 2, _size.height / 2)));
    ref.read(selectionProvider.notifier).select(id);
  }

  /// The wire a free two-terminal part [partId] at [position] would be inserted into.
  String? _insertionWire(String partId, Offset position) {
    final doc = ref.read(circuitProvider), start = _startDoc;
    final part = doc.part(partId);
    if (start == null || part == null || !part.isElement) return null;
    if (part.localTerminals.keys.any((t) => doc.isConnected('$partId.$t'))) return null;
    String? best;
    var bestDistance = 1.0; // grid units from the part's centre
    for (final w in start.wires) {
      final route = start.routes[w.id];
      if (route == null) continue;
      final d = (nearestOnPolyline(position, route) - position).distance;
      if (d <= bestDistance) {
        bestDistance = d;
        best = w.id;
      }
    }
    return best;
  }

  void _onScaleStart(ScaleStartDetails d) {
    _lastScale = 1;
    final down = _down ?? d.localFocalPoint;
    // Panning continues from where the finger went down, so the view does not jump.
    _lastFocal = d.pointerCount > 1 ? d.localFocalPoint : down;
    if (d.pointerCount > 1 || _pointers > 1) {
      _mode = _Mode.pan;
      return;
    }
    final doc = ref.read(circuitProvider);
    final p = _toGrid(down);
    // The ends of a selected wire are handles: dragging one moves that end.
    final selected = ref.read(selectionProvider);
    final wire = doc.wires.where((w) => w.id == selected).firstOrNull;
    final route = wire == null ? null : doc.wireRoute(wire);
    if (wire != null && route != null) {
      for (final (atStart, end, fixed, fixedEnd) in [
        (true, route.first, route.last, wire.to),
        (false, route.last, route.first, wire.from),
      ]) {
        if ((end - p).distance <= _tolerance) {
          setState(() {
            _mode = _Mode.reconnect;
            _dragId = wire.id;
            _reconnectStart = atStart;
            _dragWire = DragWire(fixed, p, direction: doc.endpointDirection(fixedEnd));
          });
          return;
        }
      }
    }
    switch (hitTest(doc, p, _tolerance)) {
      case TerminalHit(:final endpoint):
        _mode = _Mode.wire;
        _dragId = endpoint;
        _dragWire = DragWire(
          doc.endpointPosition(endpoint)!,
          p,
          direction: doc.endpointDirection(endpoint),
        );
      case JunctionHit(:final id):
        _mode = _Mode.junction;
        _dragId = id;
        ref.read(circuitProvider.notifier).beginGesture();
        _grab = doc.junction(id)!.position - p;
        ref.read(selectionProvider.notifier).select(id);
      case PartHit(:final id):
        _mode = _Mode.part;
        _dragId = id;
        _startDoc = doc;
        ref.read(circuitProvider.notifier).beginGesture();
        _grab = doc.part(id)!.position - p;
        ref.read(selectionProvider.notifier).select(id);
      case WireHit() || null:
        _mode = _Mode.pan;
    }
    setState(() {});
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount > 1 && _mode != _Mode.pan) {
      _mode = _Mode.pan;
      _dragWire = null;
    }
    final p = _toGrid(d.localFocalPoint);
    final notifier = ref.read(circuitProvider.notifier);
    switch (_mode) {
      case _Mode.pan:
        setState(() {
          _transform = transform
              .zoomAt(d.localFocalPoint, d.scale / _lastScale, minScale: 0.3, maxScale: 4)
              .panBy(d.localFocalPoint - _lastFocal);
        });
      case _Mode.part:
        notifier.movePart(_dragId!, p + _grab);
        final target = _insertionWire(_dragId!, p + _grab);
        if (target != _insertTarget) setState(() => _insertTarget = target);
      case _Mode.junction:
        notifier.moveJunction(_dragId!, p + _grab);
      case _Mode.wire:
        final doc = ref.read(circuitProvider);
        setState(() {
          _dragWire = DragWire(
            doc.endpointPosition(_dragId!)!,
            p,
            direction: doc.endpointDirection(_dragId!),
            valid: _dropTarget(doc, p) != null,
          );
        });
      case _Mode.reconnect:
        final doc = ref.read(circuitProvider);
        setState(() {
          _dragWire = DragWire(
            _dragWire!.from,
            p,
            direction: _dragWire!.direction,
            valid: _reconnectTarget(doc, p) != null,
          );
        });
      case _Mode.none:
        break;
    }
    _lastFocal = d.localFocalPoint;
    _lastScale = d.scale;
  }

  /// Where a wire dragged from [_dragId] would connect at [p].
  EditorHit? _dropTarget(CircuitDoc doc, Offset p) {
    final hit = hitTest(doc, p, _tolerance);
    // Only what is not connected to the dragged terminal yet.
    return switch (hit) {
      TerminalHit(:final endpoint) when !doc.sameNet(endpoint, _dragId!) => hit,
      JunctionHit(:final id) when !doc.sameNet(id, _dragId!) => hit,
      WireHit(:final id)
          when !doc.sameNet(doc.wires.firstWhere((w) => w.id == id).from, _dragId!) =>
        hit,
      _ => null,
    };
  }

  /// Where the dragged end of wire [_dragId] would go at [p]: not onto the wire itself or its
  /// other end.
  EditorHit? _reconnectTarget(CircuitDoc doc, Offset p) {
    final wire = doc.wires.firstWhere((w) => w.id == _dragId);
    final fixed = _reconnectStart ? wire.to : wire.from;
    // Not onto anything the fixed end reaches without this wire.
    final without = doc.copyWith(
      wires: [
        for (final w in doc.wires)
          if (w.id != wire.id) w,
      ],
    );
    final hit = hitTest(doc, p, _tolerance);
    return switch (hit) {
      TerminalHit(:final endpoint) when !without.sameNet(endpoint, fixed) => hit,
      JunctionHit(:final id) when !without.sameNet(id, fixed) => hit,
      WireHit(:final id)
          when id != wire.id &&
              !without.sameNet(doc.wires.firstWhere((w) => w.id == id).from, fixed) =>
        hit,
      _ => null,
    };
  }

  /// [point] on the grid if that is still on wire [id] (wires run along the grid).
  static Offset _onWire(CircuitDoc doc, String id, Offset point) {
    final route = doc.wireRoute(doc.wires.firstWhere((w) => w.id == id))!;
    final snapped = snap(point);
    return (nearestOnPolyline(snapped, route) - snapped).distance < 1e-6 ? snapped : point;
  }

  void _onScaleEnd(ScaleEndDetails d) {
    final notifier = ref.read(circuitProvider.notifier);
    if (_mode == _Mode.part) {
      if (_insertTarget != null) notifier.insertIntoWire(_dragId!, _insertTarget!);
      notifier.endGesture();
    }
    if (_mode == _Mode.junction) notifier.endGesture();
    if (_mode == _Mode.reconnect && _dragWire != null) {
      final doc = ref.read(circuitProvider);
      switch (_reconnectTarget(doc, _dragWire!.to)) {
        case TerminalHit(:final endpoint):
          notifier.reconnect(_dragId!, atStart: _reconnectStart, endpoint: endpoint);
        case JunctionHit(:final id):
          notifier.reconnect(_dragId!, atStart: _reconnectStart, endpoint: id);
        case WireHit(:final id, :final point):
          notifier.reconnectToWire(
            _dragId!,
            atStart: _reconnectStart,
            targetId: id,
            point: _onWire(doc, id, point),
          );
        default:
          break;
      }
    }
    if (_mode == _Mode.wire && _dragWire != null) {
      final doc = ref.read(circuitProvider);
      switch (_dropTarget(doc, _dragWire!.to)) {
        case TerminalHit(:final endpoint):
          notifier.connect(_dragId!, endpoint);
        case JunctionHit(:final id):
          notifier.connect(_dragId!, id);
        case WireHit(:final id, :final point):
          notifier.connectToWire(_dragId!, id, _onWire(doc, id, point));
        default:
          break;
      }
    }
    setState(() {
      _mode = _Mode.none;
      _dragId = null;
      _dragWire = null;
      _insertTarget = null;
      _startDoc = null;
    });
  }

  void _onTapUp(TapUpDetails d) {
    final doc = ref.read(circuitProvider);
    final hit = hitTest(doc, _toGrid(d.localPosition), _tolerance);
    ref.read(selectionProvider.notifier).select(switch (hit) {
      TerminalHit(:final endpoint) => endpoint.split('.').first,
      JunctionHit(:final id) || PartHit(:final id) || WireHit(:final id) => id,
      null => null,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final doc = ref.watch(circuitProvider);
    final selection = ref.watch(selectionProvider);
    final errors = ref.watch(errorPartsProvider);
    final partColors = ref.watch(partColorsProvider);

    return Column(
      children: [
        PartPalette(
          onAdd: addPart,
          insertInto: doc.wires.any((w) => w.id == selection) ? selection : null,
        ),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _size = constraints.biggest;
              _transform ??= _fit(doc, _size);
              return Listener(
                onPointerDown: (event) {
                  _pointers++;
                  if (_pointers == 1) _down = event.localPosition;
                },
                onPointerUp: (_) => _pointers = math.max(0, _pointers - 1),
                onPointerCancel: (_) => _pointers = math.max(0, _pointers - 1),
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    setState(() {
                      _transform = transform.zoomAt(
                        event.localPosition,
                        math.exp(-event.scrollDelta.dy / 400),
                        minScale: 0.3,
                        maxScale: 4,
                      );
                    });
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: _onScaleStart,
                  onScaleUpdate: _onScaleUpdate,
                  onScaleEnd: _onScaleEnd,
                  onTapUp: _onTapUp,
                  onDoubleTap: () => setState(() => _transform = _fit(doc, _size)),
                  child: ClipRect(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: EditorPainter(
                        doc: doc,
                        transform: transform,
                        colors: EditorColors.of(theme),
                        partColors: partColors,
                        selection: selection,
                        errorParts: errors,
                        dragWire: _dragWire,
                        insertTarget: _insertTarget,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Buttons that add parts.
class PartPalette extends StatelessWidget {
  const PartPalette({super.key, required this.onAdd, this.insertInto});

  final ValueChanged<PartKind> onAdd;

  /// The selected wire: R, L, C and lines are inserted into it.
  final String? insertInto;

  static const _entries = [
    (PartKind.resistor, 'R', 'Resistor'),
    (PartKind.inductor, 'L', 'Inductor'),
    (PartKind.capacitor, 'C', 'Capacitor'),
    (PartKind.line, 'TL', 'Transmission line'),
    (PartKind.load, 'Load', 'Load'),
    (PartKind.source, 'Source', 'Source'),
    (PartKind.ground, 'GND', 'Ground'),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (kind, label, tooltip) in _entries)
            Tooltip(
              message: insertInto != null && kind.index <= PartKind.line.index
                  ? 'Insert ${tooltip.toLowerCase()} into $insertInto'
                  : 'Add ${tooltip.toLowerCase()}',
              child: ActionChip(
                key: Key('add-${kind.name}'),
                avatar: Icon(
                  insertInto != null && kind.index <= PartKind.line.index
                      ? Icons.call_merge
                      : Icons.add,
                  size: 16,
                ),
                label: Text(label),
                visualDensity: VisualDensity.compact,
                onPressed: () => onAdd(kind),
              ),
            ),
          if (insertInto != null)
            Text(
              'R, L, C and TL go into $insertInto',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}
