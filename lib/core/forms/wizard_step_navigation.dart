import 'package:flutter/material.dart';

/// تنقّل معالجات متعددة الخطوات: إغلاق لوحة المفاتيح + العودة لأعلى الخطوة الجديدة.
abstract final class WizardStepNavigation {
  static int _ticket = 0;

  /// قفزة واحدة إلى أعلى الخطوة. الطلبات المتتالية تلغي السابقة حتى لا يتراكم
  /// التحريك ويعلّق النموذج عند الضغط المتكرر على السابق/التالي.
  static void scrollToTop(ScrollController controller) {
    FocusManager.instance.primaryFocus?.unfocus();
    final ticket = ++_ticket;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ticket != _ticket) return;
      if (!controller.hasClients) return;
      try {
        final pos = controller.position;
        if (!pos.hasPixels || !pos.hasContentDimensions) return;
        final target = pos.minScrollExtent;
        if ((pos.pixels - target).abs() < 1) return;
        pos.jumpTo(target);
      } catch (_) {}
    });
  }
}
