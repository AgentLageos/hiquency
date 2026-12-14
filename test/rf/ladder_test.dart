import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hiquency/rf/rf.dart';

import 'helpers.dart';

Netlist net(List<Part> parts, List<(String, String)> wires, {List<String> junctions = const []}) =>
    Netlist(parts: parts, junctions: junctions, wires: [for (final (a, b) in wires) Wire(a, b)]);

Ladder ok(Netlist netlist) {
  final result = deriveLadder(netlist);
  if (result is LadderFailed) fail('expected a ladder, got ${result.errors}');
  return (result as LadderOk).ladder;
}

List<LadderError> failed(Netlist netlist) {
  final result = deriveLadder(netlist);
  if (result is LadderOk) fail('expected errors, got ${result.ladder.stages}');
  return (result as LadderFailed).errors;
}

/// The stages as `series:L1`, `shunt:C1`, `line:T1`.
List<String> order(Ladder ladder) => [
  for (final s in ladder.stages)
    '${switch (s.stage) {
      SeriesStage() => 'series',
      ShuntStage() => 'shunt',
      LineStage() => 'line',
    }}:${s.partId}',
];

const load = LoadPart('load', Complex(200, -100));
const source = SourcePart('src');
final w100 = 2 * math.pi * 100e6;

void main() {
  group('valid drawings', () {
    // Pozar 5.1, solution 1: shunt C at the load, series L to the source (Z_ref 100 Ω).
    final c = LumpedPart('C1', Capacitor(0.92e-12));
    final l = LumpedPart('L1', Inductor(38.8e-9));
    final expected = Chain(
      load: load.z,
      stages: [ShuntStage(c.element), SeriesStage(l.element)],
    ).solve(500e6, zRef: 100).zIn;

    test('L-match with a junction', () {
      final ladder = ok(
        net(
          [load, c, l, const GroundPart('g1'), source],
          [('load.a', 'j1'), ('j1', 'C1.a'), ('C1.b', 'g1.a'), ('j1', 'L1.a'), ('L1.b', 'src.a')],
          junctions: ['j1'],
        ),
      );
      expect(order(ladder), ['shunt:C1', 'series:L1']);
      expect(ladder.loadId, 'load');
      expect(ladder.sourceId, 'src');
      expect(ladder.source, isNull);
      expect(ladder.chain.solve(500e6, zRef: 100).zIn, complexCloseTo(expected, 1e-9));
    });

    test('L-match drawn the other way: reversed terminals, wires on terminals, two grounds', () {
      final ladder = ok(
        net(
          [source, l, const GroundPart('g2'), c, const GroundPart('g1'), load],
          [
            ('src.a', 'L1.a'),
            ('L1.b', 'load.a'),
            ('C1.b', 'load.a'),
            ('C1.a', 'g2.a'),
            ('g1.a', 'g2.a'),
          ],
        ),
      );
      expect(order(ladder), ['shunt:C1', 'series:L1']);
      expect(ladder.chain.solve(500e6, zRef: 100).zIn, complexCloseTo(expected, 1e-9));
    });

    test('Pi network, parts listed in any order', () {
      final c1 = LumpedPart('C1', Capacitor(0.03 / w100));
      final l1 = LumpedPart('L1', Inductor(50 / w100));
      final c2 = LumpedPart('C2', Capacitor(0.04 / w100));
      final ladder = ok(
        net(
          [c2, source, l1, const GroundPart('g'), c1, const LoadPart('load', Complex(100))],
          [
            ('load.a', 'j1'),
            ('C1.a', 'j1'),
            ('C1.b', 'g.a'),
            ('j1', 'L1.b'),
            ('L1.a', 'j2'),
            ('j2', 'j3'),
            ('j3', 'C2.b'),
            ('C2.a', 'g.a'),
            ('j3', 'src.a'),
          ],
          junctions: ['j1', 'j2', 'j3'],
        ),
      );
      expect(order(ladder), ['shunt:C1', 'series:L1', 'shunt:C2']);
      expect(ladder.chain.solve(100e6).zIn, complexCloseTo(const Complex(50), 1e-9));
    });

    test('T network', () {
      final ladder = ok(
        net(
          [
            const LoadPart('load', Complex(20)),
            LumpedPart('L1', Inductor(40 / w100)),
            LumpedPart('C1', Capacitor(0.03 / w100)),
            LumpedPart('L2', Inductor(50 / w100)),
            const GroundPart('g'),
            source,
          ],
          [
            ('load.a', 'L1.a'),
            ('L1.b', 'C1.a'),
            ('C1.b', 'g.a'),
            ('L1.b', 'L2.a'),
            ('L2.b', 'src.a'),
          ],
        ),
      );
      expect(order(ladder), ['series:L1', 'shunt:C1', 'series:L2']);
      expect(ladder.chain.solve(100e6).zIn, complexCloseTo(const Complex(50), 1e-9));
    });

    test('quarter-wave transformer and a complex source', () {
      final ladder = ok(
        net(
          [
            const LoadPart('load', Complex(100)),
            LinePart('T1', TransmissionLine(length: LineLength.lambda(0.25), z0: math.sqrt(5000))),
            const SourcePart('src', Complex(50, 10)),
          ],
          [('load.a', 'T1.b'), ('T1.a', 'src.a')],
        ),
      );
      expect(order(ladder), ['line:T1']);
      expect(ladder.source, const Complex(50, 10));
      expect(ladder.chain.solve(1e9).zIn, complexCloseTo(const Complex(50), 1e-9));
    });

    test('parallel shunts at one node add up', () {
      final ladder = ok(
        net(
          [
            const LoadPart('load', Complex(50)),
            LumpedPart('R1', Resistor(100)),
            LumpedPart('R2', Resistor(100)),
            const GroundPart('g'),
            source,
          ],
          [
            ('load.a', 'src.a'),
            ('R1.a', 'src.a'),
            ('R2.a', 'load.a'),
            ('R1.b', 'g.a'),
            ('R2.b', 'g.a'),
          ],
        ),
      );
      expect(order(ladder), ['shunt:R1', 'shunt:R2']);
      expect(ladder.chain.solve(1e9).zIn, complexCloseTo(const Complex(25), 1e-9));
    });

    test('load wired straight to the source', () {
      final ladder = ok(net([load, source], [('load.a', 'src.a')]));
      expect(ladder.stages, isEmpty);
      expect(ladder.chain.solve(1e9).zIn, complexCloseTo(load.z, 1e-9));
    });
  });

  group('errors', () {
    LadderError single(Netlist netlist, LadderErrorKind kind) {
      final errors = failed(netlist);
      expect(errors.map((e) => e.kind), contains(kind), reason: '$errors');
      return errors.firstWhere((e) => e.kind == kind);
    }

    final r1 = LumpedPart('R1', Resistor(10));
    final r2 = LumpedPart('R2', Resistor(20));
    const g = GroundPart('g');

    test('missing and duplicate load or source, duplicate ids', () {
      expect(failed(net([source], [])).map((e) => e.kind), [
        LadderErrorKind.missingLoad,
        LadderErrorKind.unconnectedTerminal,
      ]);
      single(net([load], [('load.a', 'load.a')]), LadderErrorKind.missingSource);
      final dup = single(
        net(
          [load, const LoadPart('load2', Complex(1)), source],
          [('load.a', 'src.a'), ('load2.a', 'src.a')],
        ),
        LadderErrorKind.duplicatePart,
      );
      expect(dup.partIds, ['load', 'load2']);
      single(
        net([load, source, const SourcePart('s2')], [('load.a', 'src.a'), ('s2.a', 'src.a')]),
        LadderErrorKind.duplicatePart,
      );
      single(
        net([load, source], [('load.a', 'src.a')], junctions: ['load']),
        LadderErrorKind.duplicateId,
      );
    });

    test('unknown endpoint', () {
      final e = single(
        net([load, source], [('load.a', 'src.a'), ('load.a', 'R7.b')]),
        LadderErrorKind.unknownEndpoint,
      );
      expect(e.partIds, ['R7']);
      expect(e.message, contains('R7.b'));
    });

    test('unconnected terminal', () {
      final e = single(
        net([load, r1, source], [('load.a', 'R1.a'), ('load.a', 'src.a')]),
        LadderErrorKind.unconnectedTerminal,
      );
      expect(e.partIds, ['R1']);
    });

    test('open end', () {
      final e = single(
        net(
          [load, r1, source],
          [('load.a', 'R1.a'), ('R1.b', 'j1'), ('load.a', 'src.a')],
          junctions: ['j1'],
        ),
        LadderErrorKind.openEnd,
      );
      expect(e.partIds, ['R1']);
    });

    test('shorted element', () {
      final e = single(
        net([load, r1, source], [('load.a', 'R1.a'), ('R1.b', 'R1.a'), ('load.a', 'src.a')]),
        LadderErrorKind.shortedElement,
      );
      expect(e.partIds, ['R1']);
    });

    test('load or source shorted to ground', () {
      final e = single(
        net([load, g, source], [('load.a', 'g.a'), ('src.a', 'g.a')]),
        LadderErrorKind.shortToGround,
      );
      expect(e.partIds, ['load', 'src']);
    });

    test('a node of the main path wired to ground', () {
      final e = single(
        net(
          [load, r1, r2, g, source],
          [('load.a', 'R1.a'), ('R1.b', 'j1'), ('j1', 'g.a'), ('j1', 'R2.a'), ('R2.b', 'src.a')],
          junctions: ['j1'],
        ),
        LadderErrorKind.shortToGround,
      );
      expect(e.partIds, containsAll(['load', 'src', 'R1', 'R2']));
    });

    test('load not connected to the source', () {
      final e = single(
        net([load, source], [('load.a', 'j1'), ('src.a', 'j2')], junctions: ['j1', 'j2']),
        LadderErrorKind.noPath,
      );
      expect(e.partIds, ['load', 'src']);
    });

    test('two series elements in parallel', () {
      final e = single(
        net(
          [load, r1, r2, source],
          [('load.a', 'R1.a'), ('load.a', 'R2.a'), ('R1.b', 'src.a'), ('R2.b', 'src.a')],
        ),
        LadderErrorKind.loop,
      );
      expect(e.partIds, ['R1', 'R2']);
    });

    test('bridge', () {
      final parts = [load, source, for (var i = 1; i <= 5; i++) LumpedPart('R$i', Resistor(10))];
      final e = single(
        net(parts, [
          ('load.a', 'R1.a'),
          ('load.a', 'R2.a'),
          ('R1.b', 'R3.a'),
          ('R2.b', 'R3.b'),
          ('R1.b', 'R4.a'),
          ('R2.b', 'R5.a'),
          ('R4.b', 'src.a'),
          ('R5.b', 'src.a'),
        ]),
        LadderErrorKind.loop,
      );
      expect(e.partIds.toSet(), {'R1', 'R2', 'R3', 'R4', 'R5'});
    });

    test('series LC to ground is not a single shunt', () {
      final l = LumpedPart('L1', Inductor(1e-9));
      final c = LumpedPart('C1', Capacitor(1e-12));
      final e = single(
        net(
          [load, l, c, g, source],
          [('load.a', 'src.a'), ('load.a', 'L1.a'), ('L1.b', 'C1.a'), ('C1.b', 'g.a')],
        ),
        LadderErrorKind.shuntBranch,
      );
      expect(e.partIds.toSet(), {'L1', 'C1'});
    });

    test('line to ground', () {
      final e = single(
        net(
          [load, LinePart('T1', TransmissionLine(length: LineLength.lambda(0.1))), g, source],
          [('load.a', 'src.a'), ('load.a', 'T1.a'), ('T1.b', 'g.a')],
        ),
        LadderErrorKind.lineToGround,
      );
      expect(e.partIds, ['T1']);
    });

    test('elements away from the path', () {
      final r3 = LumpedPart('R3', Resistor(30));
      // An island: R1 between two nodes that each go to ground through R2 and R3.
      final island = single(
        net(
          [load, r1, r2, r3, g, source],
          [
            ('load.a', 'src.a'),
            ('R1.a', 'R2.a'),
            ('R1.b', 'R3.a'),
            ('R2.b', 'g.a'),
            ('R3.b', 'g.a'),
          ],
        ),
        LadderErrorKind.notOnPath,
      );
      expect(island.partIds.toSet(), {'R1', 'R2', 'R3'});
      // Two shunts in parallel at a node that is not on the path.
      final stray = single(
        net(
          [load, r1, r2, g, source],
          [('load.a', 'src.a'), ('R1.a', 'R2.a'), ('R1.b', 'g.a'), ('R2.b', 'g.a')],
        ),
        LadderErrorKind.notOnPath,
      );
      expect(stray.partIds.toSet(), {'R1', 'R2'});
      expect(stray.message, contains('are not connected'));
    });

    test('a series branch hanging off the path that does not reach ground', () {
      // R1 off the load node, R2 and R3 in parallel back to R1's far end: a dead-end loop.
      final r3 = LumpedPart('R3', Resistor(30));
      final errors = failed(
        net(
          [load, r1, r2, r3, source],
          [
            ('load.a', 'src.a'),
            ('load.a', 'R1.a'),
            ('R1.b', 'R2.a'),
            ('R1.b', 'R3.a'),
            ('R2.b', 'R3.b'),
          ],
        ),
      );
      expect(errors.single.kind, LadderErrorKind.loop);
    });

    test('a series element whose far end only reaches the path through itself', () {
      // R1 and R2 in series next to the wire from the load to the source: a loop. A branch off
      // the path that does not reach ground always ends open or forms a loop like this.
      final errors = failed(
        net(
          [load, r1, r2, source],
          [('load.a', 'src.a'), ('load.a', 'R1.a'), ('R1.b', 'R2.a'), ('R2.b', 'src.a')],
        ),
      );
      expect(errors.single.kind, LadderErrorKind.loop);
      expect(errors.single.partIds.toSet(), {'R1', 'R2'});
    });
  });

  test('parts, errors and stages describe themselves', () {
    expect(LumpedPart('R', Resistor(1)).kind, PartKind.resistor);
    expect(LumpedPart('L', Inductor(1)).kind, PartKind.inductor);
    expect(LumpedPart('C', Capacitor(1)).kind, PartKind.capacitor);
    expect(LinePart('T', TransmissionLine(length: LineLength.lambda(0.1))).kind, PartKind.line);
    expect(load.kind, PartKind.load);
    expect(source.kind, PartKind.source);
    expect(const GroundPart('g').kind, PartKind.ground);
    expect(const GroundPart('g').terminals, ['a']);
    expect(LumpedPart('R', Resistor(1)).terminals, ['a', 'b']);
    expect(
      const LadderError(LadderErrorKind.loop, ['R1'], 'x').toString(),
      'LadderError(loop, [R1]: x)',
    );
    expect(LadderStage('R1', SeriesStage(Resistor(1))).toString(), contains('R1'));
  });
}
