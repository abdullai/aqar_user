import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/app_config.dart';
import '../core/subscription/subscription_billing_context.dart';
import '../core/workflow/app_role_helper.dart';
import 'payment_service.dart';

/// اشتراكات الباقات + ربط وهمي بالدفع (حتى ربط بوابة معتمدة).
class SubscriptionService {
  SubscriptionService(this._sb);

  final SupabaseClient _sb;
  PaymentService? _pay;

  /// يمنع إغراق المتصفح/PostgREST عند فشل الاستعلام (مثلاً 500 من سياسة أو مخطط).
  static DateTime? _currentSubFetchCooldownUntil;
  static final Map<String, Future<Map<String, dynamic>?>> _currentSubInFlight =
      {};

  /// آخر اشتراك ناجح لكل مفتاح — يُعاد أثناء cooldown بدل null (كان يُظهر «التجربة مستنفذة» بعد التفعيل مباشرة).
  static final Map<String, Map<String, dynamic>?> _currentSubCache = {};

  /// كتالوج الباقات لآخر فتح — أول دخول للاشتراكات يعرضه فوراً ثم يُحدَّث بصمت.
  static final Map<String, List<Map<String, dynamic>>> planCatalogMemory = {};

  static String planCatalogKey(String uid, String? accountType) =>
      '${uid.trim()}|${(accountType ?? '').trim().toLowerCase()}';

  /// قناة Realtime وحيدة لكل user_id — تبثّ تحديثات الاشتراك على كل
  /// أجهزة المستخدم (متصفحات/تطبيقات) فوراً بعد أي عملية دفع/تعديل/إنشاء.
  static RealtimeChannel? _subscriptionsRealtimeChannel;
  static String? _subscriptionsRealtimeUid;
  static final StreamController<Map<String, dynamic>>
      _subscriptionEventsController =
      StreamController<Map<String, dynamic>>.broadcast();

  /// تيار تحديثات الاشتراك الفورية — يُستهلَك من lobby/dashboard لإعادة
  /// التحميل تلقائياً (لا polling).
  static Stream<Map<String, dynamic>> get subscriptionEvents =>
      _subscriptionEventsController.stream;

