# Hiquency: project plan

Status: in progress. Milestones 1 to 4 are done, 5 mostly (see 5.1 for the progress and the
decisions made while building). The decisions made so far are written into the sections below.

License: [MIT](LICENSE).

## 1. What the app is

**Hiquency** (high + frequency) is a Flutter app for RF students and engineers to design
matching networks and watch them work on a Smith chart. You build a circuit from resistors,
inductors, capacitors and transmission lines, and the Smith chart shows live how each element
transforms the impedance.

Users:

- **Students**, who learn how series and shunt elements and line lengths move an impedance
  around the chart.
- **Engineers**, who sketch and tune matching networks quickly on a tablet, phone or desktop.

Logo: an octagon with a small, simplified section of a Smith chart inside.

Platforms, in this order:

1. Android and Linux
2. Windows and iOS
3. macOS

## 2. Features

### 2.1 Circuit editor

- Components: **resistor**, **inductor**, **capacitor**, and a **transmission line** with a
  length.
- Every component has values you can edit:
  - R in Ω, L in H, C in F, with SI prefixes such as `4.7n` or `2.2k`.
  - Line: length, characteristic impedance Z₀, and velocity factor (see 2.2 for units).
- Every circuit has a **load** (a complex impedance) and a **frequency** f. Both are required:
  without f, L and C have no reactance.
- **Free drawing.** Components, the load, the source and ground symbols are placed anywhere and
  rotated, then connected with wires, the way a circuit is drawn in a lecture. The app works out
  from the connections which elements are in series and which are shunts (see 4.2). The user
  never has to arrange the circuit as a ladder.
- Connections are made by dragging a terminal onto another terminal or onto a wire. A wire
  tool for drawing wires with corners follows later.
- If the drawing is not a ladder network (a loop, a bridge, an open end, or a part not connected
  to anything), the problem is highlighted in the editor with a short explanation, and the chart
  shows nothing for that circuit until it is fixed.
- The canvas can be zoomed and panned with fingers (pinch and drag).

### 2.2 Line length units

The length of a line is shown in all three units at once, converted live:

| Unit | Depends on | When f changes |
|---|---|---|
| λ | nothing | the electrical length stays, the mm value changes |
| ° (electrical, 360° = 1 λ) | nothing | same as λ |
| mm | f and velocity factor | the physical length stays, the electrical length changes |

- Each line stores its length in the unit it was entered in. That unit decides what stays
  fixed when f changes. It can be switched per line.
- **The default for new lines is λ**, because that fits teaching: a λ/4 transformer stays
  λ/4. It matches the wavelength rings around the chart. The default can be changed in the
  settings.
- The velocity factor only matters for mm.

### 2.3 Input and matching

The chain is calculated from the load towards the input, which gives Z_in. It is compared with
a source impedance Z_s; the goal is a conjugate match (Z_in = Z_s\*).

- **By default, Z_s = Z_ref**, so the target is the centre of the chart. This is the usual case
  in RF lectures, and the UI shows it without extra fields.
- A complex Z_s (for example an amplifier output) is an advanced option that is hidden until
  it is needed. The chart then marks the target point Z_s\*.
- The input panel shows Z_in, Γ (magnitude and angle), SWR and return loss. Mismatch loss is
  shown as well when a complex Z_s is set.
- A "matched" indicator turns green when the return loss is better than a threshold (default
  20 dB, adjustable).

### 2.4 Smith chart

- Shows the path of the impedance from the load, through each element, to the input.
- **Live**: every change of a value or of the circuit redraws the path at once.
- **Reference resistance** Z₀ can be set (default 50 Ω). All points are normalised to it.
- **Inverted (admittance) chart** can be switched on. The paths are converted with it.
- Can be zoomed and panned with fingers, like the editor.

### 2.5 Colours

- Each component and its path segment on the chart get the **same colour**, which is assigned
  automatically from a palette with clearly different colours.
- With many components, the user can **set a colour by hand** per component. The chart segment
  follows it.
- Selecting a component highlights its segment, and the other way round.

### 2.6 Editing on the chart (stretch goal)

Dragging the end point of a segment on the chart changes the value of its component. This is
feasible because each element moves the point along **one known curve**:

| Element              | Moves along (impedance chart)       |
|----------------------|-------------------------------------|
| series R             | circle of constant reactance X      |
| series L / C         | circle of constant resistance R     |
| shunt R              | circle of constant susceptance B    |
| shunt L / C          | circle of constant conductance G    |
| line (Z₀ = reference) | circle of constant \|Γ\| around the centre |
| line (other Z₀)      | circle with its centre on the real axis (constant SWR for that Z₀) |

The drag position is projected onto that curve, and the new value is solved from it in closed
form. The rest of the circuit then updates. Limits: values stay physical (R ≥ 0, L, C > 0), and
an element cannot change into another kind (a C does not become an L).

