import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../rf/rf.dart';
import 'circuit_model.dart';

/// Whether undo and redo are possible.
typedef HistoryState = ({bool canUndo, bool canRedo});

/// The circuit being edited, the editing operations, and undo/redo.
///
/// Every operation is one undo step. A drag is one step too: [beginGesture] and [endGesture]
/// bracket it, and the operations in between only change the state.
class CircuitNotifier extends Notifier<CircuitDoc> {
  static const int historyLimit = 200;

  final _past = <CircuitDoc>[];
  final _future = <CircuitDoc>[];
  CircuitDoc? _gestureStart;

  @override
  CircuitDoc build() => CircuitDoc.example();

  void _apply(CircuitDoc next) {
    final doc = next.normalized();
    if (identical(doc, state)) return;
    if (_gestureStart == null) {
      _past.add(state);
      if (_past.length > historyLimit) _past.removeAt(0);
      _future.clear();
    }
    state = doc;
    _publish();
  }

  void _publish() => ref.read(historyProvider.notifier).set((
    canUndo: _past.isNotEmpty,
    canRedo: _future.isNotEmpty,
  ));

  /// Starts a gesture: the changes until [endGesture] become one undo step.
  void beginGesture() => _gestureStart ??= state;

  void endGesture() {
    final start = _gestureStart;
    _gestureStart = null;
    if (start == null || identical(start, state)) return;
    _past.add(start);
    if (_past.length > historyLimit) _past.removeAt(0);
    _future.clear();
    _publish();
  }

  void undo() {
    if (_past.isEmpty || _gestureStart != null) return;
    _future.add(state);
    state = _past.removeLast();
    _publish();
  }

  void redo() {
    if (_future.isEmpty || _gestureStart != null) return;
    _past.add(state);
    state = _future.removeLast();
    _publish();
  }

  /// Adds a part of [kind] at [position] (snapped) and returns its id.
  String addPart(PartKind kind, Offset position) {
    final id = state.freshId(idPrefix(kind));
    _apply(state.copyWith(parts: [...state.parts, newPart(kind, id, snap(position))]));
    return id;
  }

  /// Adds a two-terminal part of [kind] in series into wire [wireId] (in the middle of its
  /// longest stretch) and returns its id, or null if that is not possible.
  String? addPartIntoWire(PartKind kind, String wireId) {
    final route = state.routes[wireId];
    if (route == null || !newPart(kind, '', Offset.zero).isElement) return null;
    var longest = 1;
    for (var k = 2; k < route.length; k++) {
      if ((route[k] - route[k - 1]).distance > (route[longest] - route[longest - 1]).distance) {
        longest = k;
      }
    }
    final middle = snap((route[longest - 1] + route[longest]) / 2);
    final id = state.freshId(idPrefix(kind));
    final withPart = state.copyWith(parts: [...state.parts, newPart(kind, id, middle)]);
    final inserted = _insert(withPart, id, wireId);
    if (inserted == null) return null;
    _apply(inserted);
    return id;
  }

  /// Puts the unconnected two-terminal part [partId] in series into wire [wireId]: the part is
  /// placed on the wire where it is nearest, turned along it, and the wire is split to its two
  /// terminals. Returns whether that happened.
  bool insertIntoWire(String partId, String wireId) {
    final inserted = _insert(state, partId, wireId);
    if (inserted == null) return false;
    _apply(inserted);
    return true;
  }

