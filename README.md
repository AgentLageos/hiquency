# Hiquency

Design RF matching networks from resistors, inductors, capacitors and transmission lines, and
watch on a Smith chart how each element transforms the impedance.

Status: milestone 3 (Smith chart with a fixed test circuit; the RF engine derives series/shunt ladders from free drawings). See [PLAN.md](PLAN.md) for the features and
milestones.

## Building

Install [Flutter](https://docs.flutter.dev/get-started/install) (CI uses the version in
`FLUTTER_VERSION` in `.github/workflows/checks.yml`). For Linux, also install
`clang cmake ninja-build pkg-config libgtk-3-dev`.

```bash
flutter pub get
flutter run            # on an attached Android device or -d linux
flutter test
```

## Layout

- `lib/rf/`: the RF engine in plain Dart (no Flutter imports, checked by a test): complex
  numbers, SI units, elements, line lengths, transforms, chains, figures, segment sampling,
  and the derivation of a ladder from a drawing (`ladder.dart`).
- `lib/features/`: the UI features (circuit editor, Smith chart, file manager, tabs, settings).
- `lib/core/`: file format, storage and shared utilities.

## License

[MIT](LICENSE)
