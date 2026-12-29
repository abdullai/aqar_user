import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../workflow/app_role_helper.dart';
import '../../services/individual_market_offer_service.dart';
import '../../services/subscription_service.dart';
import 'listing_requests_allowance.dart';
import 'marketing_subscription_access.dart';
import 'subscription_billing_context.dart';

/// نوع الإجراء الذي يتطلب تحقق اشتراك/حصة.
enum SubscriptionGateAction {
  completeMarketDeal,
  addMarketPropertyRequest,
  addPropertyListing,
  marketingPaidWorkflow,
}

/// لقطة فورية لحالة الاشتراك — تُحمَّل في الخلفية وتنعكس على الأزرار.
class AppSubscriptionGate extends ChangeNotifier {
  AppSubscriptionGate(this._sb);

  final SupabaseClient _sb;
  StreamSubscription<Map<String, dynamic>>? _subEvents;
  StreamSubscription<AuthState>? _authSub;
  RealtimeChannel? _dealGateChannel;
  Future<void>? _refreshInFlight;
  String? _boundUid;

  bool loading = false;
  bool loaded = false;
  String accountType = 'user';
  String? organizationId;

  bool marketingFeatureAccess = false;
  bool dealCompletionSubscriptionRequired = false;
  Map<String, dynamic>? subscriptionRow;
  IndividualMarketOfferAllowance? marketOfferAllowance;
  ListingRequestsAllowance? listingRequestsAllowance;

  bool get isGuest => _sb.auth.currentUser == null;

  bool get isMarketingAccount =>
      AppRoleHelper.isMarketingAccountType(accountType);

  /// إتمام صفقة على طلبات الرئيسية — يحتاج حصة اشتراك لكل حساب مسجل.
  bool get canCompleteMarketDeal {
    if (AppConfig.devBypassSubscriptionGate) return true;
    if (isGuest) return false;
    if (!dealCompletionSubscriptionRequired) return true;
    // أثناء التحميل لا نمنع الزر حتى لا تومض شاشة الاشتراك خطأً.
    if (!loaded) return true;
    final a = marketOfferAllowance;
    if (a == null) return false;
    return a.canSubmitNow;
  }

  /// هل نُظهر زر «اشترك» بدل «إتمام الصفقة» على بطاقة طلب في الرئيسية؟
  bool get shouldShowSubscribeInsteadOfDeal {
    if (isGuest) return false;
    if (!loaded) return false;
    return !canCompleteMarketDeal;
  }

  /// نشر «طلب عقاري» — قواعده مستقلة عن حصة إتمام الصفقة.
  bool get canAddMarketPropertyRequest {
    if (AppConfig.devBypassSubscriptionGate) return true;
    return !isGuest;
  }

  /// إضافة إعلان عقاري — متاحة لكل حساب مسجل دون اشتراك.
  bool get canAddPropertyListing {
    if (AppConfig.devBypassSubscriptionGate) return true;
    return !isGuest;
  }

  /// مسار التسويق (عروض، تعاقد، تصاريح، سوق…).
  bool get canUseMarketingPaidWorkflow {
    if (AppConfig.devBypassSubscriptionGate) return true;
    if (isGuest || !isMarketingAccount) return true;
    return marketingFeatureAccess;
  }

  String alertTitleAr(SubscriptionGateAction action) {
    switch (action) {
      case SubscriptionGateAction.completeMarketDeal:
        return 'يلزم اشتراك لإتمام الصفقة';
      case SubscriptionGateAction.addMarketPropertyRequest:
        return 'يلزم تسجيل الدخول لنشر طلب عقاري';
      case SubscriptionGateAction.addPropertyListing:
        return 'يلزم تسجيل الدخول لإضافة إعلان';
      case SubscriptionGateAction.marketingPaidWorkflow:
        return 'يلزم اشتراك تسويق';
    }
  }

