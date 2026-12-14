import 'chain.dart';
import 'complex.dart';
import 'transforms.dart';

/// The default number of steps per segment.
const int defaultSampleSteps = 64;

/// The points of [stage]'s segment on the chart, starting at [start] (Γ before the stage).
///
/// Returns `steps + 1` points: the series impedance, shunt admittance or line length grows
/// linearly from 0 to its value, so the first point is [start] and the last is Γ after the
/// stage. Each point lies on the curve the element moves along (PLAN 2.6).
List<Complex> sampleStage(
  Stage stage,
  Complex start,
  double frequency,
  double zRef, {
  int steps = defaultSampleSteps,
}) {
  if (steps < 1) throw ArgumentError.value(steps, 'steps', 'must be ≥ 1');
  return [
    start,
    for (var i = 1; i <= steps; i++)
      stage.apply(start, frequency, zRef, fraction: i == steps ? 1 : i / steps),
  ];
}

/// The segments of all stages of [chain], one list of points per stage, in chain order.
List<List<Complex>> sampleChain(
  Chain chain,
  double frequency, {
  double zRef = 50,
  int steps = defaultSampleSteps,
}) {
  final result = chain.solve(frequency, zRef: zRef);
  return [
    for (var i = 0; i < chain.stages.length; i++)
      sampleStage(chain.stages[i], result.gammas[i], frequency, zRef, steps: steps),
  ];
}