  static CircuitDoc? _insert(CircuitDoc doc, String partId, String wireId) {
    final part = doc.part(partId);
    final wire = doc.wires.where((w) => w.id == wireId).firstOrNull;
    // The route as it is without the part: it is rerouted around a part lying on it.
    final route = doc
        .copyWith(
          parts: [
            for (final p in doc.parts)
              if (p.id != partId) p,
          ],
        )
        .routes[wireId];
    if (part == null || wire == null || route == null || !part.isElement) return null;
    if (part.localTerminals.keys.any((t) => doc.isConnected('$partId.$t'))) return null;
    // The stretch nearest to the part, and its direction from the wire's start to its end.
    var best = 1;
    var bestDistance = double.infinity;
    for (var k = 1; k < route.length; k++) {
      final d = (nearestOnSegment(part.position, route[k - 1], route[k]) - part.position).distance;
      if (d < bestDistance) {
        bestDistance = d;
        best = k;
      }
    }
    final a = route[best - 1], b = route[best];
    if (a == b) return null;
    final position = snap(nearestOnSegment(part.position, a, b));
    final d = b - a;
    // Terminal a toward the wire's start: a sits at (-2, 0) turned by the rotation.
    final rotation = d.dx.abs() > d.dy.abs() ? (d.dx > 0 ? 0 : 2) : (d.dy > 0 ? 1 : 3);
    final placed = doc.copyWith(
      parts: [
        for (final p in doc.parts)
          p.id == partId ? p.copyWith(position: position, rotation: rotation) : p,
      ],
    );
    final w1 = placed.freshId('w');
    final first = placed.copyWith(
      wires: [
        for (final w in placed.wires)
          if (w.id != wireId) w,
        EditorWire(w1, wire.from, '$partId.a'),
      ],
    );
    return first.copyWith(
      wires: [...first.wires, EditorWire(first.freshId('w'), '$partId.b', wire.to)],
    );
  }

  /// Moves a part (snapped); nothing changes if it stays on its grid point.
  void movePart(String id, Offset position) {
    final part = state.part(id);
    if (part == null || part.position == snap(position)) return;
    _updatePart(id, (p) => p.copyWith(position: snap(position)));
  }

  void rotatePart(String id) => _updatePart(id, (p) => p.copyWith(rotation: (p.rotation + 1) % 4));

  void moveJunction(String id, Offset position) {
    final junction = state.junction(id);
    if (junction == null || junction.position == snap(position)) return;
    _apply(
      state.copyWith(
        junctions: [for (final j in state.junctions) j.id == id ? Junction(id, snap(position)) : j],
      ),
    );
  }

  /// Replaces part [id] with [update] applied to it.
  void updatePart(String id, EditorPart Function(EditorPart) update) => _updatePart(id, update);

  void _updatePart(String id, EditorPart Function(EditorPart) update) =>
      _apply(state.copyWith(parts: [for (final p in state.parts) p.id == id ? update(p) : p]));

  /// Removes a part, a junction or a wire with [id], with the wires that end on it. Junctions
  /// left without wires are removed too.
  void delete(String id) {
    final parts = [
      for (final p in state.parts)
        if (p.id != id) p,
    ];
    final wires = [
      for (final w in state.wires)
        if (w.id != id && !_endsOn(w, id)) w,
    ];
    final junctions = [
      for (final j in state.junctions)
        if (j.id != id && wires.any((w) => w.touches(j.id))) j,
    ];
    if (parts.length == state.parts.length &&
        wires.length == state.wires.length &&
        junctions.length == state.junctions.length) {
      return;
    }
    _apply(state.copyWith(parts: parts, wires: wires, junctions: junctions));
  }

  static bool _endsOn(EditorWire w, String id) =>
      w.from == id || w.to == id || w.from.startsWith('$id.') || w.to.startsWith('$id.');

  /// Connects the endpoint [from] to [to]. Does nothing for the same endpoint or an existing
  /// wire. Returns whether a wire was added.
  bool connect(String from, String to) {
    final doc = _connected(state, from, to);
    if (doc == null) return false;
    _apply(doc);
    return true;
  }

  static CircuitDoc? _connected(CircuitDoc doc, String from, String to) {
    if (doc.endpointPosition(from) == null || doc.endpointPosition(to) == null) return null;
    if (doc.sameNet(from, to)) return null; // already connected
    return doc.copyWith(wires: [...doc.wires, EditorWire(doc.freshId('w'), from, to)]);
  }

  /// Connects [from] to the wire [wireId] at [point]: the wire is split there by a new junction.
  /// Nothing happens if [from] is already connected to that wire.
  void connectToWire(String from, String wireId, Offset point) {
    final wire = state.wires.where((w) => w.id == wireId).firstOrNull;
    if (wire == null || state.sameNet(from, wire.from)) return;
    final (split, junction) = _split(state, wireId, point)!;
    _apply(_connected(split, from, junction)!);
  }

