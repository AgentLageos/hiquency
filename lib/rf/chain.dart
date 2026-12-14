import 'complex.dart';
import 'figures.dart';
import 'line_length.dart';
import 'transforms.dart';

/// A ladder network: a [load] and the [stages] applied to it in order, from the load towards
/// the input.
///
/// The list of stages is already ordered; deriving it from a drawing is milestone 3.
class Chain {
  Chain({required this.load, required List<Stage> stages}) : stages = List.unmodifiable(stages) {
    if (load.isNaN) throw ArgumentError.value(load, 'load', 'must not be NaN');
  }

  /// The load impedance in Ω. [Complex.infinity] is an open circuit.
  final Complex load;
  final List<Stage> stages;

  /// Applies all stages at [frequency] and returns Z_in plus every intermediate point.
  ChainResult solve(double frequency, {double zRef = 50}) {
    checkFrequency(frequency);
    final gammas = <Complex>[gammaFromZ(load, zRef)];
    for (final stage in stages) {
      gammas.add(stage.apply(gammas.last, frequency, zRef));
    }
    return ChainResult._(List.unmodifiable(gammas), zRef);
  }
}

/// The points of a solved [Chain].
class ChainResult {
  ChainResult._(this.gammas, this.zRef);

  /// Γ at the load, then after each stage; the last one is at the input.
  final List<Complex> gammas;
  final double zRef;

  Complex get gammaIn => gammas.last;

  Complex get zIn => zFromGamma(gammaIn, zRef);

  /// The impedance at each point of [gammas].
  List<Complex> get impedances => [for (final g in gammas) zFromGamma(g, zRef)];

  /// The input panel figures, against Z_ref or a complex source [zSource].
  InputFigures figures({Complex? zSource}) => InputFigures.compute(zIn, zRef, zSource: zSource);
}
