import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets/si_field.dart';
import '../../rf/rf.dart';
import 'circuit_model.dart';
import 'circuit_notifier.dart';
import 'editor_painter.dart';

/// The frequency and the selected part's values, with rotate and delete.
class Inspector extends ConsumerWidget {
  const Inspector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(circuitProvider);
    final selection = ref.watch(selectionProvider);
    final notifier = ref.read(circuitProvider.notifier);
    final part = selection == null ? null : doc.part(selection);
    final other = selection != null && part == null
        ? (doc.junction(selection) != null || doc.wires.any((w) => w.id == selection))
        : false;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SiField(
              key: const ValueKey('frequency'),
              label: 'Frequency f',
              unit: 'Hz',
              value: doc.frequency,
              validator: positive,
              onChanged: notifier.setFrequency,
            ),
            if (part != null) ...[
              const Divider(height: 24),
              PartEditor(key: ValueKey('editor-${part.id}'), part: part),
            ],
            if (other) ...[
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      doc.junction(selection) != null ? 'Junction $selection' : 'Wire $selection',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    key: const Key('delete'),
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      notifier.delete(selection);
                      ref.read(selectionProvider.notifier).select(null);
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The values of one part.
class PartEditor extends ConsumerWidget {
  const PartEditor({super.key, required this.part});

  final EditorPart part;

  static String kindName(PartKind kind) => switch (kind) {
    PartKind.resistor => 'Resistor',
    PartKind.inductor => 'Inductor',
    PartKind.capacitor => 'Capacitor',
    PartKind.line => 'Transmission line',
    PartKind.load => 'Load',
    PartKind.source => 'Source',
    PartKind.ground => 'Ground',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(circuitProvider.notifier);
    final frequency = ref.watch(circuitProvider.select((d) => d.frequency));
    void update(EditorPart Function(EditorPart) f) => notifier.updatePart(part.id, f);
    const gap = SizedBox(height: 12);

    final fields = <Widget>[
      ...switch (part.kind) {
        PartKind.resistor || PartKind.inductor || PartKind.capacitor => [
          SiField(
            key: ValueKey('${part.id}.value'),
            label: switch (part.kind) {
              PartKind.resistor => 'Resistance',
              PartKind.inductor => 'Inductance',
              _ => 'Capacitance',
            },
            unit: switch (part.kind) {
              PartKind.resistor => 'Ω',
              PartKind.inductor => 'H',
              _ => 'F',
            },
            value: part.value,
            validator: positive,
            onChanged: (v) => update((p) => p.copyWith(value: v)),
          ),
        ],
        PartKind.line => _lineFields(part, frequency, update),
        PartKind.load => _impedanceFields(
          part.impedance!,
          (z) => update((p) => p.copyWith(impedance: z)),
          allowZeroRe: true,
        ),
        PartKind.source => [
          SwitchListTile(
            key: ValueKey('${part.id}.complex'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Complex source impedance'),
            subtitle: Text(part.impedance == null ? 'Z_s = Z_ref' : 'Target Z_s*'),
            value: part.impedance != null,
            onChanged: (on) => update(
              (p) =>
                  on ? p.copyWith(impedance: const Complex(50)) : p.copyWith(clearImpedance: true),
            ),
          ),
          if (part.impedance != null)
            ..._impedanceFields(part.impedance!, (z) => update((p) => p.copyWith(impedance: z))),
        ],
        PartKind.ground => const <Widget>[],
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${part.id} · ${kindName(part.kind)}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            IconButton(
              key: const Key('disconnect'),
              tooltip: 'Disconnect all wires',
              icon: const Icon(Icons.link_off),
              onPressed:
                  part.localTerminals.keys.any(
                    (t) => ref.watch(circuitProvider).isConnected('${part.id}.$t'),
                  )
                  ? () => notifier.disconnect(part.id)
                  : null,
            ),
            IconButton(
              key: const Key('rotate'),
              tooltip: 'Rotate',
              icon: const Icon(Icons.rotate_right),
              onPressed: () => notifier.rotatePart(part.id),
            ),
            IconButton(
              key: const Key('delete'),
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () {
                notifier.delete(part.id);
                ref.read(selectionProvider.notifier).select(null);
              },
            ),
          ],
        ),
        for (final f in fields) ...[gap, f],
      ],
    );
  }

  List<Widget> _lineFields(
    EditorPart part,
    double frequency,
    void Function(EditorPart Function(EditorPart)) update,
  ) {
    final length = part.length!;
    final others = [
      for (final u in LengthUnit.values)
        if (u != length.unit)
          '${formatPlain(length.inUnit(u, frequency, part.velocityFactor), significantDigits: 4)} ${lengthUnitSymbol(u)}',
    ];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SiField(
              key: ValueKey('${part.id}.length.${length.unit.name}'),
              label: 'Length',
              value: length.value,
              format: (v) => formatPlain(v, significantDigits: 4),
              validator: (v) => v >= 0 ? null : 'Must be ≥ 0',
              onChanged: (v) => update((p) => p.copyWith(length: LineLength(v, length.unit))),
            ),
          ),
          const SizedBox(width: 8),
          DropdownButton<LengthUnit>(
            key: ValueKey('${part.id}.unit'),
            value: length.unit,
            items: [
              for (final u in LengthUnit.values)
                DropdownMenuItem(value: u, child: Text(lengthUnitSymbol(u))),
            ],
            onChanged: (u) => update(
              (p) => p.copyWith(length: length.convertTo(u!, frequency, p.velocityFactor)),
            ),
          ),
        ],
      ),
      Text('= ${others.join(' = ')}'),
      SiField(
        key: ValueKey('${part.id}.z0'),
        label: 'Characteristic impedance Z₀',
        unit: 'Ω',
        value: part.z0,
        validator: positive,
        onChanged: (v) => update((p) => p.copyWith(z0: v)),
      ),
      SiField(
        key: ValueKey('${part.id}.vf'),
        label: 'Velocity factor',
        value: part.velocityFactor,
        validator: (v) => v > 0 && v <= 1 ? null : 'Must be in (0, 1]',
        format: (v) => formatPlain(v),
        onChanged: (v) => update((p) => p.copyWith(velocityFactor: v)),
      ),
    ];
  }

  List<Widget> _impedanceFields(
    Complex z,
    ValueChanged<Complex> onChanged, {
    bool allowZeroRe = false,
  }) => [
    SiField(
      key: ValueKey('${part.id}.re'),
      label: 'Resistance Re Z',
      unit: 'Ω',
      value: z.re,
      validator: (v) =>
          allowZeroRe ? (v >= 0 ? null : 'Must be ≥ 0') : (v > 0 ? null : 'Must be > 0'),
      onChanged: (v) => onChanged(Complex(v, z.im)),
    ),
    SiField(
      key: ValueKey('${part.id}.im'),
      label: 'Reactance Im Z',
      unit: 'Ω',
      value: z.im,
      onChanged: (v) => onChanged(Complex(z.re, v)),
    ),
  ];
}
