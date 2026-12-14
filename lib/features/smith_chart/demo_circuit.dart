import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../rf/rf.dart';

/// A named element of a circuit, in chain order.
class NamedStage {
  const NamedStage(this.name, this.stage);

  final String name;
  final Stage stage;
}

/// A ready ordered circuit: the fixed test circuit until the editor exists (milestone 4).
class DemoCircuit {
  const DemoCircuit({required this.frequency, required this.load, required this.stages});

  /// 25 − j15 Ω at 2.4 GHz, matched to 50 Ω by a line of 0.06 λ, a series 1.63 nH and a shunt
  /// 1.47 pF (an L-match from the point after the line; return loss about 60 dB). Drawn as a
  /// netlist and derived into a ladder, as the editor will do.
  factory DemoCircuit.standard() {
    final netlist = Netlist(
      parts: [
        const LoadPart('load', Complex(25, -15)),
        LinePart('TL1', TransmissionLine(length: LineLength.lambda(0.06))),
        LumpedPart('L1', Inductor(1.63e-9)),
        LumpedPart('C1', Capacitor(1.47e-12)),
        const GroundPart('gnd'),
        const SourcePart('src'),
      ],
      junctions: ['j1'],
      wires: const [
        Wire('load.a', 'TL1.a'),
        Wire('TL1.b', 'L1.a'),
        Wire('L1.b', 'j1'),
        Wire('j1', 'C1.a'),
        Wire('C1.b', 'gnd.a'),
        Wire('j1', 'src.a'),
      ],
    );
    final ladder = switch (deriveLadder(netlist)) {
      LadderOk(:final ladder) => ladder,
      LadderFailed(:final errors) => throw StateError('demo circuit: $errors'),
    };
    return DemoCircuit(
      frequency: 2.4e9,
      load: ladder.load,
      stages: [for (final s in ladder.stages) NamedStage(s.partId, s.stage)],
    );
  }

  final double frequency;
  final Complex load;
  final List<NamedStage> stages;

  Chain get chain => Chain(load: load, stages: [for (final s in stages) s.stage]);
}

final demoCircuitProvider = Provider<DemoCircuit>((ref) => DemoCircuit.standard());
