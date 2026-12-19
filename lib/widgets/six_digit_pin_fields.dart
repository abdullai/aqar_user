import 'package:flutter/material.dart';

import '../core/input/saudi_input_formatters.dart';

/// خانات الرمز على حقل واحد حتى يظهر الرقم فوراً دون نقل التركيز بين الخانات.
class SixDigitPinFields extends StatefulWidget {
  const SixDigitPinFields({
    super.key,
    required this.controller,
    required this.label,
    this.length = 6,
    this.enabled = true,
    this.autofocus = false,
    this.hideSystemKeyboard = false,
    this.onChanged,
    this.onCompleted,
    this.labelTextAlign = TextAlign.start,
  }) : assert(length > 0);

  final TextEditingController controller;
  final String label;
  final int length;
  final bool enabled;
  final bool autofocus;

  /// لوحة أرقام داخل الشاشة تتولى الإدخال، بلا لوحة النظام.
  final bool hideSystemKeyboard;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onCompleted;
  final TextAlign labelTextAlign;

  @override
  State<SixDigitPinFields> createState() => _SixDigitPinFieldsState();
}

class _SixDigitPinFieldsState extends State<SixDigitPinFields> {
  late final FocusNode _focus;
  bool _completedLatch = false;

  @override
  void initState() {
    super.initState();
    _focus = FocusNode();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.enabled) _focus.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(covariant SixDigitPinFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.autofocus && widget.autofocus && widget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.enabled) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    widget.onChanged?.call(value);
    final digits = arabicAndPersianDigitsToLatin(value)
        .replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= widget.length) {
      if (_completedLatch) return;
      _completedLatch = true;
      widget.onCompleted?.call();
    } else {
      _completedLatch = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.label,
          textAlign: widget.labelTextAlign,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 52,
          child: Stack(
            alignment: Alignment.center,
            children: [
              ListenableBuilder(
                listenable: Listenable.merge([widget.controller, _focus]),
                builder: (context, _) {
                  final digits = arabicAndPersianDigitsToLatin(
                    widget.controller.text,
                  ).replaceAll(RegExp(r'[^0-9]'), '');
                  final active = digits.length.clamp(0, widget.length - 1);
                  return Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: List.generate(widget.length, (index) {
                        final filled = index < digits.length;
                        final focused = _focus.hasFocus &&
                            index == active &&
                            digits.length < widget.length;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsetsDirectional.only(
                              end: index == widget.length - 1 ? 0 : 6,
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: focused
                                      ? scheme.primary
                                      : scheme.outline,
                                  width: focused ? 1.6 : 1,
                                ),
                              ),
                              child: SizedBox(
                                height: 52,
                                child: Center(
                                  child: filled
                                      ? Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: scheme.onSurface,
                                            shape: BoxShape.circle,
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  );
                },
              ),
              Positioned.fill(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  readOnly: widget.hideSystemKeyboard,
                  showCursor: false,
                  cursorWidth: 0,
                  autofocus:
                      widget.hideSystemKeyboard ? false : widget.autofocus,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  enableSuggestions: false,
                  autocorrect: false,
                  enableInteractiveSelection: false,
                  smartDashesType: SmartDashesType.disabled,
                  smartQuotesType: SmartQuotesType.disabled,
                  style: const TextStyle(
                    color: Colors.transparent,
                    height: 1,
                    fontSize: 16,
                  ),
                  cursorColor: Colors.transparent,
                  inputFormatters: [
                    LatinDigitsOnlyFormatter(maxLength: widget.length),
                  ],
                  onChanged: _onChanged,
                  contextMenuBuilder: (_, __) => const SizedBox.shrink(),
                  decoration: const InputDecoration(
                    counterText: '',
                    filled: false,
                    fillColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    isCollapsed: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
