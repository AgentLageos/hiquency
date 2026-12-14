import 'package:material_ui/material_ui.dart';

import '../../rf/units.dart';

/// A text field for a value with SI prefixes (`4.7n`, `2.2k`). The value is taken on submit
/// and when the field loses focus; invalid input shows an error and keeps the old value.
class SiField extends StatefulWidget {
  const SiField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.unit = '',
    this.validator,
    this.significantDigits = 4,
    this.format,
  });

  final String label;
  final double value;
  final String unit;
  final ValueChanged<double> onChanged;

  /// Returns an error text for a parsed value, or null if it is fine.
  final String? Function(double value)? validator;
  final int significantDigits;

  /// Formats the value for the field; default SI with [significantDigits].
  final String Function(double value)? format;

  @override
  State<SiField> createState() => _SiFieldState();
}

class _SiFieldState extends State<SiField> {
  late final TextEditingController _controller = TextEditingController(text: _text(widget.value));
  final FocusNode _focus = FocusNode();
  String? _error;

  String _text(double value) =>
      widget.format?.call(value) ?? formatSi(value, significantDigits: widget.significantDigits);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(SiField old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !_focus.hasFocus) {
      _controller.text = _text(widget.value);
      _error = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final value = parseSi(_controller.text, unit: widget.unit);
    final error = value == null ? 'Not a number' : widget.validator?.call(value);
    setState(() => _error = error);
    if (error == null && value != widget.value) widget.onChanged(value!);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focus,
      decoration: InputDecoration(
        labelText: widget.label,
        suffixText: widget.unit.isEmpty ? null : widget.unit,
        errorText: _error,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      onSubmitted: (_) => _commit(),
    );
  }
}

/// Validator for values that must be > 0.
String? positive(double value) => value > 0 ? null : 'Must be > 0';
