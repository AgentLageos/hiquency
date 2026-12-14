import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../rf/rf.dart';

/// A named element of a circuit, in chain order.
class NamedStage {
  const NamedStage(this.name, this.stage);

  final String name;
  final Stage stage;
}

/// A ready ordered circuit: the fixed test circuit of milestone 2, until the editor exists.
class DemoCircuit {
  const DemoCircuit({required this.frequency, required this.load, required this.stages});

  /// 25 − j15 Ω at 2.4 GHz, matched to 50 Ω by a line of 0.06 λ, a series 1.63 nH and a shunt
  /// 1.47 pF (an L-match from the point after the line; return loss about 60 dB).
  factory DemoCircuit.standard() => DemoCircuit(
    frequency: 2.4e9,
    load: const Complex(25, -15),
    stages: [
      NamedStage('TL1', LineStage(TransmissionLine(length: LineLength.lambda(0.06)))),
      NamedStage('L1', SeriesStage(Inductor(1.63e-9))),
      NamedStage('C1', ShuntStage(Capacitor(1.47e-12))),
    ],
  );

  final double frequency;
  final Complex load;
  final List<NamedStage> stages;

  Chain get chain => Chain(load: load, stages: [for (final s in stages) s.stage]);
}

final demoCircuitProvider = Provider<DemoCircuit>((ref) => DemoCircuit.standard());