  /// [doc] with wire [wireId] split at [point] by a new junction, and the junction's id.
  static (CircuitDoc, String)? _split(CircuitDoc doc, String wireId, Offset point) {
    final wire = doc.wires.where((w) => w.id == wireId).firstOrNull;
    if (wire == null) return null;
    final junctionId = doc.freshId('j');
    var result = doc.copyWith(junctions: [...doc.junctions, Junction(junctionId, point)]);
    final w1 = result.freshId('w');
    result = result.copyWith(
      wires: [
        for (final w in result.wires)
          if (w.id != wireId) w,
        EditorWire(w1, wire.from, junctionId),
      ],
    );
    result = result.copyWith(
      wires: [...result.wires, EditorWire(result.freshId('w'), junctionId, wire.to)],
    );
    return (result, junctionId);
  }

  /// Moves one end of wire [wireId] ([atStart]: its `from` end) to [endpoint]. Junctions left
  /// without wires are removed. Returns whether it changed.
  bool reconnect(String wireId, {required bool atStart, required String endpoint}) {
    final doc = _reconnected(state, wireId, atStart, endpoint);
    if (doc == null) return false;
    _apply(doc);
    return true;
  }

  /// Moves one end of wire [wireId] onto the wire [targetId] at [point], splitting it there.
  bool reconnectToWire(
    String wireId, {
    required bool atStart,
    required String targetId,
    required Offset point,
  }) {
    final wire = state.wires.where((w) => w.id == wireId).firstOrNull;
    final target = state.wires.where((w) => w.id == targetId).firstOrNull;
    if (wire == null || target == null || wireId == targetId) return false;
    final split = _split(state, targetId, point);
    if (split == null) return false;
    final doc = _reconnected(split.$1, wireId, atStart, split.$2);
    if (doc == null) return false;
    _apply(doc);
    return true;
  }

  static CircuitDoc? _reconnected(CircuitDoc doc, String wireId, bool atStart, String endpoint) {
    final wire = doc.wires.where((w) => w.id == wireId).firstOrNull;
    if (wire == null || doc.endpointPosition(endpoint) == null) return null;
    final other = atStart ? wire.to : wire.from;
    final old = atStart ? wire.from : wire.to;
    if (endpoint == old) return null;
    // Not onto something the other end is already connected to without this wire.
    final without = doc.copyWith(
      wires: [
        for (final w in doc.wires)
          if (w.id != wireId) w,
      ],
    );
    if (without.sameNet(endpoint, other)) return null;
    final moved = atStart
        ? EditorWire(wire.id, endpoint, wire.to)
        : EditorWire(wire.id, wire.from, endpoint);
    final wires = [for (final w in doc.wires) w.id == wireId ? moved : w];
    return doc.copyWith(
      wires: wires,
      junctions: [
        for (final j in doc.junctions)
          if (j.id != old || wires.any((w) => w.touches(j.id))) j,
      ],
    );
  }

  /// Removes all wires from the terminals of part [id] (junctions that are left with fewer
  /// than three wires are tidied away). Returns whether there were any.
  bool disconnect(String id) {
    final wires = [
      for (final w in state.wires)
        if (!w.from.startsWith('$id.') && !w.to.startsWith('$id.')) w,
    ];
    if (wires.length == state.wires.length) return false;
    _apply(state.copyWith(wires: wires));
    return true;
  }

  /// Sets the frequency in Hz; throws an [ArgumentError] unless it is finite and > 0.
  void setFrequency(double frequency) {
    checkFrequency(frequency);
    _apply(state.copyWith(frequency: frequency));
  }

  /// Replaces the whole circuit (opening a file, tests).
  void replace(CircuitDoc doc) => _apply(doc);
}

final circuitProvider = NotifierProvider<CircuitNotifier, CircuitDoc>(CircuitNotifier.new);

class HistoryNotifier extends Notifier<HistoryState> {
  @override
  HistoryState build() => (canUndo: false, canRedo: false);

  void set(HistoryState value) => state = value;
}

/// Whether the circuit can be undone or redone, for the toolbar.
final historyProvider = NotifierProvider<HistoryNotifier, HistoryState>(HistoryNotifier.new);

/// The selected part, junction or wire id, shared by the editor and the chart.
class SelectionNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;

  /// Selects [id], or clears the selection if it is already selected.
  void toggle(String? id) => state = id == state ? null : id;
}

final selectionProvider = NotifierProvider<SelectionNotifier, String?>(SelectionNotifier.new);

/// The ladder derived from the circuit, or why there is none.
final ladderProvider = Provider<LadderResult>((ref) {
  final doc = ref.watch(circuitProvider);
  return deriveLadder(doc.toNetlist());
});