### 2.7 Layout

- **Large screens** (tablet landscape, desktop): split view with the editor and the chart side
  by side, and a draggable divider.
- **Small screens**: one view at a time, with a switch between editor and chart.
- Both views always show the same circuit state.

### 2.8 Files and tabs

- Circuits are saved as files and managed in a **file manager** with folders, rename, move,
  copy, delete and thumbnails.
- **Several circuits open at once in tabs.**

## 3. Reuse from FrogNotes (`../fn`)

FrogNotes already solves much of the infrastructure:

| FrogNotes part | Where | Use here |
|---|---|---|
| File manager (folders, move/copy/rename, thumbnails) | `lib/features/file_manager/` | adapt to the circuit file type |
| Tabs | `lib/features/tabs/` (`app_shell.dart`, `tabs_notifier.dart`) | as is |
| Smith chart drawing (grid, inverted, rings, scales) | `lib/features/editor/figures/smith_chart.dart` | chart background; draw the paths on top |
| Interactive viewer (pinch/pan) | `lib/custom_widgets/custom_interactive_viewer.dart` | not taken over (milestone 2): it is a fork of Flutter's viewer built around FrogNotes' stylus gesture detector. The chart has its own small zoom/pan instead, which redraws the grid at the settled zoom so lines and text keep their size and more grid lines appear |
| Riverpod state, l10n | `lib/core/` | same structure |

**Not taken over:**

- The Rust renderer and `flutter_rust_bridge`. Circuits consist of a few simple symbols and
  lines, so Flutter's own canvas is enough, and the app has no Rust build.
- The `.bnf` format, which FrogNotes optimised for large documents and lazy loading (see 4.4).
- FrogNotes' extensive customisation settings. This app only offers **light and dark mode**.

**How the code is shared (decided): copied.** The needed files are copied into this repo and
then belong to Hiquency; there is no shared package and no dependency on FrogNotes. Both apps
develop independently, and a fix in one is carried over to the other by hand when useful.

## 4. Technical approach

### 4.1 Architecture

Same layering as FrogNotes: Flutter UI → Riverpod notifiers → plain Dart model and RF engine.

```
lib/
  core/            file format, storage, shared utils
  rf/              pure Dart, no Flutter: complex numbers, elements, transforms, solving
  features/
    circuit_editor/
    smith_chart/
    file_manager/  (from FrogNotes)
    tabs/          (from FrogNotes)
    settings/
```

`rf/` is plain Dart and gets thorough unit tests (known matching examples from textbooks).

### 4.2 Circuit model and RF calculations

**Topology: ladder network (decided).** Electrically, the circuit is a chain from the load to
the input, where each element is either in series or a shunt. This is the classic Smith chart
workflow (L-, Pi- and T-matches, stubs) and gives a clear order of transforms. The app is a
teaching and matching tool, not a SPICE-style circuit simulator, so general networks are out
of scope.

**Drawing → ladder.** The drawing is free (see 2.1), so the ladder is derived from it every time
the circuit changes:

1. **Nodes**: terminals joined by wires or junctions form one node (union-find). All ground
   symbols are one ground node. The load and the source have an implicit ground terminal; a
   line is a two-port that shares the ground (coax model).
2. **Main path**: the chain of nodes from the load to the source, joined by series elements.
3. **Classification**: an element between two neighbouring nodes on the main path is **in
   series**; an element between a main-path node and ground is **a shunt**.
4. **Errors**: anything else is reported with the elements involved: two parallel paths
   (loop or bridge), an unconnected terminal, an element that is not on any path, a
   short-circuit of the main path to ground, or a missing load or source.
5. **Order**: the transforms are applied along the main path from the load towards the source.

This step lives in `rf/` and is fully unit-tested with valid circuits (L, Pi, T and
quarter-wave matches drawn in different layouts) and invalid ones. Branches such as a series LC
to ground (one shunt branch with two elements) are errors in version 1. They could be combined
into one shunt impedance later.

Calculation per element, from the load towards the input:

- series Z: `Z_in = Z + Z_el`
- shunt Y: `Y_in = Y + 1/Z_el`
- line: `Z_in = Z₀ (Z + jZ₀ tan βl) / (Z₀ + jZ tan βl)`, with `β = 2πf / (v_f c)`
- `Γ = (Z − Z_ref) / (Z + Z_ref)`. The inverted chart uses the admittance plane.

To draw an element's segment, the element is sampled from 0 to its value, for example in 64
steps. The same functions drive both the chart and the editing on the chart.

Later: lossy lines, open and shorted stubs, a frequency sweep shown as a curve, and
S-parameter blocks.

### 4.3 Rendering

