import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:flutter/material.dart';
import 'package:aqar_user/core/platform/viewport_scroll_policy.dart';
import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';

import '../../core/navigation/payment_overlay_route.dart';
import '../../l10n/app_localizations.dart';
import '../../services/payment_card_manager.dart';
import '../../core/payment/payment_account_guard.dart';
import '../../services/development_payment_settings.dart';
import '../../services/payment_service.dart';
import '../../widgets/app_shimmer.dart';
import '../../widgets/aqar_primary_scroll_scope.dart';
import 'add_payment_card_screen.dart';
import 'package:aqar_user/widgets/app_notice.dart';

/// إدارة البطاقات المحفوظة — إضافة، تعديل، حذف، افتراضية.
class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({super.key, required this.lang});

  final String lang;

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen>
    with PaymentAccountGuard<PaymentMethodsScreen> {
  final _cardManager = PaymentCardManager();
  int _loadGeneration = 0;
  bool _loading = true;
  List<Map<String, dynamic>> _cards = [];

  bool get _isAr => widget.lang.toLowerCase() != 'en';

  bool get _canAddCard => _cards.length < PaymentService.maxSavedCards;

  @override
  void initState() {
    super.initState();
    if (!PaymentService.useMoyasarLiveFlow || PaymentService.isMoyasarTestMode) {
      DevelopmentPaymentSettings.instance.addListener(_refreshTestCards);
    }
    _load();
  }

  void _refreshTestCards() {
    if (!paymentAccountActive) return;
    if (PaymentService.testCardsVisible) {
      _load();
    } else {
      _loadGeneration++;
      setState(() {
        _loading = false;
        _cards = [];
      });
    }
  }

  @override
  void dispose() {
    DevelopmentPaymentSettings.instance.removeListener(_refreshTestCards);
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && _cards.isEmpty) setState(() => _loading = true);
    final generation = ++_loadGeneration;
    final c = await _cardManager.getSavedCards();
    if (!mounted || !paymentAccountActive || generation != _loadGeneration) return;
    setState(() {
      _cards = c;
      _loading = false;
    });
  }

  Future<void> _openAddCard() async {
    if (!_canAddCard) {
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            _isAr
                ? 'الحد الأقصى ${PaymentService.maxSavedCards} بطاقات — احذف بطاقة لإضافة أخرى.'
                : 'Maximum ${PaymentService.maxSavedCards} cards — delete one to add another.',
          ),
        ),
      );
      return;
    }
    final ok = await PaymentOverlay.push<bool>(
      context,
      name: '/subscriptions/add-card',
      page: AddPaymentCardScreen(lang: widget.lang),
    );
    if (ok == true) {
      await _load(silent: true);
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            _isAr
                ? 'تمت إضافة البطاقة وحفظها بنجاح.'
                : 'Card added successfully.',
          ),
        ),
      );
    }
  }

  static const _replaceCardMarker = '\u0000replace';

  // بيانات البطاقة مشفّرة لدى ميسر، فالتحديث = إضافة البطاقة الجديدة ثم إزالة القديمة.
  Future<void> _replaceCard(String oldId) async {
    final before = await _cardManager.getSavedCards();
    if (!mounted) return;
    final ok = await PaymentOverlay.push<bool>(
      context,
      name: '/subscriptions/add-card',
      page: AddPaymentCardScreen(lang: widget.lang),
    );
    if (ok != true || !mounted) return;
    final after = await _cardManager.getSavedCards();
    final beforeIds = before.map((c) => '${c['id']}').toSet();
    final added = after.any((c) => !beforeIds.contains('${c['id']}'));
    if (added) await _cardManager.deleteCard(oldId);
    if (mounted) {
      await _load();
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            _isAr ? 'تم تحديث البطاقة بنجاح.' : 'Card updated successfully.',
          ),
        ),
      );
    }
  }

  Future<void> _editLabel(String id, String? current) async {
    final controller = TextEditingController(text: current ?? '');
    final label = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isAr ? 'تعديل البطاقة' : 'Edit card'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AqarTextField(
              controller: controller,
              maxLength: 40,
              decoration: InputDecoration(
                labelText: _isAr ? 'اسم البطاقة' : 'Card name',
                hintText: _isAr ? 'مثال: بطاقة العمل' : 'e.g. Work card',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.autorenew),
              label: Text(
                _isAr
                    ? 'تحديث بيانات البطاقة (منتهية أو جديدة)'
                    : 'Update card details (expired or new)',
              ),
              onPressed: () => Navigator.pop(ctx, _replaceCardMarker),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(_isAr ? 'حفظ' : 'Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (label == null || !mounted) return;
    if (label == _replaceCardMarker) {
      await _replaceCard(id);
      return;
    }
    final res = await _cardManager.updateCardLabel(id, label);
    if (!mounted) return;
    AppNotice.offer(context, 
      SnackBar(
        content: Text(
          res['ok'] == true
              ? (_isAr ? 'تم التحديث' : 'Updated')
              : PaymentService.userFacingError(res['error'], isAr: _isAr),
        ),
      ),
    );
    await _load();
  }

  Future<void> _setDefault(String id) async {
    final res = await _cardManager.setDefaultCard(id);
    if (!mounted) return;
    AppNotice.offer(context, 
      SnackBar(
        content: Text(
          res['ok'] == true
              ? (_isAr ? 'تم التعيين كمفضّلة' : 'Set as preferred')
              : res['error'] == 'card_expired'
                  ? (_isAr
                      ? 'لا يمكن تعيين بطاقة منتهية'
                      : 'Cannot prefer an expired card')
                  : PaymentService.userFacingError(res['error'], isAr: _isAr),
        ),
      ),
    );
    if (res['ok'] == true) await _load();
  }

  Future<void> _deleteCard(String id) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isAr ? 'حذف البطاقة؟' : 'Delete card?'),
        content: Text(
          _isAr
              ? 'سيُحذف السجل نهائياً من حسابك.'
              : 'This card will be permanently removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_isAr ? 'حذف' : 'Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final res = await _cardManager.deleteCard(id);
    if (!mounted) return;
    AppNotice.offer(context, 
      SnackBar(
        content: Text(
          res['ok'] == true
              ? AppLocalizations.of(context)!.subscriptionsCardDeleted
              : PaymentService.userFacingError(res['error'], isAr: _isAr),
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!paymentAccountActive) return accountChangedView(_isAr);
    final t = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    if ((PaymentService.isMoyasarTestMode || !PaymentService.useMoyasarLiveFlow) &&
        !PaymentService.testCardsVisible) {
      return Center(child: Text(t.developmentPaymentDisabled));
    }

    if (_loading) {
      return const CartRowSkeletonList(count: 4, topPadding: 12);
    }

    return AqarPrimaryScrollScope(
      child: RefreshIndicator(
      notificationPredicate: ViewportScrollPolicy.deliberatePull,
        onRefresh: _load,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _isAr
                  ? 'بطاقات الدفع (${_cards.length}/${PaymentService.maxSavedCards})'
                  : 'Payment cards (${_cards.length}/${PaymentService.maxSavedCards})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            if (_cards.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.credit_card_off_outlined,
                      size: 48,
                      color: cs.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _isAr ? 'لا توجد بطاقات محفوظة' : 'No saved cards',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isAr
                          ? 'أضف بطاقة بنكية أو محفظة للدفع السريع'
                          : 'Add a bank card or wallet for faster checkout',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: cs.outline,
                          ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ..._cards.map((c) {
              final id = '${c['id']}';
              final scheme = '${c['card_scheme'] ?? ''}'.toUpperCase();
              final last = '${c['last_four'] ?? ''}';
              final em = int.tryParse('${c['expiry_month']}') ?? 0;
              final ey = int.tryParse('${c['expiry_year']}') ?? 0;
              final exp =
                  '${em.toString().padLeft(2, '0')}/${ey.toString().length > 2 ? ey.toString().substring(2) : ey}';
              final expired = c['is_expired'] == true;
              final isDefault = c['is_default'] == true;
              final label = c['label']?.toString().trim() ?? '';

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isDefault ? cs.primary : Colors.transparent,
                    width: isDefault ? 2 : 0,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            scheme == 'MADA'
                                ? Icons.payments_outlined
                                : Icons.credit_card,
                            color: expired ? cs.error : cs.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label.isNotEmpty
                                      ? label
                                      : '$scheme •••• $last',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${_isAr ? 'تنتهي' : 'Expires'}: $exp',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: expired
                                        ? cs.error
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isDefault)
                            Chip(
                              label: Text(_isAr ? 'مفضّلة' : 'Preferred'),
                              visualDensity: VisualDensity.compact,
                            ),
                          if (expired)
                            Chip(
                              label: Text(_isAr ? 'منتهية' : 'Expired'),
                              backgroundColor: cs.errorContainer,
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            tooltip: _isAr ? 'تعديل الاسم' : 'Edit label',
                            onPressed: () => _editLabel(id, label),
                          ),
                          if (!isDefault && !expired)
                            IconButton(
                              icon: const Icon(Icons.star_outline, size: 20),
                              tooltip:
                                  _isAr ? 'تعيين كمفضّلة' : 'Set preferred',
                              onPressed: () => _setDefault(id),
                            ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: cs.error,
                            ),
                            tooltip: t.subscriptionsDelete,
                            onPressed: () => _deleteCard(id),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _canAddCard ? _openAddCard : null,
              icon: Icon(appGlyph(Icons.add_card_outlined)),
              label: Text(
                _isAr
                    ? 'إضافة بطاقة أو طريقة دفع'
                    : 'Add card or payment method',
              ),
            ),
            if (!_canAddCard)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _isAr
                      ? 'وصلت للحد الأقصى (${PaymentService.maxSavedCards} بطاقات). احذف بطاقة لإضافة أخرى.'
                      : 'Card limit reached (${PaymentService.maxSavedCards}). Delete a card to add another.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