  String alertTitleEn(SubscriptionGateAction action) {
    switch (action) {
      case SubscriptionGateAction.completeMarketDeal:
        return 'Subscription required to complete deal';
      case SubscriptionGateAction.addMarketPropertyRequest:
        return 'Sign in required to post a property request';
      case SubscriptionGateAction.addPropertyListing:
        return 'Sign in required to add a property listing';
      case SubscriptionGateAction.marketingPaidWorkflow:
        return 'Marketing subscription required';
    }
  }

  String alertBodyAr(SubscriptionGateAction action) {
    switch (action) {
      case SubscriptionGateAction.completeMarketDeal:
        return marketOfferAllowance?.shortStatusAr() ??
            'يلزم اشتراك مناسب لإتمام الصفقة.';
      case SubscriptionGateAction.addMarketPropertyRequest:
        return 'سجّل الدخول للمتابعة. نشر الطلب العادي متاح دون اشتراك، والطلب الفوري يتطلب رصيداً مخصصاً.';
      case SubscriptionGateAction.addPropertyListing:
        return 'سجّل الدخول للمتابعة. إضافة الإعلان متاحة لكل أنواع الحسابات دون اشتراك.';
      case SubscriptionGateAction.marketingPaidWorkflow:
        return 'هذا الإجراء يتطلب اشتراكاً تسويقياً فعّالاً.';
    }
  }

  String alertBodyEn(SubscriptionGateAction action) {
    switch (action) {
      case SubscriptionGateAction.completeMarketDeal:
        return marketOfferAllowance?.shortStatusEn() ??
            'A suitable subscription is required to complete deals.';
      case SubscriptionGateAction.addMarketPropertyRequest:
        return 'Sign in to continue. Standard requests are free; instant requests require a dedicated credit.';
      case SubscriptionGateAction.addPropertyListing:
        return 'Sign in to continue. Property listings are available to every account type without a subscription.';
      case SubscriptionGateAction.marketingPaidWorkflow:
        return 'This action requires an active marketing subscription.';
    }
  }

  bool allows(SubscriptionGateAction action) {
    switch (action) {
      case SubscriptionGateAction.completeMarketDeal:
        return canCompleteMarketDeal;
      case SubscriptionGateAction.addMarketPropertyRequest:
        return canAddMarketPropertyRequest;
      case SubscriptionGateAction.addPropertyListing:
        return canAddPropertyListing;
      case SubscriptionGateAction.marketingPaidWorkflow:
        return canUseMarketingPaidWorkflow;
    }
  }

  void bindLifecycle() {
    final uid = _sb.auth.currentUser?.id;
    if (uid != null && uid.isNotEmpty) {
      SubscriptionService.ensureRealtimeChannelFor(_sb, uid);
      _dealGateChannel ??= _sb
          .channel('deal-completion-gate-$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'development_deal_completion_gate',
            callback: (_) => unawaited(refresh(force: true)),
          )
          .subscribe();
    }
    _subEvents ??= SubscriptionService.subscriptionEvents.listen((_) {
      SubscriptionService.invalidateSubscriptionCache();
      if (kIsWeb) {
        _scheduleWebRefresh(force: true);
      } else {
        unawaited(refresh(force: true));
      }
    });
    _authSub ??= _sb.auth.onAuthStateChange.listen((state) {
      final e = state.event;
      if (e == AuthChangeEvent.signedIn ||
          e == AuthChangeEvent.initialSession ||
          e == AuthChangeEvent.tokenRefreshed) {
        if (kIsWeb) {
          _scheduleWebRefresh(force: true);
        } else {
          unawaited(refresh(force: true));
        }
      } else if (e == AuthChangeEvent.signedOut) {
        clear();
      }
    });
    if (uid != null && uid.isNotEmpty && uid != _boundUid) {
      _boundUid = uid;
      if (kIsWeb) {
        _scheduleWebRefresh(force: true);
      } else {
        unawaited(refresh(force: true));
      }
    } else if (uid == null) {
      clear();
    }
  }

  Timer? _webRefreshDebounce;

