import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../rf/rf.dart';
import '../settings/chart_settings.dart';
import 'demo_circuit.dart';

/// The solved circuit at the current Z_ref.
final chainResultProvider = Provider<ChainResult>((ref) {
  final circuit = ref.watch(demoCircuitProvider);
  final zRef = ref.watch(chartSettingsProvider.select((s) => s.zRef));
  return circuit.chain.solve(circuit.frequency, zRef: zRef);
});

/// The sampled segments of the circuit, one per element, at the current Z_ref.
final chartSegmentsProvider = Provider<List<List<Complex>>>((ref) {
  final circuit = ref.watch(demoCircuitProvider);
  final zRef = ref.watch(chartSettingsProvider.select((s) => s.zRef));
  return sampleChain(circuit.chain, circuit.frequency, zRef: zRef);
});

/// The selected element (index in chain order), highlighted on the chart and in the panel.
class SelectedStageNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  /// Selects [index], or clears the selection if it is already selected or null.
  void toggle(int? index) => state = index == state ? null : index;
}

final selectedStageProvider = NotifierProvider<SelectedStageNotifier, int?>(
  SelectedStageNotifier.new,
);
