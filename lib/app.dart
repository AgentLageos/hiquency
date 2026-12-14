import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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

/// Milestone 2: the Smith chart with a fixed test circuit and its input panel. The editor
/// joins in milestone 4.
/// From this width on, the input panel sits beside the chart.
const double wideLayoutWidth = 900;

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(chartSettingsProvider);
    final notifier = ref.read(chartSettingsProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hiquency'),
        actions: [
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
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Wide: the panel beside the chart; narrow: over its corner (PLAN 2.7 comes later).
          if (constraints.maxWidth >= wideLayoutWidth) {
            return const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 300,
                  child: SingleChildScrollView(padding: EdgeInsets.all(8), child: InputPanel()),
                ),
                Expanded(child: SmithChartView()),
              ],
            );
          }
          return const Stack(
            children: [
              Positioned.fill(child: SmithChartView()),
              Positioned(left: 8, top: 8, child: SizedBox(width: 260, child: InputPanel())),
            ],
          );
        },
      ),
    );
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