  void _scheduleWebRefresh({required bool force}) {
    if (!kIsWeb) return;
    _webRefreshDebounce?.cancel();
    _webRefreshDebounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(refresh(force: force));
    });
  }

  void clear() {
    if (!loaded &&
        !loading &&
        _boundUid == null &&
        accountType == 'user' &&
        organizationId == null &&
        !marketingFeatureAccess &&
        subscriptionRow == null &&
        marketOfferAllowance == null &&
        listingRequestsAllowance == null) {
      return;
    }
    _boundUid = null;
    loading = false;
    loaded = false;
    accountType = 'user';
    organizationId = null;
    marketingFeatureAccess = false;
    dealCompletionSubscriptionRequired = false;
    subscriptionRow = null;
    marketOfferAllowance = null;
    listingRequestsAllowance = null;
    final channel = _dealGateChannel;
    _dealGateChannel = null;
    if (channel != null) _sb.removeChannel(channel).ignore();
    notifyListeners();
  }

  /// جلب الحالة من الخادم — idempotent أثناء التحميل.
  Future<void> refresh({bool force = false}) async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) {
      clear();
      return;
    }
    if (!force && loaded && !loading) return;
    if (_refreshInFlight != null) {
      await _refreshInFlight;
      return;
    }

    loading = true;
    notifyListeners();

    _refreshInFlight = _loadSnapshot(uid);
    try {
      await _refreshInFlight;
    } finally {
      _refreshInFlight = null;
      loading = false;
      loaded = true;
      notifyListeners();
    }
  }

  Future<void> _loadSnapshot(String uid) async {
    try {
      final (at, oid) =
          await MarketingSubscriptionAccess.loadBillingContext(_sb);
      accountType = at;
      organizationId = oid;

      final svc = SubscriptionService(_sb);
      SubscriptionService.invalidateSubscriptionCache();

      final results = await Future.wait<Object?>([
        svc.resolveBillingContext(),
        svc.getCurrentSubscription(organizationId: oid),
        IndividualMarketOfferService(_sb).currentAllowance(
          accountType: at,
          organizationId: oid,
        ),
        svc.fetchListingRequestsAllowance(organizationId: oid),
        svc.myEntitlements(),
      ]);

      final ctx = results[0];
      subscriptionRow = results[1] as Map<String, dynamic>?;
      marketOfferAllowance = results[2] as IndividualMarketOfferAllowance;
      final listingRaw = results[3] as Map<String, dynamic>;
      final entitlements = results[4] is Map
          ? Map<String, dynamic>.from(results[4] as Map)
          : <String, dynamic>{};

      if (ctx is SubscriptionBillingContext) {
        marketingFeatureAccess = ctx.ok && ctx.hasMarketingFeatureAccess;
      }
      if (entitlements['ok'] == true && entitlements['active'] == true) {
        marketingFeatureAccess =
            entitlements['can_use_marketing_workflow'] == true ||
                marketingFeatureAccess;
      }
      if (!marketingFeatureAccess) {
        marketingFeatureAccess =
            SubscriptionService.subscriptionRowGrantsMarketingAccess(
          subscriptionRow,
        );
      }

      listingRequestsAllowance = ListingRequestsAllowance.fromRpc(listingRaw);
      try {
        final gateRaw = await _sb.rpc('get_development_deal_completion_gate');
        if (gateRaw is Map) {
          if (gateRaw['subscription_required'] is bool) {
            dealCompletionSubscriptionRequired =
                gateRaw['subscription_required'] as bool;
          } else {
            dealCompletionSubscriptionRequired =
                gateRaw['enabled'] == false;
          }
        }
      } catch (_) {
        // Development fallback remains enabled until a server setting is available.
      }
    } catch (_) {
      // احتفظ بآخر لقطة إن وُجدت؛ loaded=true لتجنّب حلقة إعادة المحاولة.
    }
  }

  @override
  void dispose() {
    _subEvents?.cancel();
    _authSub?.cancel();
    final channel = _dealGateChannel;
    _dealGateChannel = null;
    if (channel != null) _sb.removeChannel(channel).ignore();
    super.dispose();
  }
}
