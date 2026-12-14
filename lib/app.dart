import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'features/circuit_editor/circuit_editor_view.dart';
import 'features/circuit_editor/circuit_notifier.dart';
import 'features/circuit_editor/inspector.dart';
import 'features/settings/chart_settings.dart';
import 'features/smith_chart/input_panel.dart';
import 'features/smith_chart/smith_chart_view.dart';
import 'rf/units.dart';

/// Seed colour of the light and dark colour schemes.
const Color _seed = Color(0xFF1E6FB8);

/// The app: light and dark theme following the system.
class HiquencyApp extends StatelessWidget {
  const HiquencyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hiquency',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: _seed)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark),
      ),
      themeMode: ThemeMode.system,
      home: const HomeShell(),
    );
  }
}

/// From this width on, details, editor and chart sit side by side.
const double wideLayoutWidth = 900;

/// The editor, the Smith chart and the details (inspector and input figures). Wide screens
/// show all three side by side; narrow ones one at a time in tabs.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(chartSettingsProvider);
    final notifier = ref.read(chartSettingsProvider.notifier);
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    final history = ref.watch(historyProvider);
    final circuit = ref.read(circuitProvider.notifier);
    final actions = [
      IconButton(
        key: const Key('undo'),
        tooltip: 'Undo (Ctrl+Z)',
        icon: const Icon(Icons.undo),
        onPressed: history.canUndo ? circuit.undo : null,
      ),
      IconButton(
        key: const Key('redo'),
        tooltip: 'Redo (Ctrl+Y)',
        icon: const Icon(Icons.redo),
        onPressed: history.canRedo ? circuit.redo : null,
      ),
      const SizedBox(width: 8),
      TextButton(
        key: const Key('zRefButton'),
        onPressed: () => _editZRef(context, ref),
        child: Text('Z₀ = ${formatSi(settings.zRef, unit: 'Ω')}'),
      ),
      const SizedBox(width: 8),
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('Z'), tooltip: 'Impedance chart'),
          ButtonSegment(value: true, label: Text('Y'), tooltip: 'Admittance chart'),
        ],
        selected: {settings.inverted},
        showSelectedIcon: false,
        onSelectionChanged: (s) => notifier.setInverted(s.first),
      ),
      const SizedBox(width: 12),
    ];
    const details = SingleChildScrollView(
      padding: EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Inspector(), SizedBox(height: 8), InputPanel()],
      ),
    );

    Widget withShortcuts(Widget child) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): circuit.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true): circuit.redo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): circuit.redo,
        const SingleActivator(LogicalKeyboardKey.delete): () => _deleteSelection(ref),
        const SingleActivator(LogicalKeyboardKey.backspace): () => _deleteSelection(ref),
      },
      child: Focus(autofocus: true, child: child),
    );

    if (wide) {
      return withShortcuts(
        Scaffold(
          appBar: AppBar(title: const Text('Hiquency'), actions: actions),
          body: const Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 300, child: details),
              VerticalDivider(width: 1),
              Expanded(child: CircuitEditorView()),
              VerticalDivider(width: 1),
              Expanded(child: SmithChartView()),
            ],
          ),
        ),
      );
    }
    return withShortcuts(
      DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Hiquency'),
            actions: actions,
            bottom: const TabBar(
              tabs: [
                Tab(text: 'Editor'),
                Tab(text: 'Chart'),
                Tab(text: 'Details'),
              ],
            ),
          ),
          body: const TabBarView(
            physics: NeverScrollableScrollPhysics(),
            children: [CircuitEditorView(), SmithChartView(), details],
          ),
        ),
      ),
    );
  }

  /// Deletes the selected part, junction or wire.
  static void _deleteSelection(WidgetRef ref) {
    final id = ref.read(selectionProvider);
    if (id == null) return;
    ref.read(circuitProvider.notifier).delete(id);
    ref.read(selectionProvider.notifier).select(null);
  }

  Future<void> _editZRef(BuildContext context, WidgetRef ref) async {
    final value = await showDialog<double>(
      context: context,
      builder: (context) => ZRefDialog(initial: ref.read(chartSettingsProvider).zRef),
    );
    if (value != null) ref.read(chartSettingsProvider.notifier).setZRef(value);
  }
}

/// Asks for the reference resistance, with SI prefixes (`75`, `1k`).
class ZRefDialog extends StatefulWidget {
  const ZRefDialog({super.key, required this.initial});

  final double initial;

  @override
  State<ZRefDialog> createState() => _ZRefDialogState();
}

class _ZRefDialogState extends State<ZRefDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: formatSi(widget.initial, significantDigits: 6),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = parseSi(_controller.text, unit: 'Ω');
    if (value == null || value <= 0) {
      setState(() => _error = 'Enter a resistance > 0, e.g. 50 or 1k');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reference resistance'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(suffixText: 'Ω', errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('OK')),
      ],
    );
  }
}
