import 'package:aqar_user/core/icons/app_glyph.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:aqar_user/core/platform/viewport_scroll_policy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/branding/app_branding.dart';
import '../../core/gestures/app_keyboard_popups.dart';
import '../../core/navigation/payment_overlay_route.dart';
import '../../core/payment/checkout_journey.dart';
import '../../core/subscription/marketing_subscription_resume_intent.dart';
import '../../core/subscription/plan_display_copy.dart';
import '../../core/subscription/subscription_billing_context.dart';
import '../../core/utils/app_money.dart';
import '../../core/utils/date_helper.dart';
import '../../core/workflow/app_role_helper.dart';
import '../../l10n/app_localizations.dart';
import '../../services/subscription_service.dart';
import '../../widgets/app_shimmer.dart';
import '../../widgets/aqar_primary_scroll_scope.dart';
import '../../widgets/fal_support_whatsapp_row.dart';
import '../../widgets/subscription/subscription_ui_helpers.dart';
import '../../widgets/subscription_cancel_flow.dart';
import 'payment_checkout_screen.dart';
import 'plan_details_screen.dart';
import 'package:aqar_user/widgets/app_notice.dart';

class SubscriptionPlansScreen extends StatefulWidget {
  const SubscriptionPlansScreen({
    super.key,
    required this.lang,
    required this.accountType,
    this.organizationId,
    this.resumeAfterPurchase,
    this.billingContext,
    this.billingContextLoading = false,
    this.marketOfferPlansOnly = false,
  });

  final String lang;
  final String accountType;
  final String? organizationId;
  final MarketingSubscriptionResumeIntent? resumeAfterPurchase;
  final SubscriptionBillingContext? billingContext;
  final bool billingContextLoading;

  /// عند true: عرض باقات عروض السوق فقط (شهري/سنوي/مرة واحدة).
  final bool marketOfferPlansOnly;

