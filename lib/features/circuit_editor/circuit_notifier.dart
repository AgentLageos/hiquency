import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../rf/rf.dart';
import 'circuit_model.dart';

/// The circuit being edited, and the editing operations.
class CircuitNotifier extends Notifier<CircuitDoc> {
  @override
  CircuitDoc build() => CircuitDoc.example();

  /// Adds a part of [kind] at [position] (snapped) and returns its id.
  String addPart(PartKind kind, Offset position) {
    final id = state.freshId(idPrefix(kind));
    state = state.copyWith(parts: [...state.parts, newPart(kind, id, snap(position))]);
    return id;
  }

  void movePart(String id, Offset position) =>
      _updatePart(id, (p) => p.copyWith(position: snap(position)));

  void rotatePart(String id) => _updatePart(id, (p) => p.copyWith(rotation: (p.rotation + 1) % 4));

  void moveJunction(String id, Offset position) => state = state.copyWith(
    junctions: [for (final j in state.junctions) j.id == id ? Junction(id, snap(position)) : j],
  );

  /// Replaces part [id] with [update] applied to it.
  void updatePart(String id, EditorPart Function(EditorPart) update) => _updatePart(id, update);

  void _updatePart(String id, EditorPart Function(EditorPart) update) =>
      state = state.copyWith(parts: [for (final p in state.parts) p.id == id ? update(p) : p]);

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
    state = state.copyWith(parts: parts, wires: wires, junctions: junctions);
  }

  static bool _endsOn(EditorWire w, String id) =>
      w.from == id || w.to == id || w.from.startsWith('$id.') || w.to.startsWith('$id.');

  /// Connects the endpoint [from] to [to]. Does nothing for the same endpoint or an existing
  /// wire. Returns whether a wire was added.
  bool connect(String from, String to) {
    if (from == to) return false;
    if (state.endpointPosition(from) == null || state.endpointPosition(to) == null) return false;
    if (state.wires.any((w) => w.touches(from) && w.touches(to))) return false;
    state = state.copyWith(wires: [...state.wires, EditorWire(state.freshId('w'), from, to)]);
    return true;
  }

  /// Connects [from] to the wire [wireId] at [point]: the wire is split there by a new junction.
  void connectToWire(String from, String wireId, Offset point) {
    final wire = state.wires.where((w) => w.id == wireId).firstOrNull;
    if (wire == null || wire.touches(from)) return;
    final junctionId = state.freshId('j');
    final junction = Junction(junctionId, point);
    var doc = state.copyWith(junctions: [...state.junctions, junction]);
    final w1 = doc.freshId('w');
    doc = doc.copyWith(
      wires: [
        for (final w in doc.wires)
          if (w.id != wireId) w,
        EditorWire(w1, wire.from, junctionId),
      ],
    );
    final w2 = doc.freshId('w');
    doc = doc.copyWith(wires: [...doc.wires, EditorWire(w2, junctionId, wire.to)]);
    final w3 = doc.freshId('w');
    state = doc.copyWith(wires: [...doc.wires, EditorWire(w3, from, junctionId)]);
  }

  /// Sets the frequency in Hz; throws an [ArgumentError] unless it is finite and > 0.
  void setFrequency(double frequency) {
    checkFrequency(frequency);
    state = state.copyWith(frequency: frequency);
  }

  /// Replaces the whole circuit (opening a file, tests).
  void replace(CircuitDoc doc) => state = doc;
}

final circuitProvider = NotifierProvider<CircuitNotifier, CircuitDoc>(CircuitNotifier.new);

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
