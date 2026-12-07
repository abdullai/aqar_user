import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/input/input_normalizers.dart';
import 'aqar_text_field.dart';

/// عدد صحيح: حقل إدخال فقط (عربي/فارسي → لاتيني فوراً) بلا قائمة منسدلة.
class SmartCountField extends StatefulWidget {
  const SmartCountField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.isAr,
    this.enabled = true,
    this.min = 0,
    this.maxPreset = 12,
    this.allowClear = false,
    this.errorText,
  });

  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;
  final bool isAr;
  final bool enabled;
  final int min;
  final int maxPreset;
  final bool allowClear;
  final String? errorText;

  @override
  State<SmartCountField> createState() => _SmartCountFieldState();
}

class _SmartCountFieldState extends State<SmartCountField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: widget.value == null ? '' : '${widget.value}',
    );
    _focus = FocusNode()..addListener(_onFocus);
  }

  @override
  void didUpdateWidget(covariant SmartCountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && !_focus.hasFocus) {
      final next = widget.value == null ? '' : '${widget.value}';
      if (_ctrl.text != next) _ctrl.text = next;
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (!_focus.hasFocus) _commitText(_ctrl.text);
  }

  void _commitText(String raw) {
    final d = digitsOnly(raw);
    if (d.isEmpty) {
      if (widget.allowClear) widget.onChanged(null);
      return;
    }
    final n = int.tryParse(d);
    if (n == null || n < widget.min) return;
    widget.onChanged(n);
    final latin = '$n';
    if (_ctrl.text != latin) {
      _ctrl.value = TextEditingValue(
        text: latin,
        selection: TextSelection.collapsed(offset: latin.length),
      );
    }
  }

  void _onChanged(String raw) {
    final latin = normalizeAsciiDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
    if (latin != raw) {
      _ctrl.value = TextEditingValue(
        text: latin,
        selection: TextSelection.collapsed(offset: latin.length),
      );
    }
    if (latin.isEmpty) {
      if (widget.allowClear) widget.onChanged(null);
      return;
    }
    final n = int.tryParse(latin);
    if (n != null && n >= widget.min) widget.onChanged(n);
  }

  @override
  Widget build(BuildContext context) {
    return AqarTextField(
      controller: _ctrl,
      focusNode: _focus,
      enabled: widget.enabled,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]')),
      ],
      decoration: InputDecoration(
        labelText: widget.label,
        border: const OutlineInputBorder(),
        enabled: widget.enabled,
        errorText: widget.errorText,
      ),
      onChanged: widget.enabled ? _onChanged : null,
      onSubmitted: widget.enabled ? _commitText : null,
    );
  }
}