- Editor: Flutter `CustomPainter` inside the interactive viewer, with simple component symbols.
- Chart: the FrogNotes Smith chart as a cached background layer. The paths are drawn as a
  separate light layer on top, so only that layer is repainted while a value is dragged.
- No Rust renderer: circuits are small, and plain Flutter painting is enough.
- Theme: light and dark mode, following the system by default.

### 4.4 File format: versioned JSON (decided)

One JSON file per circuit, with the extension **`.hff`** (Hiquency file format). A circuit is a
handful of elements, so the whole file is read and written at once: no lazy loading and no
incremental saving. That is why FrogNotes' `.bnf` block store, which was built for large
handwritten documents, is not needed here. JSON is also readable, diffable in git and easy to
test and to migrate through its `version` field.

A first draft:

```json
{
  "format": "hiquency-circuit",
  "version": 1,
  "meta": { "title": "", "created": "", "modified": "" },
  "settings": { "frequency": 2.4e9, "zRef": 50, "inverted": false },
  "components": [
    { "id": "load", "kind": "load",      "x": 0,  "y": 0,  "rotation": 90, "re": 25, "im": -15 },
    { "id": "e1",   "kind": "capacitor", "x": 30, "y": 15, "rotation": 90, "value": 2.2e-12,
      "color": null },
    { "id": "g1",   "kind": "ground",    "x": 30, "y": 30, "rotation": 0 },
    { "id": "e2",   "kind": "line",      "x": 60, "y": 0,  "rotation": 0,
      "length": { "value": 0.25, "unit": "lambda" }, "z0": 50, "velocityFactor": 0.66,
      "color": "#E4572E" },
    { "id": "src",  "kind": "source",    "x": 90, "y": 0,  "rotation": 270, "z": null }
  ],
  "junctions": [ { "id": "j1", "x": 30, "y": 0 } ],
  "wires": [
    { "from": "load.a", "to": "j1",    "points": [] },
    { "from": "j1",     "to": "e1.a",  "points": [] },
    { "from": "e1.b",   "to": "g1.a",  "points": [] },
    { "from": "j1",     "to": "e2.a",  "points": [] },
    { "from": "e2.b",   "to": "src.a", "points": [] }
  ],
  "view": { "editor": { "zoom": 1, "x": 0, "y": 0 }, "chart": { "zoom": 1, "x": 0, "y": 0 } }
}
```

The file stores only the drawing: components with position and rotation, junctions and wires
(`points` are the corners of a wire). Which elements are in series or shunt, and their order,
is derived when the file is loaded (see 4.2) and never saved, so the file cannot contradict
the drawing.

- Terminals are referenced as `<component id>.<terminal>` (`a`, `b`).
- The source's `z: null` means Z_s = Z_ref; otherwise it holds `re` and `im` like the load.
- Line length units are `lambda`, `deg` or `mm`.
- `color: null` means the colour is assigned automatically.
- Thumbnails are rendered from the file, not stored in it.

## 5. Milestones

1. **Skeleton**: Flutter project, folder structure, CI, `rf/` engine with unit tests
   (details in 6).
2. **Chart only**: Smith chart from FrogNotes with zoom and pan, settings for Z_ref and
   inverted, showing a fixed test circuit.
3. **Ladder derivation** in `rf/`: drawing → nodes → series/shunt chain, with errors, and
   unit tests.
4. **Editor**: place and rotate R, L, C, line, load, source and ground freely; connect them
   by dragging terminals; edit values, load and frequency. Live paths on the chart, with
   automatic colours, and highlighting of invalid circuits.
5. **Layout**: split view or switching, depending on screen size, and highlighting between
   the two views.
6. **Files**: `.hff` format, file manager and tabs from FrogNotes.
7. **Colours by hand** and a polished UI (light and dark mode, l10n, tutorial circuit).
8. **Editing on the chart** (drag a segment end to change the value).
9. Later: wire tool with corners, combined shunt branches, stubs, frequency sweep, lossy
   lines, export (PNG/PDF), sharing.

### 5.1 Progress

| Milestone | State |
|---|---|
| 1 Skeleton | Done. 100 % line coverage of `rf/`; CI in `.github/workflows/checks.yml` |
| 2 Chart | Done |
| 3 Ladder derivation | Done (`lib/rf/ladder.dart`) |
| 4 Editor | Done, with more editing help than planned (below) |
| 5 Layout | Mostly: side by side on wide screens, tabs on narrow ones, selection shared between editor, chart and panel. Missing: a draggable divider |
| 6 to 9 | Not started |

Decisions and changes while building:

- **Viewer not copied from FrogNotes.** Its `CustomInteractiveViewer` is a fork of Flutter's
  viewer built around FrogNotes' stylus gesture detector. Both views have their own small
  zoom/pan (`view_transform.dart`) instead. The chart redraws its grid once the zoom settles,
  so lines and text keep their size and finer grid lines appear when zooming in.
