import 'package:flutter/material.dart';

import 'aqar_text_field.dart';
import 'saudi_riyal_symbol_icon.dart';

/// تفاصيل العقار: بعد «المبلغ المحدد» يظهر رمز الريال بدل كلمة «ريال».
class SmartBudgetDetailsField extends StatefulWidget {
  const SmartBudgetDetailsField({
    super.key,
    required this.controller,
    required this.isAr,
    required this.decoration,
    this.enabled = true,
    this.minLines = 3,
    this.maxLines = 8,
  });

  final TextEditingController controller;
  final bool isAr;
  final InputDecoration decoration;
  final bool enabled;
  final int minLines;
  final int maxLines;

  @override
  State<SmartBudgetDetailsField> createState() => _SmartBudgetDetailsFieldState();
}

class _SmartBudgetDetailsFieldState extends State<SmartBudgetDetailsField> {
  final FocusNode _focus = FocusNode();
  bool _editing = false;

  static final RegExp _budget = RegExp(
    r'(المبلغ المحدد:\s*|Budget:\s*)([0-9][0-9,.\s+\-]*)(?:\s*(?:ريال|SAR|ر\.س|﷼|[\uFDFC\u20C1]))?',
  );

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    widget.controller.addListener(_onText);
  }

  void _onFocus() {
    if (!mounted) return;
    if (!_focus.hasFocus && _editing) {
      setState(() => _editing = false);
    }
  }

  void _onText() {
    if (mounted && !_editing) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  bool get _showSymbol {
    if (_editing) return false;
    return _budget.hasMatch(widget.controller.text);
  }

  double _symbolSize(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final base = Theme.of(context).textTheme.bodyLarge?.fontSize ?? 15;
    final scale = width < 380
        ? 0.70
        : width < 720
            ? 0.80
            : 0.88;
    return (base * scale).clamp(11.0, 16.0);
  }

  void _beginEdit() {
    if (!widget.enabled) return;
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  Widget _marked(BuildContext context, TextStyle style, double symbol) {
    final text = widget.controller.text;
    final color = style.color ?? Theme.of(context).colorScheme.onSurface;
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _budget.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(TextSpan(text: '${match.group(1)}${match.group(2)}'));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 3),
            child: widget.isAr
                ? SaudiRiyalSymbolIcon(size: symbol, color: color)
                : Text(
                    'SAR',
                    style: style.copyWith(
                      fontSize: symbol * 0.78,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return Text.rich(
      TextSpan(style: style, children: spans),
      textAlign: TextAlign.start,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = (theme.textTheme.bodyLarge ?? const TextStyle(fontSize: 15))
        .copyWith(height: 1.35, color: theme.colorScheme.onSurface);
    final symbol = _symbolSize(context);
    final show = _showSymbol;

    return InputDecorator(
      isFocused: _editing && _focus.hasFocus,
      isEmpty: widget.controller.text.isEmpty,
      decoration: widget.decoration,
      child: show
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _beginEdit,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: widget.minLines * 22),
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: _marked(context, style, symbol),
                ),
              ),
            )
          : AqarTextField(
              controller: widget.controller,
              focusNode: _focus,
              enabled: widget.enabled,
              minLines: widget.minLines,
              maxLines: widget.maxLines,
              style: style,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
    );
  }
}
