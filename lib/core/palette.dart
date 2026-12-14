import 'package:material_ui/material_ui.dart';

/// Colours for components and their chart segments (PLAN 2.5): clearly different from each
/// other and readable on light and dark backgrounds.
const List<Color> componentPalette = [
  Color(0xFFE4572E), // vermilion
  Color(0xFF2E86DE), // blue
  Color(0xFF2BA84A), // green
  Color(0xFFD4A017), // amber
  Color(0xFF9B59B6), // purple
  Color(0xFF17A2B8), // teal
  Color(0xFFE84393), // pink
  Color(0xFF8D6E63), // brown
];

/// The automatic colour of the component with [index].
Color paletteColor(int index) => componentPalette[index % componentPalette.length];
