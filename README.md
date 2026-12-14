# Hiquency

Design RF matching networks from resistors, inductors, capacitors and transmission lines, and
watch on a Smith chart how each element transforms the impedance.

Status: milestones 1 to 4 of [PLAN.md](PLAN.md) are done (RF engine, Smith chart, ladder
derivation, circuit editor), and most of milestone 5. Circuits are not saved yet (milestone 6).
Platforms: Android and Linux.

## What works

- **Circuit editor**: place R, L, C, transmission lines, a load, a source and ground symbols
  freely, move and rotate them, and connect them with wires. The app works out from the
  connections which elements are in series and which are shunts. If the drawing is not a
  ladder network, the problem is listed and the parts involved are highlighted.
- **Smith chart**: the impedance path from the load to the input, one coloured segment per
  element (same colour as in the editor), updated live. Grid, rings and labels from
  FrogNotes; zoom and pan with fingers, mouse wheel or trackpad. Impedance (Z) or admittance
  (Y) chart, and an adjustable reference resistance Z₀.
- **Input figures**: Z_in (or Y_in), Γ, SWR, return loss, mismatch loss for a complex source,
  and a "matched" indicator (return loss ≥ 20 dB).
- **Values** are typed with SI prefixes (`4.7n`, `2.2k`). Line lengths in λ, ° or mm, with the
  other two units shown; the unit a length was entered in stays fixed when f changes.
- **Layout**: on wide screens the details, the editor and the chart side by side; on narrow
  screens one at a time in tabs. Light and dark mode follow the system.

## Using the editor

| To | Do |
|---|---|
| Add a part | Tap it in the palette; it appears in the middle of the editor and is selected |
| Move a part or junction | Drag it (it snaps to the grid) |
| Rotate, delete, disconnect | Select the part, use the buttons in the details panel (or Delete) |
| Connect | Drag from a terminal onto another terminal, a junction or a wire |
| Insert in series | Select a wire, then tap R, L, C or TL; or drag a free part onto a wire |
| Move a wire end | Select the wire, drag one of the square handles at its ends |
| Remove a wire | Select it, delete it |
| Undo / redo | Buttons in the app bar, Ctrl+Z / Ctrl+Y |
| Pan / zoom | Drag empty space, pinch, or mouse wheel; double tap fits the circuit |

Wires are routed automatically at right angles around the parts. After every edit the wiring
is tidied (no loops within a node, junctions only where three or more wires meet), and
connecting things that are already connected does nothing. Dots mark where wires of one node
branch; wires of different nodes that cross have no dot.

## Building

Install [Flutter](https://docs.flutter.dev/get-started/install) (CI uses the version in
`FLUTTER_VERSION` in `.github/workflows/checks.yml`). For Linux, also install
`clang cmake ninja-build pkg-config libgtk-3-dev`.

```bash
flutter pub get
flutter run            # on an attached Android device or -d linux
flutter test
```

## Layout of the code

- `lib/rf/`: the RF engine in plain Dart (no Flutter imports, checked by a test): complex
  numbers, SI units, elements, line lengths, transforms on Γ, chains, figures, segment
  sampling, and the derivation of a ladder from a drawing (`ladder.dart`).
- `lib/features/circuit_editor/`: the drawing model and its tidying (`circuit_model.dart`),
  editing operations with undo/redo (`circuit_notifier.dart`), the wire router
  (`wire_router.dart`), painting, gestures and the inspector.
- `lib/features/smith_chart/`: the chart grid copied from FrogNotes (`smith_grid.dart`),
  painters, zoom/pan, the input panel.
- `lib/features/settings/`: chart settings (Z₀, Z/Y).
- `lib/core/`: formatting, palette, shared widgets.
- `test/`: unit tests for `rf/`, the editor model, the router, and widget tests.

## License

[MIT](LICENSE)
