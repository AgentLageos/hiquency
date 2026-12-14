import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings of the Smith chart (PLAN 2.4).
class ChartSettings {
  const ChartSettings({this.zRef = 50, this.inverted = false});

  /// Reference resistance in Ω; all points are normalised to it.
  final double zRef;

  /// Admittance chart: the grid turned by 180°.
  final bool inverted;

  ChartSettings copyWith({double? zRef, bool? inverted}) =>
      ChartSettings(zRef: zRef ?? this.zRef, inverted: inverted ?? this.inverted);
}

class ChartSettingsNotifier extends Notifier<ChartSettings> {
  @override
  ChartSettings build() => const ChartSettings();

  /// Sets Z_ref; throws an [ArgumentError] unless it is finite and > 0.
  void setZRef(double zRef) {
    if (!zRef.isFinite || zRef <= 0) {
      throw ArgumentError.value(zRef, 'zRef', 'must be finite and > 0');
    }
    state = state.copyWith(zRef: zRef);
  }

  void setInverted(bool inverted) => state = state.copyWith(inverted: inverted);
}

final chartSettingsProvider = NotifierProvider<ChartSettingsNotifier, ChartSettings>(
  ChartSettingsNotifier.new,
);
