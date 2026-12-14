import 'package:material_ui/material_ui.dart';

/// Seed colour of the light and dark colour schemes.
const Color _seed = Color(0xFF1E6FB8);

/// The app: light and dark theme following the system, and the empty shell of milestone 1.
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

/// Placeholder for the editor and the Smith chart (milestones 2 and 4).
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Hiquency')),
      body: Center(
        child: Text(
          'Circuit editor and Smith chart will appear here.',
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
