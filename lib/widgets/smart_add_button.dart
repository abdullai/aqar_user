import 'dart:async';

import 'package:flutter/material.dart';

/// زر «إضافة» العائم: يعرّف بنفسه عند الدخول ثم ينطوي إلى «+»، ويلتصق بالحافة
/// أثناء التمرير حتى لا يغطي البطاقات.
class SmartAddButton extends StatefulWidget {
  const SmartAddButton({
    super.key,
    required this.isAr,
    required this.onPressed,
    required this.peekToken,
    this.wide = false,
    this.tucked = false,
    this.badgeCount = 0,
  });

  final bool isAr;
  final VoidCallback onPressed;

  /// كل تغيّر (دخول الرئيسية أو تحديثها) يعيد إظهار العنوان.
  final Object peekToken;

  /// الشاشات العريضة فيها متسع: يبقى العنوان ظاهراً.
  final bool wide;
  final bool tucked;
  final int badgeCount;

  static const Duration peek = Duration(milliseconds: 3500);

  @override
  State<SmartAddButton> createState() => _SmartAddButtonState();
}

class _SmartAddButtonState extends State<SmartAddButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  Timer? _collapse;
  bool _expanded = true;

  @override
  void initState() {
    super.initState();
    _introduce();
  }

  @override
  void didUpdateWidget(SmartAddButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peekToken != widget.peekToken) _introduce();
  }

  void _introduce() {
    _collapse?.cancel();
    _expanded = true;
    _ring.forward(from: 0);
    _collapse = Timer(SmartAddButton.peek, () {
      if (mounted) setState(() => _expanded = false);
    });
  }

  @override
  void dispose() {
    _collapse?.cancel();
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final expanded = !widget.tucked && (widget.wide || _expanded);
    const radius = BorderRadius.all(Radius.circular(999));
    final label = widget.isAr ? 'إضافة' : 'Add';
    const motion = Duration(milliseconds: 180);

    Widget icon = const Icon(Icons.add_rounded, size: 28);
    if (widget.badgeCount > 0) {
      icon = Badge(
        backgroundColor: cs.error,
        textColor: cs.onError,
        label: Text(widget.badgeCount > 99 ? '99+' : '${widget.badgeCount}'),
        child: icon,
      );
    }

    return Semantics(
      button: true,
      label: widget.isAr ? 'إضافة إعلان أو طلب' : 'Add listing or request',
      child: AnimatedSlide(
        duration: motion,
        curve: Curves.easeOutCubic,
        offset: widget.tucked ? Offset(rtl ? -0.45 : 0.45, 0) : Offset.zero,
        child: AnimatedOpacity(
          duration: motion,
          opacity: widget.tucked ? 0.65 : 1,
          child: AnimatedBuilder(
            animation: _ring,
            builder: (context, child) {
              final t = _ring.value;
              return DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: [
                    if (t > 0 && t < 1)
                      BoxShadow(
                        color: cs.primary.withValues(alpha: 0.45 * (1 - t)),
                        spreadRadius: 14 * t,
                      ),
                    BoxShadow(
                      color: cs.shadow.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: child,
              );
            },
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                    colors: [
                      cs.primary,
                      Color.lerp(cs.primary, cs.tertiary, 0.55)!,
                    ],
                  ),
                ),
                child: InkWell(
                  onTap: widget.onPressed,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 56, minHeight: 56),
                    child: IconTheme(
                      data: IconThemeData(color: cs.onPrimary),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            icon,
                            AnimatedSize(
                              duration: motion,
                              curve: Curves.easeOutCubic,
                              child: expanded
                                  ? Padding(
                                      padding:
                                          const EdgeInsetsDirectional.only(
                                        start: 6,
                                        end: 4,
                                      ),
                                      child: Text(
                                        label,
                                        style: TextStyle(
                                          color: cs.onPrimary,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 15,
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
