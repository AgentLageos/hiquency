import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/palette.dart';
import '../../rf/rf.dart';
import '../circuit_editor/circuit_notifier.dart';
import '../settings/chart_settings.dart';

/// The ladder of the circuit, or null while the drawing is not a ladder.
final validLadderProvider = Provider<Ladder?>((ref) {
  return switch (ref.watch(ladderProvider)) {
    LadderOk(:final ladder) => ladder,
    LadderFailed() => null,
  };
});

/// The solved circuit at the current Z_ref, or null while the drawing is not a ladder.
final chainResultProvider = Provider<ChainResult?>((ref) {
  final ladder = ref.watch(validLadderProvider);
  if (ladder == null) return null;
  final frequency = ref.watch(circuitProvider.select((d) => d.frequency));
  final zRef = ref.watch(chartSettingsProvider.select((s) => s.zRef));
  return ladder.chain.solve(frequency, zRef: zRef);
});

/// The sampled segments, one per stage of the ladder (empty while it is not a ladder).
final chartSegmentsProvider = Provider<List<List<Complex>>>((ref) {
  final ladder = ref.watch(validLadderProvider);
  if (ladder == null) return const [];
  final frequency = ref.watch(circuitProvider.select((d) => d.frequency));
  final zRef = ref.watch(chartSettingsProvider.select((s) => s.zRef));
  return sampleChain(ladder.chain, frequency, zRef: zRef);
});

/// The part id of each segment of [chartSegmentsProvider].
final chartSegmentPartsProvider = Provider<List<String>>((ref) {
  final ladder = ref.watch(validLadderProvider);
  return [for (final s in ladder?.stages ?? const <LadderStage>[]) s.partId];
});

/// The colour of each element, automatic from the palette in drawing order (PLAN 2.5). The
/// editor and the chart use the same colours.
final partColorsProvider = Provider<Map<String, Color>>((ref) {
  final parts = ref.watch(circuitProvider.select((d) => d.parts));
  final elements = parts.where((p) => p.isElement).toList();
  return {for (var i = 0; i < elements.length; i++) elements[i].id: paletteColor(i)};
});
