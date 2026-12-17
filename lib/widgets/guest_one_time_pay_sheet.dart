import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';

import '../core/payment/payment_platform_detector.dart';
import '../core/utils/app_money.dart';
import '../services/guest_unlock_service.dart';
import '../services/payment_gateway_mock.dart';
import '../services/payment_service.dart';
import 'package:aqar_user/widgets/app_notice.dart';

/// دفع لمرة واحدة للضيف — يضبط [GuestUnlockService] عند النجاح.
Future<bool> showGuestOneTimePaySheet({
  required BuildContext context,
  required bool isAr,
  required String unlockKind,
  required double amountSar,
}) async {
  if (!PaymentService.allowMockGateway) {
    if (context.mounted) {
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            isAr
                ? 'بوابة الدفع غير مفعّلة حالياً. سجّل الدخول أو أنشئ حساباً للمتابعة.'
                : 'Payment is unavailable right now. Sign in or create an account to continue.',
          ),
        ),
      );
    }
    return false;
  }

  final ok = await showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      return _GuestPayBody(
        isAr: isAr,
        unlockKind: unlockKind,
        amountSar: amountSar,
      );
    },
  );
  return ok == true;
}

class _GuestPayBody extends StatefulWidget {
  const _GuestPayBody({
    required this.isAr,
    required this.unlockKind,
    required this.amountSar,
  });

  final bool isAr;
  final String unlockKind;
  final double amountSar;

  @override
  State<_GuestPayBody> createState() => _GuestPayBodyState();
}

class _GuestPayBodyState extends State<_GuestPayBody> {
  bool _busy = false;

  bool get _showApple {
    if (PaymentService.useMoyasarLiveFlow) {
      return PaymentPlatformDetector.supportsApplePay();
    }
    // أظهر Apple Pay على iOS/Safari فقط.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) return true;
    return kIsWeb && PaymentPlatformDetector.browser == BrowserType.safari;
  }

  bool get _showMada => true;

  bool get _showCard => true;

  Future<void> _finish(bool success) async {
    if (!success) {
      if (mounted) {
        AppNotice.offer(context, 
          SnackBar(
            content: Text(
              widget.isAr
                  ? 'تعذّر إتمام الدفع. حاول مرة أخرى.'
                  : 'Payment could not be completed. Please try again.',
            ),
          ),
        );
      }
      return;
    }
    await GuestUnlockService.markPaid(kind: widget.unlockKind);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _payWallet(String kind) async {
    if (_busy) return;
    if (!PaymentService.allowMockGateway) {
      await _finish(false);
      return;
    }
    setState(() => _busy = true);
    final ok = PaymentGatewayMock.mockWalletPay(walletKind: kind);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    setState(() => _busy = false);
    await _finish(ok);
  }

  Future<void> _payCard() async {
    if (_busy) return;
    if (!PaymentService.allowMockGateway) {
      await _finish(false);
      return;
    }
    setState(() => _busy = true);
    final token = PaymentGatewayMock.issueCardToken(
      cardBin: '424242',
      lastFour: '4242',
      expiryMonth: 12,
      expiryYear: DateTime.now().year + 3,
    );
    final ok = PaymentGatewayMock.mockProcessPayment(
      cardToken: token,
      amountKey:
          'guest_ot_${widget.unlockKind}_${widget.amountSar.toStringAsFixed(0)}',
    );
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    setState(() => _busy = false);
    await _finish(ok);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final amountStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
        );
    Widget paymentLabel(String label, Color color) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: amountStyle?.copyWith(color: color)),
            const SizedBox(width: 8),
            AppMoneyLine(
              amount: widget.amountSar,
              currencyCode: 'SAR',
              isAr: widget.isAr,
              maxFractionDigits:
                  widget.amountSar == widget.amountSar.roundToDouble() ? 0 : 2,
              style: amountStyle?.copyWith(color: color),
              symbolColor: color,
            ),
          ],
        );
    final title = widget.isAr ? 'دفع لمرة واحدة' : 'One-time payment';
    final sub = widget.isAr
        ? 'تجربة محلية على هذا الجهاز حتى تفعيل بوابة الدفع المعتمدة في المملكة.'
        : 'Local trial on this device until the licensed Saudi payment gateway is activated.';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              sub,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(widget.isAr ? 'المبلغ المستحق' : 'Amount due'),
                AppMoneyLine(
                  amount: widget.amountSar,
                  currencyCode: 'SAR',
                  isAr: widget.isAr,
                  maxFractionDigits:
                      widget.amountSar == widget.amountSar.roundToDouble()
                          ? 0
                          : 2,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: cs.primary,
                      ),
                  symbolColor: cs.primary,
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (_busy)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              )
            else ...[
              if (_showApple) ...[
                FilledButton.icon(
                  onPressed: () => _payWallet('apple_pay'),
                  icon: Icon(appGlyph(Icons.apple_rounded)),
                  label: paymentLabel('Apple Pay', cs.onPrimary),
                ),
                const SizedBox(height: 10),
              ],
              if (_showMada) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF006C35),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _payWallet('mada'),
                  icon: const Icon(Icons.credit_card_rounded),
                  label:
                      paymentLabel(widget.isAr ? 'مدى' : 'mada', Colors.white),
                ),
                const SizedBox(height: 10),
              ],
              if (_showCard)
                OutlinedButton.icon(
                  onPressed: _payCard,
                  icon: Icon(appGlyph(Icons.payment_rounded)),
                  label: paymentLabel(
                    widget.isAr ? 'بطاقة مدى أو ائتمان' : 'mada or credit card',
                    cs.primary,
                  ),
                ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context, false),
              child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
