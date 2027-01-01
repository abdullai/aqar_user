// ignore_for_file: unused_element, unused_element_parameter

part of 'user_dashboard.dart';

class _MarketOfferAllowanceSummary extends StatelessWidget {
  const _MarketOfferAllowanceSummary({
    required this.allowance,
    required this.isAr,
    required this.hasOrganizationBilling,
  });

  final IndividualMarketOfferAllowance allowance;
  final bool isAr;
  final bool hasOrganizationBilling;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final showBalance =
        !hasOrganizationBilling && allowance.audience != 'marketing';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAr ? 'حصة إتمام الصفقة' : 'Deal allowance',
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (showBalance)
            Text(
              allowance.isUnlimited
                  ? (isAr ? 'الحصة المتاحة: غير محدودة' : 'Available: unlimited')
                  : (isAr
                      ? 'المتبقي: ${allowance.remaining} · المستخدم من الرصيد الحالي: ${allowance.used}'
                      : 'Remaining: ${allowance.remaining} · Used from current balance: ${allowance.used}'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            Text(
              isAr
                  ? 'يتحقق الخادم من أهلية حسابك والحصة المتاحة عند إرسال العرض.'
                  : 'The server checks your account eligibility and available allowance when the offer is submitted.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurface,
              ),
            ),
          const SizedBox(height: 8),
          Text(
            isAr
                ? 'قد تُستهلك حصة واحدة عند إرسال العرض بنجاح، وليس عند فتح هذه النافذة. يتحقق الخادم من الرصيد وقت الإرسال وقد يتغير قبل ذلك.'
                : 'One credit may be used when the offer is submitted successfully, not when this window opens. The server checks the balance on submission, and it may change before then.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

extension _UserDashboardStateActions on _UserDashboardState {
  // =========================
  // Navigation / actions
  // =========================

  /// يفتح فوق جذر اللوحة فقط (يُبقي AppBar + الشريط السفلي ظاهرين).
  /// ويب وجوال: نفس [Navigator] الداخلي — لا rootNavigator (كان يخفي التبويبات).
  Future<T?> _pushBody<T extends Object?>(Route<T> route) async {
    return _keepCurrentTab(() async {
      if (mounted) _showDashboardChromeImmediately();
      final nestedTitle = _nestedTitleForRouteSettings(route.settings);
      _nestedTitleStack.add(nestedTitle);
      if (mounted) {
        _ss(() => _nestedShellTitle = nestedTitle);
      }

      final nav = _dashboardBodyNavKey.currentState;
      if (nav == null) {
        // احتياط نادر قبل جاهزية المفتاح.
        try {
          return await Navigator.of(context).push<T>(route);
        } finally {
          if (_nestedTitleStack.isNotEmpty) _nestedTitleStack.removeLast();
          if (mounted) {
            _ss(() {
              _nestedShellTitle =
                  _nestedTitleStack.isEmpty ? null : _nestedTitleStack.last;
            });
            unawaited(_maybeConsumeDashboardTourReplayFromPrefs());
          }
        }
      }
      try {
        return await nav.push<T>(route);
      } finally {
        if (_nestedTitleStack.isNotEmpty) _nestedTitleStack.removeLast();
        if (mounted) {
          _ss(() {
            _nestedShellTitle =
                _nestedTitleStack.isEmpty ? null : _nestedTitleStack.last;
          });
          unawaited(_maybeConsumeDashboardTourReplayFromPrefs());
        }
      }
    });
  }

  Future<T?> _pushMapBody<T extends Object?>(Route<T> route) async {
    if (mounted) _ss(() => _dashboardMapRouteOpen = true);
    try {
      return await _pushBody<T>(route);
    } finally {
      if (mounted) _ss(() => _dashboardMapRouteOpen = false);
    }
  }

  /// نماذج زر + — داخل جسم اللوحة فوراً بلا انتقال متحرك.
  Future<T?> _pushPlusForm<T extends Object?>(WidgetBuilder builder) {
    return _pushBody<T>(
      PlusComposerPageRoute<T>(builder: builder),
    );
  }

  void _rememberPlusOriginTab() {
    _tabBeforePlusComposer = _tabIndex;
  }

  Future<void> _afterPlusComposerClosed(Object? res) async {
    if (!mounted) return;
    if (res == 'subscribe') {
      await _pushSubscriptionsHubForPaidActionResume(
        const MarketingSubscriptionResumeIntent(
          kind: MarketingSubscriptionResumeKind.createMarketRequest,
        ),
      );
      return;
    }
    void restoreOriginTab({bool force = false}) {
      final origin = _tabBeforePlusComposer;
      _tabBeforePlusComposer = null;
      if (origin == null || !mounted) return;
      if (force || _tabIndex != origin) {
        _ss(() {
          _tabIndex = origin;
          _bottomNavTransientIndex = null;
          if (kIsWeb) _webVisitedTabs.add(origin);
        });
      }
    }

    if (res == 'closed') {
      restoreOriginTab();
      return;
    }
    final published = res == true ||
        res == 'home' ||
        (res is PostPublishNavResult && res.revealOnHome);
    if (res == 'another') {
      restoreOriginTab();
      unawaited(_reloadAll());
      return;
    }
    if (published) {
      _surfaceFreshPublish(
        res is PostPublishNavResult
            ? res
            : const PostPublishNavResult(
                kind: PostPublishKind.liveHome,
              ),
      );
      restoreOriginTab();
      unawaited(_reloadAll());
      return;
    }
    if (res is PostPublishNavResult &&
        res.kind == PostPublishKind.marketingDesk) {
      _surfaceUnlicensedOnAdvertiserTab();
      restoreOriginTab();
      unawaited(_reloadAll());
      return;
    }
    restoreOriginTab();
  }

  /// إعلان مرخّص: يظهر أعلى الرئيسية فوراً، والتحميل يكمل في الخلفية.
  void _surfaceFreshPublish(PostPublishNavResult res) {
    final propertyId = (res.propertyId ?? '').trim();
    final marketId = (res.marketRequestId ?? '').trim();
    if (propertyId.isNotEmpty) _homeRevealOwnPropertyId = propertyId;
    if (marketId.isNotEmpty) _homeRevealOwnMarketRequestId = marketId;
    if (propertyId.isNotEmpty || marketId.isNotEmpty) {
      _homeRevealOwnUntil = DateTime.now().add(const Duration(minutes: 3));
    }
    _ss(() {
      _dashboardTabWriteAllowed = true;
      _tabIndex = 0;
      _homeFeedKind = HomeFeedKind.all;
    });
    unawaited(_prefetchRevealedHomeItems());
    _showNotification(
      _isArabic ? 'ظهر في الرئيسية' : 'Live on Home',
      _isArabic
          ? 'الإعلان في أعلى السوق الآن، وبقية البطاقات تُحدَّث في الخلفية.'
          : 'The listing is at the top of the market now. The rest of the cards refresh in the background.',
      playSound: true,
    );
  }

  /// إعلان بلا رخصة: السوق العام يتحدّث، والحساب يراه في أول تبويب «كمعلن».
  void _surfaceUnlicensedOnAdvertiserTab() {
    _ss(() {
      _dashboardTabWriteAllowed = true;
      _tabIndex = 1;
    });
    _setMarketerPublisherHubMode(1);
    unawaited(_loadOwnerRequestsBuckets(force: true, silent: true));
    unawaited(_loadMarketHomeRequests(force: true));
    _showNotification(
      _isArabic ? 'في تبويب كمعلن' : 'In As advertiser',
      _isArabic
          ? 'الإعلان بلا رخصة يظهر في السوق العام وفي أول تبويب كمعلن، لا في سوقك كمسوّق.'
          : 'An unlicensed listing shows in the public market and the first As advertiser tab, not in your marketer market.',
      playSound: true,
    );
  }

  /// بعد إغلاق إدارتي: حدّث الشارات فقط — لا [_reloadAll] الثقيل.
  Future<void> _lightRefreshAfterDesk() async {
    if (!mounted) return;
    unawaited(_loadAccountRole());
    unawaited(_loadNotifications());
    if (kIsWeb) {
      unawaited(_ensureMyAdsHubDataLoaded(force: false));
    }
  }

  /// إغلاق مسارات اللوحة مع اعتراض النماذج غير المحفوظة.
  Future<bool> _popBodyRoutesWithFormGuard() async {
    if (PaymentOverlay.isBusy) return false;
    final nav = _dashboardBodyNavKey.currentState;
    if (nav == null || !nav.canPop()) return true;
    final ok = await ActiveFormGuard.instance.confirmLeaveIfNeeded(
      context,
      isAr: _isArabic,
      popFormRoute: () async {
        if (nav.canPop()) nav.pop();
      },
    );
    if (!ok || !mounted) return false;
    nav.popUntil((r) => r.isFirst);
    return true;
  }

  void _readArgsInBuildOnce(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final l = args['lang'];
      if (l is String && l.isNotEmpty && l != widget.lang) {
        // The dashboard language is owned by the app-level language session;
        // route arguments are intentionally ignored when they disagree.
      }
      if (!_resumeQuickBrowseHandled && args['resumeQuickBrowse'] == true) {
        _resumeQuickBrowseHandled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_openHomeShortsFeed());
        });
      }
    }
  }

  /// تنقل جذري إلى شاشة الدخول بعد تسهيل إغلاق القائمة المنبثقة وتجنّب [context]
  /// التالف بعد [signOut] (خصوصاً على الويب).
  Future<void> _navigateRootToLoginAfterLogout() async {
    try {
      await WidgetsBinding.instance.endOfFrame;
    } catch (_) {}
    await Future<void>.delayed(Duration.zero);

    final keyNav = UserSessionCoordinationService.navigatorKey?.currentState;
    if (keyNav != null) {
      keyNav.pushNamedAndRemoveUntil('/login', (route) => false);
      return;
    }
    if (mounted) {
      Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil(
        '/login',
        (route) => false,
      );
      return;
    }

    // إن أُزيل [UserDashboard] من الشجرة قبل التنقل (مثلاً بعد signOut على الويب).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UserSessionCoordinationService.navigatorKey?.currentState
          ?.pushNamedAndRemoveUntil('/login', (route) => false);
    });
  }

  /// بعد مغادرة الداشبورد: مسح تفضيلات/دخول سريع (لا يُنفَّذ على المسار الحرج للويب).
  Future<void> _logoutDeferredLocalCleanup() async {
    try {
      await FastLoginService.clearAll(preserveResumeAccount: true).timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppConfig.prefGuestModeKey);
      await prefs.remove(AppConfig.prefEntryModeKey);
      await prefs.remove(AppConfig.prefGuestLegacyIsGuestKey);
      await prefs.remove(AppConfig.prefGuestLegacyGuestKey);
      await prefs.remove(AppConfig.prefDashboardAdvancedSearchDraftKey);
    } catch (_) {}
    unawaited(
      resetStoredAppearanceForNextSignIn().timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      ),
    );
  }

  Future<bool?> _confirmLogoutMode() {
    return showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          widget.isAr
              ? 'كيف تريد إنهاء الاستخدام؟'
              : 'How would you like to exit?',
        ),
        content: Text(
          widget.isAr
              ? 'قفل الجلسة يُبقيها نشطة ويطلب الدخول السريع في المرة القادمة. تسجيل الخروج الكامل يُنهي الجلسة ويحذف إعداد الدخول السريع.'
              : 'Locking keeps the session active and requires quick login next time. Full sign-out ends the session and removes quick-login settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(widget.isAr ? 'تسجيل خروج كامل' : 'Full sign-out'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(widget.isAr ? 'قفل الجلسة' : 'Lock session'),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _ss(() => _loggingOut = true);
    AuthSignedOutNavigationGuard.enter();

    final uidForCleanup = _uid;

    try {
      if (_isGuest) {
        if (!mounted) return;
        await AppExitNavigation.leaveGuestToEntryChoice(context);
        return;
      }

      if (await FastLoginService.hasAnyLockEnabled()) {
        if (!mounted) return;
        final fullSignOut = await _confirmLogoutMode();
        if (!mounted || fullSignOut == null) return;
        if (!fullSignOut) {
          SafeSignOutService.lockAndNavigateToFastLogin(
            context,
            uidForCleanup: uidForCleanup,
          );
          return;
        }
      }

      unawaited(_clearAdvSearchDraftPrefs());
      InAppNotificationHub.setSessionUsername(null);
      InAppNotificationHub.setSessionUserId(null);
      InAppNotificationHub.dismiss();

      _propertyCache.clear();
      _profileCache.clear();
      _favoriteIds.clear();
      _clearMarketingStateOnLogout();
      SubscriptionService.invalidateSubscriptionCache();

      if (!mounted) return;
      await SafeSignOutService.signOutAndNavigateToLogin(
        context,
        uidForCleanup: uidForCleanup,
        logoutReason: 'user_logout',
      );

      unawaited(_logoutDeferredLocalCleanup());
    } catch (e) {
      if (mounted) {
        _showNotification(
          widget.isAr ? 'خطأ' : 'Error',
          widget.isAr ? 'تعذر تسجيل الخروج: $e' : 'Logout failed: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) _ss(() => _loggingOut = false);
      AuthSignedOutNavigationGuard.scheduleLeave();
    }
  }

  /// تبويب «إدارتي»: لوحة المنشأة/المسوّق/المعلن الفردي داخل الشريط السفلي.
  Future<void> _openMyDeskNav() async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }

    if (!_accountRoleLoaded || !_orgNavResolved) {
      unawaited(_loadAccountRole());
    }
    unawaited(_prefetchMyDeskWarm());
    _ss(() {
      _tabIndex = 5;
      _bottomNavTransientIndex = null;
      if (kIsWeb) _webVisitedTabs.add(5);
    });
  }

  /// مسوّق / عضو فريق بصلاحية إضافة: بوابة ترخيص الإعلان + فال ثم [AddPropertyPage].
  bool _needsRegaGateBeforeAddProperty() {
    if (_isMarketingAccountType) return true;
    if (AppRoleHelper.orgPermissionsAllowMiddleNav(_orgMembershipPermissions) &&
        !_orgNavIsOwner &&
        !AppRoleHelper.orgPermissionsOpenDeskShell(_orgMembershipPermissions)) {
      return true;
    }
    return false;
  }

  Future<void> _openMarketRequestDetail(
    MarketPropertyRequestRow row, {
    bool autoOpenSubmitOffer = false,
    bool useRootNavigator = false,
  }) async {
    AppHaptics.light();
    String? oid;
    if (_isMarketingAccountType) {
      oid = await _marketingSubscriptionOrganizationId();
    }
    if (!mounted) return;
    await showMarketRequestHomeSheet(
      context: context,
      row: row,
      isAr: widget.isAr,
      sb: _sb,
      currentUserId: _uid,
      autoOpenSubmitOffer: autoOpenSubmitOffer,
      onDidChange: () {
        unawaited(Future.wait([
          _loadMarketHomeRequests(force: true),
          _loadMyMarketRequestOfferTracking(),
        ]));
      },
      onOfferSubmitted: () {
        if (!mounted) return;
        Navigator.of(context).pop();
        _ss(() => _commitDealCardOffHome(request: row));
        unawaited(Future.wait([
          _loadCart(force: true),
          _loadMarketHomeRequests(force: true),
          _loadMyMarketRequestOfferTracking(),
        ]));
      },
      onOfferWithdrawn: (isFinal) {
        if (!mounted) return;
        _ss(() => _commitDealCardBackToHome(
              requestId: row.id,
              hideRequestFinally: isFinal,
            ));
        unawaited(Future.wait([
          _loadMarketHomeRequests(force: true),
          _loadMyMarketRequestOfferTracking(),
        ]));
      },
      onGuestRequiresAuth: _isGuest ? _showLoginDialog : null,
      onGuestPayOfferUnlock:
          _isGuest ? () => _guestPayUnlockFlow('offer', targetTab: 2) : null,
      onSubscriptionRequiredForOffer: _isGuest
          ? null
          : () => _openSubscriptionsHubForMarketOffer(
                row.id,
                resumeAfterPurchase: false,
              ),
      accountType: _accountType,
      organizationId: oid,
    );
  }

  /// Paywall → اشتراكات ومدفوعات. يُرجع true إذا عاد المستخدم بصلاحية تقديم عرض.
  Future<bool> _openSubscriptionsHubForMarketOffer(
    String marketRequestId, {
    bool resumeAfterPurchase = true,
  }) async {
    final isMarketing = _isMarketingAccountType;
    final oid = await _marketingSubscriptionOrganizationId();
    final allowance = await IndividualMarketOfferService(_sb).currentAllowance(
      accountType: _accountType,
      organizationId: oid,
    );
    await _pushSubscriptionsHubForPaidActionResume(
      MarketingSubscriptionResumeIntent(
        kind: MarketingSubscriptionResumeKind.submitOffer,
        requestId: marketRequestId,
      ),
      initialIndex: 0,
      marketOfferPlansOnly: isMarketing && allowance.hasSubscription,
      organizationId: oid,
      organizationIdResolved: true,
      resumeAction: resumeAfterPurchase,
    );
    SubscriptionService.invalidateSubscriptionCache();
    final allow = await IndividualMarketOfferService(_sb).currentAllowance(
      accountType: _accountType,
      organizationId: oid,
    );
    return allow.canSubmitNow;
  }

  /// يفتح خريطة الاستكشاف بإعلانات «صفحتي» فقط (لا تظهر فيها الطلبات
  /// بناءً على المتطلب). تُمرَّر الإعلانات الجاهزة مع عنوان سياق يوضّح
  /// التبويب الذي فُتحت منه الخريطة (مثلاً: «تبويب السوق»، «إعلاناتي»).
  /// يُجَلب من قاعدة البيانات إعلانات منشورة بإحداثيات لإكمال أيّ نقص محتمل.
  Future<void> _openMyPageListingsMap({
    required List<Property> contextProperties,
    required String contextTitle,
  }) async {
    AppHaptics.light();
    var properties = contextProperties
        .where((p) => _hasValidMapCoordinates(p.latitude, p.longitude))
        .toList(growable: false);

    if (!mounted) return;

    await _pushMapBody<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/dashboard/my-page-map'),
        builder: (_) => PropertyMapDiscoveryPage(
          isAr: widget.isAr,
          embedAppBar: true,
          listingsOnly: true,
          contextTitle: contextTitle,
          properties: properties,
          requests: const <MarketPropertyRequestRow>[],
          onAfterOpenExternal: _returnFromExactMapLocation,
          onOpenProperty: (p) {
            unawaited(_openDetails(p));
          },
        ),
      ),
    );
  }

  /// خريطة ذكية من الشريط العلوي:
  ///   • خارج «صفحتي» → خريطة الاكتشاف العامة (إعلانات + طلبات).
  ///   • داخل «صفحتي» → خريطة التبويب الحالي (إعلانات التبويب فقط).
  Future<void> _openSmartAppBarMap() async {
    if (_tabIndex == 1 && !_isGuest) {
      await _openMyPageMapForCurrentSubTab();
      return;
    }
    await _openMapDiscovery();
  }

  Future<void> _openMyPageMapForCurrentSubTab() async {
    _ensureSubTabControllers();
    final ar = widget.isAr;

    if (_isMarketingAccountType) {
      final ctrl = _marketerTabsCtrl;
      if (ctrl == null) {
        await _openMyPageListingsMap(
          contextProperties: _propertiesOwnedOrPublishedByMe(),
          contextTitle: ar ? 'صفحتي' : 'My page',
        );
        return;
      }
      final idx = ctrl.index;
      final ctx = idx == 0
          ? (ar ? 'تبويب السوق' : 'Market tab')
          : idx == 1
              ? (ar ? 'عروضي' : 'My offers')
              : idx == 2
                  ? (ar ? 'التصريح 72 ساعة' : 'Permit 72h')
                  : idx == 3
                      ? (ar ? 'بدون إجراء 72' : 'Inactive 72h')
                      : (ar ? 'مفسوخ / ملغى' : 'Terminated');
      await _openMyPageListingsMap(
        contextProperties: _marketerListingsForCurrentTab(idx),
        contextTitle: ctx,
      );
      return;
    }

    final ctrl = _ownerTabsCtrl;
    final myItems = sortedMineForHub();
    if (ctrl == null) {
      await _openMyPageListingsMap(
        contextProperties: myItems,
        contextTitle: ar ? 'صفحتي' : 'My page',
      );
      return;
    }

    final idx = ctrl.index;
    final ctx = idx == 0
        ? (ar ? 'بانتظار عروض المسوقين' : 'Awaiting marketer offers')
        : idx == 1
            ? (ar ? 'العروض المقدمة' : 'Submitted offers')
            : idx == 2
                ? (ar ? 'بانتظار التصريح' : 'Awaiting permit')
                : idx == 3
                    ? (ar ? 'لم يتخذ إجراء 72 ساعة' : 'No action (72h)')
                    : idx == 4
                        ? (ar ? 'مفسوخ / ملغى' : 'Cancelled / terminated')
                        : idx == 5
                            ? (ar ? 'العقارات المحجوزة' : 'Reserved properties')
                            : (ar ? 'صفقات مكتملة' : 'Completed deals');
    final props = idx == 1
        ? <Property>[]
        : _filterOwnerHubTab(
            myItems,
            _ownerSubTabPropertyBucket(idx),
          );
    await _openMyPageListingsMap(
      contextProperties:
          props.isEmpty ? _propertiesOwnedOrPublishedByMe() : props,
      contextTitle: ctx,
    );
  }

  /// خريطة ذكية للبحث المتقدم — نفس منطق الشريط العلوي.
  Future<void> _openSmartAdvancedSearchMap() async {
    await _openSmartAppBarMap();
  }

  Future<void> _openMapDiscovery() async {
    AppHaptics.light();
    var properties = _all
        .where((p) => _hasValidMapCoordinates(p.latitude, p.longitude))
        .where(propertyEligibleForPublicMap)
        .toList(growable: false);
    var requests = _marketHomeRequests
        .where(marketRequestEligibleForPublicMap)
        .toList(growable: false);
    var photographerRequests = <PhotoShootRequest>[];

    try {
      final extra = await Future.wait<Object>([
        _loadPublishedPropertiesWithCoordinatesForMap(),
        _loadMarketRequestsWithCoordinatesForMap(),
        if (!_isGuest) PhotographerService(_sb).myShootsForMap(),
      ]);
      properties = _mergePropertyListsForMap(
        properties,
        extra[0] as List<Property>,
      ).where(propertyEligibleForPublicMap).toList(growable: false);
      requests = _mergeMarketRequestListsForMap(
        requests,
        extra[1] as List<MarketPropertyRequestRow>,
      ).where(marketRequestEligibleForPublicMap).toList(growable: false);
      if (!_isGuest && extra.length > 2) {
        photographerRequests = extra[2] as List<PhotoShootRequest>;
      }
    } catch (e) {
      if (kDebugMode) {
        print('[DBG][MAP_OPEN] widen fetch: $e');
      }
    }

    if (!mounted) return;

    await _pushMapBody<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/dashboard/property-map'),
        builder: (_) => PropertyMapDiscoveryPage(
          isAr: widget.isAr,
          embedAppBar: true,
          initialKind: photographerRequests.isNotEmpty
              ? MapDiscoveryKind.all
              : switch (_homeFeedKind) {
                  HomeFeedKind.listings => MapDiscoveryKind.listings,
                  HomeFeedKind.requests => MapDiscoveryKind.requests,
                  HomeFeedKind.all => MapDiscoveryKind.all,
                },
          properties: properties,
          requests: requests,
          photographerRequests: photographerRequests,
          requestCoverImageUrl: (r) =>
              ListingMediaUrls.marketRequestCoverNetworkUrl(r, _sb),
          onAfterOpenExternal: _returnFromExactMapLocation,
          onOpenProperty: (p) {
            unawaited(_openDetails(p));
          },
          onOpenRequest: (r) {
            _openMarketRequestDetail(r);
          },
        ),
      ),
    );
  }

  /// صف طلب من عروض صفقاتي عندما تمنع RLS القراءة المباشرة.
  MarketPropertyRequestRow? _marketRequestRowFromMyDealOffer(String requestId) {
    final rid = requestId.trim();
    if (rid.isEmpty) return null;
    for (final e in _myMarketSubmissions) {
      if (e.id == rid) return e;
    }
    Map<String, dynamic>? hit;
    for (final o in [
      ..._myPendingMarketOffersForCart,
      ..._myArchivedMarketOffersForCart,
      ..._incomingMarketOffersOnMine,
    ]) {
      if ((o['market_request_id'] ?? '').toString().trim() == rid) {
        hit = o;
        break;
      }
    }
    if (hit == null) return null;
    final nested = hit['_request_row'] ?? hit['market_property_requests'];
    if (nested is Map) {
      try {
        return MarketPropertyRequestRow.fromMap(
          Map<String, dynamic>.from(nested),
        );
      } catch (_) {}
    }
    final title = (hit['_request_title'] ?? '').toString().trim();
    return MarketPropertyRequestRow(
      id: rid,
      title: title.isNotEmpty
          ? title
          : (widget.isAr ? 'طلب عقاري' : 'Property request'),
      description: null,
      purpose: 'purchase',
      propertyType: '',
      city: '',
      districts: const [],
      budgetMin: null,
      budgetMax: _toDouble0(hit['price_offer']) == 0
          ? null
          : _toDouble0(hit['price_offer']),
      areaMinM2: null,
      createdAt: _tryParseDt(hit['created_at']),
      updatedAt: null,
      requesterId: '',
      showRequesterName: false,
      requesterPublicName: null,
      status: (hit['_request_status'] ?? '').toString(),
      selectedOfferId:
          (hit['_selected_offer_id'] ?? '').toString().trim().isEmpty
              ? null
              : (hit['_selected_offer_id'] ?? '').toString().trim(),
    );
  }

  /// يفتح تفاصيل طلب السوق من الرئيسية أو من السلة حتى إن لم يعد الطلب في خليط الرئيسية.
  Future<void> _openMarketRequestDetailById(
    String requestId, {
    bool autoOpenSubmitOffer = false,
  }) async {
    final rid = requestId.trim();
    if (rid.isEmpty) return;
    for (final e in _marketHomeRequests) {
      if (e.id == rid) {
        _openMarketRequestDetail(e, autoOpenSubmitOffer: autoOpenSubmitOffer);
        return;
      }
    }
    try {
      final map = await MarketingFlowService(_sb)
          .marketPropertyRequestSnapshotById(rid);
      if (!mounted) return;
      if (map == null) {
        final local = _marketRequestRowFromMyDealOffer(rid);
        if (local != null) {
          _openMarketRequestDetail(
            local,
            autoOpenSubmitOffer: autoOpenSubmitOffer,
          );
          return;
        }
        _toast(
          widget.isAr
              ? 'تعذّر تحميل تفاصيل الطلب. تحقق من الاتصال أو الصلاحيات.'
              : 'Could not load this request. Check connection or permissions.',
          isError: true,
        );
        return;
      }
      _openMarketRequestDetail(
        MarketPropertyRequestRow.fromMap(map),
        autoOpenSubmitOffer: autoOpenSubmitOffer,
      );
    } catch (_) {
      if (!mounted) return;
      _toast(
        widget.isAr ? 'تعذّر فتح الطلب.' : 'Could not open the request.',
        isError: true,
      );
    }
  }

  Future<void> _openCreateMarketRequestOnly() async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }
    _rememberPlusOriginTab();
    final res = await _pushPlusForm<Object?>(
      (_) => CreateMarketPropertyRequestPage(
        userId: _uid,
        lang: widget.lang,
        embedAppBar: true,
      ),
    );
    if (!mounted) return;
    if (res == 'another') {
      await _afterPlusComposerClosed(res);
      if (!mounted) return;
      unawaited(_openCreateMarketRequestOnly());
      return;
    }
    await _afterPlusComposerClosed(res);
  }

  Future<void> _editMarketRequest(MarketPropertyRequestRow request) async {
    if (_isGuest || _uid.isEmpty || request.requesterId != _uid) {
      _showLoginDialog();
      return;
    }
    final res = await _pushBody<Object?>(
      MaterialPageRoute<Object?>(
        fullscreenDialog: true,
        settings: const RouteSettings(name: '/dashboard/market-request-edit'),
        builder: (_) => CreateMarketPropertyRequestPage(
          userId: _uid,
          lang: widget.lang,
          initialRequest: request,
          embedAppBar: true,
        ),
      ),
    );
    if (!mounted) return;
    if (res == true) {
      await _reloadAll();
      if (mounted) _ss(() => _tabIndex = 2);
    }
  }

  Future<void> _guestPayUnlockFlow(String unlockKind,
      {required int targetTab}) async {
    if (!mounted) return;
    final paid = await runGuestOneTimePaymentFlow(
      context: context,
      isAr: widget.isAr,
      unlockKind: unlockKind,
    );
    if (!paid || !mounted) return;
    try {
      final session = context.read<AppSession>();
      final up = await GuestSessionBridge.tryEstablishBrowsingUser(
        sb: _sb,
        appSession: session,
      );
      if (!mounted) return;
      if (up) {
        await GuestUnlockService.clear();
        unawaited(_reloadAll());
        if (mounted) {
          _ss(() => _tabIndex = targetTab);
          _toast(
            widget.isAr
                ? 'تم التفعيل. يمكنك المتابعة من التبويب المفتوح.'
                : 'Unlocked. Continue from the opened tab.',
          );
        }
      } else {
        await GuestUnlockService.clear();
        _toast(
          widget.isAr
              ? 'فعّل تسجيل الدخول المجهول في Auth بلوحة Supabase أو أنشئ حساباً.'
              : 'Enable anonymous sign-in in Supabase Auth, or create an account.',
          isError: true,
        );
      }
    } catch (_) {
      if (!mounted) return;
      _toast(
        widget.isAr ? 'تعذّر إكمال التفعيل.' : 'Could not complete activation.',
        isError: true,
      );
    }
  }

  Future<String?> _showPlusComposerChoices({
    required bool guest,
    int photographerRequestCount = 0,
  }) {
    final cs = Theme.of(context).colorScheme;
    final t = AppLocalizations.of(context)!;
    final showListing = guest || _canPlusSheetAddProperty;
    final showRequest = guest || _canPlusSheetAddRequest;
    return showAppDialog<String>(
      context: context,
      builder: (ctx) {
        final maxHeight = MediaQuery.sizeOf(ctx).height * 0.78;

        Widget choiceTile({
          required IconData icon,
          required Color background,
          required Color foreground,
          required String title,
          required String subtitle,
          required String value,
        }) {
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: CircleAvatar(
              backgroundColor: background,
              child: Icon(icon, color: foreground),
            ),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
            onTap: () => Navigator.pop(ctx, value),
          );
        }

        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 460, maxHeight: maxHeight),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.add_circle_outline_rounded,
                            color: cs.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.isAr ? 'اختر الإجراء' : 'Choose an action',
                            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                        AppPageCloseButton(
                          tooltip: widget.isAr ? 'إغلاق' : 'Close',
                          onPressed: () => Navigator.pop(ctx, 'closed'),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    if (showListing)
                      choiceTile(
                        icon: appGlyph(Icons.domain_add_rounded),
                        background: cs.primaryContainer,
                        foreground: cs.onPrimaryContainer,
                        title: t.navAdd,
                        subtitle: widget.isAr
                            ? 'نشر عقار للبيع أو الإيجار.'
                            : 'Publish a property for sale or rent.',
                        value: 'listing',
                      ),
                    if (showRequest)
                      choiceTile(
                        icon: appGlyph(Icons.travel_explore_rounded),
                        background: cs.secondaryContainer,
                        foreground: cs.onSecondaryContainer,
                        title: widget.isAr ? 'طلب عقاري' : 'Property request',
                        subtitle: widget.isAr
                            ? 'ابحث عن عقار للشراء أو الإيجار.'
                            : 'Find a property to buy or rent.',
                        value: 'request',
                      ),
                    choiceTile(
                      icon: Icons.photo_camera_outlined,
                      background: cs.tertiaryContainer,
                      foreground: cs.onTertiaryContainer,
                      title: t.photographerJoinCta,
                      subtitle: widget.isAr
                          ? 'إجراءات تصوير معلّقة: $photographerRequestCount · طلباتك وعروضك وأعمالك'
                          : '$photographerRequestCount photography actions · requests, offers, and work',
                      value: 'photographer',
                    ),
                    choiceTile(
                      icon: Icons.apartment_outlined,
                      background: cs.surfaceContainerHighest,
                      foreground: cs.onSurfaceVariant,
                      title: t.developerComingSoonTitle,
                      subtitle: t.developerComingSoonBody,
                      value: 'developer',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openPlusPhotographer() async {
    if (_isGuest || !mounted) return;
    _myPageRoleKind = 2;
    _ss(() {
      _tabIndex = 1;
      _bottomNavTransientIndex = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ensureMyPageRoleTabsCtrl();
      final roleIndex = _myPageRoleKinds.indexOf(2);
      final controller = _myPageRoleTabsCtrl;
      if (roleIndex >= 0 && controller != null) {
        controller.animateTo(roleIndex);
      }
    });
  }

  Future<void> _guestOpenCenterPlusFlow() async {
    final choice = await _showPlusComposerChoices(guest: true);
    if (!mounted || choice == null || choice == 'closed') return;
    if (choice == 'deal') {
      _showLoginDialog();
      return;
    }
    if (choice == 'photographer' || choice == 'developer') {
      final res = await showGuestAuthRequiredSheet(
        context: context,
        isAr: widget.isAr,
      );
      if (!mounted || res == null) return;
      if (res == GuestAuthRequiredResult.login) {
        _navigateToLogin();
      } else {
        await Navigator.of(context, rootNavigator: true).pushNamed('/register');
      }
      return;
    }
    final forListing = choice == 'listing';
    final gate = await showGuestCreateContentGateSheet(
      context: context,
      isAr: widget.isAr,
      forListing: forListing,
    );
    if (!mounted) return;
    if (gate == GuestCreateContentGateResult.login) {
      await Navigator.of(context).pushNamed('/login');
      return;
    }
    if (gate == GuestCreateContentGateResult.register) {
      await Navigator.of(context).pushNamed('/register');
      return;
    }
    if (gate == GuestCreateContentGateResult.payOnce) {
      final kind = forListing ? 'listing' : 'request';
      final tab = forListing ? 1 : 2;
      await _guestPayUnlockFlow(kind, targetTab: tab);
      if (!mounted) return;
      if (!_isGuest) {
        await _openCenterPlus();
      }
    }
  }

  Future<void> _runAddPropertyListingFlow() async {
    _rememberPlusOriginTab();
    final res = await _pushPlusForm<Object?>(
      (_) => addp.AddPropertyPage(
        userId: _uid,
        lang: widget.lang,
        embedAppBar: true,
      ),
    );

    if (!mounted) return;
    await _afterPlusComposerClosed(res);
  }

  Future<void> _warmCenterPlusPhotographerCounts() async {
    if (!mounted || _isGuest) return;

    try {
      final photographerService = PhotographerService(_sb);
      final requesterShots = await photographerService.myShootsAsRequester();
      final incomingOffers =
          await photographerService.myIncomingPhotoShootOffers();
      var photographerRequestCount = incomingOffers
              .where((offer) => offer['offer_status'] == 'submitted')
              .length +
          requesterShots
              .where((shoot) => shoot.deliveryReviewStatus == 'pending_review')
              .length;
      final photographerSubscription = await SubscriptionService(_sb)
          .getCurrentSubscriptionForPlanUserType('photographer');
      if (SubscriptionService.subscriptionRowInPaidAccess(
        photographerSubscription,
      )) {
        final shoots = await photographerService.myShootsAsPhotographer();
        final opportunities =
            await photographerService.openPhotoShootOpportunities();
        photographerRequestCount += opportunities.length;
        photographerRequestCount += shoots
            .where(
              (shoot) =>
                  shoot.status == 'pending' ||
                  shoot.deliveryReviewStatus == 'revision_requested' ||
                  ((shoot.status == 'accepted' ||
                          shoot.status == 'in_progress') &&
                      shoot.propertyId.trim().isNotEmpty),
            )
            .length;
      }

      if (!mounted || _isGuest) return;
      _ss(() =>
          _plusComposerPhotographerRequestCount = photographerRequestCount);
    } catch (_) {
      if (mounted && !_isGuest) {
        _ss(() => _plusComposerPhotographerRequestCount = 0);
      }
    }
  }

  /// زر +: إعلان، طلب، مصور عقاري، ومطور (قريباً).
  Future<void> _openCenterPlus() async {
    _rememberPlusOriginTab();
    if (_isGuest) {
      _showLoginDialog();
      return;
    }

    unawaited(_warmCenterPlusPhotographerCounts());

    final choice = await _showPlusComposerChoices(
      guest: false,
      photographerRequestCount: _plusComposerPhotographerRequestCount,
    );

    if (!mounted || choice == null || choice == 'closed') {
      await _afterPlusComposerClosed('closed');
      return;
    }

    _rememberPlusOriginTab();
    final selected = choice;

    if (selected == 'photographer') {
      await _openPlusPhotographer();
      return;
    }
    if (selected == 'developer') {
      await showDeveloperComingSoonDialog(context: context);
      return;
    }

    if (selected == 'deal') {
      if (_isMarketingAccountType) {
        _showNotification(
          widget.isAr ? 'تنبيه' : 'Notice',
          widget.isAr
              ? 'حساب التسويق لا يمكنه استخدام «صفقاتي».'
              : 'Marketing accounts cannot use Deals.',
          isError: true,
        );
        return;
      }
      _ss(() {
        _tabIndex = 3;
        _cartPaneIndex = _UserDashboardState.dealPaneListings;
        _dealSide = _UserDashboardState.dealSideMine;
        _dealAsset = _UserDashboardState.dealAssetListings;
      });
      return;
    }

    if (selected == 'request') {
      final res = await _pushPlusForm<Object?>(
        (_) => CreateMarketPropertyRequestPage(
          userId: _uid,
          lang: widget.lang,
          embedAppBar: true,
        ),
      );
      if (!mounted) return;
      if (res == 'another') {
        await _afterPlusComposerClosed(res);
        if (!mounted) return;
        unawaited(_openCreateMarketRequestOnly());
        return;
      }
      await _afterPlusComposerClosed(res);
      return;
    }

    if (selected != 'listing') {
      return;
    }

    await _runAddPropertyListingFlow();
  }

  Future<void> _openDetails(
    Property p, {
    String? marketingRequestId,
    String? marketingInviteId,
    bool allowMarketingOffer = false,
    String? marketerHubPhase,
    Future<void> Function()? onPublishMarketingListing,
    Future<void> Function()? onReportLicenseMismatch,
    bool overRoot = false,
  }) async {
    if (!_isGuest) {
      unawaited(
        MarketingFlowService(_sb).markUnreadNotificationsForProperty(p.id),
      );
    }

    final String? ownerForDetails;
    if (_isGuest) {
      ownerForDetails = null;
    } else if (p.ownerId == _uid) {
      final raw = (p.ownerDisplayName ?? '').trim();
      ownerForDetails = raw.isNotEmpty ? raw : null;
    } else {
      final vis = p.visibleAdvertiserName.trim();
      ownerForDetails = vis.isNotEmpty ? vis : null;
    }

    final route = MaterialPageRoute<void>(
      fullscreenDialog: true,
      settings: const RouteSettings(name: '/listing/details'),
      builder: (_) => details.PropertyDetailsPage(
        property: p,
        isAr: widget.isAr,
        currentUserId: _isGuest ? 'guest' : _uid,
        ownerUsername: ownerForDetails,
        marketingRequestId: marketingRequestId,
        marketingInviteId: marketingInviteId,
        embedAppBar: false,
        allowMarketingOffer: allowMarketingOffer,
        marketerHubPhase: marketerHubPhase,
        onPublishMarketingListing: onPublishMarketingListing,
        onReportLicenseMismatch: onReportLicenseMismatch,
        isFavorite: !_isGuest && _isFav(p.id),
        // اسم المعلن للمُسوّق فقط بعد اختياره (موافقة المالك) وقبل النشر.
        showOwnerLegalNameToViewer: _isMarketerRole &&
            !_isGuest &&
            (p.selectedMarketerId ?? '').trim() == _uid &&
            p.effectiveWorkflowStage != ListingWorkflowStage.published &&
            const {
              ListingWorkflowStage.marketerSelected,
              ListingWorkflowStage.contractPending,
              ListingWorkflowStage.contractSent,
              ListingWorkflowStage.contractReturned,
              ListingWorkflowStage.contractSigned,
              ListingWorkflowStage.permitPending,
              ListingWorkflowStage.permitIssued,
            }.contains(p.effectiveWorkflowStage),
        canManageProperty: !_isGuest && !_isMarketerRole && p.ownerId == _uid,
        homeFeedShowsHiddenOnly: _tabIndex == 0 && _homeShowHiddenOnly,
        onVisitorListingPreferenceChanged: _isGuest
            ? null
            : () {
                if (mounted) unawaited(_reloadHiddenFeedPreferences());
              },
        onMarketerRegaAlignEdit:
            (!_isGuest && _isMarketerRole) ? _editPropertyAsMarketerRega : null,
        onToggleFavorite: () async {
          if (_isGuest) {
            _showLoginDialog();
            return;
          }
          await _toggleFav(p.id);
        },
        onCompleteDeal: (property) async {
          await _addToCart(property);
          if (!mounted || _isGuest) return;
          final active =
              await ReservationsService.userHasActiveReservationForProperty(
            userId: _uid,
            propertyId: property.id,
          );
          if (active && mounted) {
            SafeOverlayPop.pop(context);
          }
        },
        onEditProperty: (prop) => _editProperty(prop),
        onRequestDelete: (prop) => _requestDeleteProperty(prop),
      ),
    );
    // الشورتز طبقة جذر. تفاصيل الإعلان تُفتح فوقها حتى زر X يعيد الشورتز
    // لا التبويب الذي تحته.
    if (_shortsRouteOpen || overRoot) {
      await _pushRootOverlay<void>(route);
    } else {
      await _pushBody<void>(route);
    }
  }

  // =========================
  // Property actions
  // =========================

  Future<Property?> _fetchPropertyById(String propertyId) async {
    final data = await _sb
        .from('properties')
        .select(SupabaseSchemaSelects.propertiesListing)
        .eq('id', propertyId)
        .maybeSingle();

    if (data == null) return null;
    return Property.fromJson(Map<String, dynamic>.from(data));
  }

  void _applyUpdatedPropertyToCollections(Property updated) {
    _ss(() {
      final i1 = _all.indexWhere((p) => p.id == updated.id);
      if (i1 != -1) _all[i1] = updated;

      final i2 = _mine.indexWhere((p) => p.id == updated.id);
      if (i2 != -1) _mine[i2] = updated;

      final i3 = _favoritesList.indexWhere((p) => p.id == updated.id);
      if (i3 != -1) _favoritesList[i3] = updated;

      _propertyCache[updated.id] = updated;
      _myPropertyById[updated.id] = updated;
    });
  }

  Future<Property?> _editPropertyAsMarketerRega(Property property) async {
    if (_isGuest) {
      _showLoginDialog();
      return null;
    }
    if (!ListingEditPermissions.marketerMayAlignWithRega(property, _uid)) {
      _showNotification(
        widget.isAr ? 'غير مسموح' : 'Not allowed',
        widget.isAr
            ? 'التعديل متاح بعد إصدار التصريح وقبل النشر، وللمسوّق المرتبط بالإعلان فقط.'
            : 'Editing is only allowed after the permit is issued, before publish, for the assigned marketer.',
        isError: true,
      );
      return null;
    }

    final result = await _pushBody<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => EditPropertyPage(
          property: property,
          userId: _uid,
          lang: widget.lang,
          marketerRegaAlignmentMode: true,
          embedAppBar: true,
        ),
      ),
    );

    if (!mounted) return null;

    if (result is Property) {
      _applyUpdatedPropertyToCollections(result);
      _showNotification(
        widget.isAr ? 'تم التحديث' : 'Updated',
        widget.isAr
            ? 'تم حفظ مطابقة بيانات الهيئة.'
            : 'REGA alignment changes saved.',
      );
      return result;
    }
    return null;
  }

  Future<Property?> _editProperty(Property property) async {
    if (_isGuest) {
      _showLoginDialog();
      return null;
    }

    if (_isMarketerRole) {
      _showNotification(
        widget.isAr ? 'غير مسموح' : 'Not allowed',
        widget.isAr
            ? 'استخدم «مطابقة بيانات الهيئة» من تفاصيل الإعلان بعد التصريح.'
            : 'Use REGA alignment from listing details after the permit is issued.',
        isError: true,
      );
      return null;
    }

    if (!ListingEditPermissions.ownerMayEditListingBody(property)) {
      _showNotification(
        widget.isAr ? 'غير مسموح' : 'Not allowed',
        widget.isAr
            ? 'لا يمكن تعديل الإعلان بعد مرحلة التصاريح أو بعد نشره.'
            : 'This listing cannot be edited after the permit stage or once published.',
        isError: true,
      );
      return null;
    }

    if (property.ownerId != _uid) {
      _showNotification(
        widget.isAr ? 'غير مسموح' : 'Not allowed',
        widget.isAr
            ? 'لا تملك صلاحية تعديل هذا الإعلان.'
            : 'You are not allowed to edit this listing.',
        isError: true,
      );
      return null;
    }

    final result = await _pushBody<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => EditPropertyPage(
          property: property,
          userId: _uid,
          lang: widget.lang,
          embedAppBar: true,
        ),
      ),
    );

    if (!mounted) return null;

    if (result is Property) {
      _applyUpdatedPropertyToCollections(result);

      _showNotification(
        widget.isAr ? 'تم التحديث' : 'Updated',
        widget.isAr
            ? 'تم تحديث الإعلان بنجاح.'
            : 'Listing updated successfully.',
      );

      unawaited(
        ComplianceAuditService.instance.log('listing.edit', {
          'property_id': result.id,
        }),
      );

      return result;
    }

    return null;
  }

  Future<bool> _requestDeleteProperty(Property property) async {
    if (_isGuest) {
      _showLoginDialog();
      return false;
    }

    if (_isMarketerRole) {
      _showNotification(
        widget.isAr ? 'غير مسموح' : 'Not allowed',
        widget.isAr
            ? 'حساب المسوق لا يطلب حذف الإعلانات.'
            : 'Marketer accounts cannot request listing deletion.',
        isError: true,
      );
      return false;
    }

    if (property.ownerId != _uid) {
      _showNotification(
        widget.isAr ? 'غير مسموح' : 'Not allowed',
        widget.isAr
            ? 'لا تملك صلاحية طلب حذف هذا الإعلان.'
            : 'You are not allowed to request deletion for this listing.',
        isError: true,
      );
      return false;
    }

    final reason = await _askDeleteReason();
    if (reason == null) return false;
    if (!mounted) return false;

    final confirmHard = await showAppConfirmDialog(
      context: context,
      title: widget.isAr ? 'تأكيد الحذف النهائي' : 'Confirm permanent delete',
      message: widget.isAr
          ? 'سيتم حذف الإعلان نهائياً مع الصور والبيانات المرتبطة (حسب إعدادات الخادم). لا يمكن التراجع.'
          : 'The listing and related data will be permanently removed (per server rules). This cannot be undone.',
      cancelLabel: widget.isAr ? 'إلغاء' : 'No',
      confirmLabel: widget.isAr ? 'حذف نهائي' : 'Yes, delete',
      isDanger: true,
    );
    if (!confirmHard) return false;

    _ss(() => _loadingMine = true);

    try {
      await _sb.rpc(
        'request_property_delete',
        params: {
          'p_property_id': property.id,
          'p_reason': reason,
        },
      );

      await _reloadAll();

      if (!mounted) return false;

      _showNotification(
        widget.isAr ? 'تم الحذف' : 'Deleted',
        widget.isAr
            ? 'تم حذف الإعلان والمرفقات المرتبطة وفق سياسة النظام.'
            : 'The listing and linked attachments were removed per system policy.',
      );
      AppHaptics.light();

      unawaited(
        ComplianceAuditService.instance.log('listing.delete', {
          'property_id': property.id,
        }),
      );

      return true;
    } on PostgrestException catch (e) {
      final msg = e.message.toUpperCase();

      if (mounted) {
        if (msg.contains('ALREADY_REQUESTED')) {
          _showNotification(
            widget.isAr ? 'طلب موجود' : 'Request already exists',
            widget.isAr
                ? 'يوجد طلب حذف قائم لهذا الإعلان بانتظار مراجعة الإدارة.'
                : 'A deletion request for this listing is already pending admin review.',
            isError: true,
          );
        } else {
          _showNotification(
            widget.isAr ? 'فشل الطلب' : 'Request failed',
            widget.isAr
                ? 'تعذر إرسال طلب الحذف: ${e.message}'
                : 'Failed to send deletion request: ${e.message}',
            isError: true,
          );
        }
      }

      debugPrint('requestDeleteProperty PostgrestException: $e');
      return false;
    } catch (e) {
      if (mounted) {
        _showNotification(
          widget.isAr ? 'فشل الطلب' : 'Request failed',
          widget.isAr
              ? 'تعذر إرسال طلب الحذف: $e'
              : 'Failed to send deletion request: $e',
          isError: true,
        );
      }

      debugPrint('requestDeleteProperty error: $e');
      return false;
    } finally {
      if (mounted) _ss(() => _loadingMine = false);
    }
  }

  Future<String?> _askDeleteReason() async {
    final controller = TextEditingController();

    final result = await showAppDialog<String>(
      context: context,
      builder: (context) {
        bool submitting = false;

        return StatefulBuilder(
          builder: (context, setLocal) => AlertDialog(
            title: Text(
              widget.isAr ? 'طلب حذف الإعلان' : 'Request listing deletion',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.isAr
                      ? 'اكتب سبب الحذف. سيتم إرسال الطلب للإدارة ولن يُحذف الإعلان إلا بعد الموافقة.'
                      : 'Enter the reason for deletion. The request will be sent to admin and the listing will not be deleted until approved.',
                ),
                const SizedBox(height: 12),
                AqarTextField(
                  controller: controller,
                  enabled: !submitting,
                  maxLines: 4,
                  minLines: 3,
                  decoration: InputDecoration(
                    hintText: widget.isAr
                        ? 'مثال: تم بيع العقار / الإعلان مكرر / أريد إيقافه'
                        : 'Example: Property sold / duplicate listing / want to stop it',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed:
                    submitting ? null : () => Navigator.pop(context, null),
                child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
              ),
              ElevatedButton(
                onPressed: submitting
                    ? null
                    : () {
                        final reason = controller.text.trim();
                        if (reason.isEmpty) {
                          AppNotice.offer(
                            context,
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                widget.isAr
                                    ? 'سبب الحذف مطلوب'
                                    : 'Deletion reason is required',
                              ),
                            ),
                          );
                          return;
                        }
                        if (reason.length < 5) {
                          AppNotice.offer(
                            context,
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                widget.isAr
                                    ? 'اكتب سببًا أوضح للحذف'
                                    : 'Please enter a clearer deletion reason',
                              ),
                            ),
                          );
                          return;
                        }
                        setLocal(() => submitting = true);
                        Navigator.pop(context, reason);
                      },
                child: Text(widget.isAr ? 'إرسال الطلب' : 'Send request'),
              ),
            ],
          ),
        );
      },
    );

    controller.dispose();
    return result;
  }

  // =========================
  // Reservation actions
  // =========================

  bool _isReservedByAnyone(String propertyId) {
    final pc = _propertyCache[propertyId];
    if (pc != null &&
        pc.effectiveWorkflowStage == ListingWorkflowStage.reserved) {
      return true;
    }
    final r = _activeReservationByPropertyId[propertyId];
    if (r == null) return false;
    if (!_isStillValidReservationRow(r)) return false;
    final st = (r['status'] ?? '').toString();
    // DB constraint: pending/paid/expired/cancelled فقط.
    // نعتبر "محجوز" فقط عندما يكون الحجز فعّالاً (pending/paid) ولم تنتهِ مهلة expires_at.
    return st == 'pending' || st == 'paid';
  }

  DateTime? _reservedUntil(String propertyId) {
    final pc = _propertyCache[propertyId];
    final fromProp = pc?.reservationExpiresAt;
    if (fromProp != null) return fromProp;
    final r = _activeReservationByPropertyId[propertyId];
    if (r == null) return null;
    return _tryParseDt(r['expires_at']);
  }

  String? _reservedByName(String propertyId) {
    final r = _activeReservationByPropertyId[propertyId];
    if (r == null) return null;
    final s = (r['reserved_by_name'] ?? '').toString().trim();
    return s.isEmpty ? null : s;
  }

  int _activeReservationHoldCount(String propertyId) {
    final r = _activeReservationByPropertyId[propertyId];
    if (r == null) return 0;
    if (!_isStillValidReservationRow(r)) return 0;
    final c = r['_active_reservation_count'];
    if (c is int) return c;
    return int.tryParse('$c') ?? 1;
  }

  Future<void> _shareListingFromCard(Property p) async {
    try {
      final uri = AppListingLinks.listingWebUri(
        p.id,
        lang: widget.isAr ? 'ar' : 'en',
      );
      final title = p.title.trim().isNotEmpty
          ? p.title.trim()
          : (widget.isAr ? 'إعلان عقار' : 'Property listing');
      final img = PropertyListingDisplay.propertySharePreviewUrl(p, _sb);
      final imageUrls = ListingMediaUrls.publicUrls(
        _sb,
        ListingMediaUrls.propertyCardImagePaths(p),
      );
      final videoUrls = <String>{};
      for (final v in [
        ...p.photographerVideoPaths,
        if ((p.videoUrl ?? '').trim().isNotEmpty) p.videoUrl!,
      ]) {
        if (!ListingMediaUrls.looksLikePlayableVideoRef(v)) continue;
        final u = ListingMediaUrls.videoPlayableUrl(_sb, v);
        if (u != null && u.isNotEmpty) videoUrls.add(u);
      }
      final tourUrl =
          ListingMediaUrls.looksLikePlayableTourUrl(p.virtualTourUrl)
              ? p.virtualTourUrl!.trim()
              : null;
      final hasInAppTour = p.hasInAppVirtualTour;
      final mediaLines = <String>[
        for (final imageUrl in imageUrls)
          '${widget.isAr ? 'صورة' : 'Photo'}: $imageUrl',
        for (final videoUrl in videoUrls)
          '${widget.isAr ? 'الفيديو' : 'Video'}: $videoUrl',
        if (tourUrl != null) '${widget.isAr ? 'الجولة' : 'Tour'}: $tourUrl',
        if (hasInAppTour)
          widget.isAr
              ? 'جولة تفاعلية داخل التطبيق: افتح رابط الإعلان'
              : 'Interactive in-app tour: open the listing link',
        if (p.needsPhotographerShoot)
          widget.isAr
              ? 'ملاحظة: الإعلان قيد التصوير الاحترافي وستُضاف الصور قريباً'
              : 'Note: professional shoot in progress, media coming soon',
      ];
      await shareListingRich(
        text: [title, uri.toString(), ...mediaLines].join('\n'),
        imageHttpUrl: img,
        subject: widget.isAr ? 'إعلان — $title' : 'Listing — $title',
      );
    } catch (e) {
      if (!mounted) return;
      AppNotice.offer(
        context,
        SnackBar(
          content: Text(e.toString()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _copyListingPublicLink(Property p) async {
    final uri = AppListingLinks.listingWebUri(
      p.id,
      lang: widget.isAr ? 'ar' : 'en',
    );
    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (!mounted) return;
    AppNotice.offer(
      context,
      SnackBar(
        content: Text(
          widget.isAr ? 'تم نسخ رابط الإعلان' : 'Listing link copied',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _copyMarketRequestPublicLink(MarketPropertyRequestRow r) async {
    final uri = AppListingLinks.marketRequestWebUri(
      r.id,
      lang: widget.isAr ? 'ar' : 'en',
    );
    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (!mounted) return;
    AppNotice.offer(
      context,
      SnackBar(
        content: Text(
          widget.isAr ? 'تم نسخ رابط الطلب' : 'Request link copied',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _shareMarketRequestFromCard(MarketPropertyRequestRow r) async {
    try {
      final uri = AppListingLinks.marketRequestWebUri(
        r.id,
        lang: widget.isAr ? 'ar' : 'en',
      );
      final title = r.title.trim().isNotEmpty
          ? r.title.trim()
          : (widget.isAr ? 'طلب عقاري' : 'Property request');
      final img = PropertyListingDisplay.marketRequestSharePreviewUrl(r, _sb);
      final imageUrls = ListingMediaUrls.marketRequestImageUrls(r, _sb);
      final videoUrl = ListingMediaUrls.marketRequestVideoPlayableUrl(r, _sb);
      final tourUrl = ListingMediaUrls.marketRequestTourUrl(r);
      final hasInAppTour =
          ListingMediaUrls.inAppTourFromPayload(r.details) != null;
      final mediaLines = <String>[
        for (final imageUrl in imageUrls)
          '${widget.isAr ? 'صورة' : 'Photo'}: $imageUrl',
        if (videoUrl != null) '${widget.isAr ? 'الفيديو' : 'Video'}: $videoUrl',
        if (tourUrl != null) '${widget.isAr ? 'الجولة' : 'Tour'}: $tourUrl',
        if (hasInAppTour)
          widget.isAr
              ? 'جولة تفاعلية داخل التطبيق: افتح رابط الطلب'
              : 'Interactive in-app tour: open the request link',
      ];
      await shareListingRich(
        text: [title, uri.toString(), ...mediaLines].join('\n'),
        imageHttpUrl: img,
        subject: widget.isAr ? 'طلب — $title' : 'Request — $title',
      );
    } catch (e) {
      if (!mounted) return;
      AppNotice.offer(
        context,
        SnackBar(
          content: Text(e.toString()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _addToCart(Property p, {bool preserveTab = false}) async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }

    if (p.ownerId == _uid) {
      _showNotification(
        widget.isAr ? 'غير مسموح' : 'Not Allowed',
        widget.isAr
            ? 'لا يمكنك حجز إعلانك'
            : 'You cannot reserve your own listing',
        isError: true,
      );
      return;
    }

    final offerDraft = await _showListingOfferDialog(p);
    if (offerDraft == null || !mounted) return;

    try {
      final double basePrice = offerDraft.offerPrice ??
          (p.isAuction ? (p.currentBid ?? p.price) : p.price);

      final ok = await ReservationsService.createReservation(
        userId: _uid,
        propertyId: p.id,
        basePrice: basePrice,
      );

      if (!ok) {
        if (!mounted) return;
        _showNotification(
          widget.isAr
              ? 'لا يمكن حجز هذا العقار'
              : 'Cannot reserve this property',
          widget.isAr
              ? 'هذا العقار غير متاح للحجز الآن'
              : 'This property is not available for reservation now',
          isError: true,
        );
        return;
      }

      if (offerDraft.message.trim().isNotEmpty) {
        try {
          await _sb
              .from('reservations')
              .update({'applicant_note': offerDraft.message.trim()})
              .eq('user_id', _uid)
              .eq('property_id', p.id)
              .inFilter('status', ['pending', 'paid', 'accepted']);
        } catch (_) {}
      }

      _propertyCache[p.id] = p;
      _ss(() => _commitDealCardOffHome(
            listing: p,
            price: basePrice,
            openCart: !preserveTab,
          ));

      unawaited(Future.wait([
        _loadCart(force: true),
        _loadHome(force: true),
        _loadMineAndOffers(force: true),
      ]));

      if (!mounted) return;

      _showNotification(
        widget.isAr ? 'تمت إضافة الإعلان إلى صفقاتك' : 'Added to My deals',
        widget.isAr
            ? 'العرض في «صفقاتي» ← «عروضي». عند السحب يمكنك طلب إظهار الإعلان إذا تبقت لك محاولات.'
            : 'Find your offer in My deals → My offers. On withdrawal you can restore the listing if you have attempts left.',
        playSound: true,
      );
    } catch (e) {
      if (!mounted) return;
      final mapped = RpcUserMessage.of(e, isAr: widget.isAr);
      final generic = e.toString() == mapped;
      _showNotification(
        widget.isAr ? 'لا يمكن حجز هذا العقار' : 'Cannot reserve this property',
        generic
            ? (widget.isAr
                ? 'هذا العقار غير متاح للحجز الآن'
                : 'This property is not available for reservation now')
            : mapped,
        isError: true,
      );
    }
  }

  Future<void> _completeDealFromMarketRequestHome(
    MarketPropertyRequestRow row,
  ) async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }

    if (row.requesterId == _uid) {
      _openMarketRequestDetail(row);
      return;
    }

    final used = await DealCompletionInbox.activeDealCount(_sb);
    if (!mounted) return;
    if (DealInventoryPolicy.dealsAtCap(used)) {
      await showDealSlotCapDialog(
        context: context,
        used: used,
        max: DealInventoryPolicy.maxActiveDeals,
      );
      return;
    }

    final oid = await _marketingSubscriptionOrganizationId();
    final offerService = IndividualMarketOfferService(_sb);
    var allowance = await offerService.currentAllowance(
      accountType: _accountType,
      organizationId: oid,
    );
    if (!mounted) return;
    if (!allowance.ok) {
      _showNotification(
        widget.isAr ? allowance.shortStatusAr() : allowance.shortStatusEn(),
        '',
        isError: true,
      );
      return;
    }
    if (!allowance.canSubmitNow) {
      final goPlans = await showMarketOfferPaywallDialog(
        context: context,
        isAr: widget.isAr,
        allowance: allowance,
      );
      if (!mounted || !goPlans) return;
      await _openSubscriptionsHubForMarketOffer(
        row.id,
        resumeAfterPurchase: false,
      );
      if (!mounted) return;
      allowance = await offerService.currentAllowance(
        accountType: _accountType,
        organizationId: oid,
      );
      if (!mounted) return;
      if (!allowance.ok || !allowance.canSubmitNow) {
        _showNotification(
          widget.isAr ? allowance.shortStatusAr() : allowance.shortStatusEn(),
          '',
          isError: true,
        );
        return;
      }
    }

    final draft = await _showMarketRequestCompleteDealDialog(
      row,
      allowance: allowance,
      hasOrganizationBilling: oid != null,
    );
    if (draft == null || !mounted) return;

    try {
      final added = await MarketRequestOffersService(_sb).submitOffer(
        marketRequestId: row.id,
        offerMessage: draft.message,
        priceOffer: draft.price,
      );
      if (!mounted) return;

      if (added) unawaited(_subscriptionGate.refresh(force: true));
      _ss(() => _commitDealCardOffHome(
            request: row,
            message: draft.message,
            price: draft.price,
          ));
      unawaited(Future.wait([
        _loadCart(force: true),
        _loadHome(force: true),
        _loadMarketHomeRequests(force: true),
        _loadMyMarketRequestOfferTracking(),
      ]));

      if (!mounted) return;

      _showNotification(
        widget.isAr ? 'تمت إضافة الطلب إلى صفقاتك' : 'Added to My deals',
        added
            ? (widget.isAr
                ? 'العرض في «صفقاتي» ← «عروضي». عند السحب يمكنك طلب إظهار الطلب إذا تبقت لك محاولات.'
                : 'Find your offer in My deals → My offers. On withdrawal you can restore the request if you have attempts left.')
            : (widget.isAr
                ? 'الطلب موجود بالفعل في «صفقاتي».'
                : 'This request is already in My deals.'),
        playSound: true,
      );
    } catch (e) {
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تعذر إتمام الصفقة' : 'Could not complete deal',
        RpcUserMessage.of(e, isAr: widget.isAr),
        isError: true,
      );
    }
  }

  Future<({String message, double? price})?>
      _showMarketRequestCompleteDealDialog(
    MarketPropertyRequestRow row, {
    required IndividualMarketOfferAllowance allowance,
    required bool hasOrganizationBilling,
  }) async {
    final msgCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final budgetMax = row.budgetMax;
    if (budgetMax != null && budgetMax > 0) {
      priceCtrl.text = budgetMax.toStringAsFixed(
        budgetMax.truncateToDouble() == budgetMax ? 0 : 2,
      );
    }

    try {
      final ok = await showAppDialog<bool>(
        context: context,
        useRootNavigator: true,
        builder: (dCtx) {
          return AlertDialog(
            title: Text(widget.isAr ? 'إتمام الصفقة' : 'Complete deal'),
            content: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.isAr
                        ? 'سيُضاف الطلب إلى «صفقاتي». نص الحقل يظهر داخل الصفقة، ولا يذهب إلى الجرس إلا عند المراسلة بعد اختيار المالك.'
                        : 'The request is added to My deals. Your note stays on the deal and reaches the bell only when you message after the owner chooses you.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                  ),
                  const SizedBox(height: 16),
                  _MarketOfferAllowanceSummary(
                    allowance: allowance,
                    isAr: widget.isAr,
                    hasOrganizationBilling: hasOrganizationBilling,
                  ),
                  const SizedBox(height: 12),
                  AqarTextField(
                    controller: msgCtrl,
                    decoration: InputDecoration(
                      labelText: widget.isAr
                          ? 'رسالتك (اختياري)'
                          : 'Your message (optional)',
                    ),
                    minLines: 2,
                    maxLines: 4,
                  ),
                  const SizedBox(height: 10),
                  AqarTextField(
                    controller: priceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: latinDecimalNumberFormatters(),
                    decoration: InputDecoration(
                      labelText: widget.isAr ? 'سعر مقترح' : 'Suggested price',
                      suffixIcon: AqarCurrencyMark(
                        isAr: widget.isAr,
                        size: 16,
                        color: Theme.of(dCtx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dCtx, false),
                child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dCtx, true),
                child: Text(widget.isAr
                    ? 'استمرار وإرسال العرض'
                    : 'Continue and submit offer'),
              ),
            ],
          );
        },
      );
      if (ok != true) return null;
      final parsed = double.tryParse(
        normalizeWesternDigits(priceCtrl.text.trim()).replaceAll(',', ''),
      );
      return (
        message: msgCtrl.text.trim(),
        price: (parsed == null || parsed <= 0) ? null : parsed,
      );
    } finally {
      msgCtrl.dispose();
      priceCtrl.dispose();
    }
  }

  Future<({String message, double? offerPrice})?> _showListingOfferDialog(
    Property p,
  ) async {
    final msgCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final currentPrice = p.isAuction ? (p.currentBid ?? p.price) : p.price;
    if (currentPrice > 0) {
      priceCtrl.text = currentPrice.toStringAsFixed(
        currentPrice.truncateToDouble() == currentPrice ? 0 : 2,
      );
    }

    try {
      final ok = await showAppDialog<bool>(
        context: context,
        useRootNavigator: true,
        builder: (dCtx) {
          return AlertDialog(
            title: Text(widget.isAr ? 'إتمام الصفقة' : 'Complete deal'),
            content: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.isAr
                        ? 'سيُضاف الإعلان إلى «صفقاتي». نص الحقل يبقى على الصفقة ويظهر عند فتحها، ولا يُرسل إلى الجرس إلا عند المراسلة بعد اختيار الطرف.'
                        : 'The listing is added to My deals. Your note stays on the deal and is not sent to the bell until you message after a partner is chosen.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                  ),
                  const SizedBox(height: 12),
                  if (p.isAuction) ...[
                    Text(
                      widget.isAr ? 'آخر مزايدة' : 'Latest bid',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Theme.of(context)
                              .colorScheme
                              .outlineVariant
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        currentPrice > 0
                            ? AppMoney.formatWithCurrencyCode(
                                currentPrice,
                                isAr: widget.isAr,
                              )
                            : (widget.isAr
                                ? 'لا توجد مزايدة بعد'
                                : 'No bid yet'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  AqarTextField(
                    controller: msgCtrl,
                    decoration: InputDecoration(
                      labelText: widget.isAr
                          ? (p.isAuction
                              ? 'رسالتك للمسوق (اختياري)'
                              : 'رسالتك للمسوق')
                          : (p.isAuction
                              ? 'Message to marketer (optional)'
                              : 'Message to marketer'),
                    ),
                    minLines: 2,
                    maxLines: 4,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dCtx, false),
                child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dCtx, true),
                child: Text(widget.isAr ? 'إتمام الصفقة' : 'Complete deal'),
              ),
            ],
          );
        },
      );

      if (ok != true) return null;
      final parsedOfferPrice =
          p.isAuction ? NumberHelper.toDouble(priceCtrl.text.trim()) : null;
      if (p.isAuction &&
          parsedOfferPrice != null &&
          currentPrice > 0 &&
          parsedOfferPrice + 0.009 < currentPrice) {
        if (mounted) {
          _showNotification(
            widget.isAr ? 'سعر غير صالح' : 'Invalid price',
            widget.isAr
                ? 'لا يمكن أن يكون العرض أقل من سعر الإعلان الحالي.'
                : 'The offer cannot be lower than the current listing price.',
            isError: true,
          );
        }
        return null;
      }
      return (
        message: msgCtrl.text.trim(),
        offerPrice: (parsedOfferPrice == null || parsedOfferPrice <= 0)
            ? null
            : parsedOfferPrice,
      );
    } finally {
      msgCtrl.dispose();
      priceCtrl.dispose();
    }
  }

  Future<void> _acceptIncomingMarketOffer(String offerId) async {
    final oid = offerId.trim();
    if (oid.isEmpty) return;
    try {
      await MarketRequestOffersService(_sb).respondOffer(
        offerId: oid,
        accept: true,
      );
      if (!mounted) return;
      _ss(() {
        _cartPaneIndex = _UserDashboardState.dealPaneRequests;
        _dealSide = _UserDashboardState.dealSideMine;
        _dealAsset = _UserDashboardState.dealAssetRequests;
        _requestQuietPaint();
      });
      unawaited(Future.wait([
        _loadMyMarketSubmissions(force: true, silent: true),
        _loadIncomingMarketOffersOnMine(),
        _loadMyMarketRequestOfferTracking(),
        _loadMarketHomeRequests(force: true),
        _loadHome(force: true, silent: true),
      ]));
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تم اختيار العرض' : 'Offer selected',
        widget.isAr
            ? 'اضغط العرض ثم «إتمام الصفقة».'
            : 'Open the offer, then tap Complete deal.',
        playSound: true,
      );
    } catch (e) {
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تعذّر قبول العرض' : 'Could not accept offer',
        RpcUserMessage.of(e, isAr: widget.isAr),
        isError: true,
      );
    }
  }

  Future<void> _rejectIncomingMarketOffer(String offerId) async {
    final controller = TextEditingController();
    try {
      final reason = await showAppDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title:
              Text(widget.isAr ? 'استبعاد مقدم الصفقة' : 'Exclude applicant'),
          content: AqarTextField(
            controller: controller,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: widget.isAr ? 'سبب الاستبعاد' : 'Exclusion reason',
              hintText: widget.isAr
                  ? 'اكتب سبباً واضحاً ليظهر في سجل الصفقة.'
                  : 'Write a clear reason for the deal record.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.length < 3) return;
                Navigator.pop(ctx, value);
              },
              child: Text(widget.isAr ? 'استبعاد' : 'Exclude'),
            ),
          ],
        ),
      );
      if (!mounted || reason == null || reason.trim().length < 3) return;
      await MarketRequestOffersService(_sb).respondOffer(
        offerId: offerId,
        accept: false,
        rejectionReason: reason.trim(),
      );
      if (!mounted) return;
      await Future.wait([
        _loadMyMarketSubmissions(force: true, silent: true),
        _loadIncomingMarketOffersOnMine(),
        _loadMyMarketRequestOfferTracking(),
        _loadMarketHomeRequests(force: true),
      ]);
      if (!mounted) return;
      _ss(() {
        _cartPaneIndex = _UserDashboardState.dealPaneExcluded;
        _dealSide = _UserDashboardState.dealSideMine;
        _dealAsset = _UserDashboardState.dealAssetRequests;
      });
      _showNotification(
        widget.isAr ? 'تم الاستبعاد' : 'Applicant excluded',
        widget.isAr
            ? 'تم نقل مقدم الصفقة إلى قائمة المستبعدين.'
            : 'The applicant was moved to the excluded list.',
        playSound: true,
      );
    } catch (e) {
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تعذر الاستبعاد' : 'Could not exclude applicant',
        RpcUserMessage.of(e, isAr: widget.isAr),
        isError: true,
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _completeIncomingMarketOffer(Map<String, dynamic> o) async {
    final rid = (o['market_request_id'] ?? '').toString().trim();
    if (rid.isEmpty) return;
    String title = (o['_request_title'] ?? '').toString().trim();
    if (title.isEmpty) {
      for (final r in _myMarketSubmissions) {
        if (r.id == rid) {
          title = r.title;
          break;
        }
      }
    }
    final deal = OpenAcceptedDeal(
      kind: 'market_request',
      id: (o['id'] ?? rid).toString(),
      title: title,
      role: 'owner',
      requestId: rid,
      offerId: (o['id'] ?? '').toString(),
    );
    final note = await showDealCompletionNoteSheet(context: context);
    if (note == null || note.trim().isEmpty || !mounted) return;
    await _submitDealCompletion(deal: deal, note: note.trim());
  }

  Future<void> _completeListingSaleFromOwner(String propertyId) =>
      _completeSaleFromCart(propertyId);

  Future<void> _acceptListingReservationFromOwner(Map r) async {
    final id = (r['id'] ?? '').toString().trim();
    if (id.isEmpty) return;
    try {
      await ReservationsService.acceptListingReservation(id);
      if (!mounted) return;
      _ss(() {
        _cartPaneIndex = _UserDashboardState.dealPaneListings;
        _dealSide = _UserDashboardState.dealSideMine;
        _dealAsset = _UserDashboardState.dealAssetListings;
        _requestQuietPaint();
      });
      unawaited(Future.wait([
        _loadCart(force: true, silent: true),
        _loadMineAndOffers(force: true, silent: true),
        _loadHome(force: true, silent: true),
      ]));
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تم اختيار العرض' : 'Offer selected',
        widget.isAr
            ? 'اضغط العرض ثم «إتمام الصفقة».'
            : 'Open the offer, then tap Complete deal.',
        playSound: true,
      );
    } catch (e) {
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تعذّر قبول الحجز' : 'Could not accept reservation',
        RpcUserMessage.of(e, isAr: widget.isAr),
        isError: true,
      );
    }
  }

  Future<void> _rejectListingReservationFromOwner(Map r) async {
    final id = (r['id'] ?? '').toString().trim();
    if (id.isEmpty) return;
    final controller = TextEditingController();
    try {
      final reason = await showAppDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title:
              Text(widget.isAr ? 'استبعاد مقدم الصفقة' : 'Exclude applicant'),
          content: AqarTextField(
            controller: controller,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: widget.isAr ? 'سبب الاستبعاد' : 'Exclusion reason',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.length >= 3) Navigator.pop(ctx, value);
              },
              child: Text(widget.isAr ? 'استبعاد' : 'Exclude'),
            ),
          ],
        ),
      );
      if (!mounted || reason == null) return;
      await ReservationsService.rejectListingReservation(
        reservationId: id,
        reason: reason,
      );
      if (!mounted) return;
      await Future.wait(
          [_loadCart(force: true), _loadMineAndOffers(force: true)]);
      if (mounted) {
        _ss(() {
          _cartPaneIndex = _UserDashboardState.dealPaneExcluded;
          _dealSide = _UserDashboardState.dealSideMine;
          _dealAsset = _UserDashboardState.dealAssetListings;
        });
        _showNotification(
          widget.isAr ? 'تم الاستبعاد' : 'Applicant excluded',
          widget.isAr
              ? 'تم نقل مقدم الصفقة إلى المستبعدين.'
              : 'Applicant moved to excluded.',
          playSound: true,
        );
      }
    } catch (e) {
      if (mounted) {
        _showNotification(
          widget.isAr ? 'تعذر الاستبعاد' : 'Could not exclude applicant',
          RpcUserMessage.of(e, isAr: widget.isAr),
          isError: true,
        );
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _completeSaleFromCart(String propertyId) async {
    if (propertyId.trim().isEmpty) return;
    final p = _cartPropertyById[propertyId] ??
        _myPropertyById[propertyId] ??
        _propertyCache[propertyId];
    final deal = OpenAcceptedDeal(
      kind: 'listing',
      id: propertyId,
      title: p?.title ?? '',
      role: (p?.ownerId == _uid) ? 'owner' : 'partner',
      propertyId: propertyId,
    );
    final note = await showDealCompletionPledgeDialog(context: context);
    if (note == null || note.trim().isEmpty || !mounted) return;
    await _submitDealCompletion(deal: deal, note: note.trim());
  }

  Future<void> _relistCompletedPropertyFromCart(Property property) async {
    final ok = await showAppConfirmDialog(
      context: context,
      title: widget.isAr ? 'إعادة تسويق العقار' : 'Relist property',
      message: widget.isAr
          ? 'سيتم إنشاء رحلة تسويق جديدة باسمك كمالك/معلن جديد، ولن تعود هذه الصفقة للظهور ضمن الصفقات المنتهية بعد إعادة التسويق.'
          : 'A new marketing journey will be created under your account as the new owner/advertiser. This completed deal will no longer appear as a finished deal after relisting.',
      confirmLabel: widget.isAr ? 'إعادة التسويق' : 'Relist',
      cancelLabel: widget.isAr ? 'إلغاء' : 'Cancel',
    );
    if (!ok || !mounted) return;
    try {
      final newId = await MarketingFlowService(_sb)
          .relistCompletedPropertyAsNew(property.id);
      _propertyCache.clear();
      await Future.wait([
        _loadCart(force: true),
        _loadHome(force: true),
        _loadMineAndOffers(force: true),
      ]);
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تمت إعادة التسويق' : 'Relisted',
        widget.isAr
            ? 'تم إنشاء إعلان/طلب تسويق جديد للعقار باسمك.'
            : 'A new listing/marketing request was created under your account.',
      );
      if ((newId ?? '').isNotEmpty) {
        _ss(() => _tabIndex = 1);
      }
    } catch (e) {
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تعذرت إعادة التسويق' : 'Relist failed',
        e.toString(),
        isError: true,
      );
    }
  }

  Future<void> _cancelReservationFromCart(Map<String, dynamic> r) async {
    final id = (r['id'] ?? '').toString();
    if (id.isEmpty) return;
    final st = (r['status'] ?? '').toString();
    if (DealMessagingGate.reservationApprovedByOwner(st)) {
      final blocked =
          AppLocalizations.of(context)?.cartWithdrawBlockedAfterAccept;
      _showNotification(
        widget.isAr ? 'لا يمكن السحب' : 'Cannot withdraw',
        blocked ??
            (widget.isAr
                ? 'بعد موافقة المالك لا يُسحب العرض إلا من الإدارة.'
                : 'After the owner accepts, only admin can withdraw this offer.'),
        isError: true,
      );
      return;
    }

    final propertyId = (r['property_id'] ?? '').toString().trim();
    if (propertyId.isEmpty) return;
    final uid = _uid;
    final epoch = _dashboardAccountEpoch;
    final choice = await chooseDealReappearance(context, widget.isAr);
    if (choice == null || !_isCurrentDashboardAccount(uid, epoch)) return;
    try {
      await ReservationsService.cancelReservation(id);
      if (!_isCurrentDashboardAccount(uid, epoch)) return;
      final visible =
          await saveDealReappearance(_sb, 'listing', propertyId, choice);
      if (!_isCurrentDashboardAccount(uid, epoch)) return;
      _ss(() => _commitDealCardBackToHome(
          propertyId: propertyId, hideListingFinally: visible != true));
      _propertyCache.remove(propertyId);
      unawaited(Future.wait([
        _loadCart(force: true, silent: true),
        if (visible == true) _loadHome(force: true, silent: true),
      ]));
      if (!mounted) return;
      _showNotification(
        widget.isAr ? 'تم سحب العرض' : 'Offer withdrawn',
        dealWithdrawalNotice(widget.isAr, visible),
        playSound: true,
      );
    } catch (e) {
      if (!_isCurrentDashboardAccount(uid, epoch)) return;
      _showNotification(
        widget.isAr ? 'فشل الإلغاء' : 'Cancel Failed',
        RpcUserMessage.of(e, isAr: widget.isAr),
        isError: true,
      );
    }
  }

  Future<void> _reloadHiddenFeedPreferences() async {
    final requestUid = _uid;
    final accountEpoch = _dashboardAccountEpoch;
    if (_isGuest || requestUid.isEmpty) {
      _homeHiddenPreferencesLoaded = true;
      if (_hiddenPropertyIds.isNotEmpty ||
          _hiddenMarketRequestIds.isNotEmpty ||
          _hiddenCompletedDealPropertyIds.isNotEmpty ||
          _hiddenCartMarketOfferIds.isNotEmpty) {
        _ssHomeFeed(() {
          _hiddenPropertyIds = {};
          _hiddenMarketRequestIds = {};
          _hiddenCompletedDealPropertyIds = {};
          _hiddenCartMarketOfferIds = {};
        });
      }
      _tryReleaseHomeFeedIdentity(accountEpoch);
      return;
    }
    final version = ++_visibilityVersion;
    Future<void> readVisibility() async {
      try {
        final state = await _sb.rpc('get_my_deal_visibility');
        if (!_isCurrentDashboardAccount(requestUid, accountEpoch) ||
            version != _visibilityVersion ||
            state is! Map ||
            state['hidden_listing_ids'] is! List ||
            state['hidden_request_ids'] is! List) {
          return;
        }
        _dealHiddenListings =
            (state['hidden_listing_ids'] as List).whereType<String>().toSet();
        _dealHiddenRequests =
            (state['hidden_request_ids'] as List).whereType<String>().toSet();
        _dealRestorableListings = (state['restorable_listing_ids'] as List?)
                ?.whereType<String>()
                .toSet() ??
            {};
        _dealRestorableRequests = (state['restorable_request_ids'] as List?)
                ?.whereType<String>()
                .toSet() ??
            {};
        _hasDealSnapshot = true;
        _markDashboardFeedDirty();
      } catch (_) {
        // Older databases still require both cart and offer tracking.
      }
    }

    final (hp, hr, hc, ho, _) = await (
      UserListingPreferencesService.hiddenPropertyIds(),
      UserListingPreferencesService.hiddenMarketRequestIds(),
      UserListingPreferencesService.hiddenCompletedDealPropertyIds(),
      UserListingPreferencesService.hiddenCartMarketOfferIds(),
      readVisibility(),
    ).wait;
    if (!_isCurrentDashboardAccount(requestUid, accountEpoch)) return;
    _ssHomeFeed(() {
      _hiddenPropertyIds = hp;
      _hiddenMarketRequestIds = hr;
      _hiddenCompletedDealPropertyIds = hc;
      _hiddenCartMarketOfferIds = ho;
    });
    _homeHiddenPreferencesLoaded = true;
    _tryReleaseHomeFeedIdentity(accountEpoch);
  }

  Future<void> _copyPlainToClipboard(
    String text,
    String okMessage, {
    bool playSound = false,
  }) async {
    final t = text.trim();
    if (t.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: t));
    if (!mounted) return;
    final msg = okMessage.trim();
    _showNotification(
      msg,
      '',
      playSound: playSound,
    );
  }

  Future<void> _hideCompletedDealFromOwnerHub(String propertyId) async {
    final id = propertyId.trim();
    if (id.isEmpty) return;
    await UserListingPreferencesService.addHiddenCompletedDealProperty(id);
    if (!mounted) return;
    _ss(() {
      _hiddenCompletedDealPropertyIds = {
        ..._hiddenCompletedDealPropertyIds,
        id,
      };
    });
    _showNotification(
      AppLocalizations.of(context)!.cartArchive,
      AppLocalizations.of(context)!.cartArchivedNotice,
    );
  }

  Future<void> _hideCartMarketOffer(String offerId) async {
    final id = offerId.trim();
    if (id.isEmpty) return;
    await UserListingPreferencesService.addHiddenCartMarketOffer(id);
    if (!mounted) return;
    _ss(() {
      _hiddenCartMarketOfferIds = {..._hiddenCartMarketOfferIds, id};
    });
    _showNotification(
      widget.isAr ? 'تم الإخفاء' : 'Hidden',
      widget.isAr
          ? 'لن يظهر هذا العرض في «صفقاتي» على هذا الجهاز.'
          : 'This offer is hidden from My deals on this device.',
    );
  }

  Future<void> _withdrawCartMarketOffer(
      String requestId, String offerId) async {
    final rid = requestId.trim();
    if (rid.isEmpty) return;
    final ar = widget.isAr;
    final uid = _uid;
    final epoch = _dashboardAccountEpoch;
    final choice = await chooseDealReappearance(context, ar);
    if (choice == null || !_isCurrentDashboardAccount(uid, epoch)) return;
    final res = await IndividualMarketOfferService(_sb).withdrawMyOffer(rid);
    if (!_isCurrentDashboardAccount(uid, epoch)) return;
    final ok = res['ok'] == true;
    if (!ok) {
      final code = (res['error'] ?? '').toString();
      _showNotification(
        ar ? 'تعذّر سحب العرض' : 'Could not withdraw',
        ar
            ? individualOfferShortReasonAr(code)
            : individualOfferShortReasonEn(code),
      );
      return;
    }

    final visible = await saveDealReappearance(
        _sb, 'request', rid, choice && res['final'] != true);
    if (!_isCurrentDashboardAccount(uid, epoch)) return;
    final isFinal = visible != true;
    _ss(() {
      _commitDealCardBackToHome(
        requestId: rid,
        hideRequestFinally: isFinal,
      );
      if (offerId.trim().isNotEmpty) {
        _myArchivedMarketOffersForCart = _myArchivedMarketOffersForCart
            .where((m) => (m['id'] ?? '').toString().trim() != offerId.trim())
            .toList();
      }
      _myArchivedMarketOffersForCart = _myArchivedMarketOffersForCart
          .where((m) => (m['market_request_id'] ?? '').toString().trim() != rid)
          .toList();
    });

    unawaited(_loadMyMarketRequestOfferTracking());
    unawaited(_loadMarketHomeRequests(force: true));

    _showNotification(
      ar ? 'تم سحب العرض' : 'Offer withdrawn',
      dealWithdrawalNotice(ar, visible),
      playSound: true,
    );
  }

  Future<void> _restoreAllHiddenCompletedDeals() async {
    await UserListingPreferencesService.clearHiddenCompletedDeals();
    if (!mounted) return;
    _ss(() => _hiddenCompletedDealPropertyIds = {});
    _showNotification(
      widget.isAr ? 'تم الإظهار' : 'Restored',
      widget.isAr
          ? 'عُيدت جميع الصفقات المخفية إلى القائمة.'
          : 'All hidden completed deals are visible again.',
    );
  }

  /// مسار مختصر لإعلان جديد بعد البيع (نفس بوابة الريجا للمسوّقين عند الحاجة).
  Future<void> _openOwnerAddPropertyShortcut() async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }
    if (_isMarketerRole) {
      _showNotification(
        widget.isAr ? 'غير متاح هنا' : 'Not here',
        widget.isAr
            ? 'استخدم «إعلان عقاري» من زر + للمسوّقين.'
            : 'Use the + menu to add a listing as a marketer.',
        isError: true,
      );
      return;
    }

    _rememberPlusOriginTab();
    final res = await _pushPlusForm<Object?>(
      (_) => addp.AddPropertyPage(
        userId: _uid,
        lang: widget.lang,
        embedAppBar: true,
      ),
    );
    if (!mounted) return;
    await _afterPlusComposerClosed(res);
  }

  Future<void> _onHomeHideProperty(Property p) async {
    if (_isGuest) return;
    await UserListingPreferencesService.addHiddenProperty(p.id);
    if (!mounted) return;
    _ss(() => _hiddenPropertyIds = {..._hiddenPropertyIds, p.id});
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      _toast(l10n.dashboardToastListingHiddenFromHome);
    }
  }

  Future<bool> _restoreDealCard(String kind, String id) async {
    final restorable =
        kind == 'listing' ? _dealRestorableListings : _dealRestorableRequests;
    if (!restorable.contains(id)) return true;
    final visible = await saveDealReappearance(_sb, kind, id, true);
    if (!mounted) return false;
    if (visible != true) {
      _showNotification(
        widget.isAr ? 'تعذّر الإظهار' : 'Could not restore',
        widget.isAr ? 'تحقق من الاتصال وحاول مرة أخرى.' : 'Try again.',
        isError: true,
      );
      return false;
    }
    _ss(() {
      _visibilityVersion++;
      if (kind == 'listing') {
        _dealHiddenListings.remove(id);
        _dealRestorableListings.remove(id);
      } else {
        _dealHiddenRequests.remove(id);
        _dealRestorableRequests.remove(id);
      }
      _markDashboardFeedDirty();
    });
    return true;
  }

  Future<void> _onRestorePropertyToHome(Property p) async {
    if (_isGuest) return;
    if (!await _restoreDealCard('listing', p.id)) return;
    await UserListingPreferencesService.removeHiddenProperty(p.id);
    if (!mounted) return;
    _ss(() {
      final next = {..._hiddenPropertyIds}..remove(p.id);
      _hiddenPropertyIds = next;
    });
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      _toast(l10n.dashboardToastListingShownOnHomeAgain);
    }
  }

  Future<void> _onWithdrawPropertyReport(Property p) async {
    if (_isGuest) return;
    await UserListingPreferencesService.withdrawPendingPropertyReport(
        _sb, p.id);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      _toast(l10n.dashboardToastListingReportWithdrawn);
    }
    await _reloadHiddenFeedPreferences();
  }

  Future<void> _onRestoreMarketRequest(MarketPropertyRequestRow r) async {
    if (_isGuest) return;
    if (!await _restoreDealCard('request', r.id)) return;
    await UserListingPreferencesService.removeHiddenMarketRequest(r.id);
    if (!mounted) return;
    _ss(() {
      final next = {..._hiddenMarketRequestIds}..remove(r.id);
      _hiddenMarketRequestIds = next;
    });
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      _toast(l10n.dashboardToastMarketRequestShownOnHomeAgain);
    }
  }

  Future<void> _onHomeReportProperty(Property p) async {
    if (_isGuest) return;
    await showPropertyListingReportSheet(
      context,
      sb: _sb,
      property: p,
      onDone: () {
        if (mounted) unawaited(_reloadHiddenFeedPreferences());
      },
    );
    if (mounted) await _reloadHiddenFeedPreferences();
  }

  Future<void> _onHomeHideMarketRequest(MarketPropertyRequestRow r) async {
    if (_isGuest) return;
    await UserListingPreferencesService.addHiddenMarketRequest(r.id);
    if (!mounted) return;
    _ss(() => _hiddenMarketRequestIds = {..._hiddenMarketRequestIds, r.id});
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      _toast(l10n.dashboardToastMarketRequestHiddenFromHome);
    }
  }

  Future<void> _onHomeReportMarketRequest(MarketPropertyRequestRow r) async {
    if (_isGuest) return;
    await showMarketRequestReportSheet(
      context,
      sb: _sb,
      request: r,
      onDone: () {
        if (mounted) unawaited(_reloadHiddenFeedPreferences());
      },
    );
    if (mounted) await _reloadHiddenFeedPreferences();
  }

  List<Property> _mergePropertyListsForMap(
    List<Property> primary,
    List<Property> extra,
  ) {
    final m = <String, Property>{};
    for (final p in primary) {
      m[p.id] = p;
    }
    for (final p in extra) {
      m[p.id] = p;
    }
    return m.values.toList(growable: false);
  }

  List<MarketPropertyRequestRow> _mergeMarketRequestListsForMap(
    List<MarketPropertyRequestRow> primary,
    List<MarketPropertyRequestRow> extra,
  ) {
    final m = <String, MarketPropertyRequestRow>{};
    for (final r in primary) {
      m[r.id] = r;
    }
    for (final r in extra) {
      m[r.id] = r;
    }
    return m.values.toList(growable: false);
  }

  Future<String?> _orgUnitIdForSubscriptionsMenu() async {
    if (!_orgNavIsOwner) return null;
    try {
      final o = await OrgTeamService(_sb).orgUnitForOwner();
      return o?['id']?.toString();
    } catch (_) {
      return null;
    }
  }

  /// منشأة الفريق لاشتراك التسويق (مكاتب/شركات/مؤسسات/وكالة)، أو اشتراك المالك عند التوفر.
  Future<String?> _marketingSubscriptionOrganizationId() async {
    if (!AppRoleHelper.isMarketingAccountType(_accountType)) return null;
    if (AppRoleHelper.isStandaloneMarketer(_accountType)) return null;
    try {
      final ctx = await OrgTeamService(_sb).myOrgContext();
      final id = '${ctx?['org_id'] ?? ''}'.trim();
      if (id.isNotEmpty) return id;
    } catch (_) {}
    if (_orgNavIsOwner) {
      return await _orgUnitIdForSubscriptionsMenu();
    }
    return null;
  }

  AppSubscriptionGate get _subscriptionGate =>
      context.read<AppSubscriptionGate>();

  Future<void> _refreshSubscriptionGate({bool force = true}) async {
    await _subscriptionGate.refresh(force: force);
  }

  Future<void> _openSubscriptionsFromGate(
    SubscriptionGateAction action, {
    MarketingSubscriptionResumeIntent? resume,
    String? organizationId,
    bool organizationIdResolved = false,
  }) async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }
    final intent = resume ??
        MarketingSubscriptionResumeIntent(
          kind: switch (action) {
            SubscriptionGateAction.completeMarketDeal =>
              MarketingSubscriptionResumeKind.submitOffer,
            SubscriptionGateAction.addPropertyListing =>
              MarketingSubscriptionResumeKind.addPropertyListing,
            SubscriptionGateAction.addMarketPropertyRequest =>
              MarketingSubscriptionResumeKind.postPaidUnlock,
            SubscriptionGateAction.marketingPaidWorkflow =>
              MarketingSubscriptionResumeKind.postPaidUnlock,
          },
        );
    // إتمام الصفقة للمسوّق: اعرض باقات «إضافة صفقات» فقط (لا الباقات الكاملة).
    final marketOfferOnly =
        action == SubscriptionGateAction.completeMarketDeal &&
            _isMarketingAccountType;
    await _pushSubscriptionsHubForPaidActionResume(
      intent,
      marketOfferPlansOnly: marketOfferOnly,
      organizationId: organizationId,
      organizationIdResolved: organizationIdResolved,
    );
    await _refreshSubscriptionGate(force: true);
  }

  Future<bool> _ensureSubscriptionGate(
    SubscriptionGateAction action, {
    MarketingSubscriptionResumeIntent? resume,
    bool presentDialog = true,
  }) async {
    if (_isGuest) {
      _showLoginDialog();
      return false;
    }
    await _refreshSubscriptionGate(force: false);
    if (_subscriptionGate.allows(action)) return true;
    if (!mounted || !presentDialog) return false;

    if (action == SubscriptionGateAction.completeMarketDeal) {
      final allow = _subscriptionGate.marketOfferAllowance;
      if (allow != null) {
        final goPay = await showMarketOfferPaywallDialog(
          context: context,
          isAr: widget.isAr,
          allowance: allow,
        );
        if (!mounted || !goPay) return false;
        await _openSubscriptionsFromGate(
          action,
          resume: resume,
        );
        await _refreshSubscriptionGate(force: true);
        return _subscriptionGate.allows(action);
      }
    }

    if (action == SubscriptionGateAction.marketingPaidWorkflow ||
        (action == SubscriptionGateAction.addPropertyListing &&
            _isMarketingAccountType)) {
      final oid = await _marketingSubscriptionOrganizationId();
      final row = _subscriptionGate.subscriptionRow ??
          await SubscriptionService(_sb)
              .getCurrentSubscription(organizationId: oid);
      if (!mounted) return false;
      var openPlans = false;
      await showMarketingSubscriptionPaywallDialog(
        context: context,
        isAr: widget.isAr,
        subscriptionRow: row,
        onSubscribe: () => openPlans = true,
      );
      if (openPlans && mounted) {
        await _openSubscriptionsFromGate(
          action,
          resume: resume,
          organizationId: oid,
          organizationIdResolved: true,
        );
      }
      await _refreshSubscriptionGate(force: true);
      return _subscriptionGate.allows(action);
    }

    await showAppDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: Text(
          widget.isAr
              ? _subscriptionGate.alertTitleAr(action)
              : _subscriptionGate.alertTitleEn(action),
        ),
        content: Text(
          widget.isAr
              ? _subscriptionGate.alertBodyAr(action)
              : _subscriptionGate.alertBodyEn(action),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(widget.isAr ? 'لاحقاً' : 'Later'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              unawaited(_openSubscriptionsFromGate(action, resume: resume));
            },
            icon: const Icon(Icons.subscriptions_outlined),
            label: Text(widget.isAr ? 'الذهاب للاشتراك' : 'Go to subscription'),
          ),
        ],
      ),
    );
    await _refreshSubscriptionGate(force: true);
    return _subscriptionGate.allows(action);
  }

  /// بوابة اشتراك لكل إجراء تسويقي مدفوع/تعاقدي من لوحة «صفحتي».
  Future<bool> _ensureMarketingSubscriptionForPaidWorkflow(
    MarketingSubscriptionResumeIntent resume,
  ) async {
    if (_isGuest) return false;
    if (!_isMarketingAccountType) {
      return true;
    }
    if (_subscriptionGate.canUseMarketingPaidWorkflow) return true;
    return _ensureSubscriptionGate(
      SubscriptionGateAction.marketingPaidWorkflow,
      resume: resume,
    );
  }

  /// إشعار «اشتراك على وشك الانتهاء» — يُعرض مرة واحدة لكل جلسة عند بقاء ≤ 3 أيام.
  Future<void> _maybeShowExpiringSubscriptionPrompt() async {
    if (!mounted || _isGuest) return;
    if (_expiringPromptShown) return;
    if (!_isMarketingAccountType) return;
    try {
      final oid = await _marketingSubscriptionOrganizationId();
      final svc = SubscriptionService(_sb);
      final row = await svc.getCurrentSubscription(organizationId: oid);
      if (row == null) return;
      final end = SubscriptionService.subscriptionExclusiveEndUtc(row);
      if (end == null) return;
      final now = DateTime.now().toUtc();
      final diff = end.difference(now);
      if (diff.isNegative) return;
      if (diff > const Duration(days: 3)) return;
      if (!mounted) return;
      _expiringPromptShown = true;

      final isAr = widget.isAr;
      final endLocal = end.toLocal();
      final formatted = DateHelper.fmtCivilDateTime(endLocal, isAr: isAr);
      final days = diff.inDays;
      final hours = diff.inHours - days * 24;

      await showAppDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            isAr
                ? 'اشتراكك على وشك الانتهاء'
                : 'Your subscription is ending soon',
          ),
          content: Text(
            isAr
                ? 'يتبقى على انتهاء اشتراكك ${days > 0 ? '$days يوم و ' : ''}$hours ساعة.\nتاريخ ووقت الانتهاء: $formatted.\n\nجدّد الاشتراك قبل الانتهاء لتجنّب توقف ميزات النشر والتعاقد.'
                : 'Your subscription ends in ${days > 0 ? '$days days and ' : ''}$hours hours.\nEnds at: $formatted.\n\nRenew now to avoid interruption.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(isAr ? 'لاحقاً' : 'Later'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                unawaited(_pushSubscriptionsHubForPaidActionResume(
                  const MarketingSubscriptionResumeIntent(
                    kind: MarketingSubscriptionResumeKind.postPaidUnlock,
                  ),
                ));
              },
              child: Text(isAr ? 'جدّد الآن' : 'Renew now'),
            ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('_maybeShowExpiringSubscriptionPrompt error: $e');
    }
  }

  Future<void> _pushSubscriptionsHubForPaidActionResume(
    MarketingSubscriptionResumeIntent intent, {
    int initialIndex = 0,
    bool marketOfferPlansOnly = false,
    String? organizationId,
    bool organizationIdResolved = false,
    bool resumeAction = true,
  }) async {
    if (_isGuest) {
      _showLoginDialog();
      return;
    }
    final oid = organizationIdResolved
        ? organizationId
        : await _marketingSubscriptionOrganizationId();
    if (!mounted) return;
    final popped = await _pushBody<MarketingSubscriptionResumeIntent?>(
      MaterialPageRoute<MarketingSubscriptionResumeIntent?>(
        settings: const RouteSettings(name: '/dashboard/subscriptions'),
        builder: (_) => SubscriptionsRootScreen(
          lang: widget.lang,
          accountType: _accountType,
          organizationId: oid,
          initialIndex: initialIndex,
          embedAppBar: true,
          resumeAfterPurchase: intent,
          marketOfferPlansOnly: marketOfferPlansOnly,
        ),
      ),
    );
    if (!mounted) return;
    unawaited(_refreshSubscriptionMenuBadge());
    await _refreshSubscriptionGate(force: true);
    if (resumeAction && popped != null && popped.isValid) {
      await _resumeMarketingSubscriptionAfterPurchase(popped);
    }
  }

  Future<void> _resumeMarketingSubscriptionAfterPurchase(
    MarketingSubscriptionResumeIntent intent,
  ) async {
    SubscriptionService.invalidateSubscriptionCache();
    await _loadMarketerBuckets(force: true);
    if (!mounted) return;
    switch (intent.kind) {
      case MarketingSubscriptionResumeKind.submitOffer:
        final rid = intent.requestId.trim();
        if (rid.isNotEmpty && !_isMarketingAccountType) {
          await _openMarketRequestDetailById(
            rid,
            autoOpenSubmitOffer: true,
          );
        } else {
          final row = _findMarketerRowForSubscriptionResume(intent);
          if (row != null) {
            await _showMarketingOfferSheetForRow(row);
          } else if (rid.isNotEmpty) {
            await _openMarketRequestDetailById(
              rid,
              autoOpenSubmitOffer: true,
            );
          } else {
            _showNotification(
              widget.isAr ? 'تنبيه' : 'Notice',
              widget.isAr
                  ? 'تم تفعيل الاشتراك. حدّث القائمة أو أعد فتح الطلب لإتمام الصفقة.'
                  : 'Subscription active. Refresh the list or reopen the request to complete your deal.',
              isError: false,
            );
          }
        }
        break;
      case MarketingSubscriptionResumeKind.createContract:
        final r1 = _findMarketerRowForSubscriptionResume(intent);
        if (r1 != null) {
          await _createMarketingContract(r1);
        } else {
          _showNotification(
            widget.isAr ? 'تنبيه' : 'Notice',
            widget.isAr
                ? 'تم تفعيل الاشتراك. حدّث القائمة ثم أنشئ العقد من بطاقة العرض المقبول.'
                : 'Subscription active. Refresh the list, then create the contract from the accepted offer card.',
            isError: false,
          );
        }
        break;
      case MarketingSubscriptionResumeKind.submitPermit:
        final rp = _findMarketerRowForSubscriptionResume(intent);
        if (rp != null) {
          await _submitMarketingPermit(rp);
        } else {
          _showNotification(
            widget.isAr ? 'تنبيه' : 'Notice',
            widget.isAr
                ? 'تم تفعيل الاشتراك. حدّث القائمة ثم ارفع التصريح من بطاقة التراخيص.'
                : 'Subscription active. Refresh the list, then submit the permit from the permits card.',
            isError: false,
          );
        }
        break;
      case MarketingSubscriptionResumeKind.linkRegaPermit:
        final rl = _findMarketerRowForSubscriptionResume(intent);
        if (rl != null) {
          await _linkRegaAdLicenseWithAuthority(rl);
        } else {
          _showNotification(
            widget.isAr ? 'تنبيه' : 'Notice',
            widget.isAr
                ? 'تم تفعيل الاشتراك. حدّث القائمة ثم أكمل ربط التصريح.'
                : 'Subscription active. Refresh the list, then complete REGA linking.',
            isError: false,
          );
        }
        break;
      case MarketingSubscriptionResumeKind.publishListing:
        final pub = _findMarketerRowForSubscriptionResume(intent);
        if (pub != null) {
          await _showPublishMarketingListingDialog(pub);
        } else {
          _showNotification(
            widget.isAr ? 'تنبيه' : 'Notice',
            widget.isAr
                ? 'تم تفعيل الاشتراك. حدّث القائمة ثم أكمل النشر.'
                : 'Subscription active. Refresh the list, then complete publishing.',
            isError: false,
          );
        }
        break;
      case MarketingSubscriptionResumeKind.reportRegaMismatch:
        final rr = _findMarketerRowForSubscriptionResume(intent);
        if (rr != null) {
          await _reportRegaLicenseMismatch(rr);
        } else {
          _showNotification(
            widget.isAr ? 'تنبيه' : 'Notice',
            widget.isAr
                ? 'تم تفعيل الاشتراك. حدّث القائمة ثم سجّل البلاغ إن لزم.'
                : 'Subscription active. Refresh the list, then submit the report if needed.',
            isError: false,
          );
        }
        break;
      case MarketingSubscriptionResumeKind.contractChat:
        final rc = _findMarketerRowForSubscriptionResume(intent);
        if (rc != null) {
          await _openMarketerChatWithOwnerGated(rc);
        } else {
          _showNotification(
            widget.isAr ? 'تنبيه' : 'Notice',
            widget.isAr
                ? 'تم تفعيل الاشتراك. افتح دردشة المالك من البطاقة بعد التحديث.'
                : 'Subscription active. Open owner chat from the card after refresh.',
            isError: false,
          );
        }
        break;
      case MarketingSubscriptionResumeKind.postPaidUnlock:
        _showNotification(
          widget.isAr ? 'تم' : 'Done',
          widget.isAr
              ? 'تم تفعيل الاشتراك — يمكنك تنفيذ الإجراء الآن من نفس البطاقة.'
              : 'Subscription active — you can complete the action from the same card.',
          isError: false,
        );
        break;
      case MarketingSubscriptionResumeKind.addPropertyListing:
        await _runAddPropertyListingFlow();
        break;
      case MarketingSubscriptionResumeKind.createMarketRequest:
        await _openCreateMarketRequestOnly();
        break;
    }
  }

  Future<void> _refreshSubscriptionMenuBadge() async {
    if (_isGuest || _uid.isEmpty) {
      _ss(() => _subscriptionMenuBadge = 0);
      return;
    }
    try {
      final svc = SubscriptionService(_sb);
      var badge = await svc.subscriptionMenuBadge();
      if (_orgNavIsOwner) {
        final oid = await _orgUnitIdForSubscriptionsMenu();
        if (oid != null && oid.isNotEmpty) {
          final b2 = await svc.subscriptionMenuBadge(organizationId: oid);
          if (b2 > badge) badge = b2;
        }
      }
      if (AppRoleHelper.isMarketingAccountType(_accountType) &&
          !AppRoleHelper.isStandaloneMarketer(_accountType)) {
        final oidM = await _marketingSubscriptionOrganizationId();
        if (oidM != null && oidM.isNotEmpty) {
          final b3 = await svc.subscriptionMenuBadge(organizationId: oidM);
          if (b3 > badge) badge = b3;
        }
      }
      _ss(() => _subscriptionMenuBadge = badge);
    } catch (_) {
      _ss(() => _subscriptionMenuBadge = 0);
    }
  }

  Future<void> _warmSubscriptionCatalog() async {
    if (_isGuest || _uid.isEmpty || !_accountRoleLoaded) return;
    final uid = _uid;
    final key = SubscriptionService.planCatalogKey(uid, _accountType);
    if (SubscriptionService.planCatalogMemory.containsKey(key)) return;
    try {
      final plans =
          await SubscriptionService(_sb).fetchPlansByUserType(_accountType);
      if (!mounted || _uid != uid || plans.isEmpty) return;
      SubscriptionService.planCatalogMemory[key] = plans;
    } catch (_) {}
  }

  /// سياق المنشأة والصلاحيات يُحفظ لهذا الحساب أثناء استقرار الرئيسية.
  Future<void> _warmOrgContext(int epoch) async {
    final uid = _uid;
    if (_isGuest || uid.isEmpty) return;
    if (!_isCurrentDashboardAccount(uid, epoch)) return;
    try {
      final ctx = await OrgTeamService(_sb)
          .myOrgContext()
          .timeout(const Duration(seconds: 8));
      if (ctx == null || !_isCurrentDashboardAccount(uid, epoch)) return;
      AccountWarmStore.saveOrg(uid, ctx);
    } catch (_) {}
  }

  void _openSubscriptionsHub({int initialIndex = 0}) {
    unawaited(() async {
      if (_isGuest) {
        _showLoginDialog();
        return;
      }
      final oid = await _orgUnitIdForSubscriptionsMenu();
      if (!mounted) return;
      await _pushBody<void>(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/dashboard/subscriptions'),
          builder: (_) => SubscriptionsRootScreen(
            lang: widget.lang,
            accountType: _accountType,
            organizationId: oid,
            initialIndex: initialIndex,
            embedAppBar: true,
          ),
        ),
      );
      if (mounted) unawaited(_refreshSubscriptionMenuBadge());
    }());
  }
}
