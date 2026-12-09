import 'package:flutter/material.dart';

import '../core/gestures/app_keyboard_popups.dart';
import '../services/fast_login_service.dart';

/// يسأل عند دخول حساب مختلف: الإبقاء على قفل الجهاز السابق أو حذفه.
/// يعيد true إذا بقي القفل للحساب السابق.
Future<bool> settleForeignDeviceLock(
  BuildContext context, {
  required bool isAr,
  required String uid,
}) async {
  final offer = await FastLoginService.foreignLockOffer(uid);
  if (offer == null || !context.mounted) {
    await FastLoginService.dropStagedLockSession();
    return false;
  }
  final keep = await showForeignLockKeepDialog(
    context,
    isAr: isAr,
    pin: offer.pin,
    face: offer.face,
    fingerprint: offer.fingerprint,
  );
  if (keep != false) {
    await FastLoginService.retainForeignDeviceLock();
    return true;
  }
  await FastLoginService.discardForeignDeviceLock();
  return false;
}

Future<bool?> showForeignLockKeepDialog(
  BuildContext context, {
  required bool isAr,
  required bool pin,
  required bool face,
  required bool fingerprint,
}) {
  final kinds = <String>[
    if (pin) isAr ? 'الدخول السريع' : 'quick sign-in',
    if (face) isAr ? 'بصمة الوجه' : 'Face ID',
    if (fingerprint) isAr ? 'بصمة الإصبع' : 'fingerprint',
  ];
  final listed = kinds.join(isAr ? ' و' : ' and ');
  return showAppDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return AlertDialog(
        title: Text(
          isAr ? 'الاحتفاظ ببيانات الدخول السابقة؟' : 'Keep previous sign-in?',
        ),
        content: Text(
          isAr
              ? 'هذا الجهاز فيه $listed لحساب آخر. نعم يبقيها ويمكن الرجوع إليها من طريقة الدخول، وهي لا تفتح جلسة هذا الحساب. لا يحذفها من خيارات الدخول.'
              : 'This device has $listed for another account. Yes keeps it under Sign-in method for that account, and it does not open this account. No removes it from sign-in options.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isAr ? 'لا' : 'No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isAr ? 'نعم' : 'Yes'),
          ),
        ],
      );
    },
  );
}
