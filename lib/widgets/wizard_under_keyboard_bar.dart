import 'package:flutter/material.dart';

import '../core/gestures/app_keyboard_inset.dart';

/// شريط السابق / التالي / النشر يثبت أسفل الشاشة.
/// لوحة اللمس تغطيه، ولا يُرفع فوقها. اللمسات تُهمل ما دامت اللوحة مفتوحة
/// حتى لا يُضغط زر مختفٍ خلفها.
class WizardUnderKeyboardBar extends StatelessWidget {
  const WizardUnderKeyboardBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final covered = AppKeyboardInset.rawInsetOf(context) > 48;
    return IgnorePointer(
      ignoring: covered,
      child: child,
    );
  }
}