  /// يُشغَّل مرة واحدة عند الدخول (في main.dart أو dashboard) — لتفعيل
  /// قناة Realtime لاشتراكات هذا المستخدم.
  static void ensureRealtimeChannelFor(SupabaseClient client, String uid) {
    if (uid.isEmpty) return;
    if (_subscriptionsRealtimeUid == uid &&
        _subscriptionsRealtimeChannel != null) {
      return;
    }
    try {
      _subscriptionsRealtimeChannel?.unsubscribe();
    } catch (_) {}
    _subscriptionsRealtimeUid = uid;
    final ch = client.channel('user_subscriptions_$uid');
    ch.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'user_subscriptions',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'user_id',
        value: uid,
      ),
      callback: (payload) {
        invalidateSubscriptionCache();
        _subscriptionEventsController.add({
          'event': payload.eventType.name,
          'row': payload.newRecord,
        });
      },
    );
    ch.subscribe();
    _subscriptionsRealtimeChannel = ch;
  }

  /// يُغلَق عند تسجيل الخروج لمنع تسريب الاشتراك بين المستخدمين على نفس التبويب.
  static void teardownRealtimeChannel() {
    try {
      _subscriptionsRealtimeChannel?.unsubscribe();
    } catch (_) {}
    _subscriptionsRealtimeChannel = null;
    _subscriptionsRealtimeUid = null;
  }

  PaymentService get _payments => _pay ??= PaymentService(_sb);

  static const _plans = 'subscription_plans';
  static const _subs = 'user_subscriptions';
  static const _extra = 'extra_seats_requests';
  static const _lifecycle = 'subscription_lifecycle_events';
  static const _retentionPrompts = 'user_subscription_retention_prompts';

  User? get _user => _sb.auth.currentUser;

  /// نهاية الفترة المدفوعة (حدّ علوي **حصري**): صالح ما دام [DateTime.now().toUtc().isBefore(endsAt)].
  static DateTime? subscriptionExclusiveEndUtc(Map<String, dynamic>? row) {
    if (row == null) return null;
    final raw = row['ends_at'];
    if (raw != null) {
      final p = _parseDateField(raw);
      return p?.toUtc();
    }
    final ed = _parseDateField(row['end_date']);
    if (ed == null) return null;
    final u = ed.isUtc ? ed : ed.toUtc();
    return DateTime.utc(u.year, u.month, u.day).add(const Duration(days: 1));
  }

  static DateTime? subscriptionStartsAtUtc(Map<String, dynamic>? row) {
    if (row == null) return null;
    final raw = row['starts_at'];
    if (raw != null) {
      final p = _parseDateField(raw);
      return p?.toUtc();
    }
    final sd = _parseDateField(row['start_date']);
    if (sd == null) return null;
    return sd.isUtc ? sd : sd.toUtc();
  }

  static DateTime? _parseDateField(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  /// اشتراك يسمح بميزات التسويق (نشر، تعاقد، تصاريح): مدفوع أو تجربة فعّالة.
  static bool subscriptionRowGrantsMarketingAccess(Map<String, dynamic>? row) {
    if (AppConfig.devBypassSubscriptionGate) return true;
    if (subscriptionRowInPaidAccess(row)) return true;
    return isActiveTrial(row);
  }

  /// اشتراك يسمح بتقديم عروض التسويق: `active` أو `cancelled` ما دامت [ends_at] لم تُتجاوَز (حصري بالثواني).
  ///
  /// يفضّل [resolve_subscription_billing_context] أولاً (يشمل اشتراك مالك المنشأة
  /// لأعضاء الفريق) ثم يُكمّل بجلب صف الاشتراك من العميل.
  Future<bool> hasActiveMarketingSubscriptionAccess({
    String? organizationId,
  }) async {
    if (AppConfig.devBypassSubscriptionGate) return true;
    try {
      final ctx = await resolveBillingContext();
      if (ctx.ok && ctx.hasMarketingFeatureAccess) return true;
    } catch (_) {}
    final row = await getCurrentSubscription(organizationId: organizationId);
    return subscriptionRowGrantsMarketingAccess(row);
  }

  Future<void> logLifecycleEvent({
    required String eventType,
    String? organizationId,
    String? subscriptionId,
    Map<String, dynamic>? payload,
  }) async {
    final uid = _user?.id;
    if (uid == null) return;
    try {
      await _sb.from(_lifecycle).insert({
        'user_id': uid,
        'organization_id': (organizationId != null && organizationId.isNotEmpty)
            ? organizationId
            : null,
        'subscription_id': (subscriptionId != null && subscriptionId.isNotEmpty)
            ? subscriptionId
            : null,
        'event_type': eventType,
        'payload': payload ?? const <String, dynamic>{},
      });
    } catch (_) {}
  }

  Future<bool> hasRetentionOfferBeenUsed() async {
    final uid = _user?.id;
    if (uid == null) return true;
    try {
      final row = await _sb
          .from(_retentionPrompts)
          .select('user_id')
          .eq('user_id', uid)
          .maybeSingle();
      return row != null;
    } catch (_) {
      return true;
    }
  }

  Future<void> markRetentionOfferShown() async {
    final uid = _user?.id;
    if (uid == null) return;
    try {
      await _sb.from(_retentionPrompts).insert({'user_id': uid});
    } catch (_) {}
  }

  /// بعد الدفع أو من أي شاشة: إبطال تهدئة الاستعلام حتى يُعاد جلب الاشتراك فوراً.
  static void invalidateSubscriptionCache() {
    _currentSubFetchCooldownUntil = null;
    _currentSubInFlight.clear();
    _currentSubCache.clear();
  }

  /// يطابق أعمدة `subscription_plans.user_type` في قاعدة البيانات.
  static String planUserTypeForAccountType(String? accountType) {
    if (AppRoleHelper.isPhotographerAccount(accountType)) {
      return 'photographer';
    }
    final k = AppRoleHelper.fromAccountType(accountType);
    switch (k) {
      case AppRoleKind.marketer:
        return 'marketer';
      case AppRoleKind.realEstateOffice:
      case AppRoleKind.agency:
        return 'office';
      case AppRoleKind.realEstateCompany:
        return 'company';
      case AppRoleKind.realEstateInstitution:
        return 'institution';
      case AppRoleKind.ownerIndividual:
      case AppRoleKind.publicUser:
        return 'individual';
    }
  }

  /// تسمية نوع الحساب في شاشة الباقات.
  static String planAudienceLabel({required bool isAr, String? accountType}) {
    if (AppRoleHelper.isPhotographerAccount(accountType)) {
      return isAr ? 'مصور عقاري' : 'Property photographer';
    }
    switch (AppRoleHelper.fromAccountType(accountType)) {
      case AppRoleKind.marketer:
        return isAr ? 'مسوّق عقاري فردي' : 'Independent marketer';
      case AppRoleKind.realEstateOffice:
      case AppRoleKind.agency:
        return isAr ? 'مكتب عقاري' : 'Real estate office';
      case AppRoleKind.realEstateInstitution:
        return isAr ? 'مؤسسة عقارية' : 'Real estate institution';
      case AppRoleKind.realEstateCompany:
        return isAr ? 'شركة عقارية' : 'Real estate company';
      case AppRoleKind.ownerIndividual:
        return isAr ? 'شريك عقاري (مالك/معلن)' : 'Real estate partner (owner)';
      case AppRoleKind.publicUser:
        return isAr ? 'مستخدم' : 'User';
    }
  }

  /// أي رتب من sort_order تظهر لهذا الحساب — السياسة المعتمدة v6
  /// (2026-06-02): «باقة رئيسية + توب-أب الطلبات + تجريبية» لكل دور.
  ///
  ///   • المسوّق الفردي     → الأساسية (1) + الشامل (4) + توب-أب طلبات (21/22/23)
  ///   • المكتب / الوكالة   → الاحترافية (2) + الشامل (4) + توب-أب طلبات (21/22/23)
  ///   • المؤسسة            → الاحترافية (2) + الشامل (4) + توب-أب طلبات (21/22/23)
  ///   • الشركة             → المميّزة (3) + الشامل (4)
  ///   • المالك الفردي / المستخدم العام → الشريك (1) + الشامل (14) + توب-أب صفقات (11/12/13)
  static List<int> allowedSortOrdersForAccountType(String? accountType) {
    if (AppRoleHelper.isPhotographerAccount(accountType)) {
      return const [31, 32, 33];
    }
    final k = AppRoleHelper.fromAccountType(accountType);
    switch (k) {
      case AppRoleKind.marketer:
        return const [1, 4, 11, 12, 16, 21, 22, 24];
      case AppRoleKind.realEstateOffice:
      case AppRoleKind.realEstateInstitution:
      case AppRoleKind.agency:
        return const [2, 4, 11, 12, 16, 21, 22, 24];
      case AppRoleKind.realEstateCompany:
        return const [3, 4, 11, 12, 16, 24];
      case AppRoleKind.ownerIndividual:
      case AppRoleKind.publicUser:
        return const [1, 14, 11, 12, 15, 16, 23];
    }
  }

  /// باقة «الشامل» — فرد (14) أو أدوار تسويقية (4).
  static bool isComprehensivePlanSortOrder(int sortOrder) =>
      sortOrder == 4 || sortOrder == 14;

  /// باقة رئيسية (ليست توب-أب عروض/طلبات).
  static bool isMainPlanSortOrder(int sortOrder) {
    if (isMarketOffersTopUpSortOrder(sortOrder) ||
        isListingRequestsTopUpSortOrder(sortOrder)) {
      return false;
    }
    return sortOrder == 1 ||
        sortOrder == 2 ||
        sortOrder == 3 ||
        sortOrder == 4 ||
        sortOrder == 14 ||
        sortOrder == 15 ||
        sortOrder == 31 ||
        sortOrder == 32 ||
        sortOrder == 33;
  }

  /// هل هذا sort_order تَوب-أب طلبات عقارية إضافية؟
  static bool isListingRequestsTopUpSortOrder(int sortOrder) =>
      sortOrder == 21 || sortOrder == 22 || sortOrder == 23 || sortOrder == 24;

  /// هل هذا sort_order توب-أب عروض السوق (للفرد)؟
  static bool isMarketOffersTopUpSortOrder(int sortOrder) =>
      sortOrder == 11 || sortOrder == 12 || sortOrder == 13 || sortOrder == 16;

  /// يحوّل استجابة [list_subscription_catalog_plans] إلى قائمة صفوف.
  static List<Map<String, dynamic>> _plansFromCatalogRpc(dynamic raw) {
    if (raw is! Map) return const [];
    final m = Map<String, dynamic>.from(
      raw.map((k, v) => MapEntry(k.toString(), v)),
    );
    if (m['ok'] != true) return const [];
    final plans = m['plans'];
    if (plans is! List) return const [];
    return plans
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((p) => p['is_trial_plan'] != true)
        .toList();
  }

  static List<Map<String, dynamic>> _dedupePlansByCatalogIdentity(
    List<Map<String, dynamic>> rows,
  ) {
    final byIdentity = <String, Map<String, dynamic>>{};
    for (final p in rows) {
      if (p['is_trial_plan'] == true) continue;
      final n = int.tryParse('${p['sort_order'] ?? 0}') ?? 0;
      final audience = '${p['user_type'] ?? ''}'.trim().toLowerCase();
      final program =
          '${p['plan_program'] ?? 'monthly'}'.trim().toLowerCase();
      byIdentity.putIfAbsent('$audience:$n:$program', () => p);
    }
    final plans = byIdentity.values.toList();
    plans.sort((a, b) {
      final sortA = int.tryParse('${a['sort_order'] ?? 0}') ?? 0;
      final sortB = int.tryParse('${b['sort_order'] ?? 0}') ?? 0;
      final bySort = sortA.compareTo(sortB);
      if (bySort != 0) return bySort;
      return '${a['plan_program'] ?? 'monthly'}'
          .compareTo('${b['plan_program'] ?? 'monthly'}');
    });
    return plans;
  }

  /// يُبقي باقات [accountType] فقط — لا تُعرض باقة دور آخر حتى لو رجعها RPC.
  static List<Map<String, dynamic>> filterCatalogPlansForAccountType(
    List<Map<String, dynamic>> rows,
    String? accountType,
  ) {
    final t = planUserTypeForAccountType(accountType);
    final allowed = allowedSortOrdersForAccountType(accountType);
    if (allowed.isEmpty) return const [];
    final filtered = <Map<String, dynamic>>[];
    for (final p in rows) {
      if (p['is_trial_plan'] == true) continue;
      final ut = '${p['user_type'] ?? ''}'.trim().toLowerCase();
      if (ut.isNotEmpty && ut != t) continue;
      final n = int.tryParse('${p['sort_order'] ?? 0}') ?? 0;
      if (!allowed.contains(n)) continue;
      filtered.add(p);
    }
    return _dedupePlansByCatalogIdentity(filtered);
  }

  Future<List<Map<String, dynamic>>> fetchPlansByUserType(
    String? accountType,
  ) async {
    final rpc = await _sb.rpc(
      'list_subscription_catalog_plans',
      params: {'p_account_type': accountType},
    );
    return _dedupePlansByCatalogIdentity(_plansFromCatalogRpc(rpc));
  }

  /// هل استخدم المستخدم التجربة المجانية من قبل؟ (RPC has_user_used_trial)
  Future<bool> hasUserUsedTrial() async {
    if (_user?.id == null) return true;
    try {
      final res = await _sb.rpc('has_user_used_trial');
      if (res is bool) return res;
      return res?.toString().toLowerCase() == 'true';
    } catch (_) {
      // عند فشل RPC لا نُخفِ التجربة — يُعاد الفحص من سياق الفوترة.
      return false;
    }
  }

  Future<bool> hasPhotographerTrialBeenUsed() async {
    if (_user?.id == null) return true;
    try {
      final res = await _sb.rpc('photographer_trial_already_used');
      if (res is bool) return res;
      return res?.toString().toLowerCase() == 'true';
    } catch (_) {
      return true;
    }
  }

  /// تفعيل تجربة 3 أيام (مرة واحدة). يستدعي activate_marketing_trial_subscription.
  Future<Map<String, dynamic>> activateMarketingTrialSubscription() async {
    try {
      final res = await _sb.rpc('activate_marketing_trial_subscription');
      if (res is Map) {
        return Map<String, dynamic>.from(
          res.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
      return {'ok': false, 'error': 'unexpected_response'};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> activatePhotographerTrialSubscription() async {
    try {
      final res = await _sb.rpc('activate_photographer_trial_subscription');
      if (res is Map) {
        return Map<String, dynamic>.from(
          res.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
      return {'ok': false, 'error': 'unexpected_response'};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  /// هل هذا اشتراك تجريبي؟
  static bool isTrialSubscription(Map<String, dynamic>? row) {
    if (row == null) return false;
    final v = row['is_trial'];
    if (v is bool) return v;
    return '${v ?? ''}'.trim().toLowerCase() == 'true';
  }

  /// هل التجربة فعّالة الآن (is_trial=true وفي الفترة المدفوعة)؟
  static bool isActiveTrial(Map<String, dynamic>? row) {
    if (row == null) return false;
    if (!isTrialSubscription(row)) return false;
    final end = subscriptionExclusiveEndUtc(row);
    if (end == null) return false;
    return end.isAfter(DateTime.now().toUtc());
  }

  /// هل التجربة انتهت (is_trial=true لكن خارج الفترة)؟
  static bool isExpiredTrial(Map<String, dynamic>? row) {
    if (row == null) return false;
    if (!isTrialSubscription(row)) return false;
    final end = subscriptionExclusiveEndUtc(row);
    if (end == null) return true;
    return !end.isAfter(DateTime.now().toUtc());
  }

  Future<Map<String, dynamic>?> getPlanById(String planId) async {
    try {
      final row =
          await _sb.from(_plans).select().eq('id', planId).maybeSingle();
      if (row == null) return null;
      return Map<String, dynamic>.from(row as Map);
    } catch (_) {
      return null;
    }
  }

  /// أحدث اشتراك يخص المستخدم (شخصي أو منشأة محددة).
  Future<Map<String, dynamic>?> getCurrentSubscription({
    String? organizationId,
  }) async {
    final uid = _user?.id;
    if (uid == null) return null;

    final key =
        '$uid|${organizationId == null || organizationId.isEmpty ? '' : organizationId}';

    final cool = _currentSubFetchCooldownUntil;
    if (cool != null && DateTime.now().isBefore(cool)) {
      final cached = _currentSubCache[key];
      if (cached != null && subscriptionRowGrantsMarketingAccess(cached)) {
        return cached;
      }
    }

    final inflight = _currentSubInFlight[key];
    if (inflight != null) {
      return inflight;
    }

    final run = _fetchCurrentSubscriptionOnce(
      uid,
      organizationId: organizationId,
      cacheKey: key,
    );
    _currentSubInFlight[key] = run;
    try {
      return await run;
    } finally {
      _currentSubInFlight.remove(key);
    }
  }

  /// Latest subscription for an opted-in service audience, separate from the
  /// user's primary account plan (for example, photographer on an owner account).
  Future<Map<String, dynamic>?> getCurrentSubscriptionForPlanUserType(
    String userType,
  ) async {
    final uid = _user?.id;
    if (uid == null) return null;
    final audience = userType.trim().toLowerCase();
    if (audience.isEmpty) return null;

    try {
      final rows = await _loadSubscriptionRowsForContext(
        uid,
        withPlan: true,
      );
      final matching = <Map<String, dynamic>>[];
      for (final raw in rows) {
        final row = Map<String, dynamic>.from(raw as Map);
        final planRaw = row['plan'];
        if (planRaw is! Map) continue;
        final plan = Map<String, dynamic>.from(planRaw);
        if ('${plan['user_type'] ?? ''}'.trim().toLowerCase() == audience) {
          matching.add(row);
        }
      }
      return pickPreferredSubscriptionRow(matching);
    } catch (_) {
      return null;
    }
  }

  /// Purchase actions require a fresh read and must not treat a failed query
  /// or a cached subscription as proof that no subscription exists.
  Future<Map<String, dynamic>?> getVerifiedCurrentSubscription({
    String? organizationId,
    String? planUserType,
  }) async {
    final uid = _user?.id;
    if (uid == null) throw StateError('Authentication required');
    final rows = await _loadSubscriptionRowsForContext(
      uid,
      organizationId: organizationId,
      withPlan: true,
    );
    if (planUserType == null) return pickPreferredSubscriptionRow(rows);
    final audience = planUserType.trim().toLowerCase();
    if (audience.isEmpty) {
      throw ArgumentError.value(planUserType, 'planUserType');
    }
    final matching = rows.where((raw) {
      final row = Map<String, dynamic>.from(raw as Map);
      if (row['is_topup'] == true) return false;
      final plan = row['plan'];
      if (plan is! Map || '${plan['user_type'] ?? ''}'.trim().isEmpty) {
        throw StateError('Subscription plan audience unavailable');
      }
      return '${plan['user_type']}'.trim().toLowerCase() == audience;
    }).toList();
    return pickPreferredSubscriptionRow(matching);
  }

  /// يفضّل اشتراكاً يمنح وصولاً فعلياً (مدفوع أو تجربة)؛ وإلا أحدث صف.
  static Map<String, dynamic>? pickPreferredSubscriptionRow(
      List<dynamic> rows) {
    if (rows.isEmpty) return null;
    Map<String, dynamic>? bestAccess;
    DateTime? bestEnd;
    Map<String, dynamic>? latest;
    DateTime? latestEnd;
    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw as Map);
      if (row['is_topup'] == true) continue;
      final end = subscriptionExclusiveEndUtc(row);
      final plan = row['plan'] is Map
          ? Map<String, dynamic>.from(row['plan'] as Map)
          : const <String, dynamic>{};
      final isLifetime = row['is_lifetime'] == true ||
          '${plan['plan_program'] ?? ''}'.trim() == 'lifetime_one_time';
      if (end != null && (latestEnd == null || end.isAfter(latestEnd))) {
        latestEnd = end;
        latest = row;
      }
      if (!subscriptionRowGrantsMarketingAccess(row) ||
          (end == null && !isLifetime)) {
        continue;
      }
      if (isLifetime) {
        bestAccess = row;
        bestEnd = null;
        continue;
      }
      if (bestEnd == null && bestAccess != null) continue;
      if (bestEnd == null || end!.isAfter(bestEnd)) {
        bestEnd = end;
        bestAccess = row;
      }
    }
    return bestAccess ?? latest;
  }

  /// اشتراك شخصي (organization_id IS NULL) + اشتراك المنشأة إن وُجد.
  Future<List<dynamic>> _loadSubscriptionRowsForContext(
    String uid, {
    String? organizationId,
    bool withPlan = true,
  }) async {
    final personal = await _querySubscriptionRows(
      uid,
      organizationId: null,
      withPlan: withPlan,
    );
    if (organizationId == null || organizationId.isEmpty) {
      return personal;
    }
    final org = await _querySubscriptionRows(
      uid,
      organizationId: organizationId,
      withPlan: withPlan,
    );
    return [...personal, ...org];
  }

  Future<List<dynamic>> _querySubscriptionRows(
    String uid, {
    String? organizationId,
    bool withPlan = true,
  }) async {
    final select = withPlan ? '*, plan:subscription_plans(*)' : '*';
    var q = _sb.from(_subs).select(select).eq('user_id', uid);
    if (organizationId != null && organizationId.isNotEmpty) {
      q = q.eq('organization_id', organizationId);
    } else {
      q = q.filter('organization_id', 'is', 'null');
    }
    return await q
        .order('end_date', ascending: false)
        .limit(25)
        .timeout(const Duration(seconds: 5)) as List;
  }

  Future<Map<String, dynamic>?> _fetchCurrentSubscriptionOnce(
    String uid, {
    String? organizationId,
    required String cacheKey,
  }) async {
    void armCooldown() {
      _currentSubFetchCooldownUntil =
          DateTime.now().add(const Duration(seconds: 90));
    }

    void storeCache(Map<String, dynamic>? row) {
      _currentSubCache[cacheKey] = row;
    }

    try {
      final list = await _loadSubscriptionRowsForContext(
        uid,
        organizationId: organizationId,
        withPlan: true,
      );
      var picked = pickPreferredSubscriptionRow(list);
      if (picked != null && subscriptionRowGrantsMarketingAccess(picked)) {
        _currentSubFetchCooldownUntil = null;
        storeCache(picked);
        return picked;
      }
      if (picked != null) {
        _currentSubFetchCooldownUntil = null;
        storeCache(picked);
        return picked;
      }
      _currentSubFetchCooldownUntil = null;
      storeCache(null);
    } catch (_) {
      try {
        final list2 = await _loadSubscriptionRowsForContext(
          uid,
          organizationId: organizationId,
          withPlan: false,
        );
        final picked = pickPreferredSubscriptionRow(list2);
        if (picked != null) {
          _currentSubFetchCooldownUntil = null;
          storeCache(picked);
          return picked;
        }
        _currentSubFetchCooldownUntil = null;
        storeCache(null);
      } catch (_) {
        armCooldown();
        final cached = _currentSubCache[cacheKey];
        if (cached != null && subscriptionRowGrantsMarketingAccess(cached)) {
          return cached;
        }
        return null;
      }
    }
    return null;
  }

  /// شارة قائمة الاشتراك: لا نعرض رقماً غامضاً عند قرب الانتهاء.
  Future<int> subscriptionMenuBadge({
    String? organizationId,
  }) async {
    return 0;
  }

  /// ترتيب الباقة في الجدول — الأعلى = باقة أعلى (للترقية).
  static int planSortOrder(Map<String, dynamic>? plan) =>
      int.tryParse('${plan?['sort_order'] ?? 0}') ?? 0;

  /// حصة طلبات الإعلان (الباقة الرئيسية + الإضافات).
  Future<Map<String, dynamic>> fetchListingRequestsAllowance({
    String? organizationId,
  }) async {
    try {
      final dynamic res = await _sb.rpc(
        'listing_requests_unified_allowance',
        params: {
          if (organizationId != null && organizationId.trim().isNotEmpty)
            'p_organization_id': organizationId.trim(),
        },
      );
      if (res is Map) {
        return Map<String, dynamic>.from(
          res.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
      return {'ok': false};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  /// فترة مدفوعة فعّالة (نشط أو ملغى حتى [ends_at] حصرية: صالح ما دام now < ends_at.
  static bool subscriptionRowInPaidAccess(Map<String, dynamic>? row) {
    if (AppConfig.devBypassSubscriptionGate) return true;
    if (row == null) return false;
    final st = '${row['status'] ?? ''}'.trim().toLowerCase();
    if (st == 'pending' || st == 'expired') return false;
    final plan = row['plan'] is Map
        ? Map<String, dynamic>.from(row['plan'] as Map)
        : const <String, dynamic>{};
    final isLifetime = row['is_lifetime'] == true ||
        '${plan['plan_program'] ?? ''}'.trim() == 'lifetime_one_time';
    if (isLifetime) return st == 'active' || st == 'cancelled';
    final end = subscriptionExclusiveEndUtc(row);
    if (end == null) return false;
    final now = DateTime.now().toUtc();
    if (!now.isBefore(end)) return false;
    return st == 'active' || st == 'cancelled';
  }

  /// تاريخ النهاية الظاهر للمستخدم مضى (يوم التقويم المحلي). لا يشمل الباقة مدى الحياة.
  static bool subscriptionCalendarDayEnded(Map<String, dynamic>? row) {
    if (row == null) return false;
    final plan = row['plan'] is Map
        ? Map<String, dynamic>.from(row['plan'] as Map)
        : const <String, dynamic>{};
    final isLifetime = row['is_lifetime'] == true ||
        '${plan['plan_program'] ?? ''}'.trim() == 'lifetime_one_time';
    if (isLifetime) return false;
    final raw = row['cancellation_effective_at'] ??
        row['end_date'] ??
        row['ends_at'];
    final ed = _parseDateField(raw);
    if (ed == null) return false;
    final local = ed.toLocal();
    final endDay = DateTime(local.year, local.month, local.day);
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return endDay.isBefore(today);
  }

  static bool subscriptionAutoRenewEnabled(Map<String, dynamic>? row) {
    if (row == null) return false;
    final v = row['auto_renew'];
    if (v is bool) return v;
    return '${v ?? ''}'.trim().toLowerCase() == 'true';
  }

  static bool subscriptionRenewalFailureFlag(Map<String, dynamic>? row) {
    if (row == null) return false;
    if (row['auto_renew_last_failure_at'] != null) return true;
    return '${row['auto_renew_last_failure_reason'] ?? ''}'.trim().isNotEmpty;
  }

  /// رصيد تقريبي للفترة المتبقية (نسبة الزمن المتبقي × سعر الفترة الحالية).
  static double prorationCreditRemaining(
    Map<String, dynamic> subscriptionRow,
    double fullPeriodPrice,
  ) {
    if (fullPeriodPrice <= 0) return 0;
    final end = subscriptionExclusiveEndUtc(subscriptionRow);
    final start = subscriptionStartsAtUtc(subscriptionRow);
    if (end == null || start == null) return 0;
    final now = DateTime.now().toUtc();
    if (!now.isBefore(end)) return 0;
    final totalSec = end.difference(start).inSeconds;
    if (totalSec <= 0) return 0;
    final remSec = end.difference(now).inSeconds.clamp(0, totalSec);
    return fullPeriodPrice * (remSec / totalSec);
  }

  /// مبلغ مستحق عند تغيير الباقة أو الفترة (سعر الجديد − رصيد المتبقي).
  static double computePlanChangeCharge({
    required Map<String, dynamic> subscriptionRow,
    required Map<String, dynamic> oldPlan,
    required Map<String, dynamic> newPlan,
    required String targetPeriod,
  }) {
    final curPeriod = '${subscriptionRow['period'] ?? 'monthly'}';
    final oldUnit = curPeriod == 'yearly'
        ? _toDouble(oldPlan['price_yearly'])
        : _toDouble(oldPlan['price_monthly']);
    final newUnit = targetPeriod == 'yearly'
        ? _toDouble(newPlan['price_yearly'])
        : _toDouble(newPlan['price_monthly']);
    final credit = prorationCreditRemaining(subscriptionRow, oldUnit);
    final raw = newUnit - credit;
    return double.parse(raw.clamp(0, 1e12).toStringAsFixed(2));
  }

  Future<Map<String, dynamic>> _validateNewSubscriptionEligibility({
    required String planId,
    required String period,
    String? organizationId,
  }) async {
    // طبقة 1: استدعِ RPC الحراسة في DB (مصدر الحقيقة) مع تمرير plan_id
    // ليَعرف الخادم إن كانت الباقة top-up (يُسمح بها مع رئيسية فعّالة).
    try {
      final res = await _sb.rpc(
        'subscription_can_subscribe',
        params: {'p_target_plan_id': planId},
      );
      if (res is Map) {
        final m = Map<String, dynamic>.from(res);
        if (m['can_subscribe'] != true) {
          final reason = '${m['reason'] ?? ''}';
          if (reason == 'team_member_uses_owner_subscription') {
            return {
              'ok': false,
              'error': 'team_member_not_allowed_to_subscribe'
            };
          }
          if (reason == 'topup_requires_main_subscription') {
            return {'ok': false, 'error': 'topup_requires_main_subscription'};
          }
          if (reason == 'already_active_subscription') {
            final upgradeOnly = m['upgrade_only'] == true;
            return {
              'ok': false,
              'error':
                  upgradeOnly ? 'use_upgrade_flow' : 'active_plan_conflict',
            };
          }
        } else {
          // top-up مسموح به → اقفز فوق الفحوص المحلية (تُعتبر باقات إضافية).
          if (m['topup_purchase'] == true) return {'ok': true, 'topup': true};
        }
      }
    } catch (_) {}

    // طبقة 2: مقارنة محلّية كاحتياط
    final targetPlan = await getPlanById(planId);
    final cur = '${targetPlan?['user_type'] ?? ''}'.trim().toLowerCase() ==
            'photographer'
        ? await getCurrentSubscriptionForPlanUserType('photographer')
        : await getCurrentSubscription(organizationId: organizationId);
    if (!subscriptionRowInPaidAccess(cur)) return {'ok': true};
    final curPlanId = '${cur!['plan_id'] ?? ''}'.trim();
    if (curPlanId != planId) {
      final oldP = await getPlanById(curPlanId);
      final newP = await getPlanById(planId);
      final o = planSortOrder(oldP);
      final n = planSortOrder(newP);
      if (n > o) {
        return {'ok': false, 'error': 'use_upgrade_flow'};
      }
      return {'ok': false, 'error': 'active_plan_conflict'};
    }
    final curPeriod = '${cur['period'] ?? ''}'.trim();
    if (curPeriod == period) {
      return {'ok': false, 'error': 'duplicate_active_same_plan'};
    }
    return {'ok': false, 'error': 'use_period_switch_flow'};
  }

  /// خصم تفعيل الدفع التلقائي (10% — شهري فقط) — يقرأها من خطة الباقة.
  static double autoPayDiscountPercent(Map<String, dynamic>? plan) {
    final v = plan?['auto_pay_discount_percent'];
    if (v is num && v >= 0) return v.toDouble();
    return 10.0;
  }

  /// المبلغ المستحق بعد تطبيق خصم الدفع التلقائي إن كان مفعّلاً.
  static double computeAmountAfterAutoPayDiscount({
    required Map<String, dynamic> plan,
    required String period,
    required bool autoRenew,
  }) {
    final base = period == 'yearly'
        ? _toDouble(plan['price_yearly'])
        : _toDouble(plan['price_monthly']);
    if (!autoRenew || period != 'monthly') return base;
    final pct = autoPayDiscountPercent(plan);
    final factor = (1.0 - (pct / 100.0)).clamp(0.0, 1.0);
    return double.parse((base * factor).toStringAsFixed(2));
  }

  /// بوابة الميزات المدفوعة لأعضاء الفريق — تستدعي
  /// public.team_member_paid_feature_gate(). تُستخدم لفلترة الإجراءات في الواجهة.
  Future<Map<String, dynamic>> teamMemberPaidFeatureGate() async {
    try {
      final res = await _sb.rpc('team_member_paid_feature_gate');
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e', 'allow': false};
    }
    return const {'ok': false, 'allow': false};
  }

  /// عرض «خصم الاحتفاظ» مرّة واحدة لمالك الاشتراك عند ضغط «إلغاء».
  /// يُرجع: {ok, available, discount_percent, used_at, …}
  Future<Map<String, dynamic>> offerCancellationRetention(
      String subscriptionId) async {
    try {
      final res = await _sb.rpc(
        'subscription_offer_cancellation_retention',
        params: {'p_subscription_id': subscriptionId},
      );
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
    return const {'ok': false};
  }

  /// التحقّق سيرفر-سايد من نيّة الدفع قبل بدء أي تحصيل في Moyasar.
  /// يَفحص: الحد المعدّل، الأحقيّة، والمبلغ الكانوني.
  ///
  /// يُرجع `expected_amount` المُعتمَد من DB — استخدمه بدل أي حساب محلي.
  Future<Map<String, dynamic>> validatePaymentIntent({
    required String planId,
    required String period,
    required double amountSar,
    bool withAutoPay = false,
    String? upgradeSubscriptionId,
    String? idempotencyKey,
    String? promoCode,
  }) async {
    try {
      final res = await _sb.rpc(
        'validate_payment_intent',
        params: {
          'p_plan_id': planId,
          'p_period': period,
          'p_amount_sar': amountSar,
          'p_with_auto_pay': withAutoPay,
          'p_upgrade_subscription_id': upgradeSubscriptionId,
          'p_idempotency_key': idempotencyKey,
          if (promoCode != null && promoCode.trim().isNotEmpty)
            'p_promo_code': promoCode.trim(),
        },
      );
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
    return const {'ok': false, 'error': 'unexpected'};
  }

  /// عرض السعر النهائي المعتمد من الخادم — لا يُحجز الكود ولا يُستهلك.
  Future<Map<String, dynamic>> quoteCheckoutOffer({
    required String planId,
    required String period,
    bool withAutoPay = false,
    String? promoCode,
    String? upgradeSubscriptionId,
    String? purpose,
  }) async {
    try {
      final res = await _sb.rpc(
        'quote_checkout_offer',
        params: {
          'p_plan_id': planId,
          'p_period': period,
          'p_with_auto_pay': withAutoPay,
          if ((promoCode ?? '').trim().isNotEmpty)
            'p_promo_code': promoCode!.trim(),
          'p_upgrade_subscription_id': upgradeSubscriptionId,
          if ((purpose ?? '').trim().isNotEmpty) 'p_purpose': purpose!.trim(),
        },
      );
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
    return const {'ok': false, 'error': 'unexpected'};
  }

  Future<Map<String, dynamic>> listEligiblePromoCodes({
    required String planId,
    required String period,
    String sort = 'highest',
    String? upgradeSubscriptionId,
  }) async {
    try {
      final res = await _sb.rpc(
        'list_eligible_promo_codes',
        params: {
          'p_plan_id': planId,
          'p_period': period,
          'p_sort': sort,
          'p_upgrade_subscription_id': upgradeSubscriptionId,
        },
      );
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e', 'codes': const []};
    }
    return const {'ok': false, 'error': 'unexpected', 'codes': []};
  }

  Future<Map<String, dynamic>> quotePromoCode({
    required String code,
    required double amountSar,
    String? planId,
    String? period,
  }) async {
    try {
      final res = await _sb.rpc(
        'quote_promo_code',
        params: {
          'p_code': code.trim(),
          'p_amount_sar': amountSar,
          if ((planId ?? '').trim().isNotEmpty) 'p_plan_id': planId!.trim(),
          if ((period ?? '').trim().isNotEmpty) 'p_period': period!.trim(),
        },
      );
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
    return const {'ok': false, 'error': 'unexpected'};
  }

  Future<Map<String, dynamic>> redeemPromoCode({
    required String code,
    required String billingTransactionId,
  }) async {
    final bid = billingTransactionId.trim();
    if (code.trim().isEmpty || bid.isEmpty) {
      return const {'ok': false, 'error': 'bad_args'};
    }
    try {
      final res = await _sb.rpc(
        'redeem_promo_code',
        params: {
          'p_code': code.trim(),
          'p_billing_transaction_id': bid,
        },
      );
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
    return const {'ok': false, 'error': 'unexpected'};
  }

  Future<Map<String, dynamic>> applyPromoToPendingBilling({
    required String billingTransactionId,
    required String code,
  }) async {
    try {
      final res = await _sb.rpc(
        'apply_promo_to_pending_billing',
        params: {
          'p_billing_id': billingTransactionId,
          'p_code': code.trim(),
        },
      );
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
    return const {'ok': false, 'error': 'unexpected'};
  }

  Future<Map<String, dynamic>> promoCheckoutEligibility() async {
    try {
      final res = await _sb.rpc('promo_checkout_eligibility');
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
    return const {'ok': false, 'error': 'unexpected'};
  }

  Future<void> recordPaymentOutcome({
    required String event,
    String? planId,
    String? period,
    double? amountSar,
    Map<String, dynamic> payload = const {},
  }) async {
    try {
      await _sb.rpc(
        'record_payment_outcome',
        params: {
          'p_event': event,
          'p_plan_id': planId,
          'p_period': period,
          'p_amount_sar': amountSar,
          'p_payload': payload,
        },
      );
    } catch (_) {}
  }

  /// بعد دفع ميسّر: تحويل اشتراك شهري لنفس الباقة إلى سنوي مع تمديد [end_date].
  Future<Map<String, dynamic>> switchSubscriptionToYearlyAfterPayment({
    required String subscriptionId,
    required String verifiedBillingTransactionId,
    required double expectedChargeSar,
    String? organizationId,
    bool autoRenew = true,
  }) async {
    final uid = _user?.id;
    if (uid == null) return {'ok': false, 'error': 'auth'};
    Map<String, dynamic>? row;
    try {
      final raw = await _sb
          .from(_subs)
          .select('*, plan:subscription_plans(*)')
          .eq('id', subscriptionId)
          .eq('user_id', uid)
          .maybeSingle();
      if (raw != null) row = Map<String, dynamic>.from(raw as Map);
    } catch (_) {}
    if (row == null) return {'ok': false, 'error': 'not_found'};
    if (!subscriptionRowInPaidAccess(row)) {
      return {'ok': false, 'error': 'subscription_not_active'};
    }
    if ('${row['period'] ?? ''}'.trim() != 'monthly') {
      return {'ok': false, 'error': 'period_switch_monthly_only'};
    }
    final plan = row['plan'] is Map
        ? Map<String, dynamic>.from(row['plan'] as Map)
        : <String, dynamic>{};
    final expected = computePlanChangeCharge(
      subscriptionRow: row,
      oldPlan: plan,
      newPlan: plan,
      targetPeriod: 'yearly',
    );
    if ((expected - expectedChargeSar).abs() > 0.05) {
      return {'ok': false, 'error': 'amount_mismatch_reopen_plans'};
    }
    final billingId = verifiedBillingTransactionId.trim();
    final v = await _payments.verifyBillingTransactionPaid(
      billingTransactionId: billingId,
      expectedAmountSar: expectedChargeSar,
    );
    if (v['ok'] != true) {
      return {'ok': false, 'error': v['error'] ?? 'billing_not_paid'};
    }
    return fulfillPaidBilling(
      billingTransactionId: billingId,
      expectedAmountSar: expectedChargeSar,
      titleAr: 'تحويل إلى سنوي',
      titleEn: 'Switched to yearly billing',
    );
  }

  Future<Map<String, dynamic>> subscribeToPlan({
    required String planId,
    required String period,
    required String paymentMode,
    String? cardId,
    String? organizationId,
    String? titleAr,
    String? titleEn,
    String? verifiedBillingTransactionId,
    bool autoRenew = true,
    double? billedAmountSar,
  }) async {
    final uid = _user?.id;
    if (uid == null) return {'ok': false, 'error': 'auth'};
    final plan = await getPlanById(planId);
    if (plan == null) return {'ok': false, 'error': 'plan'};
    final basePrice = period == 'yearly'
        ? _toDouble(plan['price_yearly'])
        : _toDouble(plan['price_monthly']);
    // خصم الدفع التلقائي 10% — شهري فقط
    final applyAutoPay = autoRenew && period == 'monthly';
    final amount = applyAutoPay
        ? computeAmountAfterAutoPayDiscount(
            plan: plan,
            period: period,
            autoRenew: true,
          )
        : basePrice;
    final verifyAmount = billedAmountSar ?? amount;
    final billingId = verifiedBillingTransactionId?.trim() ?? '';
    if (billingId.isEmpty) {
      final gate = await _validateNewSubscriptionEligibility(
        planId: planId,
        period: period,
        organizationId: organizationId,
      );
      if (gate['ok'] != true) return gate;

      // طبقة أمنية ثالثة: تحقّق سيرفر-سايد من المبلغ + الحد المعدّل + سجِّل النيّة.
      final intent = await validatePaymentIntent(
        planId: planId,
        period: period,
        amountSar: verifyAmount,
        withAutoPay: applyAutoPay,
      );
      if (intent['ok'] != true) {
        return {
          'ok': false,
          'error': intent['error'] ?? 'payment_intent_invalid',
          'detail': intent,
        };
      }
    }
    Map<String, dynamic> payRes;
    if (billingId.isNotEmpty) {
      final v = await _payments.verifyBillingTransactionPaid(
        billingTransactionId: billingId,
        expectedAmountSar: verifyAmount,
      );
      if (v['ok'] != true) {
        return {'ok': false, 'error': v['error'] ?? 'billing_not_paid'};
      }
      payRes = {'ok': true, 'transaction_id': billingId};
    } else if (paymentMode == 'apple_pay') {
      payRes = await _payments.processApplePay(
        amount: amount,
        titleAr: titleAr,
        titleEn: titleEn,
        subscriptionId: null,
      );
    } else if (paymentMode == 'mada_pay') {
      if (cardId != null && cardId.trim().isNotEmpty) {
        payRes = await _payments.processPayment(
          amount: amount,
          cardId: cardId,
          paymentMethod: 'mada_pay',
          titleAr: titleAr,
          titleEn: titleEn,
        );
      } else {
        payRes = await _payments.processMadaPay(
          amount: amount,
          titleAr: titleAr,
          titleEn: titleEn,
          subscriptionId: null,
        );
      }
    } else {
      payRes = await _payments.processPayment(
        amount: amount,
        cardId: cardId,
        paymentMethod: 'card',
        titleAr: titleAr,
        titleEn: titleEn,
      );
    }
    if (payRes['ok'] != true) {
      return {'ok': false, 'error': payRes['error'] ?? 'payment_failed'};
    }
    final paidBillingId = billingId.isNotEmpty
        ? billingId
        : '${payRes['transaction_id'] ?? ''}'.trim();
    if (paidBillingId.isEmpty) {
      return {'ok': false, 'error': 'billing_required'};
    }
    return fulfillPaidBilling(
      billingTransactionId: paidBillingId,
      expectedAmountSar: verifyAmount,
      titleAr: titleAr,
      titleEn: titleEn,
    );
  }

  /// تفعيل خادمي بعد نجاح الفاتورة — لا يُنشئ الاشتراك من العميل.
  Future<Map<String, dynamic>> fulfillPaidBilling({
    required String billingTransactionId,
    double? expectedAmountSar,
    String? titleAr,
    String? titleEn,
  }) async {
    try {
      if (expectedAmountSar != null && expectedAmountSar > 0) {
        final v = await _payments.verifyBillingTransactionPaid(
          billingTransactionId: billingTransactionId,
          expectedAmountSar: expectedAmountSar,
        );
        if (v['ok'] != true) {
          return {'ok': false, 'error': v['error'] ?? 'billing_not_paid'};
        }
      }
      final res = await _sb.rpc(
        'fulfill_paid_billing',
        params: {'p_billing_transaction_id': billingTransactionId},
      );
      final map =
          res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      if (map['ok'] != true) {
        return {
          'ok': false,
          'error': '${map['error'] ?? 'fulfill_failed'}',
          'detail': map,
        };
      }
      if (expectedAmountSar != null) {
        await _payments.notifyBillingSuccessForTransaction(
          billingTransactionId: billingTransactionId,
          amount: expectedAmountSar,
          titleAr: titleAr,
          titleEn: titleEn,
        );
      }
      invalidateSubscriptionCache();
      return {
        'ok': true,
        'subscription_id': map['subscription_id'],
        'duplicate': map['duplicate'] == true,
      };
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> cancelSubscription(
    String subscriptionId, {
    String? organizationId,
    String? churnReasonKey,
    String? churnDetail,
  }) async {
    final uid = _user?.id;
    if (uid == null) return {'ok': false, 'error': 'auth'};
    try {
      final res = await _sb.rpc(
        'cancel_subscription',
        params: {
          'p_subscription_id': subscriptionId,
          'p_churn_reason_key': churnReasonKey,
          'p_churn_detail': churnDetail,
        },
      );
      final map =
          res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      if (map['ok'] != true) {
        return {'ok': false, 'error': '${map['error'] ?? 'cancel_failed'}'};
      }
      invalidateSubscriptionCache();
      return {'ok': true};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> renewSubscription({
    required String subscriptionId,
    required String paymentMode,
    String? cardId,
    String? verifiedBillingTransactionId,
    bool autoRenewAfterPayment = true,
  }) async {
    final uid = _user?.id;
    if (uid == null) return {'ok': false, 'error': 'auth'};
    Map<String, dynamic>? row;
    try {
      final raw = await _sb
          .from(_subs)
          .select('*, plan:subscription_plans(*)')
          .eq('id', subscriptionId)
          .eq('user_id', uid)
          .maybeSingle();
      if (raw != null) row = Map<String, dynamic>.from(raw as Map);
    } catch (_) {}
    if (row == null) return {'ok': false, 'error': 'not_found'};
    final plan = row['plan'] is Map
        ? Map<String, dynamic>.from(row['plan'] as Map)
        : <String, dynamic>{};
    final period = '${row['period'] ?? 'monthly'}';
    final amount = period == 'yearly'
        ? _toDouble(plan['price_yearly'])
        : _toDouble(plan['price_monthly']);
    Map<String, dynamic> payRes;
    final billingId = verifiedBillingTransactionId?.trim() ?? '';
    if (billingId.isNotEmpty) {
      final v = await _payments.verifyBillingTransactionPaid(
        billingTransactionId: billingId,
        expectedAmountSar: amount,
      );
      if (v['ok'] != true) {
        return {'ok': false, 'error': v['error'] ?? 'billing_not_paid'};
      }
      payRes = {'ok': true, 'transaction_id': billingId};
    } else if (paymentMode == 'apple_pay') {
      payRes = await _payments.processApplePay(
        amount: amount,
        subscriptionId: subscriptionId,
      );
    } else if (paymentMode == 'mada_pay') {
      if (cardId != null && cardId.trim().isNotEmpty) {
        payRes = await _payments.processPayment(
          amount: amount,
          cardId: cardId,
          subscriptionId: subscriptionId,
          paymentMethod: 'mada_pay',
        );
      } else {
        payRes = await _payments.processMadaPay(
          amount: amount,
          subscriptionId: subscriptionId,
        );
      }
    } else {
      payRes = await _payments.processPayment(
        amount: amount,
        cardId: cardId,
        subscriptionId: subscriptionId,
        paymentMethod: 'card',
      );
    }
    if (payRes['ok'] != true) {
      return {'ok': false, 'error': payRes['error'] ?? 'payment_failed'};
    }
    final paidId = billingId.isNotEmpty
        ? billingId
        : '${payRes['transaction_id'] ?? ''}'.trim();
    if (paidId.isEmpty) return {'ok': false, 'error': 'billing_required'};
    return fulfillPaidBilling(
      billingTransactionId: paidId,
      expectedAmountSar: amount,
    );
  }

  Future<Map<String, dynamic>> upgradePlan({
    required String subscriptionId,
    required String newPlanId,
    required String paymentMode,
    String? cardId,
    String? verifiedBillingTransactionId,
    double? billedAmountSar,
  }) async {
    final uid = _user?.id;
    if (uid == null) return {'ok': false, 'error': 'auth'};
    final newPlan = await getPlanById(newPlanId);
    if (newPlan == null) return {'ok': false, 'error': 'plan'};
    Map<String, dynamic>? row;
    try {
      final raw = await _sb
          .from(_subs)
          .select('*, plan:subscription_plans(*)')
          .eq('id', subscriptionId)
          .eq('user_id', uid)
          .maybeSingle();
      if (raw != null) row = Map<String, dynamic>.from(raw as Map);
    } catch (_) {}
    if (row == null) return {'ok': false, 'error': 'not_found'};
    if (!subscriptionRowInPaidAccess(row)) {
      return {'ok': false, 'error': 'subscription_not_active'};
    }
    final oldPlan = row['plan'] is Map
        ? Map<String, dynamic>.from(row['plan'] as Map)
        : <String, dynamic>{};
    if (planSortOrder(newPlan) <= planSortOrder(oldPlan)) {
      return {'ok': false, 'error': 'upgrade_only_higher_tier'};
    }
    final period = '${row['period'] ?? 'monthly'}';
    final diff = billedAmountSar ??
        computePlanChangeCharge(
          subscriptionRow: row,
          oldPlan: oldPlan,
          newPlan: newPlan,
          targetPeriod: period,
        );
    Map<String, dynamic> payRes;
    final billingId = verifiedBillingTransactionId?.trim() ?? '';
    if (billingId.isNotEmpty) {
      final v = await _payments.verifyBillingTransactionPaid(
        billingTransactionId: billingId,
        expectedAmountSar: diff,
      );
      if (v['ok'] != true) {
        return {'ok': false, 'error': v['error'] ?? 'billing_not_paid'};
      }
      payRes = {'ok': true, 'transaction_id': billingId};
    } else if (paymentMode == 'apple_pay') {
      payRes = await _payments.processApplePay(
        amount: diff,
        subscriptionId: subscriptionId,
        titleAr: 'ترقية باقة',
        titleEn: 'Plan upgrade',
      );
    } else if (paymentMode == 'mada_pay') {
      if (cardId != null && cardId.trim().isNotEmpty) {
        payRes = await _payments.processPayment(
          amount: diff,
          cardId: cardId,
          subscriptionId: subscriptionId,
          paymentMethod: 'mada_pay',
          titleAr: 'ترقية باقة',
          titleEn: 'Plan upgrade',
        );
      } else {
        payRes = await _payments.processMadaPay(
          amount: diff,
          subscriptionId: subscriptionId,
          titleAr: 'ترقية باقة',
          titleEn: 'Plan upgrade',
        );
      }
    } else {
      payRes = await _payments.processPayment(
        amount: diff,
        cardId: cardId,
        subscriptionId: subscriptionId,
        titleAr: 'ترقية باقة',
        titleEn: 'Plan upgrade',
      );
    }
    if (payRes['ok'] != true) {
      return {'ok': false, 'error': payRes['error'] ?? 'payment_failed'};
    }
    final paidId = billingId.isNotEmpty
        ? billingId
        : '${payRes['transaction_id'] ?? ''}'.trim();
    if (paidId.isEmpty) return {'ok': false, 'error': 'billing_required'};
    return fulfillPaidBilling(
      billingTransactionId: paidId,
      expectedAmountSar: diff,
      titleAr: 'ترقية باقة',
      titleEn: 'Plan upgrade',
    );
  }

  Future<Map<String, dynamic>> purchaseExtraSeats({
    required int extraSeats,
    int validityDays = 365,
  }) async {
    try {
      final raw = await _sb.rpc(
        'org_purchase_extra_seats',
        params: {
          'p_extra': extraSeats,
          'p_days': validityDays,
        },
      );
      if (raw is Map) {
        return Map<String, dynamic>.from(
          raw.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
      return {'ok': false, 'error': 'bad_response'};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  /// شراء مقاعد إضافية بسعر العضو (خصم 50% تلقائي على السعر الشهري).
  /// يستدعي RPC `org_purchase_extra_seats_priced` الذي يحسب الكلفة + يسجّل
  /// طلب مقاعد في `extra_seats_requests` ويربطه بـ billing_transaction.
  Future<Map<String, dynamic>> purchaseExtraSeatsPriced({
    required int extraSeats,
    String? billingTransactionId,
  }) async {
    try {
      final raw = await _sb.rpc(
        'org_purchase_extra_seats_priced',
        params: {
          'p_extra': extraSeats,
          'p_billing_transaction_id': billingTransactionId,
        },
      );
      if (raw is Map) {
        invalidateSubscriptionCache();
        return Map<String, dynamic>.from(
          raw.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
      return {'ok': false, 'error': 'bad_response'};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  /// صلاحيات الباقة الحالية من الخادم.
  Future<Map<String, dynamic>> myEntitlements() async {
    try {
      final res = await _sb.rpc('subscription_my_entitlements');
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
    return const {'ok': false};
  }

  /// فحص فوري واحد: فردي/فريق/منشأة + أهلية التجربة + فال + خصم العضو.
  Future<SubscriptionBillingContext> resolveBillingContext() async {
    try {
      final raw = await _sb
          .rpc('resolve_subscription_billing_context')
          .timeout(const Duration(seconds: 8));
      return SubscriptionBillingContext.fromRpc(raw);
    } on TimeoutException {
      return const SubscriptionBillingContext(ok: false, error: 'timeout');
    } catch (e) {
      return SubscriptionBillingContext(ok: false, error: e.toString());
    }
  }

  /// يرجّع سعر العضو الإضافي + المتبقي من حد الفريق + معلومات الخصم.
  Future<Map<String, dynamic>> getSeatUnitPriceInfo() async {
    try {
      final raw = await _sb.rpc('org_seat_unit_price');
      if (raw is Map) {
        return Map<String, dynamic>.from(
          raw.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
      return {'ok': false, 'error': 'bad_response'};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  /// تسجيل طلب مقاعد إضافية مع صف دفع (اختياري — يكمّل RPC عند التفعيل الكامل).
  Future<Map<String, dynamic>> recordExtraSeatsRequest({
    required String organizationId,
    required int seats,
    required double amount,
    String? transactionId,
  }) async {
    try {
      await _sb.from(_extra).insert({
        'organization_id': organizationId,
        'seats_requested': seats,
        'amount': amount,
        'status': transactionId != null ? 'completed' : 'pending',
        'transaction_id': transactionId,
      });
      return {'ok': true};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  /// بعد تسجيل الدخول أو تجديد الجلسة: يُعيد الطلبات التي تجاوز فيها المسوّق مهلة إنشاء العقد (٧٢ ساعة بعد قبول العرض).
  Future<int> syncMarketingContractCreationDeadlines72h() async {
    try {
      final raw = await _sb.rpc('sync_expired_accepted_offer_contract_windows');
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
    } catch (_) {}
    return 0;
  }

  static double _toDouble(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }
}