  @override
  State<SubscriptionPlansScreen> createState() =>
      _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState extends State<SubscriptionPlansScreen>
    with WidgetsBindingObserver {
  static final Set<String> _trialNoticeDismissedUntilLogin = {};

  final _svc = SubscriptionService(Supabase.instance.client);
  bool _loading = true;
  bool _plansLoadFailed = false;
  bool _activatingTrial = false;
  List<Map<String, dynamic>> _plans = [];
  String _period = SubscriptionUiHelpers.initialPlanPeriod();
  Map<String, dynamic>? _current;
  bool _trialAlreadyUsed = true;
  bool _trialNoticeHiddenForever = false;
  StreamSubscription<AuthState>? _trialAuthSubscription;
  StreamSubscription<Map<String, dynamic>>? _subscriptionEvents;
  SubscriptionBillingContext? _billingCtx;
  String? _resolvedSubscriptionUserId;
  String? _loadedAuthUserId;
  bool _subscriptionLoadFailed = false;
  int _loadGeneration = 0;
  bool _teamNoteDismissed = false;
  bool _checkoutOpen = false;

  bool get _isAr => widget.lang.toLowerCase() != 'en';

  Widget _periodSegLabel(String text) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.visible,
      ),
    );
  }

  double? _catalogPrice(int sortOrder, {required String period}) {
    for (final p in _plans) {
      final n = int.tryParse('${p['sort_order'] ?? 0}') ?? 0;
      if (n != sortOrder) continue;
      final raw = period == 'yearly'
          ? p['price_yearly']
          : (period == 'one_time'
              ? (p['price_monthly'] ?? p['price_yearly'])
              : p['price_monthly']);
      if (raw is num) return raw.toDouble();
      return double.tryParse('$raw');
    }
    return null;
  }

  String _dealTopupHint() {
    final monthly = _catalogPrice(11, period: 'monthly');
    final once = _catalogPrice(16, period: 'one_time');
    final mLabel = monthly == null
        ? ''
        : AppMoney.formatWithCurrencyCode(monthly,
            isAr: _isAr, maxFractionDigits: 0);
    final oLabel = once == null
        ? ''
        : AppMoney.formatWithCurrencyCode(once,
            isAr: _isAr, maxFractionDigits: 0);
    if (_isAr) {
      if (monthly != null && once != null) {
        return 'عند نفاد حصة «إتمام الصفقة»: اشترِ «إضافة صفقات» — شهري $mLabel (+10 صفقات) أو مرة واحدة $oLabel (صفقة واحدة). تُفعَّل فوراً.';
      }
      return 'عند نفاد حصة «إتمام الصفقة»: اشترِ «إضافة صفقات» من الباقات أدناه. تُفعَّل فوراً.';
    }
    if (monthly != null && once != null) {
      return 'When deal quota runs out: buy «Deal top-up» — $mLabel/month (+10 deals) or $oLabel one-time (one deal). Applies immediately.';
    }
    return 'When deal quota runs out: buy «Deal top-up» from the plans below. Applies immediately.';
  }

  SubscriptionBillingContext? get _ctx =>
      _isPhotographerPlan ? null : _billingCtx;

  bool get _purchaseStateReady {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    return SubscriptionUiHelpers.canShowPurchaseActions(
      userId: uid,
      resolvedUserId: _resolvedSubscriptionUserId,
      subscriptionLoadFailed: _subscriptionLoadFailed,
      requiresBillingContext: !_isPhotographerPlan,
      billingContextReady: _ctx?.ok == true,
    );
  }

  bool get _isMarketingRole =>
      AppRoleHelper.isMarketingAccountType(widget.accountType);

  bool get _isPhotographerPlan =>
      AppRoleHelper.isPhotographerAccount(widget.accountType);

  bool get _yearlySubscriptionSelectedMonthly =>
      _period == 'monthly' &&
      _inPaidPeriod(_current) &&
      '${_current?['period'] ?? ''}'.trim().toLowerCase() == 'yearly';

  bool get _isTrialEligibleAccount {
    if (_isPhotographerPlan) return true;
    if (_isMarketingRole) return true;
    final k = AppRoleHelper.fromAccountType(widget.accountType);
    return k == AppRoleKind.ownerIndividual || k == AppRoleKind.publicUser;
  }

  /// التجربة فعّالة الآن لهذا المستخدم.
  bool get _hasActiveTrial => SubscriptionService.isActiveTrial(_current);

  bool get _hasVerifiedActivePaidSubscription =>
      _inPaidPeriod(_current) ||
      (_ctx?.ok == true && _ctx!.hasActivePaidSubscription);

  /// بانر «جرّب 3 أيام» — متاح للأدوار التسويقية وللفرد بعد ترحيل v6.
  /// يُخفى عن: من له اشتراك مدفوع فعّال، من سبق له استهلاك التجربة.
  bool get _showTrialBanner {
    if (_loading) return false;
    if (!_purchaseStateReady) return false;
    if (widget.marketOfferPlansOnly) return false;
    if (!_isTrialEligibleAccount) return false;
    final c = _ctx;
    if (c != null && c.ok) {
      return c.canShowTrialTab &&
          !c.hasActivePaidSubscription &&
          (_current == null ||
              !SubscriptionService.subscriptionRowInPaidAccess(_current));
    }
    return !_trialAlreadyUsed &&
        (_current == null ||
            !SubscriptionService.subscriptionRowInPaidAccess(_current));
  }

  bool get _showTeamMemberNote {
    final c = _ctx;
    if (_teamNoteDismissed) return false;
    if (c != null && c.ok) return c.showTeamMemberNote;
    return false;
  }

  /// عضو فريق: الباقة للمنشأة — لا اشتراك/دفع شخصي (يمنع شاشة ميسّر لباقة دور آخر).
  bool get _teamMemberBlocksCheckout {
    if (_isPhotographerPlan) return false;
    final c = _ctx;
    if (c != null && c.ok) {
      return c.isTeamMember || c.billingMode == 'team_member';
    }
    return false;
  }

  bool get _paymentBlockedByFal {
    if (_isPhotographerPlan) return false;
    final c = _ctx;
    if (c != null && c.ok) return c.falBlocksPayment;
    return false;
  }

  /// شارة «تم استنفاذ الخدمة» — تظهر فقط لمن استخدم التجربة فعلاً ولديه
  /// سجل تجربة قديم منتهٍ (is_trial=true && ends_at <= now).
  /// لا تُظهر للأشخاص الذين لم يستخدموها بعد، ولا أثناء التجربة الفعّالة.
  bool get _showTrialExhaustedBadge {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
    if (!_isTrialEligibleAccount || _loading || uid.isEmpty) return false;
    if (_trialNoticeHiddenForever ||
        _trialNoticeDismissedUntilLogin.contains(uid)) {
      return false;
    }
    if (_hasActiveTrial) return false;
    if (SubscriptionService.subscriptionRowGrantsMarketingAccess(_current)) {
      return false;
    }
    if (_ctx?.ok == true && _ctx!.hasActiveTrial) return false;
    final ctxUsed = (_ctx?.ok == true) && _ctx!.trialUsedBySelf;
    final hasExpiredTrialRow = SubscriptionService.isExpiredTrial(_current);
    // سجّل في user_trial_subscriptions_used لكن التجربة ما زالت فعّالة → لا شارة.
    if (ctxUsed && _hasActiveTrial) return false;
    return (ctxUsed || hasExpiredTrialRow) && !_hasActiveTrial;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _trialAuthSubscription =
        Supabase.instance.client.auth.onAuthStateChange.listen((event) {
      if (event.event == AuthChangeEvent.signedOut) {
        _trialNoticeDismissedUntilLogin.clear();
        _loadGeneration++;
        if (mounted) {
          setState(() {
            _loadedAuthUserId = '';
            _resolvedSubscriptionUserId = null;
            _subscriptionLoadFailed = false;
            _current = null;
            _billingCtx = null;
            _plans = [];
          });
        }
        return;
      }
      if (event.event == AuthChangeEvent.signedIn ||
          event.event == AuthChangeEvent.initialSession) {
        final uid = event.session?.user.id;
        if (uid != null) {
          _trialNoticeDismissedUntilLogin.remove(uid);
          SubscriptionService.ensureRealtimeChannelFor(
            Supabase.instance.client,
            uid,
          );
        }
        if (mounted) unawaited(_load());
      }
    });
    _subscriptionEvents = SubscriptionService.subscriptionEvents.listen((_) {
      if (mounted) unawaited(_load(silent: true));
    });
    SubscriptionService.invalidateSubscriptionCache();
    final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
    if (uid.isNotEmpty) {
      SubscriptionService.ensureRealtimeChannelFor(
        Supabase.instance.client,
        uid,
      );
    }
    _loadedAuthUserId = uid;
    final cached = SubscriptionService.planCatalogMemory[
        SubscriptionService.planCatalogKey(uid, widget.accountType)];
    if (cached != null && cached.isNotEmpty) {
      _plans = List<Map<String, dynamic>>.from(cached);
      _loading = false;
    }
    _load(silent: _plans.isNotEmpty);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _trialAuthSubscription?.cancel();
    _subscriptionEvents?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_load(silent: true));
    }
  }

  Future<void> _load({bool silent = false}) async {
    final generation = ++_loadGeneration;
    final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
    if (_loadedAuthUserId != uid) {
      _current = null;
      _billingCtx = null;
      _plans = [];
      _plansLoadFailed = false;
    }
    _loadedAuthUserId = uid;
    final quiet = silent || _plans.isNotEmpty;
    setState(() {
      _resolvedSubscriptionUserId = null;
      _subscriptionLoadFailed = false;
      if (!quiet) _loading = true;
    });

    // عرض الباقات يجب ألا يتعطّل بسبب فشل جلب الاشتراك الحالي أو سياق الفوترة
    // (resolveBillingContext قد يفشل/يتأخّر بعد تخصيص الدفع حسب المستخدم).
    // لذلك نعزل كل نداء على حدة ولا نسمح لأي فشل بإسقاط تحميل الباقات.
    List<Map<String, dynamic>> plans = const [];
    var plansLoadFailed = false;
    try {
      plans = await _svc.fetchPlansByUserType(widget.accountType);
      plans = SubscriptionService.filterCatalogPlansForAccountType(
        plans,
        widget.accountType,
      );
    } catch (e, st) {
      debugPrint('[SubscriptionPlans] catalog load failed: $e\n$st');
      plansLoadFailed = true;
      plans = const [];
    }

    Map<String, dynamic>? cur;
    var subscriptionLoadFailed = uid.isEmpty;
    if (uid.isNotEmpty) {
      try {
        cur = await _svc.getVerifiedCurrentSubscription(
          organizationId: _isPhotographerPlan ? null : widget.organizationId,
          planUserType: _isPhotographerPlan ? 'photographer' : null,
        );
      } catch (e, st) {
        debugPrint(
            '[SubscriptionPlans] current subscription load failed: $e\n$st');
        subscriptionLoadFailed = true;
      }
    }

    SubscriptionBillingContext? ctx;
    if (!_isPhotographerPlan && uid.isNotEmpty) {
      try {
        ctx = await _svc.resolveBillingContext();
        if (!ctx.ok) {
          debugPrint(
            '[SubscriptionPlans] billing context unavailable: ${ctx.error ?? 'unknown'}',
          );
          subscriptionLoadFailed = true;
        }
      } catch (e, st) {
        debugPrint('[SubscriptionPlans] billing context load failed: $e\n$st');
        subscriptionLoadFailed = true;
      }
    }

    if (!_isCurrentLoad(generation, uid)) return;

    // «التجربة مستهلكة» — لا تُظهر أثناء تجربة فعّالة أو إذا لم يُثبت الاستخدام بعد.
    var used = false;
    if (ctx != null && ctx.ok) {
      used = ctx.trialUsedBySelf;
    } else if (_isTrialEligibleAccount) {
      try {
        used = _isPhotographerPlan
            ? await _svc.hasPhotographerTrialBeenUsed()
            : await _svc.hasUserUsedTrial();
      } catch (_) {
        used = false;
      }
    }

    var hideTrialNoticeForever = false;
    if (uid.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        hideTrialNoticeForever =
            prefs.getBool('trial_exhausted_notice_hidden_$uid') ?? false;
      } catch (_) {}
    }
    if (!_isCurrentLoad(generation, uid)) return;

    var visible = plans;
    if (widget.marketOfferPlansOnly) {
      visible = plans.where((p) {
        final n = int.tryParse('${p['sort_order'] ?? 0}') ?? 0;
        return n == 11 || n == 12 || n == 13;
      }).toList();
    }

    final uidKey = Supabase.instance.client.auth.currentUser?.id ?? '';
    if (uidKey.isNotEmpty &&
        visible.isNotEmpty &&
        !widget.marketOfferPlansOnly) {
      SubscriptionService.planCatalogMemory[SubscriptionService.planCatalogKey(
        uidKey,
        widget.accountType,
      )] = List<Map<String, dynamic>>.from(visible);
    }

    setState(() {
      _plans = visible;
      _plansLoadFailed = plansLoadFailed;
      _current = cur;
      _billingCtx = ctx;
      _trialAlreadyUsed = used;
      _trialNoticeHiddenForever = hideTrialNoticeForever;
      _subscriptionLoadFailed = subscriptionLoadFailed;
      _resolvedSubscriptionUserId =
          subscriptionLoadFailed || uid.isEmpty ? null : uid;
      _loading = false;
    });
  }

  bool _isCurrentLoad(int generation, String uid) {
    return mounted &&
        generation == _loadGeneration &&
        (Supabase.instance.client.auth.currentUser?.id ?? '') == uid;
  }

  Future<void> _dismissTrialExhaustedBadge() async {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
    if (uid.isEmpty) return;
    final choice = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isAr ? 'تنبيه انتهاء التجربة' : 'Trial notice'),
        content: Text(
          _isAr
              ? 'هل تريد إخفاء التنبيه حتى تسجيل الدخول القادم، أم عدم عرضه مجددًا لهذا الحساب؟'
              : 'Hide this notice until your next login, or never show it again for this account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'next_login'),
            child: Text(_isAr ? 'حتى الدخول القادم' : 'Until next login'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'forever'),
            child: Text(_isAr ? 'لا تعرضه مجددًا' : 'Never show again'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'forever') {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('trial_exhausted_notice_hidden_$uid', true);
      } catch (_) {}
      if (mounted) setState(() => _trialNoticeHiddenForever = true);
      return;
    }
    _trialNoticeDismissedUntilLogin.add(uid);
    setState(() {});
  }

  /// نافذة تأكيد تشرح حدود التجربة قبل التفعيل (لا رجعة بعد التأكيد).
  Future<bool> _confirmTrialActivation() async {
    final cs = Theme.of(context).colorScheme;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.card_giftcard_outlined, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child:
                  Text(_isAr ? 'تفعيل التجربة ٣ أيام' : 'Activate 3-day trial'),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isPhotographerPlan
                    ? (_isAr
                        ? 'تجربة مصور عقاري لمدة ٣ أيام لاستقبال طلبات التصوير وتسليم الوسائط. تنتهي تلقائيًا، ويمكنك الاشتراك بعدها للاستمرار.'
                        : 'Try photographer requests and media delivery for 3 days. Access ends automatically; subscribe afterward to continue.')
                    : (_isAr
                        ? 'فعّل التجربة مرة واحدة لمدة ٣ أيام. تنتهي تلقائيًا دون خصم.'
                        : 'Activate the one-time 3-day trial. It ends automatically with no charge.'),
              ),
              if (!_isPhotographerPlan) ...[
                const SizedBox(height: 12),
                Text(
                  _isAr ? 'حدود التجربة:' : 'Trial limits:',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(_isAr
                    ? '• لا يمكن إضافة عضو إلى الفريق.'
                    : '• Cannot add team members.'),
                Text(_isAr
                    ? '• إعلان عقاري واحد فقط داخل تبويب «صفحتي» (تستفيد منه في كل التبويبات: تعاقد، عروض، رسائل…).'
                    : '• Only 1 real-estate listing under "My desk" (full access on it: contract, offers, chat…).'),
                Text(
                  _isAr
                      ? '• إعلان عقاري واحد، وطلب واحد، وصفقة واحدة خلال التجربة.'
                      : '• 1 listing, 1 property request, and 1 deal during the trial.',
                ),
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.errorContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _isPhotographerPlan
                      ? (_isAr
                          ? 'تنبيه: التجربة لمدة ٣ أيام مرة واحدة لكل مستخدم، سواء من الحساب الأساسي أو المصور.'
                          : 'Note: One 3-day trial per user, shared by primary and photographer accounts.')
                      : (_isAr
                          ? 'تنبيه: التجربة مرة واحدة لكل مستخدم، ولا يمكن تكرارها بعد انتهائها.'
                          : 'Note: The trial is available once per user and cannot be repeated after it ends.'),
                  style: TextStyle(color: cs.onErrorContainer),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_isAr ? 'موافق وتفعيل' : 'Agree & activate'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _activateTrial() async {
    if (_activatingTrial) return;
    final agreed = await _confirmTrialActivation();
    if (!mounted || !agreed) return;

    setState(() => _activatingTrial = true);
    final res = _isPhotographerPlan
        ? await _svc.activatePhotographerTrialSubscription()
        : await _svc.activateMarketingTrialSubscription();
    if (!mounted) return;
    final ok = res['ok'] == true;
    final err = res['error']?.toString();
    SubscriptionService.invalidateSubscriptionCache();
    setState(() => _activatingTrial = false);
    if (ok) {
      AppNotice.offer(
        context,
        SnackBar(
          content: Text(_isPhotographerPlan
              ? (_isAr
                  ? 'تم تفعيل تجربة المصور ٣ أيام.'
                  : '3-day photographer trial activated.')
              : (_isAr
                  ? 'تم تفعيل تجربة ٣ أيام — تستطيع الآن استخدام الميزات.'
                  : '3-day trial activated. You can use paid features now.')),
        ),
      );
      await _load();
      if (_isPhotographerPlan &&
          widget.resumeAfterPurchase != null &&
          mounted) {
        Navigator.of(context).pop(widget.resumeAfterPurchase);
      }
    } else {
      String msg;
      if (err == 'trial_already_used') {
        msg = _isAr
            ? 'لقد استخدمت التجربة المجانية من قبل.'
            : 'You already used the free trial.';
      } else if (err == 'paid_subscription_active') {
        msg = _isAr
            ? 'لديك اشتراك مدفوع — لا حاجة للتجربة.'
            : 'You already have an active paid subscription.';
      } else if (err == 'photographer_profile_not_verified') {
        msg = _isAr
            ? 'يجب توثيق حساب المصور أولاً.'
            : 'Your photographer profile must be verified first.';
      } else if (err == 'photographer_subscription_active') {
        msg = _isAr
            ? 'لديك اشتراك مصور فعال بالفعل.'
            : 'You already have an active photographer subscription.';
      } else if (err == 'photographer_trial_plan_missing') {
        msg = _isAr
            ? 'باقة تجربة المصور غير مفعّلة في الكتالوج.'
            : 'The photographer trial plan is not active in the catalog.';
      } else {
        msg = _isAr
            ? 'تعذّر التفعيل: ${err ?? 'unknown'}'
            : 'Failed: ${err ?? 'unknown'}';
      }
      AppNotice.offer(context, SnackBar(content: Text(msg)));
    }
  }

  Widget _activeTrialBanner(ColorScheme cs) {
    final t = AppLocalizations.of(context)!;
    final end = SubscriptionService.subscriptionExclusiveEndUtc(_current);
    final endLocal = end?.toLocal();
    final formatted = endLocal == null
        ? ''
        : DateHelper.fmtCivilDateTime(endLocal, isAr: _isAr);
    final diff =
        end == null ? Duration.zero : end.difference(DateTime.now().toUtc());
    final days = diff.inDays;
    final hours = diff.inHours - days * 24;
    final remaining = days > 0
        ? (_isAr ? '$days يوم و $hours ساعة' : '$days days · $hours hours')
        : (_isAr ? '$hours ساعة' : '$hours hours');

    return Card(
      color: cs.tertiaryContainer.withValues(alpha: 0.5),
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.timer_outlined, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.trialStatusActive,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(_isAr ? 'المتبقي: $remaining' : 'Remaining: $remaining'),
            if (formatted.isNotEmpty)
              Text(
                _isAr ? 'تنتهي: $formatted' : 'Ends: $formatted',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 4),
            Align(
              alignment: _isAr ? Alignment.centerRight : Alignment.centerLeft,
              child: TextButton(
                onPressed: () => unawaited(
                  _openTrialDetailsDialog(
                    remaining: remaining,
                    formatted: formatted,
                  ),
                ),
                child: Text(t.trialLearnMore),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openTrialDetailsDialog({
    required String remaining,
    required String formatted,
  }) async {
    final t = AppLocalizations.of(context)!;
    await showAppDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(t.trialDetailsTitle),
          content: SingleChildScrollView(
            child: Table(
              columnWidths: const {
                0: FlexColumnWidth(1.1),
                1: FlexColumnWidth(1.4),
              },
              children: [
                _trialRow(t.trialStatusActive, t.trialStatusActive),
                _trialRow(
                  _isAr ? 'المتبقي' : 'Remaining',
                  remaining,
                ),
                if (formatted.isNotEmpty)
                  _trialRow(_isAr ? 'تنتهي' : 'Ends', formatted),
                _trialRow(t.trialLimitListing, t.trialLimitListingValue),
                _trialRow(t.trialLimitTeam, t.trialLimitTeamValue),
                _trialRow(t.trialLimitRequests, t.trialLimitRequestsValue),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_isAr ? 'إغلاق' : 'Close'),
            ),
          ],
        );
      },
    );
  }

  TableRow _trialRow(String label, String value) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child:
              Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(value),
        ),
      ],
    );
  }

  /// الباقات الرئيسية فقط — توب-أب العروض/الطلبات بدون سطر فال.
  bool _planShowsFalSupport(Map<String, dynamic> p) {
    final sort = int.tryParse('${p['sort_order'] ?? 0}') ?? 0;
    return SubscriptionService.isMainPlanSortOrder(sort);
  }

  /// عند عدم تضمين فال في الباقة: دعم فني عبر واتساب.
  Widget _falContactRow(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: FalSupportWhatsappRow(isAr: _isAr, compact: true),
    );
  }

  Widget _teamMemberNoteBanner(ColorScheme cs) {
    final ownerUsed = _ctx?.trialUsedByOrgOwner == true;
    return Dismissible(
      key: const ValueKey('team_member_sub_note'),
      direction: DismissDirection.up,
      onDismissed: (_) => setState(() => _teamNoteDismissed = true),
      child: Material(
        color: cs.errorContainer.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(appGlyph(Icons.groups_2_outlined),
                  size: 20, color: cs.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ownerUsed
                      ? (_isAr
                          ? 'أنت عضو ضمن فريق — الاشتراك والتجربة تُدار من قِبل مدير المنشأة (استُنفِذت تجربته).'
                          : 'You are on a team — subscription/trial is managed by the org owner (their trial was used).')
                      : (_isAr
                          ? 'أنت عضو ضمن فريق ولست حساباً مستقلاً — الباقات والتجربة عبر مدير المنشأة.'
                          : 'You are a team member, not an independent account — plans/trial via the org owner.'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onErrorContainer,
                        height: 1.35,
                      ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(Icons.close, size: 18, color: cs.onErrorContainer),
                onPressed: () => setState(() => _teamNoteDismissed = true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _falComplianceBanner(ColorScheme cs) {
    final c = _ctx;
    final exp = c?.falLicenseExpiresAt?.toLocal();
    final expStr = exp == null ? '' : DateHelper.fmtCivilDate(exp, isAr: _isAr);
    final blocked = _paymentBlockedByFal;
    return Card(
      color: blocked
          ? cs.errorContainer.withValues(alpha: 0.45)
          : cs.tertiaryContainer.withValues(alpha: 0.4),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  blocked
                      ? Icons.gpp_bad_outlined
                      : Icons.warning_amber_outlined,
                  color: blocked ? cs.error : cs.tertiary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    blocked
                        ? (_isAr
                            ? 'رخصة فال منتهية — يُوقف الدفع حتى التجديد'
                            : 'FAL license expired — payment blocked until renewal')
                        : (_isAr
                            ? 'رخصة فال تنتهي قريباً'
                            : 'FAL license expiring soon'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                ),
              ],
            ),
            if (expStr.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                _isAr ? 'تاريخ الانتهاء: $expStr' : 'Expires: $expStr',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            FalSupportWhatsappRow(isAr: _isAr, compact: true, inline: false),
          ],
        ),
      ),
    );
  }

  Widget _trialExhaustedBadge(ColorScheme cs) {
    // ملاحظة حمراء واضحة بأن الفترة التجريبية انتهت — وفق طلب المستخدم.
    return Card(
      color: cs.errorContainer,
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.do_not_disturb_alt_outlined, color: cs.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _isAr
                    ? 'تم استنفاذ الفترة التجريبية المجانية — لا يمكن تكرارها. اشترك من الباقات أدناه للمتابعة.'
                    : 'Free trial already used — cannot be repeated. Please subscribe from the plans below.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: cs.onErrorContainer,
                      fontWeight: FontWeight.w800,
                      height: 1.35,
                    ),
              ),
            ),
            IconButton(
              tooltip: _isAr ? 'إغلاق التنبيه' : 'Dismiss notice',
              onPressed: _dismissTrialExhaustedBadge,
              icon: Icon(Icons.close_rounded, color: cs.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }

  String _planName(Map<String, dynamic> p) => _isAr
      ? AppBranding.planNameFromRow(p, isAr: true)
      : AppBranding.planNameFromRow(p, isAr: false);

  double _planPriceAmount(Map<String, dynamic> p) {
    final program = (p['plan_program'] ?? 'monthly').toString().trim();
    final v = program == 'lifetime_one_time'
        ? p['price_monthly']
        : (_period == 'yearly' ? p['price_yearly'] : p['price_monthly']);
    return v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
  }

  /// تصفية الخطط حسب البلَّيت _period — نُبقي «مرة واحدة» منفصلة عن شهري/سنوي.
  bool _planMatchesCurrentPeriod(Map<String, dynamic> p) {
    final program = (p['plan_program'] ?? 'monthly').toString().trim();
    final sort = int.tryParse('${p['sort_order'] ?? 0}') ?? 0;
    final audience = '${p['user_type'] ?? ''}'.trim().toLowerCase();
    final isMainPlan = SubscriptionService.isMainPlanSortOrder(sort);

    if (_period == 'one_time') {
      if (program != 'lifetime_one_time') return false;
      return audience != 'individual' || sort == 15 || sort == 16 || sort == 23;
    }
    if (program == 'lifetime_one_time') {
      return false;
    }
    // الباقة الرئيسية تظهر في شهري وسنوي (السعر يتغيّر حسب الشريحة).
    if (isMainPlan) return true;
    if (_period == 'monthly') {
      return sort == 21 || sort == 11 || program == 'monthly';
    }
    if (_period == 'yearly') {
      return sort == 22 || sort == 12 || program == 'yearly';
    }
    return true;
  }

  bool get _hasAnyOneTimePlan => _plans
      .any((p) => (p['plan_program'] ?? '').toString() == 'lifetime_one_time');

  /// سياسة الاشتراك — من [PlanDisplayCopy] حسب بيانات الباقة.
  String _subscriptionPolicyLine(Map<String, dynamic> p) =>
      PlanDisplayCopy.policyLine(p, lang: widget.lang);

  String _listingRequestsLine(Map<String, dynamic> p) =>
      PlanDisplayCopy.listingRequestsLine(p, lang: widget.lang);

  String? _comprehensivePlanNote(Map<String, dynamic> p) =>
      PlanDisplayCopy.comprehensiveNote(p, lang: widget.lang);

  String _propertyListingsLine(Map<String, dynamic> p, AppLocalizations t) =>
      PlanDisplayCopy.listingsLine(p, lang: widget.lang);

  String _marketOffersLine(Map<String, dynamic> p) =>
      PlanDisplayCopy.marketOffersLine(p, lang: widget.lang);

  bool _inPaidPeriod(Map<String, dynamic>? row) =>
      SubscriptionService.subscriptionRowInPaidAccess(row);

  /// زر التجديد يظهر فقط عند انتهاء الاشتراك أو اقترابه (≤7 أيام) أو فشل التجديد التلقائي.
  bool _canRenewSubscription(Map<String, dynamic>? row) {
    if (row == null) return false;
    if (!SubscriptionUiHelpers.isRecurringSubscription(row)) return false;
    final status = '${row['status'] ?? ''}'.trim().toLowerCase();
    if (status == 'pending') return false;
    if (SubscriptionService.subscriptionCalendarDayEnded(row)) return true;

    final now = DateTime.now().toUtc();
    final end = SubscriptionService.subscriptionExclusiveEndUtc(row);
    final inAccess = SubscriptionService.subscriptionRowInPaidAccess(row);
    if (!inAccess) return true;

    if (SubscriptionService.subscriptionRenewalFailureFlag(row)) {
      if (end == null) return true;
      final daysLeft = end.difference(now).inDays;
      return daysLeft <= 14;
    }

    if (status == 'active' && end != null) {
      final daysLeft = end.difference(now).inDays;
      if (daysLeft <= 7 &&
          !SubscriptionService.subscriptionAutoRenewEnabled(row)) {
        return true;
      }
    }

    return false;
  }

  String _billingPeriodForCheckout() =>
      _period == 'one_time' ? 'lifetime_one_time' : _period;

  Future<void> _afterCheckoutPop(bool? ok) async {
    if (ok != true || !mounted) return;
    SubscriptionService.invalidateSubscriptionCache();
    final resume = widget.resumeAfterPurchase;
    if (resume != null && resume.isValid) {
      Navigator.of(context).pop(resume);
      return;
    }
    await _load(silent: true);
  }

  Future<void> _openCheckout(PaymentCheckoutScreen page) async {
    if (_checkoutOpen || !_purchaseStateReady) return;
    setState(() => _checkoutOpen = true);
    try {
      final ok = await PaymentOverlay.push<bool>(
        context,
        name: '/subscriptions/checkout',
        page: page,
      );
      await _afterCheckoutPop(ok);
    } finally {
      if (mounted) setState(() => _checkoutOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    if (_loading) {
      return const DetailPageSkeleton(rows: 8);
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
              SubscriptionService.planAudienceLabel(
                isAr: _isAr,
                accountType: widget.accountType,
              ),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: cs.primary,
                  ),
            ),
            const SizedBox(height: 8),
            if (_plansLoadFailed)
              Card(
                color: cs.errorContainer.withValues(alpha: 0.55),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _isAr
                            ? 'تعذّر تحميل الباقات من الخادم. تحقق من اتصال Supabase وتطبيق ترحيلات الاشتراكات، ثم أعد المحاولة.'
                            : 'Plans could not be loaded from the server. Check the Supabase connection and subscription migrations, then retry.',
                        style: TextStyle(
                          color: cs.onErrorContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => unawaited(_load()),
                        icon: const Icon(Icons.refresh),
                        label: Text(_isAr ? 'إعادة المحاولة' : 'Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  ),
                ),
                segments: [
                  ButtonSegment<String>(
                    value: 'monthly',
                    label: _periodSegLabel(t.subscriptionsMonthly),
                  ),
                  ButtonSegment<String>(
                    value: 'yearly',
                    label: _periodSegLabel(t.subscriptionsYearly),
                  ),
                  if (_hasAnyOneTimePlan)
                    ButtonSegment<String>(
                      value: 'one_time',
                      label: _periodSegLabel(_isAr ? 'مرة واحدة' : 'One-time'),
                    ),
                ],
                selected: {
                  (_period == 'one_time' && !_hasAnyOneTimePlan)
                      ? 'yearly'
                      : _period,
                },
                onSelectionChanged: (s) {
                  if (s.isEmpty) return;
                  setState(() => _period = s.first);
                },
              ),
            ),
            if (_yearlySubscriptionSelectedMonthly) ...[
              const SizedBox(height: 10),
              Text(
                _isAr
                    ? 'اشتراكك الحالي سنوي. لا يمكن شراء باقة رئيسية شهرية أو الترقية إلى دورة شهرية قبل انتهاء الاشتراك؛ اختر الباقة السنوية للترقية. تبقى الإضافات متاحة حسب شروطها.'
                    : 'Your current subscription is yearly. You cannot buy a monthly main plan or switch an upgrade to monthly before it ends. Choose the yearly tab to upgrade. Add-ons remain available under their own terms.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              _period == 'one_time'
                  ? (_isAr
                      ? 'دفع لمرة واحدة برصيد محدود لإتمام الصفقات على طلبات السوق — لا يُجدَّد ولا ينتهي بالوقت.'
                      : 'One-time payment with a limited deal balance for market requests — no renewal, no time expiry.')
                  : _period == 'monthly'
                      ? (_isAr
                          ? 'الفوترة الشهرية هي الافتراضية. يظهر السعر السنوي الفعلي بجوار كل باقة.'
                          : 'Monthly is the default. Each plan shows its configured yearly price.')
                      : (_isAr
                          ? 'السعر السنوي بجوار كل باقة هو سعرها لهذه الفترة.'
                          : 'The yearly price shown on each plan is its price for this billing period.'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
            ),
            if (widget.marketOfferPlansOnly) ...[
              Card(
                color: cs.primaryContainer.withValues(alpha: 0.35),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    _dealTopupHint(),
                    style: SubscriptionUiHelpers.denseBody(context),
                  ),
                ),
              ),
            ],
            if (!_isMarketingRole) ...[
              const SizedBox(height: 6),
              Text(
                _isAr
                    ? 'تنبيه عدالة: الاشتراك يفتح حصة لإتمام الصفقات ولا يضمن إغلاق أي صفقة. الاختيار يبقى لصاحب الطلب.'
                    : 'Fairness notice: a subscription grants deal quota only and does not guarantee a closed deal. The requester always picks the party.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
              ),
            ],
            const SizedBox(height: 16),
            if (_showTeamMemberNote) ...[
              _teamMemberNoteBanner(cs),
              const SizedBox(height: 8),
            ],
            if (_ctx?.falWarnsSoon == true || _paymentBlockedByFal)
              _falComplianceBanner(cs),
            if (_hasActiveTrial) _activeTrialBanner(cs),
            if (Supabase.instance.client.auth.currentUser != null &&
                !_purchaseStateReady)
              Card(
                color: _subscriptionLoadFailed
                    ? cs.errorContainer.withValues(alpha: 0.55)
                    : cs.surfaceContainerHighest.withValues(alpha: 0.45),
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _subscriptionLoadFailed
                            ? (_isAr
                                ? 'تعذّر التحقق من اشتراكك وصلاحية الفوترة؛ أُخفيت خيارات الشراء.'
                                : 'Your subscription and billing permissions could not be verified; purchase actions are hidden.')
                            : (_isAr
                                ? 'جارٍ التحقق من اشتراكك وصلاحية الفوترة قبل عرض خيارات الشراء.'
                                : 'Verifying your subscription and billing permissions before showing purchase actions.'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      if (_subscriptionLoadFailed) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh),
                          label: Text(
                              _isAr ? 'إعادة التحقق' : 'Retry verification'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (_showTrialBanner) ...[
              Card(
                color: cs.primaryContainer.withValues(alpha: 0.45),
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.card_giftcard_outlined, color: cs.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _isAr
                                  ? 'هديتك: جرّب ${AppBranding.shortNameAr} ٣ أيام مجاناً'
                                  : 'Your gift: try ${AppBranding.shortNameEn} free for 3 days',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isPhotographerPlan
                            ? (_isAr
                                ? 'فعّل تجربة المصور لمرة واحدة واستقبل طلبات التصوير وسلّم الوسائط لمدة ٣ أيام؛ تنتهي تلقائيًا دون خصم.'
                                : 'Activate the one-time photographer trial to receive requests and deliver media for 3 days; it ends automatically without a charge.')
                            : (_isAr
                                ? 'فعّل التجربة لمرة واحدة وجرّب أهم الميزات: إعلان عقاري واحد + طلبات غير محدودة. تنتهي تلقائياً بعد ٣ أيام بدون أي خصم.'
                                : 'Activate the one-time trial: 1 listing + unlimited requests. Ends automatically after 3 days, no charge.'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _activatingTrial ? null : _activateTrial,
                        icon: _activatingTrial
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.play_arrow_outlined),
                        label: Text(
                          _isAr ? 'تفعيل تجربة ٣ أيام' : 'Activate 3-day trial',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_showTrialExhaustedBadge) _trialExhaustedBadge(cs),
            if (!_plansLoadFailed &&
                _plans.where(_planMatchesCurrentPeriod).isEmpty) ...[
              Card(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _isAr
                            ? 'لا توجد باقات مدفوعة ظاهرة حالياً'
                            : 'No paid plans are visible right now',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isAr
                            ? 'اسحب للأسفل للتحديث. إن استمرت المشكلة تأكد من تفعيل الباقات في قاعدة البيانات أو تواصل مع الدعم.'
                            : 'Pull to refresh. If this persists, ensure plans are active in the database or contact support.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              height: 1.35,
                            ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                        label: Text(_isAr ? 'تحديث الباقات' : 'Refresh plans'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            ..._plans.where(_planMatchesCurrentPeriod).map((p) {
              final id = '${p['id']}';
              final curId = '${_current?['plan_id'] ?? ''}';
              final curPlanMap = _current?['plan'] is Map
                  ? Map<String, dynamic>.from(_current!['plan'] as Map)
                  : <String, dynamic>{};
              final isCurrent = _inPaidPeriod(_current) &&
                  (curId == id ||
                      (curPlanMap.isNotEmpty &&
                          SubscriptionService.planSortOrder(p) ==
                              SubscriptionService.planSortOrder(curPlanMap)));
              final end =
                  '${_current?['end_date'] ?? _current?['ends_at'] ?? ''}';
              final canUpgrade = SubscriptionUiHelpers.showUpgradePlanButton(
                currentRow: _current,
                targetPlan: p,
                targetPeriod: _period,
                inPaidPeriod: _inPaidPeriod,
                planSortOrder: SubscriptionService.planSortOrder,
              );
              final isAddon = CheckoutJourney.isAddOnPlan(p);
              final isStandaloneOneTimeCredit =
                  isAddon && CheckoutJourney.isStandaloneOperationCredit(p);
              final addonNeedsMainPlan = isAddon &&
                  !isStandaloneOneTimeCredit &&
                  !_hasVerifiedActivePaidSubscription;
              final sameCurrentPlan = curId.isNotEmpty && curId == id;
              final contextHasActivePaidSubscription =
                  _ctx?.ok == true && _ctx!.hasActivePaidSubscription;
              final activeSubscriptionDetailsUnavailable =
                  contextHasActivePaidSubscription && !_inPaidPeriod(_current);
              final renewLapsedSamePlan = sameCurrentPlan &&
                  !_inPaidPeriod(_current) &&
                  !contextHasActivePaidSubscription &&
                  '${_current?['id'] ?? ''}'.trim().isNotEmpty;
              final blockedLowerMain = _hasVerifiedActivePaidSubscription &&
                  !isAddon &&
                  !isCurrent &&
                  !canUpgrade &&
                  !renewLapsedSamePlan;
              final upgradeCharge = canUpgrade && curPlanMap.isNotEmpty
                  ? SubscriptionService.computePlanChangeCharge(
                      subscriptionRow: _current!,
                      oldPlan: curPlanMap,
                      newPlan: p,
                      targetPeriod: _period,
                    )
                  : null;
              final isPeriodSwitch = isCurrent &&
                  _inPaidPeriod(_current) &&
                  '${_current?['period'] ?? ''}'.trim() == 'monthly' &&
                  _period == 'yearly' &&
                  curPlanMap.isNotEmpty;
              final periodSwitchCharge = isPeriodSwitch
                  ? SubscriptionService.computePlanChangeCharge(
                      subscriptionRow: _current!,
                      oldPlan: curPlanMap,
                      newPlan: curPlanMap,
                      targetPeriod: 'yearly',
                    )
                  : null;
              return Card(
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                _planName(p),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              PaymentOverlay.push<void>(
                                context,
                                name: '/subscriptions/plan-details',
                                page: PlanDetailsScreen(
                                  lang: widget.lang,
                                  plan: p,
                                  selectedPeriod: _period,
                                ),
                              );
                            },
                            child: Text(_isAr ? 'تفاصيل أكثر' : 'More details'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          AppMoneyLine(
                            amount: _planPriceAmount(p),
                            currencyCode: 'SAR',
                            isAr: _isAr,
                            maxFractionDigits: 0,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              (p['plan_program'] ?? 'monthly').toString() ==
                                      'lifetime_one_time'
                                  ? ' · ${_isAr ? 'دفع مرة واحدة' : 'one-time payment'}'
                                  : ' / ${_period == 'yearly' ? t.subscriptionsYearly.split(' ').first : t.subscriptionsMonthly}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _subscriptionPolicyLine(p),
                        softWrap: true,
                      ),
                      Text(
                        _propertyListingsLine(p, t),
                        softWrap: true,
                      ),
                      Text(
                        _listingRequestsLine(p),
                        softWrap: true,
                      ),
                      Text(
                        _marketOffersLine(p),
                        softWrap: true,
                      ),
                      if (_comprehensivePlanNote(p) != null)
                        Text(
                          _comprehensivePlanNote(p)!,
                          softWrap: true,
                        ),
                      if (_planShowsFalSupport(p) &&
                          p['has_fal_license'] != true &&
                          !SubscriptionService.isComprehensivePlanSortOrder(
                            int.tryParse('${p['sort_order'] ?? 0}') ?? 0,
                          ))
                        _falContactRow(cs),
                      const SizedBox(height: 12),
                      if (!_purchaseStateReady)
                        const SizedBox.shrink()
                      else if (!isCurrent)
                        _teamMemberBlocksCheckout
                            ? Text(
                                _isAr
                                    ? 'الاشتراك يُدار من مدير المنشأة حسب صلاحياتك — لا دفع مباشر من حساب العضو.'
                                    : 'Your org owner manages the subscription for your role — members cannot pay from this account.',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: cs.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                      height: 1.35,
                                    ),
                              )
                            : blockedLowerMain
                                ? Text(
                                    activeSubscriptionDetailsUnavailable
                                        ? (_isAr
                                            ? 'يوجد اشتراك مدفوع فعّال لهذا الحساب؛ لا يمكن بدء باقة رئيسية أخرى حتى تتطابق تفاصيل الاشتراك.'
                                            : 'This account has an active paid subscription; another main plan cannot start until its subscription details are available.')
                                        : _yearlySubscriptionSelectedMonthly
                                            ? (_isAr
                                                ? 'الباقات الرئيسية الشهرية غير متاحة أثناء اشتراكك السنوي. اختر التبويب السنوي للترقية.'
                                                : 'Monthly main plans are unavailable while your yearly subscription is active. Choose the yearly tab to upgrade.')
                                            : _isAr
                                                ? 'باقتك الحالية أعلى أو مساوية — لا اشتراك جديد هنا. استخدم الترقية لباقة أعلى أو «شراء الإضافة» للصفقات الإضافية.'
                                                : 'Your current plan is equal or higher — no new subscribe here. Upgrade a higher tier or buy an add-on for extra deals.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: cs.onSurfaceVariant,
                                          fontWeight: FontWeight.w700,
                                          height: 1.35,
                                        ),
                                  )
                                : addonNeedsMainPlan
                                    ? Text(
                                        _isAr
                                            ? 'هذه إضافة عروض وليست باقة رئيسية. فعّل باقة رئيسية أولاً لتتمكن من شرائها.'
                                            : 'This is an offer add-on, not a main plan. Activate a main plan first to purchase it.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: cs.onSurfaceVariant,
                                              fontWeight: FontWeight.w700,
                                              height: 1.35,
                                            ),
                                      )
                                    : FilledButton(
                                        onPressed: _paymentBlockedByFal ||
                                                _checkoutOpen
                                            ? null
                                            : () async {
                                                await _openCheckout(
                                                  PaymentCheckoutScreen(
                                                    lang: widget.lang,
                                                    accountType:
                                                        widget.accountType,
                                                    plan: p,
                                                    period:
                                                        _billingPeriodForCheckout(),
                                                    organizationId:
                                                        widget.organizationId,
                                                    upgradeSubscriptionId:
                                                        canUpgrade
                                                            ? '${_current?['id']}'
                                                            : null,
                                                    renewSubscriptionId:
                                                        renewLapsedSamePlan
                                                            ? '${_current?['id']}'
                                                            : null,
                                                    chargeAmountOverride:
                                                        canUpgrade
                                                            ? upgradeCharge
                                                            : null,
                                                    billingContext:
                                                        _isPhotographerPlan
                                                            ? null
                                                            : _ctx,
                                                  ),
                                                );
                                              },
                                        child: Text(
                                          canUpgrade
                                              ? t.subscriptionsUpgradeCta
                                              : renewLapsedSamePlan
                                                  ? t.subscriptionsRenew
                                                  : isAddon
                                                      ? (_isAr
                                                          ? 'شراء الإضافة'
                                                          : 'Buy add-on')
                                                      : t.subscriptionsSubscribeNow,
                                        ),
                                      )
                      else ...[
                        if (isPeriodSwitch && periodSwitchCharge != null) ...[
                          Text(
                            _isAr
                                ? 'المتبقي من الفترة الشهرية يُخصم من سعر السنة. المستحق: '
                                    '${AppMoney.formatWithCurrencyCode(periodSwitchCharge, isAr: true, maxFractionDigits: 0)}'
                                : 'Remaining monthly value is credited toward yearly. Due: '
                                    '${AppMoney.formatWithCurrencyCode(periodSwitchCharge, isAr: false, maxFractionDigits: 0)}',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: cs.onSurfaceVariant,
                                      height: 1.35,
                                    ),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: _teamMemberBlocksCheckout ||
                                    _checkoutOpen
                                ? null
                                : () async {
                                    await _openCheckout(
                                      PaymentCheckoutScreen(
                                        lang: widget.lang,
                                        accountType: widget.accountType,
                                        plan: p,
                                        period: 'yearly',
                                        organizationId: widget.organizationId,
                                        periodSwitchSubscriptionId:
                                            '${_current?['id']}',
                                        chargeAmountOverride:
                                            periodSwitchCharge,
                                        billingContext:
                                            _isPhotographerPlan ? null : _ctx,
                                      ),
                                    );
                                  },
                            child: Text(
                              _isAr
                                  ? 'دفع الفرق والتحويل لسنوي'
                                  : 'Pay difference & switch to yearly',
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          SubscriptionUiHelpers.billingCycleStatusLine(
                            isAr: _isAr,
                            row: _current,
                          ),
                          style: SubscriptionUiHelpers.denseBody(context),
                        ),
                        const SizedBox(height: 6),
                        Builder(
                          builder: (context) {
                            if (!SubscriptionUiHelpers.isRecurringSubscription(
                              _current,
                            )) {
                              return const SizedBox.shrink();
                            }
                            final autoRenewOn = SubscriptionService
                                .subscriptionAutoRenewEnabled(
                              _current,
                            );
                            final canRenew = _canRenewSubscription(_current);
                            final canCancel = SubscriptionUiHelpers
                                .showCancelSubscriptionButton(
                              row: _current,
                            );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (autoRenewOn && !canRenew)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      _isAr
                                          ? 'التجديد التلقائي مفعّل — لا حاجة للتجديد اليدوي'
                                          : 'Auto-renewal is on — no manual renewal needed',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                if (canRenew)
                                  FilledButton.tonal(
                                    onPressed: _teamMemberBlocksCheckout ||
                                            _checkoutOpen
                                        ? null
                                        : () async {
                                            final sid = '${_current?['id']}';
                                            if (sid.isEmpty) return;
                                            await _openCheckout(
                                              PaymentCheckoutScreen(
                                                lang: widget.lang,
                                                accountType: widget.accountType,
                                                plan: p,
                                                period:
                                                    _billingPeriodForCheckout(),
                                                organizationId:
                                                    widget.organizationId,
                                                renewSubscriptionId: sid,
                                                billingContext:
                                                    _isPhotographerPlan
                                                        ? null
                                                        : _ctx,
                                              ),
                                            );
                                          },
                                    child: Text(t.subscriptionsRenew),
                                  ),
                                if (canCancel) ...[
                                  if (canRenew) const SizedBox(height: 8),
                                  OutlinedButton(
                                    onPressed: () async {
                                      final sid = '${_current?['id']}';
                                      if (sid.isEmpty) return;
                                      final ok =
                                          await SubscriptionCancelFlow.run(
                                        context: context,
                                        t: t,
                                        svc: _svc,
                                        subscriptionId: sid,
                                        endDateLabel: end.isEmpty
                                            ? '—'
                                            : SubscriptionUiHelpers
                                                .formatBillingDate(
                                                end,
                                                isAr: _isAr,
                                              ),
                                        organizationId: widget.organizationId,
                                      );
                                      if (!mounted) return;
                                      AppNotice.offer(
                                        context,
                                        SnackBar(
                                          content: Text(
                                            ok
                                                ? (_isAr
                                                    ? 'تم طلب الإلغاء — تبقى المزايا حتى نهاية الفترة.'
                                                    : 'Cancellation scheduled — access stays until period end.')
                                                : (_isAr
                                                    ? 'لم يُكمل الإلغاء.'
                                                    : 'Cancellation not completed.'),
                                          ),
                                        ),
                                      );
                                      if (ok) await _load();
                                    },
                                    child: Text(t.subscriptionsCancel),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
