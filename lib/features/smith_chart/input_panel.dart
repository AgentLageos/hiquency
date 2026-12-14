import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../rf/rf.dart';
import '../settings/chart_settings.dart';
import 'chart_state.dart';
import '../circuit_editor/circuit_notifier.dart';

/// The circuit's elements and the input figures (PLAN 2.3): Z_in (Y_in on the admittance
/// chart), Γ, SWR, return loss and the matched indicator. While the drawing is not a ladder
/// network, the problems instead.
class InputPanel extends ConsumerWidget {
  const InputPanel({super.key, this.matchThresholdDb = 20});

  final double matchThresholdDb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(chartSettingsProvider);
    final derived = ref.watch(ladderProvider);
    final selection = ref.watch(selectionProvider);
    final colors = ref.watch(partColorsProvider);
    final label = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    final ladder = switch (derived) {
      LadderOk(:final ladder) => ladder,
      LadderFailed() => null,
    };
    if (derived is LadderFailed) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.error_outline, color: theme.colorScheme.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Not a ladder network', style: theme.textTheme.titleSmall)),
                ],
              ),
              const SizedBox(height: 8),
              for (final e in derived.errors)
                InkWell(
                  onTap: e.partIds.isEmpty
                      ? null
                      : () => ref.read(selectionProvider.notifier).select(e.partIds.first),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text('• ${e.message}', style: theme.textTheme.bodyMedium),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final result = ref.watch(chainResultProvider)!;
    final figures = result.figures(zSource: ladder!.source);
    final matched = figures.isMatched(matchThresholdDb);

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
            row('Load', formatComplex(ladder.load)),
            if (ladder.stages.isNotEmpty) const Divider(height: 16),
            for (final stage in ladder.stages)
              InkWell(
                onTap: () => ref.read(selectionProvider.notifier).toggle(stage.partId),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                  decoration: BoxDecoration(
                    color: stage.partId == selection
                        ? colors[stage.partId]?.withValues(alpha: 0.15)
                        : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Container(width: 12, height: 12, color: colors[stage.partId]),
                      const SizedBox(width: 8),
                      SizedBox(width: 40, child: Text(stage.partId)),
                      Expanded(child: Text(describeStage(stage.stage), style: label)),
                    ],
                  ),
                ),
              ),
            const Divider(height: 16),
            if (settings.inverted)
              row('Y_in', formatComplex(admittance(result.zIn).scale(1000), unit: 'mS'))
            else
              row('Z_in', formatComplex(result.zIn)),
            if (ladder.source != null) row('Target', formatComplex(ladder.source!.conjugate)),
            row(
              'Γ',
              '${figures.matchGamma.abs.toStringAsFixed(3)} ∠ ${formatDegrees(figures.matchGamma.arg)}',
            ),
            row('SWR', formatRatio(figures.swr)),
            row('RL', formatDb(figures.returnLossDb)),
            if (figures.mismatchLossDb != null) row('ML', formatDb(figures.mismatchLossDb!)),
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
