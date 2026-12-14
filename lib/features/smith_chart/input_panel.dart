import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/palette.dart';
import '../../rf/rf.dart';
import '../settings/chart_settings.dart';
import 'chart_state.dart';
import 'demo_circuit.dart';

/// The circuit's elements and the input figures (PLAN 2.3): Z_in (Y_in on the admittance
/// chart), Γ, SWR, return loss and the matched indicator.
class InputPanel extends ConsumerWidget {
  const InputPanel({super.key, this.matchThresholdDb = 20});

  final double matchThresholdDb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final circuit = ref.watch(demoCircuitProvider);
    final settings = ref.watch(chartSettingsProvider);
    final result = ref.watch(chainResultProvider);
    final selected = ref.watch(selectedStageProvider);
    final figures = result.figures();
    final matched = figures.isMatched(matchThresholdDb);
    final label = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    Widget row(String name, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          SizedBox(width: 64, child: Text(name, style: label)),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            row('f', formatSi(circuit.frequency, unit: 'Hz')),
            row('Load', formatComplex(circuit.load)),
            const Divider(height: 16),
            for (var i = 0; i < circuit.stages.length; i++)
              InkWell(
                onTap: () => ref.read(selectedStageProvider.notifier).toggle(i),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                  decoration: BoxDecoration(
                    color: i == selected ? paletteColor(i).withValues(alpha: 0.15) : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Container(width: 12, height: 12, color: paletteColor(i)),
                      const SizedBox(width: 8),
                      SizedBox(width: 36, child: Text(circuit.stages[i].name)),
                      Expanded(child: Text(describeStage(circuit.stages[i].stage), style: label)),
                    ],
                  ),
                ),
              ),
            const Divider(height: 16),
            if (settings.inverted)
              row('Y_in', formatComplex(admittance(result.zIn).scale(1000), unit: 'mS'))
            else
              row('Z_in', formatComplex(result.zIn)),
            row(
              'Γ',
              '${figures.matchGamma.abs.toStringAsFixed(3)} ∠ ${formatDegrees(figures.matchGamma.arg)}',
            ),
            row('SWR', formatRatio(figures.swr)),
            row('RL', formatDb(figures.returnLossDb)),
            const SizedBox(height: 8),
            Chip(
              avatar: Icon(
                matched ? Icons.check_circle : Icons.cancel,
                color: matched ? Colors.green : theme.colorScheme.error,
              ),
              label: Text(matched ? 'Matched' : 'Not matched'),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

/// A short description of a stage: `series L 1.63 nH`, `line 0.06 λ · 50 Ω`.
String describeStage(Stage stage) {
  String lumped(LumpedElement e) => switch (e) {
    Resistor(:final resistance) => 'R ${formatSi(resistance, unit: 'Ω')}',
    Inductor(:final inductance) => 'L ${formatSi(inductance, unit: 'H')}',
    Capacitor(:final capacitance) => 'C ${formatSi(capacitance, unit: 'F')}',
  };
  return switch (stage) {
    SeriesStage(:final element) => 'series ${lumped(element)}',
    ShuntStage(:final element) => 'shunt ${lumped(element)}',
    LineStage(:final line) =>
      'line ${formatPlain(line.length.value)} ${_unitSymbol(line.length.unit)} · ${formatSi(line.z0, unit: 'Ω')}',
  };
}

String _unitSymbol(LengthUnit unit) => switch (unit) {
  LengthUnit.lambda => 'λ',
  LengthUnit.degrees => '°',
  LengthUnit.mm => 'mm',
};