- **Smith chart grid copied** from FrogNotes (`smith_grid.dart`) and placed by centre and
  radius. The rings are only left out below a chart radius of 12 mm (FrogNotes: 25 mm), so a
  chart beside the editor on a tablet keeps them. The radially scaled parameters below the
  chart are not shown yet.
- **Transforms work on Γ** instead of Z, so open circuits (Γ = 1) need no special cases.
- **`Element` is `LumpedElement`** in `rf/`; `Element` clashes with Flutter.
- **`package:material_ui`** instead of `package:flutter/material.dart`, which is deprecated
  from Flutter 3.47 on. Code copied from FrogNotes needs its import changed.
- **Wires are routed automatically** (A* on the grid, `wire_router.dart`): only right angles,
  never through part bodies or past other terminals and junctions; wires of other nets are
  avoided, wires of the same net may share a path. Dots are computed from the drawn lines of
  each net. Wires store only their two ends, as in 4.4 with `points` left empty.
- **The wiring is tidied after every edit**: no loops within a net, junctions only where three
  or more wires meet, nothing dangling; connecting what is already connected does nothing.
- **Editing help** beyond the plan: insert a part into a wire (drop it on the wire, or select
  the wire and tap the palette), move wire ends with handles, disconnect a part, undo/redo
  (also Ctrl+Z / Ctrl+Y), Delete key.
- The single-stub test uses the stub's equivalent shunt C or L; stubs as elements come later.

Known gaps: circuits are not saved; labels can overlap neighbouring parts or wires; deleting
a series part leaves a gap instead of joining the wires; no l10n yet (English only).

## 6. Milestone 1 in detail

Goal: an empty app that builds and runs on Android and Linux, with CI, and a tested `rf/`
engine that later milestones build on. There is no chart and no editor yet.

### 6.1 Flutter project

- `flutter create` with the package name `hiquency` and the platforms Android and Linux. The
  other platforms are added in their own milestones (see 1).
- Dependencies: `flutter_riverpod`, plus `flutter_lints` for analysis. No other packages yet.
- The app starts with an empty shell: app bar, light and dark theme that follow the system,
  and a placeholder text where the editor and chart will go.

### 6.2 Folder structure

The folders from 4.1 are created at once, even if most are still empty, so that later
milestones only fill them:

```
lib/
  main.dart
  core/
  rf/
  features/
    circuit_editor/
    smith_chart/
    file_manager/
    tabs/
    settings/
test/
  rf/
```

`rf/` must not import Flutter. A test (or an analysis rule) checks this, so the engine stays
plain Dart.

### 6.3 CI

GitHub Actions on every push and pull request:

1. `dart format --set-exit-if-changed`
2. `flutter analyze`
3. `flutter test`
4. Build an Android debug APK and a Linux debug build, so that platform breakage shows up
   early.

### 6.4 `rf/` engine

| Part | Contents |
|---|---|
| Complex numbers | immutable `Complex` with +, −, ×, ÷, conjugate, magnitude, angle |
| Units | parse and format values with SI prefixes (`4.7n`, `2.2k`, `100`), in both directions |
| Elements | R, L, C and line, each with its impedance at a frequency f |
| Line length | λ, ° and mm, with conversion through f and the velocity factor, and the stored unit that stays fixed when f changes (see 2.2) |
| Transforms | series element, shunt element and line, as in 4.2 |
| Chain | apply a list of series/shunt/line elements from the load towards the input and return Z_in plus every intermediate point |
| Figures | Γ (magnitude and angle), SWR, return loss, mismatch loss for a complex Z_s, normalisation to Z_ref, impedance ↔ admittance |
| Sampling | points of one element's segment, from 0 to its value (64 steps by default), for drawing the paths later |

The chain takes a ready ordered list of elements. Deriving that list from a drawing is
milestone 3.

### 6.5 Tests

- Complex arithmetic and SI parsing/formatting, including invalid input and round trips.
- Single transforms against hand-calculated values: series L and C, shunt L and C, series and
  shunt R.
- Lines: λ/4 transformer (100 Ω load, 70.7 Ω line → 50 Ω), λ/2 line (load unchanged), shorted
  and open lines (pure reactance), and the unit conversions between λ, ° and mm.
- Known matching examples from textbooks: L-match, Pi and T networks, single-stub match. Each
  ends at the chart centre within a tolerance.
- Edge cases: a matched load (Γ = 0), a short and an open load (|Γ| = 1), and f = 0 or values
  of 0 that must be rejected cleanly.

### 6.6 Done when

- CI is green.
- The app starts on an Android device or emulator and on Linux.
- All `rf/` tests pass, and every public function in `rf/` is covered by at least one test.
