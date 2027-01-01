import 'package:flutter/material.dart';

import '../core/gestures/app_keyboard_popups.dart';
import '../services/individual_market_offer_service.dart';

/// نافذة منبثقة قبل تحويل المستخدم لصفحة الاشتراكات (عروض السوق).
Future<bool> showMarketOfferPaywallDialog({
  required BuildContext context,
  required bool isAr,
  required IndividualMarketOfferAllowance allowance,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      return AlertDialog(
        icon: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(
            Icons.handshake_outlined,
            color: cs.onPrimaryContainer,
            size: 28,
          ),
        ),
        iconPadding: const EdgeInsets.only(top: 24, bottom: 12),
        title: Text(
          isAr ? 'أكملها باشتراك مناسب' : 'Choose a plan to continue',
          textAlign: TextAlign.center,
          style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
        ),
        content: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isAr
                      ? 'لإرسال عرضك على هذا الطلب، يلزم وجود حصة متاحة ضمن باقة فعّالة أو رصيد لمرة واحدة.'
                      : 'To send an offer on this request, you need available quota from an active plan or a one-time credit.',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        height: 1.5,
                        color: cs.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _periodChip(ctx, isAr ? 'شهري' : 'Monthly'),
                    _periodChip(ctx, isAr ? 'سنوي' : 'Yearly'),
                    _periodChip(
                      ctx,
                      isAr ? 'مرة واحدة' : 'One-time',
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAr ? 'حالتك الآن' : 'Your current status',
                        style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: cs.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isAr
                            ? allowance.shortStatusAr()
                            : allowance.shortStatusEn(),
                        style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isAr
                      ? 'ستظهر لك الباقات المتاحة لنوع حسابك وأسعارها قبل الدفع. إتمام العرض لا يضمن قبول الطلب؛ القرار لصاحب الطلب.'
                      : 'You’ll see plans and prices available for your account before paying. Sending an offer does not guarantee acceptance; the requester chooses.',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        height: 1.45,
                        color: cs.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isAr ? 'لاحقاً' : 'Later'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.subscriptions_outlined),
            label: Text(
              isAr ? 'عرض الباقات المناسبة' : 'View eligible plans',
            ),
          ),
        ],
      );
    },
  );
  return result == true;
}

Widget _periodChip(BuildContext context, String label) {
  final cs = Theme.of(context).colorScheme;
  return DecoratedBox(
    decoration: BoxDecoration(
      color: cs.primaryContainer,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: cs.onPrimaryContainer,
              fontWeight: FontWeight.w800,
            ),
      ),
    ),
  );
}
