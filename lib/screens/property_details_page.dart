// ignore_for_file: unused_element, unused_element_parameter

import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:aqar_user/widgets/deal_clasp_icon.dart';
import 'dart:async' show Timer, unawaited;
import 'dart:convert';

import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/branding/aqar_brand_colors.dart';
import '../core/branding/branding_logo_image.dart';
import '../core/listing/in_app_tour.dart';
import '../core/listing/listing_media_urls.dart';
import '../core/listing/property_listing_display.dart';
import '../core/listing/property_type_catalog.dart';
import '../core/marketing/marketing_workflow_ui_config.dart';
import '../core/navigation/safe_overlay_pop.dart';
import '../core/session/app_session.dart';
import '../core/share/app_listing_links.dart';
import '../core/share/listing_share_helper.dart';
import '../core/share/property_share_content.dart';
import '../core/subscription/app_subscription_gate.dart';
import '../core/subscription/subscription_gate_helper.dart';
import '../core/utils/app_money.dart';
import '../core/utils/geo_helper.dart';
import '../core/utils/users_profiles_safe_select.dart';
import '../core/utils/date_helper.dart';
import '../core/utils/display_ids.dart';
import '../core/workflow/listing_edit_permissions.dart';
import '../core/workflow/listing_permissions_helper.dart';
import '../core/workflow/listing_workflow_copy.dart';
import '../core/workflow/listing_workflow_stage.dart';
import '../core/workflow/listing_workflow_ui_context.dart';
import '../core/notifications/in_app_notification_catalog.dart';
import '../core/notifications/in_app_notification_writer.dart';
import '../core/workflow/workflow_display_texts.dart';
import '../l10n/app_localizations.dart';
import '../models/property.dart';
import '../navigation/chat_inbox_launch.dart';
import '../navigation/chat_navigation.dart';
import '../services/guest_session_bridge.dart';
import '../shared/core/app_flags.dart';
import '../services/guest_unlock_service.dart';
import '../services/listing_payment_service.dart';
import '../services/marketing_flow_service.dart';
import '../services/marketing_workflow_hub.dart';
import '../services/photographer_service.dart';
import '../services/property_auction_service.dart';
import '../services/property_view_service.dart';
import '../services/reservations_service.dart';
import '../services/user_listing_preferences_service.dart';
import '../widgets/app_logo_loading.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/crystal_listing_media.dart';
import '../widgets/government_in_app_web_page.dart';
import '../widgets/guest_participation_gate.dart';
import '../widgets/in_app_tour_viewer.dart';
import '../widgets/inline_property_video.dart';
import '../widgets/listing_marketing_tracking_sheet.dart';
import '../widgets/listing_media_gallery.dart';
import '../widgets/listing_pricing_breakdown.dart';
import '../widgets/listing_public_actions_menu.dart';
import '../widgets/listing_report_sheet.dart';
import '../widgets/listing_watermark_overlay.dart';
import '../widgets/marketer_policy_notice_card.dart';
import '../widgets/market_request_home_sheet.dart' show saveDealReappearance;
import '../widgets/marketing_offer_submit_sheet.dart';
import '../widgets/property_video_sheet.dart';
import '../widgets/property_viewing_panel.dart';
import '../widgets/rega_official_bench_card.dart';
import '../widgets/saudi_riyal_symbol_icon.dart';
import '../widgets/shorts_tour_pane.dart';
import 'listing_contract_chat_page.dart';
import 'listing_request_status_page.dart';
import 'submit_permits_page.dart';
import 'owner_offers_page.dart';
import 'photo_shoot_book_page.dart';
import 'property_map_discovery_page.dart';
import 'subscriptions/subscriptions_root_screen.dart';
import 'package:aqar_user/widgets/app_notice.dart';

class PropertyDetailsPage extends StatefulWidget {
  final Property property;
  final bool isAr;
  final String currentUserId;
  final String? ownerUsername;
  final bool isFavorite;
  final Future<void> Function() onToggleFavorite;
  final bool canManageProperty;
  final String? marketingRequestId;
  final String? marketingInviteId;
  final bool allowMarketingOffer;

  /// من لوحة المسوق: `invite` | `offer` | `contract` | `permit` لإظهار اختصارات الطلب.
  final String? marketerHubPhase;

  /// من تبويب «التصريح 72 ساعة»: نشر الإعلان بنفس مسار البطاقة.
  final Future<void> Function()? onPublishMarketingListing;

  /// من تبويب «التصريح 72 ساعة»: بلاغ عدم مطابقة فال/REGA بنفس مسار البطاقة.
  final Future<void> Function()? onReportLicenseMismatch;

  /// قبل النشر: للمسوّق فقط — إظهار الاسم الرباعي للمعلن تحت «هذا الإعلان بواسطة».
  /// بعد النشر يُخفى تلقائياً من الرابط العام؛ يُفضّل تمرير false عندما تكون `published`.
  final bool showOwnerLegalNameToViewer;

  /// عند `true` فُتح من الرئيسية أو طلباتي/إعلاناتي (كتالوج) وليس من مسار التسويق.
  final bool openedFromCatalog;
  final Future<Property?> Function(Property property)? onEditProperty;

  /// تعديل المسوّق لمطابقة بيانات الهيئة بعد إصدار التصريح وقبل النشر.
  final Future<Property?> Function(Property property)? onMarketerRegaAlignEdit;
  final Future<bool> Function(Property property)? onRequestDelete;

  /// من الرئيسية عند تفعيل عرض «المخفية» فقط — قائمة ⋮ تعرض إظهارًا وسحب بلاغ معلّق.
  final bool homeFeedShowsHiddenOnly;

  /// بعد إخفاء/إظهار/بلاغ/سحب بلاغ من جهة الزائر — لتحديث شريط المخفية في الرئيسية.
  final VoidCallback? onVisitorListingPreferenceChanged;
  final VoidCallback? onClose;

  /// عند `true`: لا يُعرض سهم الرجوع الداخلي — الشريط العلوي للوحة الداشبورد
  /// يعرض سهم الرجوع الموحَّد. يُمرَّر `true` من `_pushBody` في الداشبورد.
  final bool embedAppBar;

  /// إتمام صفقة على إعلان منشور (إضافة للسلة) — يُمرَّر من الداشبورد.
  final Future<void> Function(Property property)? onCompleteDeal;

  const PropertyDetailsPage({
    super.key,
    required this.property,
    required this.isAr,
    required this.currentUserId,
    required this.isFavorite,
    required this.onToggleFavorite,
    this.onClose,
    this.ownerUsername,
    this.canManageProperty = false,
    this.marketingRequestId,
    this.marketingInviteId,
    this.allowMarketingOffer = false,
    this.marketerHubPhase,
    this.onPublishMarketingListing,
    this.onReportLicenseMismatch,
    this.showOwnerLegalNameToViewer = false,
    this.openedFromCatalog = false,
    this.onEditProperty,
    this.onMarketerRegaAlignEdit,
    this.onRequestDelete,
    this.homeFeedShowsHiddenOnly = false,
    this.onVisitorListingPreferenceChanged,
    this.embedAppBar = false,
    this.onCompleteDeal,
  });

  @override
  State<PropertyDetailsPage> createState() => _PropertyDetailsPageState();
}

class _PropertyDetailsPageState extends State<PropertyDetailsPage> {
  final _sb = Supabase.instance.client;
  final _page = PageController();

  static const String _imagesBucket = 'property-images';
  static const String _videosBucket = 'property-videos';

  late Property _property;

  int _imgIndex = 0;
  double? lat;
  double? lng;
  bool _loadingCoords = false;
  bool _checkingMarketingOffer = false;
  bool _offerSentThisRound = false;
  bool _openingChat = false;
  bool _openingVideo = false;
  bool _runningOwnerAction = false;
  bool _loadingWorkflowSidecars = false;
  String? _resolvedListingRequestId;
  String? _resolvedListingRequestWorkflow;
  Map<String, dynamic>? _ownerRequestBrief;
  String? _resolvedListingContractId;
  DateTime? _resolvedContractStartedAt;
  int _ownerOffersCount = 0;
  bool _loadingDeleteMeta = false;
  bool _sharing = false;

  final _bidAmountController = TextEditingController();
  bool _loadingAuctionBids = false;
  bool _placingBid = false;
  List<Map<String, dynamic>> _auctionBids = const [];

  RealtimeChannel? _auctionRtChannel;
  RealtimeChannel? _photoShootReviewChannel;
  List<PhotoShootRequest> _photoShootReviews = const [];
  List<PhotoShootRequest> _photoShootConsentRequests = const [];
  bool _loadingPhotoShootReviews = false;

  Map<String, dynamic>? _openAuctionSession;
  bool _loadingAuctionSession = false;
  bool _openingAuctionSession = false;
  bool _closingAuctionSession = false;
  Timer? _auctionSessionTick;

  bool _platformStaff = false;
  String? _partyDistanceLine;
  List<Map<String, dynamic>> _paymentEvents = const [];
  bool _loadingPaymentEvents = false;
  bool _recordingPaymentEvent = false;

  bool _deleteRequested = false;
  bool _deleteApproved = false;
  DateTime? _deleteRequestedAt;
  String? _deleteRequestReason;

  bool _viewerInCartForListing = false;
  bool _viewerOwnerAcceptedDeal = false;
  bool _buyerDealSubscriptionOk = false;
  bool _loadingBuyerDealAccess = false;

  bool get _isGuest => widget.currentUserId == 'guest';
  bool get _isOwnerManager => widget.canManageProperty;
  String get _effectiveMarketingRequestId {
    final w = (widget.marketingRequestId ?? '').trim();
    if (w.isNotEmpty) return w;
    return (_resolvedListingRequestId ?? '').trim();
  }

  String get _effectiveOwnerListingRequestId {
    final w = (widget.marketingRequestId ?? '').trim();
    if (w.isNotEmpty) return w;
    return (_resolvedListingRequestId ?? '').trim();
  }

  /// لا تُفعَّل من مجرّد وجود طلب مربوط — وإلا يظهر «عرض تسويقي» من السوق قبل الدعوة/الموافقة.
  bool get _allowMarketingOfferEffective => widget.allowMarketingOffer;

  bool get _canUseMarketingOfferAction =>
      _allowMarketingOfferEffective &&
      !_isGuest &&
      _effectiveMarketingRequestId.isNotEmpty;

  bool get _marketerWorkflowBlocksNewOffer {
    final phase = (widget.marketerHubPhase ?? '').trim().toLowerCase();
    if (const {
      'inactive72h',
      'inactive_72h',
      'cancelled',
      'published',
      'permit',
    }.contains(phase)) {
      return true;
    }
    final s = _property.effectiveWorkflowStage;
    switch (s) {
      case ListingWorkflowStage.marketerSelected:
      case ListingWorkflowStage.contractPending:
      case ListingWorkflowStage.contractSent:
      case ListingWorkflowStage.contractReturned:
      case ListingWorkflowStage.contractSigned:
      case ListingWorkflowStage.contractCancelled:
      case ListingWorkflowStage.permitPending:
      case ListingWorkflowStage.permitIssued:
      case ListingWorkflowStage.published:
      case ListingWorkflowStage.reserved:
      case ListingWorkflowStage.cancelled:
      case ListingWorkflowStage.terminated:
      case ListingWorkflowStage.archived:
      case ListingWorkflowStage.inactive72h:
        return true;
      default:
        return false;
    }
  }

  bool get _hubOpenedFromMarketTab {
    final p = _effectiveMarketerHubPhase;
    if (p == 'invite') return true;
    if (p.isEmpty &&
        widget.allowMarketingOffer &&
        !_offerSentThisRound &&
        !_isPartyMarketerOnListing) {
      return true;
    }
    return false;
  }

  bool get _hubOpenedFromOffersTab {
    final p = _effectiveMarketerHubPhase;
    return p == 'offer' || p == 'offer_pending';
  }

  bool get _hubOpenedFromPermitTab {
    final p = _effectiveMarketerHubPhase;
    return p == 'permit' || p == 'signed';
  }

  bool get _showMarketerSubmitOfferButton =>
      _canUseMarketingOfferAction &&
      !_isPublishedLikeListing &&
      !_marketerWorkflowBlocksNewOffer &&
      !_offerSentThisRound &&
      !_checkingMarketingOffer &&
      _hubOpenedFromMarketTab;

  String get _effectiveMarketerHubPhase {
    final raw = (widget.marketerHubPhase ?? '').trim();
    if (raw.isNotEmpty) return raw.toLowerCase();
    if (!_canUseMarketingOfferAction && !_isPartyMarketerOnListing) {
      return '';
    }
    if (_offerSentThisRound) return 'offer_pending';
    final s = _property.effectiveWorkflowStage;
    if (s == ListingWorkflowStage.marketerSelected) return 'accepted';
    if (s == ListingWorkflowStage.contractPending ||
        s == ListingWorkflowStage.contractSent ||
        s == ListingWorkflowStage.contractReturned) {
      return 'contract';
    }
    if (s == ListingWorkflowStage.contractSigned) return 'signed';
    // مرحلة «التصاريح 72 ساعة»: العقد موقَّع والمسوّق ينتظر/يُدخل تصريح REGA.
    if (s == ListingWorkflowStage.permitPending ||
        s == ListingWorkflowStage.permitIssued) {
      return 'permit';
    }
    return '';
  }

  /// `true` إذا كان المسوّق وصل إلى مرحلة «تصاريح 72 ساعة» أو ما بعدها — يحلّ
  /// لنا قرار كشف رقم جوّال المالك للمسوّق فقط في هذه المرحلة وما تلاها.
  bool get _marketerCanSeeOwnerContact {
    if (_isListingOwner) return true; // المالك يرى بياناته دائماً
    if (!_isPartyMarketerOnListing && !widget.allowMarketingOffer) {
      return false; // مستخدم عادي/ضيف لا يرى رقم المالك (يبقى التواصل عبر المسوّق)
    }
    final phase = _effectiveMarketerHubPhase;
    return phase == 'accepted' ||
        phase == 'contract' ||
        phase == 'signed' ||
        phase == 'permit';
  }

  bool get _selectedPartiesMaySeeContact {
    // التواصل الخاص متاح فقط قبل النشر؛ بعده يُستخدم مسار الإعلان العام.
    if (_isGuest || _isPublishedLikeListing) return false;
    if (!_isListingOwner && !_isSelectedMarketerForListing) return false;
    if (_isListingOwner &&
        (_property.selectedMarketerId ?? '').trim().isEmpty) {
      return false;
    }
    final startedAt = _resolvedContractStartedAt;
    if (startedAt != null &&
        !DateTime.now().toUtc().isBefore(
              startedAt
                  .toUtc()
                  .add(const Duration(hours: 72)),
            )) {
      return false;
    }
    return const {
      ListingWorkflowStage.marketerSelected,
      ListingWorkflowStage.contractPending,
      ListingWorkflowStage.contractSent,
      ListingWorkflowStage.contractReturned,
      ListingWorkflowStage.contractSigned,
      ListingWorkflowStage.permitPending,
      ListingWorkflowStage.permitIssued,
    }.contains(_property.effectiveWorkflowStage);
  }

  bool get _showMarketerHubShortcuts =>
      !_isGuest &&
      _effectiveMarketingRequestId.isNotEmpty &&
      (_effectiveMarketerHubPhase.isNotEmpty || _isPartyMarketerOnListing);

  /// إخفاء بطاقة «التسويق والتعاقد» عندما يكون عرض المسوّق قيد المراجعة فقط — يكفي «مسار التسويق» أعلاه والفوترة.
  bool get _showMarketerMarketingHubCard {
    if (_isPublishedLikeListing) return false;
    if (_isListingOwner) return false;
    if (_hubOpenedFromOffersTab) return false;
    if (_hubOpenedFromMarketTab) {
      return _showMarketerSubmitOfferButton;
    }
    if (_hubOpenedFromPermitTab) return true;
    if (!_canUseMarketingOfferAction && !_showMarketerHubShortcuts) {
      return false;
    }
    return true;
  }

  /// البطاقة تظهر فقط حين يوجد إجراء تسويق أو تصريح لهذه المرحلة.
  bool get _marketingHubCardHasActions {
    if (_showMarketerSubmitOfferButton) return true;
    if (_offerSentThisRound && !_marketerWorkflowBlocksNewOffer) return true;
    if (_effectiveMarketerHubPhase == 'accepted') return true;
    if (_effectiveMarketerHubPhase == 'signed') return true;
    if (_effectiveMarketerHubPhase == 'contract' &&
        MarketingWorkflowUiConfig.contractsSigningEnabled) {
      return true;
    }
    if (_hubOpenedFromPermitTab) return true;
    return false;
  }

  bool get _ownerMarketingDeskEligible =>
      _isListingOwner &&
      !_isGuest &&
      !_isPublishedLikeListing &&
      _effectiveOwnerListingRequestId.isNotEmpty;

  /// زر/بطاقة «تتبع التسويق» — للمالك، أو المسوّق من تبويب عروضي فقط.
  bool get _showMarketingTrackingEntry {
    if (widget.openedFromCatalog ||
        _isPublishedLikeListing ||
        _isGuest ||
        widget.currentUserId.trim().isEmpty ||
        _effectiveMarketingRequestId.isEmpty) {
      return false;
    }
    if (_hubOpenedFromMarketTab || _hubOpenedFromPermitTab) return false;
    if (_isListingOwner) return true;
    return _hubOpenedFromOffersTab;
  }

  /// زر العروض للمالك المعلن فقط، لا لمسار المسوّق.
  bool get _offersButtonForOwnerAdvertiser {
    if (!_ownerMarketingDeskEligible) return false;
    final phase = (widget.marketerHubPhase ?? '').trim();
    if (phase.isNotEmpty) return false;
    return _isListingOwner;
  }

  bool get _ownerOffersChoiceLocked {
    if (!_offersButtonForOwnerAdvertiser || _ownerRequestBrief == null) {
      return false;
    }
    final brief = _ownerRequestBrief!;
    final ctx = ListingWorkflowUiContext.fromListingRequest(brief);
    if (ctx.isPublishedPublic) return false;
    final selected =
        (brief['selected_offer_id'] ?? brief['selected_marketer_id'] ?? '')
            .toString()
            .trim();
    return selected.isNotEmpty && !ctx.showOwnerOffersEntry;
  }

  bool get _ownerShowsOffersEntry {
    if (!_offersButtonForOwnerAdvertiser) return false;
    final brief = _ownerRequestBrief;
    if (brief == null || brief.isEmpty) return false;
    return ListingWorkflowUiContext.fromListingRequest(brief)
        .showOwnerOffersEntry;
  }

  bool get _ownerShowsContractDeskEntry =>
      MarketingWorkflowUiConfig.contractsSigningEnabled &&
      _ownerMarketingDeskEligible &&
      (_resolvedListingContractId ?? '').trim().isNotEmpty &&
      <ListingWorkflowStage>{
        ListingWorkflowStage.contractSent,
        ListingWorkflowStage.contractPending,
        ListingWorkflowStage.marketerSelected,
        ListingWorkflowStage.contractReturned,
      }.contains(_property.effectiveWorkflowStage);

  String get _marketingLang => widget.isAr ? 'ar' : 'en';

  /// رقم الجوال لا يُعرض للعامة — التواصل عبر الدردشة داخل التطبيق.
  bool get _isListingOwner =>
      !_isGuest &&
      widget.currentUserId.trim().isNotEmpty &&
      widget.currentUserId == _property.ownerId;

  bool get _isPublishingMarketer =>
      !_isGuest &&
      widget.currentUserId.trim().isNotEmpty &&
      widget.currentUserId == (_property.publishedByMarketerId ?? '').trim();

  bool get _canManageAuctionSession =>
      !_isGuest &&
      (_isListingOwner || _isPublishingMarketer || _platformStaff) &&
      _isPublishedLikeListing;

  bool get _canRecordPaymentAsPrivileged =>
      !_isGuest &&
      _isPublishedLikeListing &&
      (_isListingOwner || _isPublishingMarketer || _platformStaff);

  bool get _isSelectedMarketerForListing =>
      !_isGuest &&
      widget.currentUserId == (_property.selectedMarketerId ?? '').trim();

  /// عدّاد ٧٢ ساعة للتصريح والنشر بعد قبول المالك لعرض المسوّق.
  bool get _showMarketerPublish72Countdown =>
      !_isGuest &&
      !_isListingOwner &&
      _isSelectedMarketerForListing &&
      _resolvedContractStartedAt != null &&
      const {
        ListingWorkflowStage.marketerSelected,
        ListingWorkflowStage.contractPending,
        ListingWorkflowStage.contractSent,
        ListingWorkflowStage.contractReturned,
        ListingWorkflowStage.contractSigned,
        ListingWorkflowStage.permitPending,
        ListingWorkflowStage.permitIssued,
      }.contains(_property.effectiveWorkflowStage);

  /// مشتري محتمل فقط — ليس مالكاً ولا مسوّقاً مرتبطاً بالإعلان (منشّر/مختار).
  bool get _canRecordBuyerGoodFaith =>
      !_isGuest &&
      _property.isAuction &&
      _isPublishedLikeListing &&
      !_isListingOwner &&
      !_isPublishingMarketer &&
      !_isSelectedMarketerForListing &&
      !_platformStaff;

  bool get _auctionSessionTimeEnded {
    final s = _openAuctionSession;
    if (s == null) return false;
    final e = s['ends_at'];
    if (e == null) return false;
    final dt = DateTime.tryParse(e.toString());
    if (dt == null) return false;
    return !dt.toUtc().isAfter(DateTime.now().toUtc());
  }

  /// محادثة العقار مع المسوّق المنشّر/المختار فقط (لا المالك).
  String? get _chatMarketerId {
    final p = (_property.publishedByMarketerId ?? '').trim();
    if (p.isNotEmpty) return p;
    final s = (_property.selectedMarketerId ?? '').trim();
    return s.isNotEmpty ? s : null;
  }

  bool get _canOpenMarketerChat =>
      !_isGuest &&
      (_chatMarketerId ?? '').isNotEmpty &&
      _chatMarketerId != widget.currentUserId;

  bool get _isPartyMarketerOnListing =>
      !_isGuest &&
      widget.currentUserId.trim().isNotEmpty &&
      widget.currentUserId != _property.ownerId &&
      (widget.currentUserId == (_property.selectedMarketerId ?? '').trim() ||
          widget.currentUserId ==
              (_property.publishedByMarketerId ?? '').trim());

  /// مراسلة المالك: بعد قبول العرض وفي مراحل التعاقد/التصاريح فقط — ليست من السوق العقاري.
  bool get _canOpenListingOwnerChat {
    if (_isGuest) return false;
    if (widget.currentUserId.trim() == _property.ownerId) return false;
    if (!_isSelectedMarketerForListing && !_isPublishingMarketer) {
      return false;
    }
    final startedAt = _resolvedContractStartedAt;
    if (startedAt != null &&
        !DateTime.now().toUtc().isBefore(
              startedAt
                  .toUtc()
                  .add(const Duration(hours: 72)),
            )) {
      return false;
    }
    if (_includeOwnerInChat) return true;
    if (_isPublishedLikeListing) return false;
    final s = _property.effectiveWorkflowStage;
    return const {
      ListingWorkflowStage.marketerSelected,
      ListingWorkflowStage.contractPending,
      ListingWorkflowStage.contractSent,
      ListingWorkflowStage.contractReturned,
      ListingWorkflowStage.contractSigned,
      ListingWorkflowStage.permitPending,
      ListingWorkflowStage.permitIssued,
    }.contains(s);
  }

  /// إخفاء/بلاغ الرئيسية لا معنى له قبل النشر، ولا من تبويبات صفحتي للمسوّق.
  bool get _offerPublicHomeMutations {
    if (widget.homeFeedShowsHiddenOnly) return false;
    if ((widget.marketerHubPhase ?? '').trim().isNotEmpty) return false;
    return _isPublishedLikeListing;
  }

  /// ⋮ للزائر: ليس مالكاً ولا مسوّقاً مرتبطاً بالإعلان ولا موظف منصّة.
  bool get _showVisitorListingPublicMenu {
    if (_isGuest) return false;
    if (widget.canManageProperty) return false;
    if (_isListingOwner) return false;
    if (_isPublishingMarketer) return false;
    if (_isSelectedMarketerForListing) return false;
    if (_platformStaff) return false;
    return true;
  }

  bool get _isPublicBuyerOnPublishedListing =>
      _isPublishedLikeListing &&
      !_isGuest &&
      !_isListingOwner &&
      !_isPublishingMarketer &&
      !_isSelectedMarketerForListing &&
      !_platformStaff &&
      !_isPartyMarketerOnListing &&
      !_allowMarketingOfferEffective;

  bool get _publicBuyerMayChatMarketer =>
      _viewerOwnerAcceptedDeal && _buyerDealSubscriptionOk;

  /// إعلان مُغلق للسوق: لا مراسلة عامة بعد البيع/الإغلاق أو الحذف.
  bool get _listingClosedForPublicContact {
    if (_property.isDeletedLike) return true;
    const closed = <String>{
      'sold',
      'sold_out',
      'completed',
      'closed',
      'expired',
      'unavailable',
      'gone',
    };
    return closed.contains(_property.normalizedStatus);
  }

  bool get _showMarketerChatButton {
    if (!_canOpenMarketerChat) return false;
    if (_listingClosedForPublicContact &&
        !_isListingOwner &&
        !_isPublishingMarketer &&
        !_isSelectedMarketerForListing &&
        !_platformStaff) {
      return false;
    }
    if (_isListingOwner) {
      return _ownerOffersCount > 0 && _selectedPartiesMaySeeContact;
    }
    final marketViewer = !_isPublishingMarketer &&
        !_isSelectedMarketerForListing &&
        !_isPartyMarketerOnListing &&
        !_platformStaff;
    if (_isPublishedLikeListing && marketViewer) {
      return _publicBuyerMayChatMarketer;
    }
    if (_platformStaff) return true;
    if (!_isPublishedLikeListing) return true;
    return false;
  }

  bool get _showIdentityChatActions =>
      (_showMarketerChatButton &&
          (!_isListingOwner || _ownerOffersCount > 0)) ||
      _canOpenListingOwnerChat;

  bool get _showGuestCompleteDealBar =>
      _isGuest &&
      _isPublishedLikeListing &&
      !_allowMarketingOfferEffective &&
      widget.onCompleteDeal != null;

  bool get _showBuyerCompleteDealBar =>
      !_isGuest &&
      _isPublishedLikeListing &&
      !_isListingOwner &&
      !_isPublishingMarketer &&
      !_isSelectedMarketerForListing &&
      !_allowMarketingOfferEffective &&
      !_platformStaff &&
      widget.onCompleteDeal != null &&
      !_viewerInCartForListing;

  Future<void> _loadBuyerDealAccess() async {
    if (_isGuest) return;
    final uid = widget.currentUserId.trim();
    if (uid.isEmpty || uid == 'guest') return;
    setState(() => _loadingBuyerDealAccess = true);
    try {
      final inCart =
          await ReservationsService.userHasActiveReservationForProperty(
        userId: uid,
        propertyId: _property.id,
      );
      final accepted =
          await ReservationsService.userHasOwnerAcceptedReservationForProperty(
        userId: uid,
        propertyId: _property.id,
      );
      final gate = context.read<AppSubscriptionGate>();
      await gate.refresh(force: false);
      if (!mounted) return;
      setState(() {
        _viewerInCartForListing = inCart;
        _viewerOwnerAcceptedDeal = accepted;
        _buyerDealSubscriptionOk = gate.canCompleteMarketDeal;
        _loadingBuyerDealAccess = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingBuyerDealAccess = false);
    }
  }

  bool get _showMarketerRegaEdit =>
      widget.onMarketerRegaAlignEdit != null &&
      ListingEditPermissions.marketerMayAlignWithRega(
        _property,
        widget.currentUserId,
      );

  bool get _hasDeedInfo {
    if ((_property.deedNumber ?? '').trim().isNotEmpty) return true;
    if (_property.deedDate != null) return true;
    if ((_property.deedIssuer ?? '').trim().isNotEmpty) return true;
    // احتياطي من لقطة الترخيص إن لم تُملأ أعمدة الصك على الصف.
    final snapDeed = _licenseField('deed_or_benefit_doc_number');
    if (snapDeed.isNotEmpty) return true;
    final snapDate = _licenseField('deed_date');
    if (snapDate.isNotEmpty) return true;
    return false;
  }

  String get _deedNumberDisplay {
    final n = (_property.deedNumber ?? '').trim();
    if (n.isNotEmpty) return n;
    return _licenseField('deed_or_benefit_doc_number');
  }

  String get _deedDateDisplay {
    if (_property.deedDate != null) {
      return DateHelper.fmtCivilDate(_property.deedDate!, isAr: widget.isAr);
    }
    return DateHelper.fmtCivilDateRaw(
      _licenseField('deed_date'),
      isAr: widget.isAr,
      fallback: _licenseField('deed_date'),
    );
  }

  String get _deedIssuerDisplay {
    final i = (_property.deedIssuer ?? '').trim();
    if (i.isNotEmpty) return i;
    return _licenseField('deed_issuer');
  }

  bool _guidanceFlag(String key) {
    final v = _property.listingGuidance?[key];
    return v == true || v == 'true' || v == 1 || v == '1';
  }

  bool get _includeOwnerInChat => _guidanceFlag('include_owner_in_chat');

  bool get _ownerRequestsDealView => _guidanceFlag('owner_requests_deal_view');

  String get _cleanDescription {
    var t = _property.description.trim();
    t = t.replaceAll(RegExp(r'تتبع\s*مسار\s*التسويق[^\n]*'), '');
    t = t.replaceAll(
        RegExp(r'Track marketing[^\n]*', caseSensitive: false), '');
    return t.trim();
  }

  String get _publisherRoleHeading {
    return AppLocalizations.of(context)?.listingCreatedBy ??
        (widget.isAr ? 'أُنشئ الإعلان بواسطة:' : 'Listing created by:');
  }

  Map<String, dynamic>? get _licenseSnap => _property.marketingLicenseSnapshot;

  String? get _marketerPublicLine =>
      _property.marketerEntityPublicLine(widget.isAr);

  String _licenseField(String k) => (_licenseSnap?[k] ?? '').toString().trim();

  String _licenseQrImageSrc() {
    final p = _licenseField('ad_qr_storage_path');
    if (p.isNotEmpty) return p;
    return _licenseField('ad_qr_image_url');
  }

  bool get _hasMarketingLicenseInfo {
    final m = _licenseSnap;
    if (m == null || m.isEmpty) return false;
    const keys = <String>[
      'rega_ad_license_number',
      'rega_issue_date',
      'rega_expiry_date',
      'fal_broker_license_number',
      'deed_or_benefit_doc_number',
      'notes',
      'ad_qr_storage_path',
      'ad_qr_image_url',
      'rega_source_url',
      'marketer_entity_display_name',
      'rega_advertiser_unified_number',
      'rega_ad_responsible_name',
      'rega_ad_responsible_mobile',
      'rega_ad_purpose',
      'rega_deed_doc_type',
      'rega_unit_price',
    ];
    return keys.any((k) => _licenseField(k).isNotEmpty);
  }

  @override
  void initState() {
    super.initState();
    _property = widget.property;
    _loadCoordinates();
    _loadDeleteMeta();
    _loadMarketingOfferAvailability();
    unawaited(_loadPartyDistanceLine());
    unawaited(_loadWorkflowSidecars());
    _loadAuctionBidsIfNeeded();
    _ensureAuctionRealtimeChannel();
    if (!_isGuest) {
      unawaited(_loadPhotoShootReviews());
      _ensurePhotoShootReviewChannel();
    }
    unawaited(_loadAuctionSession());
    if (!_isGuest) {
      unawaited(_loadPlatformStaff());
    }
    unawaited(_loadPaymentEvents());
    unawaited(_hydrateSpecDetails());
    if (!_isGuest) {
      unawaited(_loadBuyerDealAccess());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_isGuest) {
        PropertyViewService.recordView(_sb, _property.id);
      }
    });
  }

  /// طلب المعاينة للزائر فقط، وبعد النشر العام. الناشر يرد من الإشعار.
  bool get _showPropertyViewingRequest {
    if (_isGuest || !_isPublishedLikeListing) return false;
    final me = widget.currentUserId.trim();
    if (me.isEmpty) return false;
    if (me == _property.ownerId.trim()) return false;
    final publisher = (_property.publishedByMarketerId ?? '').trim();
    if (publisher.isNotEmpty && me == publisher) return false;
    return true;
  }

  bool get _isPublishedLikeListing {
    final reqWf = (_resolvedListingRequestWorkflow ?? '').trim().toLowerCase();
    if (const {
      'waiting_marketers',
      'inactive_72h',
      'inactive72h',
      'owner_action_required',
    }.contains(reqWf)) {
      return false;
    }
    final st = (_property.status ?? '').trim().toLowerCase();
    final wf = (_property.workflowStage ?? '').trim().toLowerCase();
    if (const {
      'waiting_marketers',
      'inactive_72h',
      'inactive72h',
      'owner_action_required',
    }.contains(wf)) {
      return false;
    }
    if (_property.effectiveWorkflowStage == ListingWorkflowStage.inactive72h) {
      return false;
    }
    return ListingPermissionsHelper.shouldShowInPublicHome(_property) ||
        st == 'published' ||
        st == 'live' ||
        wf == 'published';
  }

  Future<void> _loadWorkflowSidecars() async {
    if (_isGuest || _isPublishedLikeListing) return;
    final pid = _property.id.trim();
    if (pid.isEmpty) return;
    setState(() => _loadingWorkflowSidecars = true);
    try {
      Map<String, dynamic>? row = await MarketingFlowService(_sb)
          .listingRequestSummaryForPreviewProperty(pid);
      final midPass = (widget.marketingRequestId ?? '').trim();
      if (row == null && midPass.isNotEmpty) {
        row = await MarketingFlowService(_sb)
            .ownerListingRequestSnapshot(midPass);
      }
      if (!mounted) return;
      if (row == null) {
        setState(() {
          _resolvedListingRequestId = null;
          _ownerRequestBrief = null;
          _resolvedListingContractId = null;
          _resolvedContractStartedAt = null;
          _ownerOffersCount = 0;
          _loadingWorkflowSidecars = false;
        });
        await _loadMarketingOfferAvailability();
        return;
      }
      final rid = (row['id'] ?? '').toString().trim();
      final reqWf = (row['workflow_stage'] ?? '').toString().trim();
      final cid = (row['contract_id'] ?? '').toString().trim();
      final cStart = DateTime.tryParse(
        (row['contract_started_at'] ?? '').toString(),
      );
      var count = 0;
      if (_isListingOwner && rid.isNotEmpty) {
        final brief = Map<String, dynamic>.from(row);
        final ctx = ListingWorkflowUiContext.fromListingRequest(brief);
        final selected =
            (brief['selected_offer_id'] ?? brief['selected_marketer_id'] ?? '')
                .toString()
                .trim();
        count = await MarketingFlowService(_sb).ownerActionableOffersCount(
          rid,
          includeHeld: selected.isNotEmpty && ctx.showOwnerOffersEntry,
        );
      }
      if (!mounted) return;
      final brief = Map<String, dynamic>.from(row);
      setState(() {
        _resolvedListingRequestId = rid.isNotEmpty ? rid : null;
        _resolvedListingRequestWorkflow = reqWf.isNotEmpty ? reqWf : null;
        _ownerRequestBrief = brief;
        _resolvedListingContractId = cid.isNotEmpty ? cid : null;
        _resolvedContractStartedAt = cStart;
        _ownerOffersCount = count;
        _loadingWorkflowSidecars = false;
      });
      await _loadMarketingOfferAvailability();
    } catch (_) {
      if (mounted) {
        setState(() => _loadingWorkflowSidecars = false);
      }
    }
  }

  Future<void> _loadMarketingOfferAvailability() async {
    if (_isGuest || _isListingOwner) return;
    final reqId = _effectiveMarketingRequestId.trim();
    if (reqId.isEmpty) return;
    setState(() => _checkingMarketingOffer = true);
    try {
      final has = await MarketingFlowService(_sb)
          .marketerHasLiveOfferForRequestRound(reqId);
      if (!mounted) return;
      setState(() => _offerSentThisRound = has);
    } catch (_) {
      if (!mounted) return;
      setState(() => _offerSentThisRound = false);
    } finally {
      if (mounted) setState(() => _checkingMarketingOffer = false);
    }
  }

  Future<bool> _ensureMarketingSubscriptionForPropertyDetails() async {
    if (!_showMarketerHubShortcuts &&
        !_isPartyMarketerOnListing &&
        !widget.allowMarketingOffer) {
      return true;
    }
    return SubscriptionGateHelper.ensure(
      context,
      isAr: widget.isAr,
      action: SubscriptionGateAction.marketingPaidWorkflow,
      onGoSubscribe: () {
        if (!mounted) return;
        final lang = widget.isAr ? 'ar' : 'en';
        unawaited(
          Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              settings:
                  const RouteSettings(name: '/propertyDetails/subscriptions'),
              builder: (_) => SubscriptionsRootScreen(
                lang: lang,
                accountType: '',
                embedAppBar: false,
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _submitMarketingOfferFromDetails() async {
    if (!await _ensureMarketingSubscriptionForPropertyDetails()) return;
    if (!mounted) return;
    final reqId = _effectiveMarketingRequestId.trim();
    if (reqId.isEmpty) return;
    final inv = (widget.marketingInviteId ?? '').trim();
    final hint = _property.price > 0 ? _property.price : null;
    await showMarketingOfferSubmitSheet(
      context,
      requestId: reqId,
      inviteId: inv.isEmpty ? null : inv,
      isAr: widget.isAr,
      propertyBaseSarHint: hint,
      onAfterSubmit: () async {
        MarketingWorkflowHub.requestMarketerHubTab(1);
        MarketingWorkflowHub.notifyBucketsChanged();
        if (!mounted) return;
        await _loadMarketingOfferAvailability();
      },
    );
  }

  Future<void> _openMarketingListingStatusPage() async {
    if (!await _ensureMarketingSubscriptionForPropertyDetails()) return;
    if (!mounted) return;
    final rid = _effectiveMarketingRequestId.trim();
    if (rid.isEmpty) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ListingRequestStatusPage(
          requestId: rid,
          lang: _marketingLang,
        ),
      ),
    );
  }

  static const _regaBrokerEntry =
      'https://eservicesredp.rega.gov.sa/auth/queries/Brokerage';

  Future<void> _openRegaBrokerFromDetails() async {
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => GovernmentInAppWebViewPage(
          uri: Uri.parse(_regaBrokerEntry),
          title: widget.isAr
              ? 'الهيئة العامة للعقار — استعلامات الوساطة'
              : 'REGA — brokerage inquiries',
        ),
      ),
    );
  }

  Future<void> _openSubmitPermitsFromDetails() async {
    if (!await _ensureMarketingSubscriptionForPropertyDetails()) return;
    if (!mounted) return;
    final rid = _effectiveMarketingRequestId.trim();
    if (rid.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => SubmitPermitsPage(
          requestId: rid,
          lang: _marketingLang,
        ),
      ),
    );
  }

  double? _asCoord(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse((v ?? '').toString().trim());
  }

  String _formatPartyDistanceKm(double km) {
    if (!km.isFinite) {
      return widget.isAr ? 'المسافة غير متوفرة بعد' : 'Distance not available yet';
    }
    final shown = km < 1
        ? (widget.isAr ? 'أقل من 1 كم' : 'Under 1 km')
        : (widget.isAr
            ? '${km.toStringAsFixed(1)} كم'
            : '${km.toStringAsFixed(1)} km');
    return widget.isAr
        ? 'المسافة بين المالك والمسوّق: $shown'
        : 'Owner–marketer distance: $shown';
  }

  Future<void> _loadPartyDistanceLine() async {
    if (_isGuest || widget.currentUserId.trim().isEmpty) return;
    final propLat = lat ?? _property.latitude;
    final propLng = lng ?? _property.longitude;
    final uid = widget.currentUserId.trim();
    final peerId = _isListingOwner
        ? (_property.selectedMarketerId ?? '').trim()
        : _property.ownerId.trim();
    final ids = <String>{
      if (uid.isNotEmpty) uid,
      if (peerId.isNotEmpty && peerId != uid) peerId,
    };
    if (ids.isEmpty) return;
    try {
      final profs = await UsersProfilesSafeSelect.fetchProfilesByIds(
        _sb,
        ids,
        columnAttempts: UsersProfilesSafeSelect.structuredLegalNameColumns,
      );
      final viewer = profs[uid];
      final peer = peerId.isNotEmpty ? profs[peerId] : null;
      final vLat = _asCoord(viewer?['lat'] ?? viewer?['latitude']);
      final vLng = _asCoord(viewer?['lng'] ?? viewer?['longitude']);
      final pLat = _asCoord(peer?['lat'] ?? peer?['latitude']) ?? propLat;
      final pLng = _asCoord(peer?['lng'] ?? peer?['longitude']) ?? propLng;
      String? line;
      if (vLat != null && vLng != null && pLat != null && pLng != null) {
        line = _formatPartyDistanceKm(
          GeoHelper.distanceKm(
            lat1: vLat,
            lon1: vLng,
            lat2: pLat,
            lon2: pLng,
          ),
        );
      } else {
        final city = (peer?['city'] ??
                peer?['city_ar'] ??
                peer?['city_en'] ??
                '')
            .toString()
            .trim();
        if (city.isNotEmpty) {
          line = widget.isAr ? 'موقع الجهة: $city' : 'Party location: $city';
        }
      }
      if (!mounted || line == null || line == _partyDistanceLine) return;
      setState(() => _partyDistanceLine = line);
    } catch (_) {}
  }

  Future<void> _openMarketingTrackingSheet() async {
    final rid = _effectiveMarketingRequestId.trim();
    final uid = widget.currentUserId.trim();
    if (rid.isEmpty || uid.isEmpty) return;
    await showListingMarketingTrackingSheet(
      context: context,
      sb: _sb,
      requestId: rid,
      isAr: widget.isAr,
      viewerUserId: uid,
    );
  }

  void _openOwnerOffersFromDetails() {
    final rid = _effectiveOwnerListingRequestId.trim();
    if (rid.isEmpty) return;
    Navigator.of(context)
        .push<void>(
      MaterialPageRoute<void>(
        builder: (_) => OwnerOffersPage(
          requestId: rid,
          lang: _marketingLang,
        ),
      ),
    )
        .then((_) {
      if (mounted) unawaited(_loadWorkflowSidecars());
    });
  }

  Future<void> _openMarketerListingContractDetails() async {
    if (!await _ensureMarketingSubscriptionForPropertyDetails()) return;
    if (!mounted) return;
    final cid = (_resolvedListingContractId ?? '').trim();
    if (cid.isEmpty) {
      await _openMarketingListingStatusPage();
      return;
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ListingContractChatPage(
          contractId: cid,
          lang: _marketingLang,
          strictReadOnly: true,
          lockAfterOwnerSigns: true,
          embedAppBar: false,
        ),
      ),
    );
  }

  @override
  void dispose() {
    try {
      _auctionRtChannel?.unsubscribe();
    } catch (_) {}
    _auctionRtChannel = null;
    try {
      _photoShootReviewChannel?.unsubscribe();
    } catch (_) {}
    _photoShootReviewChannel = null;
    _auctionSessionTick?.cancel();
    _auctionSessionTick = null;
    _bidAmountController.dispose();
    _page.dispose();
    super.dispose();
  }

  Future<void> _loadPhotoShootReviews() async {
    if (_isGuest) return;
    if (mounted) setState(() => _loadingPhotoShootReviews = true);
    try {
      final rows = await PhotographerService(_sb)
          .shootsAwaitingOwnerReview(propertyId: _property.id);
      final consentRows = await PhotographerService(_sb)
          .shootsNeedingOwnerConsent(propertyId: _property.id);
      if (!mounted) return;
      setState(() {
        _photoShootReviews = rows;
        _photoShootConsentRequests = consentRows;
        _loadingPhotoShootReviews = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingPhotoShootReviews = false);
    }
  }

  Future<void> _reloadPropertyMedia() async {
    try {
      final row = await _sb
          .from('properties')
          .select('*, property_images(path, sort_order)')
          .eq('id', _property.id)
          .maybeSingle();
      if (row == null || !mounted) return;
      final map = Map<String, dynamic>.from(row);
      final rawImages = map['property_images'];
      final orderedImages = rawImages is List
          ? rawImages.whereType<Map>().map((raw) {
              return Map<String, dynamic>.from(raw);
            }).toList()
          : <Map<String, dynamic>>[];
      orderedImages.sort((a, b) {
        final sortA = (a['sort_order'] as num?)?.toInt() ?? 0;
        final sortB = (b['sort_order'] as num?)?.toInt() ?? 0;
        return sortA.compareTo(sortB);
      });
      final imageUrls = orderedImages
          .map((image) => (image['path'] ?? '').toString().trim())
          .where((path) => path.isNotEmpty)
          .map((path) => ListingMediaUrls.storagePublicUrl(_sb, path))
          .whereType<String>()
          .toList(growable: false);
      final updated = Property.fromDbRow(map, imageUrls: imageUrls);
      if (!mounted) return;
      setState(() => _property = updated);
    } catch (_) {}
  }

  void _ensurePhotoShootReviewChannel() {
    final pid = _property.id.trim();
    if (_isGuest || pid.isEmpty) return;
    try {
      final channel = _sb.channel('property_photo_shoot_review_$pid');
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'photo_shoot_requests',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'property_id',
          value: pid,
        ),
        callback: (_) => unawaited(_loadPhotoShootReviews()),
      );
      channel.subscribe();
      _photoShootReviewChannel = channel;
    } catch (_) {}
  }

  Future<void> _reviewPhotographerDelivery(
    PhotoShootRequest shoot, {
    required bool approve,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    var replaceExisting = false;
    var setCover = false;
    String? revisionNote;
    if (approve) {
      final accepted = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: Text(
                widget.isAr ? 'اعتماد وسائط العقار' : 'Approve listing media'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.isAr
                        ? 'ستضاف الوسائط لهذا الإعلان فقط بعد اعتمادك.'
                        : 'The media will be added to this listing only after your approval.',
                  ),
                  if (shoot.ownerCoverChangeConsent)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: setCover,
                      title: Text(
                        widget.isAr
                            ? 'استخدم وسائط المصور كغلاف'
                            : 'Use photographer media as the cover',
                      ),
                      onChanged: (value) => setLocal(() {
                        setCover = value ?? false;
                        if (!setCover) replaceExisting = false;
                      }),
                    ),
                  if (shoot.ownerReplaceMediaConsent)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: replaceExisting,
                      title: Text(
                        widget.isAr
                            ? 'استبدل الصور الحالية'
                            : 'Replace existing photos',
                      ),
                      onChanged: (value) => setLocal(() {
                        replaceExisting = value ?? false;
                        if (replaceExisting) setCover = true;
                      }),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.photographerDialogCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(widget.isAr ? 'اعتماد وإضافة' : 'Approve and add'),
              ),
            ],
          ),
        ),
      );
      if (accepted != true) return;
    } else {
      final note = TextEditingController();
      final accepted = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title:
              Text(widget.isAr ? 'طلب تعديل الوسائط' : 'Request media changes'),
          content: AqarTextField(
            controller: note,
            maxLines: 3,
            decoration: InputDecoration(
              labelText:
                  widget.isAr ? 'التعديلات المطلوبة' : 'Changes requested',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.photographerDialogCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(widget.isAr ? 'إرسال الملاحظة' : 'Send request'),
            ),
          ],
        ),
      );
      if (accepted != true) {
        note.dispose();
        return;
      }
      revisionNote = note.text.trim();
      note.dispose();
      if (revisionNote.isEmpty) return;
    }

    try {
      await PhotographerService(_sb).reviewDelivery(
        requestId: shoot.id,
        approve: approve,
        replaceExistingMedia: replaceExisting,
        setCover: setCover,
        revisionNote: revisionNote,
      );
      if (approve) await _reloadPropertyMedia();
      await _loadPhotoShootReviews();
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            approve
                ? (widget.isAr
                    ? 'تم اعتماد الوسائط وإضافتها'
                    : 'Media approved and added')
                : (widget.isAr
                    ? 'أُرسلت ملاحظة التعديل للمصور'
                    : 'Revision request sent to photographer'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _grantPhotographerDeliveryConsent(
    PhotoShootRequest shoot,
  ) async {
    var allowMedia = false;
    var allowCoverChange = false;
    var allowReplaceExisting = false;
    final granted = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(widget.isAr
              ? 'إذن تصوير هذا العقار'
              : 'Authorize this property shoot'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: allowMedia,
                  title: Text(
                    widget.isAr
                        ? 'أوافق على إضافة الوسائط إلى هذا الإعلان بعد مراجعتي.'
                        : 'I allow media to be added to this listing after my review.',
                  ),
                  onChanged: (value) => setLocal(() {
                    allowMedia = value ?? false;
                    if (!allowMedia) {
                      allowCoverChange = false;
                      allowReplaceExisting = false;
                    }
                  }),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: allowCoverChange,
                  title: Text(
                    widget.isAr
                        ? 'أسمح باختيار غلاف من وسائط المصور.'
                        : 'Allow a photographer file to be selected as the cover.',
                  ),
                  onChanged: !allowMedia
                      ? null
                      : (value) => setLocal(
                            () => allowCoverChange = value ?? false,
                          ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: allowReplaceExisting,
                  title: Text(
                    widget.isAr
                        ? 'أسمح باستبدال الوسائط الحالية عند الاعتماد.'
                        : 'Allow existing media to be replaced upon approval.',
                  ),
                  onChanged: !allowMedia
                      ? null
                      : (value) => setLocal(() {
                            allowReplaceExisting = value ?? false;
                            if (allowReplaceExisting) allowCoverChange = true;
                          }),
                ),
                Text(
                  widget.isAr
                      ? 'الإذن خاص بهذا الإعلان وطلب التصوير فقط؛ لن تُنشر الوسائط قبل اعتمادك.'
                      : 'This permission applies only to this listing and shoot request; media stays unpublished until you approve it.',
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppLocalizations.of(ctx)!.photographerDialogCancel),
            ),
            FilledButton(
              onPressed: allowMedia ? () => Navigator.pop(ctx, true) : null,
              child: Text(widget.isAr ? 'منح الإذن' : 'Grant permission'),
            ),
          ],
        ),
      ),
    );
    if (granted != true) return;

    try {
      await PhotographerService(_sb).grantDeliveryConsent(
        requestId: shoot.id,
        allowCoverChange: allowCoverChange,
        allowReplaceExistingMedia: allowReplaceExisting,
      );
      await _loadPhotoShootReviews();
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(
            widget.isAr
                ? 'تم تسجيل إذن الوسائط لهذا الإعلان'
                : 'Media consent saved for this listing',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  List<Widget> _buildPhotographerConsentCards() {
    if (_photoShootConsentRequests.isEmpty) return const [];
    return [
      for (final shoot in _photoShootConsentRequests) ...[
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.isAr
                    ? 'طلب تصوير يحتاج إذنك'
                    : 'Photographer request needs your permission',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                shoot.locationText.trim().isEmpty
                    ? _property.title
                    : shoot.locationText,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _loadingPhotoShootReviews
                    ? null
                    : () => _grantPhotographerDeliveryConsent(shoot),
                icon: const Icon(Icons.fact_check_outlined),
                label: Text(widget.isAr ? 'مراجعة الإذن' : 'Review permission'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  List<Widget> _buildPhotographerReviewCards() {
    if (_photoShootReviews.isEmpty) return _buildPhotographerConsentCards();
    final cs = Theme.of(context).colorScheme;
    return [
      ..._buildPhotographerConsentCards(),
      for (final shoot in _photoShootReviews) ...[
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.isAr
                    ? 'وسائط مصور بانتظار موافقتك'
                    : 'Photographer media awaiting your approval',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                '${widget.isAr ? 'العقار' : 'Property'}: ${shoot.locationText.isEmpty ? _property.title : shoot.locationText}',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
              if (shoot.deliveredMedia['image_paths'] is List) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 76,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final rawPath
                          in shoot.deliveredMedia['image_paths'] as List)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: InkWell(
                            onTap: () => showAppDialog<void>(
                              context: context,
                              barrierColor: Colors.black.withValues(alpha: 0.9),
                              builder: (ctx) => Dialog.fullscreen(
                                backgroundColor: Colors.black,
                                child: Stack(
                                  children: [
                                    Center(
                                      child: InteractiveViewer(
                                        child: CachedNetworkImage(
                                          imageUrl: _sb.storage
                                              .from(_imagesBucket)
                                              .getPublicUrl(rawPath.toString()),
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                                    PositionedDirectional(
                                      top: 8,
                                      start: 8,
                                      child: AppPageCloseButton(
                                        isArabic: widget.isAr,
                                        color: Colors.white,
                                        onPressed: () => Navigator.pop(ctx),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: CachedNetworkImage(
                                imageUrl: _sb.storage
                                    .from(_imagesBucket)
                                    .getPublicUrl(rawPath.toString()),
                                width: 88,
                                height: 76,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => const SizedBox(
                                  width: 88,
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if ((shoot.deliveredMedia['video_path'] ?? '')
                      .toString()
                      .isNotEmpty ||
                  shoot.deliveredMedia['in_app_tour'] != null) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    if ((shoot.deliveredMedia['video_path'] ?? '')
                        .toString()
                        .isNotEmpty)
                      widget.isAr ? 'فيديو مرفق' : 'Video attached',
                    if (shoot.deliveredMedia['in_app_tour'] != null)
                      widget.isAr
                          ? 'جولة افتراضية مرفقة'
                          : 'Virtual tour attached',
                  ].join(' · '),
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if ((shoot.deliveredMedia['video_path'] ?? '')
                    .toString()
                    .trim()
                    .isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => unawaited(
                      PropertyVideoSheet.open(
                        context,
                        isAr: widget.isAr,
                        title: _property.title,
                        videoUrl: _resolveVideoPlayableUrl(
                          shoot.deliveredMedia['video_path'].toString(),
                        ),
                      ),
                    ),
                    icon: Icon(appGlyph(Icons.play_circle_outline_rounded)),
                    label:
                        Text(widget.isAr ? 'معاينة الفيديو' : 'Preview video'),
                  ),
                if (shoot.deliveredMedia['in_app_tour'] != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      final tour = InAppTour.fromRaw(
                        shoot.deliveredMedia['in_app_tour'],
                      );
                      if (tour == null || tour.isEmpty) return;
                      unawaited(
                        openInAppTourViewer(
                          context: context,
                          tour: tour,
                          isAr: widget.isAr,
                          photographerCreditForMedia: (_) =>
                              (shoot.deliveredMedia['photographer_name'] ?? '')
                                  .toString(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.threed_rotation_outlined),
                    label: Text(widget.isAr ? 'معاينة الجولة' : 'Preview tour'),
                  ),
              ],
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final buttons = [
                    FilledButton.icon(
                      onPressed: _loadingPhotoShootReviews
                          ? null
                          : () =>
                              _reviewPhotographerDelivery(shoot, approve: true),
                      icon: const Icon(Icons.verified_outlined),
                      label: Text(
                          widget.isAr ? 'اعتماد وإضافة' : 'Approve and add'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _loadingPhotoShootReviews
                          ? null
                          : () => _reviewPhotographerDelivery(shoot,
                              approve: false),
                      icon: Icon(appGlyph(Icons.edit_note_rounded)),
                      label:
                          Text(widget.isAr ? 'طلب تعديل' : 'Request changes'),
                    ),
                  ];
                  if (constraints.maxWidth < 420) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        buttons[0],
                        const SizedBox(height: 8),
                        buttons[1],
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: buttons[0]),
                      const SizedBox(width: 8),
                      Expanded(child: buttons[1]),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  void _ensureAuctionRealtimeChannel() {
    if (!_property.isAuction || !_isPublishedLikeListing) return;
    try {
      _auctionRtChannel?.unsubscribe();
      _auctionRtChannel = null;
      final pid = _property.id.trim();
      if (pid.isEmpty) return;
      final ch = _sb.channel('property_auction_rt_$pid');
      ch.onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'property_auction_bids',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'property_id',
          value: pid,
        ),
        callback: (_) {
          if (!mounted) return;
          unawaited(() async {
            await _loadAuctionBidsIfNeeded();
            final nb =
                await PropertyAuctionService.refreshCurrentBid(_property.id);
            if (mounted && nb != null) {
              setState(() => _property = _property.copyWith(currentBid: nb));
            }
          }());
        },
      );
      ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'property_auction_sessions',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'property_id',
          value: pid,
        ),
        callback: (_) {
          if (!mounted) return;
          unawaited(_loadAuctionSession());
        },
      );
      ch.subscribe();
      _auctionRtChannel = ch;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('auction realtime bind failed: $e');
      }
    }
  }

  Future<void> _loadAuctionBidsIfNeeded() async {
    if (!_property.isAuction || !_isPublishedLikeListing) return;
    setState(() => _loadingAuctionBids = true);
    try {
      final rows =
          await PropertyAuctionService.fetchRecentBids(_property.id, limit: 50);
      if (!mounted) return;
      setState(() => _auctionBids = rows);
    } finally {
      if (mounted) setState(() => _loadingAuctionBids = false);
    }
  }

  Future<void> _submitPropertyBid() async {
    if (!_property.isAuction || !_isPublishedLikeListing) return;
    if (_isGuest) {
      _snackLoginRequired();
      return;
    }
    if (_isListingOwner || _isPublishingMarketer) {
      _snack(
        widget.isAr
            ? 'لا يمكن للمالك أو المسوّق المنشّر المزايدة على هذا الإعلان'
            : 'Owner or publishing marketer cannot bid here',
        isError: true,
      );
      return;
    }
    if (_openAuctionSession != null && _auctionSessionTimeEnded) {
      _snack(
        widget.isAr
            ? 'انتهت جلسة المزاد — لا يمكن المزايدة.'
            : 'The auction session has ended — bidding is closed.',
        isError: true,
      );
      return;
    }
    final raw = _bidAmountController.text.trim().replaceAll(',', '');
    final amt = double.tryParse(raw);
    if (amt == null || amt <= 0) {
      _snack(
        widget.isAr ? 'أدخل مبلغاً صحيحاً' : 'Enter a valid amount',
        isError: true,
      );
      return;
    }
    setState(() => _placingBid = true);
    try {
      try {
        final ok = await PropertyAuctionService.placeBid(
          propertyId: _property.id,
          amount: amt,
        );
        if (!ok) {
          if (!mounted) return;
          _snack(
            widget.isAr
                ? 'تعذّر تسجيل المزايدة. تحقق من أن المبلغ يزيد عن الحد الأدنى وأن الإعلان مفتوحاً.'
                : 'Could not place bid. Check minimum amount and listing status.',
            isError: true,
          );
          return;
        }
      } on PostgrestException catch (e) {
        if (!mounted) return;
        final msg = PropertyAuctionService.userFacingErrorMessage(
          e,
          isAr: widget.isAr,
        );
        _snack(msg ?? e.message, isError: true);
        return;
      }
      final newBid =
          await PropertyAuctionService.refreshCurrentBid(_property.id);
      if (!mounted) return;
      if (newBid != null) {
        setState(() => _property = _property.copyWith(currentBid: newBid));
      }
      _bidAmountController.clear();
      await _loadAuctionBidsIfNeeded();
      _snack(widget.isAr ? 'تم تسجيل مزايدتك' : 'Your bid was recorded');
    } finally {
      if (mounted) setState(() => _placingBid = false);
    }
  }

  bool _isUrl(String s) => s.startsWith('http://') || s.startsWith('https://');

  String _normalizeImageUrl(String value) {
    final v = value.trim();
    if (v.isEmpty) return v;
    if (_isUrl(v)) return v;
    return _sb.storage.from(_imagesBucket).getPublicUrl(v);
  }

  String _resolveVideoPlayableUrl(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return v;
    if (_isUrl(v)) return v;
    return _sb.storage.from(_videosBucket).getPublicUrl(v);
  }

  List<String> get _galleryUrls {
    final out = <String>[];
    for (final raw in ListingMediaUrls.propertyCardImagePaths(_property)) {
      final normalized = _normalizeImageUrl(raw);
      if (normalized.isNotEmpty) {
        out.add(normalized);
      }
    }
    return out;
  }

  String _localizedListingStatusLine() {
    if (widget.openedFromCatalog) {
      return widget.isAr ? 'منشور' : 'Published';
    }
    final st = (_property.status ?? '').trim().toLowerCase();
    final wf = (_property.workflowStage ?? '').trim().toLowerCase();
    String mapOne(String s) {
      if (!widget.isAr) {
        switch (s) {
          case 'draft':
            return 'Draft';
          case 'waiting_marketers':
            return 'Waiting for marketers';
          case 'published':
            return 'Published';
          case 'active':
          case 'live':
            return 'Live';
          case 'reserved':
            return 'Reserved';
          default:
            return s.replaceAll('_', ' ');
        }
      }
      switch (s) {
        case 'draft':
          return 'مسودة';
        case 'waiting_marketers':
          return 'بانتظار المسوّقين';
        case 'offers_received':
          return 'وصلت عروض';
        case 'marketer_selected':
          return 'تم اختيار مسوّق';
        case 'contract_pending':
        case 'contract_sent':
          return 'بانتظار العقد';
        case 'contract_signed':
          return 'تم التوقيع';
        case 'permit_pending':
          return 'بانتظار التصريح';
        case 'permit_issued':
          return 'صدر التصريح';
        case 'published':
          return 'منشور';
        case 'active':
        case 'live':
          return 'ظاهر';
        case 'reserved':
          return 'محجوز';
        case 'sold':
        case 'completed':
          return 'مكتمل';
        default:
          return s.replaceAll('_', ' ');
      }
    }

    // المرحلة التشغيلية أوضح من حالة الصف العامة (draft).
    if (wf.isNotEmpty) return mapOne(wf);
    if (st.isNotEmpty) return mapOne(st);
    return '';
  }

  bool get _coverPrimaryPrefersVideo {
    final g = _property.listingGuidance;
    final v = (g?['cover_primary'] ?? 'image').toString().trim().toLowerCase();
    return v == 'video';
  }

  /// فيديو يظهر كشريحة أولى في المعرض (لا صور، أو الإعداد يفضّل فيديو الغلاف).
  bool get _videoAsGalleryLead =>
      _hasVideo && (_galleryUrls.isEmpty || _coverPrimaryPrefersVideo);

  Uri get _listingShareUri => AppListingLinks.listingWebUri(
        _property.id,
        lang: widget.isAr ? 'ar' : 'en',
      );

  List<String> get _shareImageUrls {
    final rawPaths = <String>[
      ..._property.images,
      ..._property.photographerMediaPaths.where(
        (path) => !ListingMediaUrls.looksLikeVideoPath(path),
      ),
      for (final tour in _property.photographerTours)
        for (final scene in tour.scenes)
          if (int.tryParse(scene.imageRef.trim()) == null) scene.imageRef,
    ];
    final urls = <String>[];
    final seen = <String>{};
    final imagePaths = ListingMediaUrls.imagePathsExcludingVideo(rawPaths);
    for (final url in ListingMediaUrls.publicUrls(_sb, imagePaths)) {
      final uri = Uri.tryParse(url);
      final key = uri == null
          ? url.trim().toLowerCase()
          : '${uri.host.toLowerCase()}${uri.path}'.toLowerCase();
      if (seen.add(key)) urls.add(url);
    }
    return urls;
  }

  List<String> get _shareVideoUrls {
    final paths = <String>[
      ..._property.photographerVideoPaths,
      if ((_property.videoUrl ?? '').trim().isNotEmpty) _property.videoUrl!,
      if ((_property.displayVideoUrl ?? '').trim().isNotEmpty)
        _property.displayVideoUrl!,
    ];
    final urls = <String>[];
    final seen = <String>{};
    for (final path in paths) {
      if (!ListingMediaUrls.looksLikePlayableVideoRef(path)) continue;
      final url = _resolveVideoPlayableUrl(path);
      final uri = Uri.tryParse(url);
      final key = uri == null
          ? url.trim().toLowerCase()
          : '${uri.host.toLowerCase()}${uri.path}'.toLowerCase();
      if (seen.add(key)) urls.add(url);
    }
    return urls;
  }

  List<String> get _shareTourUrls {
    final url = (_property.virtualTourUrl ?? '').trim();
    return ListingMediaUrls.looksLikePlayableTourUrl(url) ? [url] : const [];
  }

  String get _shareImageUrlForRichShare => _shareImageUrls.isNotEmpty
      ? _shareImageUrls.first
      : PropertyListingDisplay.propertySharePreviewUrl(_property, _sb);

  Map<String, String> get _shareMediaAttributions {
    final attributions = <String, String>{};
    for (final path in _property.photographerMediaPaths) {
      final name = _property.photographerAttributionForMedia(path);
      if (name.isEmpty || ListingMediaUrls.looksLikeVideoPath(path)) continue;
      final url = ListingMediaUrls.storagePublicUrl(_sb, path);
      if (url != null && url.isNotEmpty) attributions[url] = name;
    }
    for (final path in _property.photographerVideoPaths) {
      final name = _property.photographerAttributionForMedia(path);
      if (name.isEmpty) continue;
      final url = ListingMediaUrls.videoPlayableUrl(_sb, path);
      if (url != null && url.isNotEmpty) attributions[url] = name;
    }
    for (final tour in _property.photographerTours) {
      for (final scene in tour.scenes) {
        final path = scene.imageRef.trim();
        final name = _property.photographerAttributionForMedia(path);
        if (path.isEmpty || int.tryParse(path) != null || name.isEmpty) {
          continue;
        }
        final url = ListingMediaUrls.storagePublicUrl(_sb, path);
        if (url != null && url.isNotEmpty) attributions[url] = name;
      }
    }
    return attributions;
  }

  String get _shareBodyWithLinkAndBrand => PropertyShareContent.build(
        property: _property,
        isArabic: widget.isAr,
        listingUrl: _listingShareUri.toString(),
        imageUrls: _shareImageUrls,
        videoUrls: _shareVideoUrls,
        tourUrls: _shareTourUrls,
        hasInAppTour: _property.hasInAppVirtualTour,
        description: _cleanDescription,
        mediaAttributions: _shareMediaAttributions,
      );

  Future<void> _loadDeleteMeta() async {
    if (!_isOwnerManager) return;

    setState(() => _loadingDeleteMeta = true);

    try {
      final row = await _sb
          .from('properties')
          .select(
            'delete_requested, delete_approved, delete_requested_at, delete_request_reason',
          )
          .eq('id', _property.id)
          .maybeSingle();

      if (row == null || !mounted) return;

      setState(() {
        _deleteRequested = row['delete_requested'] == true;
        _deleteApproved = row['delete_approved'] == true;
        _deleteRequestedAt = DateTime.tryParse(
          (row['delete_requested_at'] ?? '').toString(),
        );
        final reason = (row['delete_request_reason'] ?? '').toString().trim();
        _deleteRequestReason = reason.isEmpty ? null : reason;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingDeleteMeta = false);
    }
  }

  Future<void> _loadCoordinates() async {
    setState(() => _loadingCoords = true);

    if (_property.latitude != null && _property.longitude != null) {
      setState(() {
        lat = _property.latitude;
        lng = _property.longitude;
        _loadingCoords = false;
      });
      unawaited(_loadPartyDistanceLine());
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'coords_${_property.id}';
      final raw = prefs.getString(key);

      if (raw != null) {
        final data = json.decode(raw) as Map<String, dynamic>;
        lat = (data['lat'] as num?)?.toDouble();
        lng = (data['lng'] as num?)?.toDouble();
      }

      if (lat == null || lng == null) {
        final temp = prefs.getString('coords_temp_${widget.currentUserId}');
        if (temp != null) {
          final data = json.decode(temp) as Map<String, dynamic>;
          lat = (data['lat'] as num?)?.toDouble();
          lng = (data['lng'] as num?)?.toDouble();
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _loadingCoords = false);
    }
    unawaited(_loadPartyDistanceLine());
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    AppNotice.offer(context, 
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? cs.error : null,
        content: Text(
          msg,
          style: TextStyle(color: isError ? cs.onError : null),
        ),
      ),
    );
  }

  void _snackLoginRequired() {
    _snack(
      widget.isAr ? 'يجب تسجيل الدخول أولاً' : 'You must log in first',
      isError: true,
    );
  }

  Future<void> _onGuestSubmitOfferTap() async {
    final choice = await showGuestHomeOfferGateSheet(
      context: context,
      isAr: widget.isAr,
    );
    if (!mounted) return;
    if (choice == GuestHomeOfferGateResult.login) {
      await Navigator.of(context).pushNamed('/login');
      return;
    }
    if (choice == GuestHomeOfferGateResult.register) {
      await Navigator.of(context, rootNavigator: true).pushNamed('/register');
      return;
    }
    if (choice == GuestHomeOfferGateResult.payOnce) {
      final paid = await runGuestOneTimePaymentFlow(
        context: context,
        isAr: widget.isAr,
        unlockKind: 'offer',
      );
      if (!paid || !mounted) return;
      final up = await GuestSessionBridge.tryEstablishBrowsingUser(
        sb: Supabase.instance.client,
        appSession: context.read<AppSession>(),
      );
      if (!mounted) return;
      if (up) {
        await GuestUnlockService.clear();
        if (mounted) Navigator.of(context).pop();
      } else {
        await GuestUnlockService.clear();
        _snack(
          widget.isAr
              ? 'فعّل تسجيل الدخول المجهول في Supabase أو أنشئ حساباً.'
              : 'Enable anonymous sign-in in Supabase or create an account.',
          isError: true,
        );
      }
    }
  }

  Widget _guestParticipationBottomBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      elevation: 10,
      color: cs.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: SafeArea(
          top: false,
          child: FilledButton.icon(
            onPressed: () => unawaited(_onGuestSubmitOfferTap()),
            icon: const Icon(Icons.local_offer_outlined),
            label: Text(widget.isAr ? 'إتمام الصفقة' : 'Complete deal'),
          ),
        ),
      ),
    );
  }

  Widget _buyerCompleteDealBottomBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      elevation: 10,
      color: cs.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: SafeArea(
          top: false,
          child: FilledButton.icon(
            onPressed: _loadingBuyerDealAccess
                ? null
                : () async {
                    final fn = widget.onCompleteDeal;
                    if (fn == null) return;
                    await fn(_property);
                    if (!mounted) return;
                    await _loadBuyerDealAccess();
                  },
            icon: _loadingBuyerDealAccess
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: AppLogoLoading(compact: true, size: 20),
                  )
                : const DealClaspIcon(),
            label: Text(widget.isAr ? 'إتمام الصفقة' : 'Complete deal'),
          ),
        ),
      ),
    );
  }

  Future<void> _setListingGuidanceFlag(
    String key,
    bool enabled, {
    required String notifyUserId,
    required String titleAr,
    required String titleEn,
    required String bodyAr,
    required String bodyEn,
  }) async {
    final g = Map<String, dynamic>.from(_property.listingGuidance ?? {});
    g[key] = enabled;
    try {
      await _sb
          .from('properties')
          .update({'listing_guidance': g}).eq('id', _property.id);
      if (!mounted) return;
      setState(() {
        _property = _property.copyWith(listingGuidance: g);
      });
      final target = notifyUserId.trim();
      if (enabled && target.isNotEmpty && target != widget.currentUserId) {
        unawaited(
          InAppNotificationWriter.insert(
            _sb,
            userId: target,
            type: InAppNotifTypes.workflow,
            entityType: 'property',
            entityId: _property.id,
            titleFallbackAr: titleAr,
            titleFallbackEn: titleEn,
            bodyFallbackAr: bodyAr,
            bodyFallbackEn: bodyEn,
            data: {
              'title_ar': titleAr,
              'title_en': titleEn,
              'body_ar': bodyAr,
              'body_en': bodyEn,
              'deep_route': InAppDeepRoutes.userDashboard,
              'property_id': _property.id,
            },
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      _snack(
        widget.isAr ? 'تعذر حفظ الخيار.' : 'Could not save this option.',
        isError: true,
      );
    }
  }

  Future<void> _setIncludeOwnerInChat(bool enabled) async {
    final title = (_property.title).trim();
    await _setListingGuidanceFlag(
      'include_owner_in_chat',
      enabled,
      notifyUserId: _property.ownerId,
      titleAr: 'يمكنك متابعة الصفقة',
      titleEn: 'You can follow the deal',
      bodyAr: title.isEmpty
          ? 'فعّل المسوّق اطلاعك على صفقات هذا الإعلان.'
          : 'فعّل المسوّق اطلاعك على صفقات «$title».',
      bodyEn: title.isEmpty
          ? 'The marketer allowed you to follow this listing’s deals.'
          : 'The marketer allowed you to follow deals on “$title”.',
    );
  }

  Future<void> _setOwnerRequestsDealView(bool enabled) async {
    final title = (_property.title).trim();
    await _setListingGuidanceFlag(
      'owner_requests_deal_view',
      enabled,
      notifyUserId: (_property.publishedByMarketerId ?? '').trim(),
      titleAr: 'طلب المالك الاطلاع على الصفقة',
      titleEn: 'The owner asked to follow the deal',
      bodyAr: title.isEmpty
          ? 'طلب المالك إظهار صفقات هذا الإعلان له.'
          : 'طلب المالك إظهار صفقات «$title» له.',
      bodyEn: title.isEmpty
          ? 'The owner asked to see this listing’s deals.'
          : 'The owner asked to see deals on “$title”.',
    );
  }

  Future<void> _openChatWithMarketer() async {
    if (_isGuest) {
      _snackLoginRequired();
      return;
    }
    if (!_canOpenMarketerChat) {
      _snack(
        widget.isAr
            ? 'لا يوجد مسوّق مسؤول عن هذا الإعلان للمراسلة بعد.'
            : 'No marketer is assigned for this listing yet.',
        isError: true,
      );
      return;
    }
    if (_isPublicBuyerOnPublishedListing) {
      if (!_viewerInCartForListing) {
        _snack(
          widget.isAr
              ? 'أكمل الصفقة أولاً (أضف الإعلان إلى صفقاتك) ثم يمكنك مراسلة المسوّق بعد موافقة المالك.'
              : 'Add the listing to My deals first. Messaging appears after the owner accepts your deal.',
          isError: true,
        );
        return;
      }
      if (!await SubscriptionGateHelper.ensure(
        context,
        isAr: widget.isAr,
        action: SubscriptionGateAction.completeMarketDeal,
        onGoSubscribe: () {
          if (!mounted) return;
          final lang = widget.isAr ? 'ar' : 'en';
          unawaited(
            Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                settings: const RouteSettings(
                  name: '/propertyDetails/subscriptions',
                ),
                builder: (_) => SubscriptionsRootScreen(
                  lang: lang,
                  accountType: '',
                  embedAppBar: false,
                  marketOfferPlansOnly: true,
                ),
              ),
            ),
          );
        },
      )) {
        return;
      }
      if (!mounted) return;
      await _loadBuyerDealAccess();
      if (!mounted) return;
      if (!_publicBuyerMayChatMarketer) {
        _snack(
          AppLocalizations.of(context)?.dealWaitingOwnerAccept ??
              (widget.isAr
                  ? 'بانتظار موافقة المالك على إتمام الصفقة. المراسلة تظهر بعد الموافقة.'
                  : 'Waiting for the owner to approve this deal. Messaging appears after approval.'),
          isError: false,
        );
        return;
      }
    }
    if (_openingChat) return;

    setState(() => _openingChat = true);

    try {
      final conversationId =
          await ReservationsService.getOrCreatePropertyConversation(
        propertyId: _property.id,
        title: _property.title,
      );

      if (!mounted) return;

      ChatInboxLaunch.arm(ChatInboxLane.listing);
      await ChatNavigation.push(
        context,
        isAr: widget.isAr,
        conversationId: conversationId,
        propertyId: _property.id,
      );
    } catch (_) {
      if (!mounted) return;

      _snack(
        widget.isAr
            ? 'تعذر فتح الدردشة مع المسوّق'
            : 'Failed to open chat with the marketer',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _openingChat = false);
      }
    }
  }

  Future<void> _openChatWithListingOwner() async {
    if (_isGuest) {
      _snackLoginRequired();
      return;
    }
    if (!_canOpenListingOwnerChat) {
      _snack(
        widget.isAr
            ? 'لا يمكن فتح محادثة المالك في هذه المرحلة.'
            : 'Owner chat is not available at this stage.',
        isError: true,
      );
      return;
    }
    if (_openingChat) return;

    setState(() => _openingChat = true);

    try {
      final conversationId =
          await ReservationsService.getOrCreatePropertyOwnerConversation(
        propertyId: _property.id,
        title: _property.title,
      );

      if (!mounted) return;

      await ChatNavigation.push(
        context,
        isAr: widget.isAr,
        conversationId: conversationId,
        propertyId: _property.id,
      );
    } catch (_) {
      if (!mounted) return;

      _snack(
        widget.isAr
            ? 'تعذر فتح الدردشة مع المالك'
            : 'Failed to open chat with the owner',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _openingChat = false);
      }
    }
  }

  Future<void> _handleEditProperty() async {
    if (!_isOwnerManager || widget.onEditProperty == null) return;
    if (_runningOwnerAction) return;
    if (!ListingEditPermissions.ownerMayEditListingBody(_property)) {
      _snack(
        widget.isAr
            ? 'لا يمكن تعديل الإعلان بعد انتقاله إلى مرحلة التصاريح أو بعد نشره.'
            : 'This listing can no longer be edited after permits or once published.',
        isError: true,
      );
      return;
    }

    setState(() => _runningOwnerAction = true);

    try {
      final updated = await widget.onEditProperty!(_property);
      if (updated != null && mounted) {
        setState(() {
          _property = updated;
          lat = updated.latitude ?? lat;
          lng = updated.longitude ?? lng;
          _imgIndex = 0;
        });
        await _loadDeleteMeta();
        await _loadAuctionBidsIfNeeded();
      }
    } finally {
      if (mounted) {
        setState(() => _runningOwnerAction = false);
      }
    }
  }

  Future<void> _handleMarketerRegaAlignEdit() async {
    if (widget.onMarketerRegaAlignEdit == null) return;
    if (_runningOwnerAction) return;
    if (!ListingEditPermissions.marketerMayAlignWithRega(
      _property,
      widget.currentUserId,
    )) {
      _snack(
        widget.isAr
            ? 'التعديل متاح فقط بعد إصدار التصريح وقبل النشر، وللمسوّق المرتبط بالإعلان.'
            : 'Editing is only available after the permit is issued, before publish, for the assigned marketer.',
        isError: true,
      );
      return;
    }

    setState(() => _runningOwnerAction = true);

    try {
      final updated = await widget.onMarketerRegaAlignEdit!(_property);
      if (updated != null && mounted) {
        setState(() {
          _property = updated;
          lat = updated.latitude ?? lat;
          lng = updated.longitude ?? lng;
          _imgIndex = 0;
        });
        await _loadDeleteMeta();
        await _loadAuctionBidsIfNeeded();
      }
    } finally {
      if (mounted) {
        setState(() => _runningOwnerAction = false);
      }
    }
  }

  Future<void> _handleDeleteRequest() async {
    if (!_isOwnerManager || widget.onRequestDelete == null) return;
    if (_runningOwnerAction) return;

    setState(() => _runningOwnerAction = true);

    try {
      final ok = await widget.onRequestDelete!(_property);
      if (ok && mounted) {
        await _loadDeleteMeta();
      }
    } finally {
      if (mounted) {
        setState(() => _runningOwnerAction = false);
      }
    }
  }

  String _formatNumber(num value) {
    final s = value.toStringAsFixed(0);
    final b = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  String get _currencyCode =>
      _property.currency.trim().isEmpty ? 'SAR' : _property.currency.trim();

  String _moneyLabel(num n) {
    return AppMoney.formatWithCurrencyCode(
      n.toDouble(),
      isAr: widget.isAr,
      currencyCode: _currencyCode,
      maxFractionDigits: 2,
    );
  }

  /// السعر المُدخل من المعلن (أو المزايدة الحالية في المزاد) قبل أي حساب.
  double get _enteredPrice {
    final p = _property.price.toDouble();
    final bid = (_property.currentBid ?? p).toDouble();
    return _property.isAuction ? bid : p;
  }

  /// تفاصيل الفاتورة المطابقة لـ ZATCA / REGA — مشتقة من بيانات العقار المخزّنة.
  ListingInvoiceModel get _invoice => ListingInvoiceModel(
        enteredPrice: _enteredPrice,
        priceIncludesVat: _property.priceIncludesVat,
        vatRate: _property.vatRate,
        commissionKind: _property.marketingCommissionKind,
        commissionRate: _property.marketingCommissionRate,
        commissionAmount: _property.marketingCommissionAmount,
        marketerOfferSar: _property.marketingCommissionKind == 'none' &&
                _property.marketingCommissionAmount > 0
            ? _property.marketingCommissionAmount
            : null,
        currencyCode: _currencyCode,
      );

  /// السعر الأساسي قبل الضريبة (يستحقّه البائع).
  double get _basePrice => _invoice.basePrice;
  double get _vatAmount => _invoice.vatAmount;
  double get _platformFee => _invoice.commissionTotal;
  double get _totalAfterVat => _invoice.totalWithVat;
  double get _finalTotal => _invoice.finalTotal;

  String get _licensedMarketerPhone =>
      _licenseField('rega_ad_responsible_mobile');

  Future<void> _loadAuctionSession() async {
    if (!_property.isAuction || !_isPublishedLikeListing) return;
    if (mounted) setState(() => _loadingAuctionSession = true);
    try {
      final row = await PropertyAuctionService.fetchOpenSession(_property.id);
      if (!mounted) return;
      setState(() {
        _loadingAuctionSession = false;
        _openAuctionSession = row;
      });
      _armAuctionSessionTicker();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingAuctionSession = false;
        _openAuctionSession = null;
      });
    }
  }

  Future<void> _loadPlatformStaff() async {
    // أدوات المنصة على سطح تشغيل ويندوز فقط؛ على الجوال والويب الموظف مستخدم عادي.
    if (!kIsOpsDesktopSurface ||
        _isGuest ||
        widget.currentUserId.trim().isEmpty) {
      if (mounted) setState(() => _platformStaff = false);
      return;
    }
    try {
      final ok = await _sb.rpc('is_platform_staff') == true;
      if (mounted) setState(() => _platformStaff = ok);
    } catch (_) {
      if (mounted) setState(() => _platformStaff = false);
    }
  }

  Future<void> _loadPaymentEvents() async {
    if (!_property.isAuction || !_isPublishedLikeListing) return;
    if (mounted) setState(() => _loadingPaymentEvents = true);
    try {
      final rows = await ListingPaymentService.fetchEventsForProperty(
          _property.id,
          limit: 12);
      if (!mounted) return;
      setState(() {
        _paymentEvents = rows;
        _loadingPaymentEvents = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingPaymentEvents = false);
    }
  }

  void _armAuctionSessionTicker() {
    _auctionSessionTick?.cancel();
    _auctionSessionTick = null;
    if (!_property.isAuction || !_isPublishedLikeListing) return;
    final s = _openAuctionSession;
    if (s == null) return;
    final e = s['ends_at'];
    if (e == null) return;
    final dt = DateTime.tryParse(e.toString());
    if (dt == null) return;
    if (!dt.toUtc().isAfter(DateTime.now().toUtc())) return;
    _auctionSessionTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final endRaw = _openAuctionSession?['ends_at']?.toString();
      final end = endRaw != null ? DateTime.tryParse(endRaw) : null;
      if (end == null) {
        _auctionSessionTick?.cancel();
        _auctionSessionTick = null;
        return;
      }
      if (!end.toUtc().isAfter(DateTime.now().toUtc())) {
        _auctionSessionTick?.cancel();
        _auctionSessionTick = null;
      }
      setState(() {});
    });
  }

  String _formatAuctionCountdown(Duration d) {
    if (d.isNegative) {
      return widget.isAr ? 'انتهى الوقت' : 'Time ended';
    }
    final days = d.inDays;
    final h = d.inHours.remainder(24);
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (widget.isAr) {
      final parts = <String>[];
      if (days > 0) parts.add('$days يوم');
      if (days > 0 || h > 0) parts.add('$h ساعة');
      parts.add('$m د $s ث');
      return parts.join(' ');
    }
    final parts = <String>[];
    if (days > 0) parts.add('${days}d');
    if (days > 0 || h > 0) parts.add('${h}h');
    parts.add('${m}m ${s}s');
    return parts.join(' ');
  }

  Duration? _remainingUntilSessionEnd() {
    final raw = _openAuctionSession?['ends_at']?.toString();
    if (raw == null) return null;
    final end = DateTime.tryParse(raw);
    if (end == null) return null;
    return end.toUtc().difference(DateTime.now().toUtc());
  }

  Future<void> _openAuctionSessionDialog() async {
    if (!_canManageAuctionSession) return;
    var useDeadline = true;
    var endAt = DateTime.now().add(const Duration(days: 1));
    final minCtrl = TextEditingController(text: '100');
    var capturedMinText = '100';

    bool? ok;
    try {
      ok = await showAppDialog<bool>(
        context: context,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setLocal) {
              return AlertDialog(
                title: Text(
                  widget.isAr ? 'بدء جلسة مزاد' : 'Start auction session',
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          widget.isAr ? 'تحديد وقت انتهاء' : 'Set end time',
                        ),
                        value: useDeadline,
                        onChanged: (v) => setLocal(() => useDeadline = v),
                      ),
                      if (useDeadline) ...[
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            widget.isAr ? 'ينتهي في' : 'Ends at',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            _fmtDateTime(endAt.toLocal()),
                            style: TextStyle(
                                color: Theme.of(ctx).colorScheme.primary),
                          ),
                          trailing: const Icon(Icons.event_outlined),
                          onTap: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: endAt,
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now()
                                  .add(const Duration(days: 365 * 2)),
                            );
                            if (d == null || !ctx.mounted) return;
                            final t = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay.fromDateTime(endAt),
                            );
                            if (t == null || !ctx.mounted) return;
                            setLocal(() {
                              endAt = DateTime(
                                  d.year, d.month, d.day, t.hour, t.minute);
                            });
                          },
                        ),
                      ],
                      const SizedBox(height: 8),
                      AqarTextField(
                        controller: minCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: widget.isAr
                              ? 'الحد الأدنى للزيادة — اختياري'
                              : 'Min increment — optional',
                          suffixIcon: AqarCurrencyMark(
                            isAr: widget.isAr,
                            size: 16,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          border: const OutlineInputBorder(),
                          helperText: widget.isAr
                              ? 'اتركه 100 للافتراضي من الخادم'
                              : 'Leave as 100 for server default',
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(widget.isAr ? 'بدء' : 'Start'),
                  ),
                ],
              );
            },
          );
        },
      );
      capturedMinText = minCtrl.text;
    } finally {
      minCtrl.dispose();
    }

    if (ok != true || !mounted) return;

    double? minInc;
    final minParsed = double.tryParse(
      capturedMinText.trim().replaceAll(',', ''),
    );
    if (minParsed != null && minParsed >= 1) {
      minInc = minParsed;
    }

    setState(() => _openingAuctionSession = true);
    try {
      await PropertyAuctionService.openAuctionSession(
        propertyId: _property.id,
        endsAt: useDeadline ? endAt : null,
        minIncrementSar: minInc,
      );
      if (!mounted) return;
      await _loadAuctionSession();
      _snack(
        widget.isAr ? 'تم فتح جلسة المزاد' : 'Auction session started',
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      final msg = PropertyAuctionService.userFacingErrorMessage(
        e,
        isAr: widget.isAr,
      );
      _snack(
        msg ?? e.message,
        isError: true,
      );
    } catch (e) {
      if (mounted) {
        _snack(e.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _openingAuctionSession = false);
    }
  }

  Future<void> _closeAuctionSessionConfirmed() async {
    if (!_canManageAuctionSession) return;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          widget.isAr ? 'إغلاق جلسة المزاد؟' : 'Close auction session?',
        ),
        content: Text(
          widget.isAr
              ? 'لن يُقبل مزايدات جديدة وفق وقت/حالة الجلسة في الخادم.'
              : 'New bids follow server rules for session state.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(widget.isAr ? 'إغلاق' : 'Close'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;

    setState(() => _closingAuctionSession = true);
    try {
      await PropertyAuctionService.closeAuctionSession(_property.id);
      if (!mounted) return;
      await _loadAuctionSession();
      _snack(
        widget.isAr ? 'تم إغلاق الجلسة' : 'Session closed',
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      final msg = PropertyAuctionService.userFacingErrorMessage(
        e,
        isAr: widget.isAr,
      );
      _snack(msg ?? e.message, isError: true);
    } catch (e) {
      if (mounted) _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _closingAuctionSession = false);
    }
  }

  Widget _buildAuctionSessionPanel(ColorScheme cs) {
    if (_loadingAuctionSession) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            const AppLogoLoading(compact: true, size: 22),
            const SizedBox(width: 10),
            Text(
              widget.isAr
                  ? 'جاري تحميل جلسة المزاد…'
                  : 'Loading auction session…',
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    final session = _openAuctionSession;
    if (session == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.isAr
                ? 'لا توجد جلسة مزاد «مفتوحة» مسجّلة. يمكن للمالك أو المسوّق المنشّر أو مشرف المنصة بدء جلسة؛ وإلا تبقى المزايدة وفق سياسة الخادم الحالية.'
                : 'No open session. Owner, publishing marketer, or platform staff can start one; otherwise server rules apply.',
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.35),
          ),
          if (_canManageAuctionSession) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _openingAuctionSession
                  ? null
                  : () => unawaited(_openAuctionSessionDialog()),
              icon: _openingAuctionSession
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: AppLogoLoading(compact: true, size: 18),
                    )
                  : const Icon(Icons.play_circle_outline),
              label: Text(
                widget.isAr ? 'بدء جلسة مزاد' : 'Start auction session',
              ),
            ),
          ],
        ],
      );
    }

    final rem = _remainingUntilSessionEnd();
    final endedByTime = _auctionSessionTimeEnded;
    final minIncRaw = session['min_increment_sar'];
    final minInc = minIncRaw is num
        ? minIncRaw.toDouble()
        : double.tryParse('${minIncRaw ?? ''}');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.timer_outlined, color: cs.primary, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.isAr ? 'جلسة المزاد' : 'Auction session',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Text(
                widget.isAr ? 'نشطة' : 'Open',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  color: Colors.green.shade900,
                ),
              ),
            ),
          ],
        ),
        if (rem != null) ...[
          const SizedBox(height: 8),
          Text(
            endedByTime
                ? (widget.isAr
                    ? 'انتهى وقت الجلسة المحدد — لا يُقبل مزايدات جديدة.'
                    : 'The scheduled session time has ended — no new bids.')
                : (widget.isAr
                    ? 'الوقت المتبقي: ${_formatAuctionCountdown(rem)}'
                    : 'Time left: ${_formatAuctionCountdown(rem)}'),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: endedByTime ? cs.error : cs.primary,
              height: 1.3,
            ),
          ),
        ] else ...[
          const SizedBox(height: 8),
          Text(
            widget.isAr
                ? 'جلسة مفتوحة بدون وقت انتهاء محدد في السجل.'
                : 'Open session with no fixed end time in the record.',
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.3),
          ),
        ],
        if (minInc != null && minInc > 0) ...[
          const SizedBox(height: 6),
          Text(
            widget.isAr
                ? 'الحد الأدنى للزيادة المسجّل للجلسة: ${_moneyLabel(minInc)} (الخادم يحدّد خطوة المزايدة الفعلية حسب السياسة الحالية).'
                : 'Session min. increment on file: ${_moneyLabel(minInc)} (server applies its bid-step rules).',
            style: TextStyle(
                fontSize: 12, color: cs.onSurfaceVariant, height: 1.35),
          ),
        ],
        if (_canManageAuctionSession) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _closingAuctionSession
                ? null
                : () => unawaited(_closeAuctionSessionConfirmed()),
            icon: _closingAuctionSession
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: AppLogoLoading(compact: true, size: 16),
                  )
                : const Icon(Icons.stop_circle_outlined),
            label: Text(
              widget.isAr ? 'إغلاق الجلسة' : 'Close session',
            ),
          ),
        ],
      ],
    );
  }

  String _paymentKindLabelUi(String raw) {
    if (!widget.isAr) return raw;
    return switch (raw) {
      'auction_escrow_hold' => 'عربون/ضمان مزاد',
      'bidder_good_faith' => 'نية عربون (مشتري)',
      'marketer_service_fee' => 'رسوم خدمة تسويق',
      'platform_fee' => 'رسوم منصة',
      'manual_ledger' => 'تسجيل يدوي',
      'other' => 'أخرى',
      _ => raw,
    };
  }

  Future<void> _showRegisterPaymentDialog({required bool buyerOnly}) async {
    if (buyerOnly && !_canRecordBuyerGoodFaith) return;
    if (!buyerOnly && !_canRecordPaymentAsPrivileged) return;

    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var kind = buyerOnly ? 'bidder_good_faith' : 'auction_escrow_hold';
    var provider = 'manual';

    final kindsPrivileged = <String>[
      'auction_escrow_hold',
      'marketer_service_fee',
      if (_platformStaff) 'platform_fee',
      'manual_ledger',
      'other',
    ];

    bool? ok;
    var capturedAmount = '';
    var capturedNotes = '';
    try {
      ok = await showAppDialog<bool>(
        context: context,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setLocal) {
              return AlertDialog(
                title: Text(
                  buyerOnly
                      ? (widget.isAr
                          ? 'تسجيل نية عربون'
                          : 'Record good-faith deposit')
                      : (widget.isAr
                          ? 'تسجيل حدث دفع/ضمان'
                          : 'Record payment / escrow'),
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!buyerOnly)
                        DropdownButtonFormField<String>(
                          initialValue: kind,
                          decoration: InputDecoration(
                            labelText: widget.isAr ? 'نوع الحدث' : 'Event kind',
                          ),
                          items: kindsPrivileged
                              .map(
                                (k) => DropdownMenuItem(
                                  value: k,
                                  child: Text(_paymentKindLabelUi(k)),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setLocal(() => kind = v);
                          },
                        ),
                      if (!buyerOnly) const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: provider,
                        decoration: InputDecoration(
                          labelText: widget.isAr ? 'البوابة' : 'Provider',
                          helperText: widget.isAr
                              ? 'Stripe: يفتح صفحة دفع بعد التسجيل. Moyasar: يُكمَل من الخادم.'
                              : 'Stripe opens checkout after save. Moyasar: complete server-side.',
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'manual',
                            child: Text(widget.isAr
                                ? 'يدوي / تحويل'
                                : 'Manual / transfer'),
                          ),
                          const DropdownMenuItem(
                            value: 'stripe',
                            child: Text('Stripe'),
                          ),
                          const DropdownMenuItem(
                            value: 'moyasar',
                            child: Text('Moyasar'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setLocal(() => provider = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      AqarTextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: widget.isAr ? 'المبلغ' : 'Amount',
                          suffixIcon: AqarCurrencyMark(
                            isAr: widget.isAr,
                            size: 16,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AqarTextField(
                        controller: notesCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: widget.isAr
                              ? 'ملاحظات (اختياري)'
                              : 'Notes (optional)',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(widget.isAr ? 'إلغاء' : 'Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(widget.isAr ? 'حفظ' : 'Save'),
                  ),
                ],
              );
            },
          );
        },
      );
      capturedAmount = amountCtrl.text;
      capturedNotes = notesCtrl.text;
    } finally {
      amountCtrl.dispose();
      notesCtrl.dispose();
    }

    if (ok != true || !mounted) return;

    final amt = double.tryParse(capturedAmount.trim().replaceAll(',', ''));
    if (amt == null || amt <= 0) {
      _snack(
        widget.isAr ? 'أدخل مبلغاً صحيحاً' : 'Enter a valid amount',
        isError: true,
      );
      return;
    }

    final sessId = (_openAuctionSession?['id'] ?? '').toString().trim();
    setState(() => _recordingPaymentEvent = true);
    try {
      final id = await ListingPaymentService.registerEvent(
        propertyId: _property.id,
        kind: kind,
        provider: provider,
        amountSar: amt,
        auctionSessionId: sessId.isEmpty ? null : sessId,
        escrowNotes: capturedNotes.trim().isEmpty ? null : capturedNotes.trim(),
      );
      if (!mounted) return;
      if (id == null) {
        _snack(
          widget.isAr ? 'تعذّر التسجيل' : 'Could not save',
          isError: true,
        );
        return;
      }
      await _loadPaymentEvents();
      _snack(widget.isAr ? 'تم تسجيل الحدث' : 'Event recorded');
      if (provider == 'stripe' && mounted) {
        final go = await showAppDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(widget.isAr ? 'متابعة الدفع؟' : 'Open checkout?'),
            content: Text(
              widget.isAr
                  ? 'سيتم فتح صفحة Stripe في المتصفح (عند تفعيل المفتاح في الخادم).'
                  : 'Opens Stripe Checkout in the browser when the server secret is set.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(widget.isAr ? 'لاحقاً' : 'Later'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(widget.isAr ? 'متابعة' : 'Continue'),
              ),
            ],
          ),
        );
        if (go == true && mounted) {
          final r = await ListingPaymentService.openStripeCheckoutIfAvailable(
            paymentEventId: id,
          );
          _snack(
            widget.isAr ? r.messageAr : r.messageEn,
            isError: !r.ok,
          );
          if (mounted) await _loadPaymentEvents();
        }
      } else if (provider == 'moyasar' && mounted) {
        _snack(
          widget.isAr
              ? 'سجّلنا الحدث بحالة «في انتظار البوابة». أكمل دمج Moyasar في Edge Function.'
              : 'Recorded as pending gateway. Complete Moyasar in the Edge Function.',
        );
      }
    } on PostgrestException catch (e) {
      if (!mounted) return;
      final msg = ListingPaymentService.userFacingRegisterError(
        e,
        isAr: widget.isAr,
      );
      _snack(msg ?? e.message, isError: true);
    } catch (e) {
      if (mounted) _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _recordingPaymentEvent = false);
    }
  }

  Widget _buildListingPaymentsSection(ColorScheme cs) {
    if (!_property.isAuction || !_isPublishedLikeListing) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        Row(
          children: [
            Icon(Icons.account_balance_wallet_outlined, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.isAr
                    ? 'المدفوعات والعربون (السجل)'
                    : 'Payments & escrow (ledger)',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          widget.isAr
              ? 'سجل تدقيق للعربون والضمان والرسوم. التحصيل الفعلي عبر بوابة معتمدة (Stripe دولياً، Moyasar/مدى محلياً) بعد ضبط الأسرار في Supabase. المسوّق غير المنشّر لا يُسجّل هنا لهذا الإعلان.'
              : 'Audit trail for deposits and fees. Actual collection uses a licensed gateway (Stripe international; Moyasar/Mada locally) once secrets are set. Non-publishing marketers cannot record here.',
          style: TextStyle(
              fontSize: 12.5, color: cs.onSurfaceVariant, height: 1.35),
        ),
        if (_canRecordPaymentAsPrivileged || _canRecordBuyerGoodFaith) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_canRecordPaymentAsPrivileged)
                FilledButton.icon(
                  onPressed: _recordingPaymentEvent
                      ? null
                      : () => unawaited(
                          _showRegisterPaymentDialog(buyerOnly: false)),
                  icon: _recordingPaymentEvent
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: AppLogoLoading(compact: true, size: 16),
                        )
                      : const Icon(Icons.add_chart_outlined),
                  label: Text(
                    widget.isAr
                        ? 'تسجيل حدث (مالك/منشّر/مشرف)'
                        : 'Record (owner/publisher/staff)',
                  ),
                ),
              if (_canRecordBuyerGoodFaith)
                OutlinedButton.icon(
                  onPressed: _recordingPaymentEvent
                      ? null
                      : () => unawaited(
                          _showRegisterPaymentDialog(buyerOnly: true)),
                  icon: Icon(appGlyph(Icons.handshake_outlined)),
                  label: Text(
                    widget.isAr ? 'نية عربون مشتري' : 'Buyer deposit intent',
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        if (_loadingPaymentEvents)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(8),
              child: AppLogoLoading(compact: true, size: 24),
            ),
          )
        else if (_paymentEvents.isEmpty)
          Text(
            widget.isAr
                ? 'لا توجد أحداث مسجّلة بعد.'
                : 'No recorded events yet.',
            style: TextStyle(color: cs.onSurfaceVariant),
          )
        else
          ..._paymentEvents.map((row) {
            final id = (row['id'] ?? '').toString();
            final kind = (row['kind'] ?? '').toString();
            final st = (row['status'] ?? '').toString();
            final prov = (row['provider'] ?? '').toString();
            final role = (row['recorded_as_role'] ?? '').toString();
            final amtRaw = row['amount_sar'];
            final amt = amtRaw is num
                ? amtRaw.toDouble()
                : double.tryParse('${amtRaw ?? ''}') ?? 0;
            final created = row['created_at']?.toString() ?? '';
            final dt = DateTime.tryParse(created);
            final timeStr = dt != null ? _fmtDateTime(dt.toLocal()) : created;
            final mine = (row['initiator_id'] ?? '').toString() ==
                widget.currentUserId.trim();
            final pendingStripe =
                mine && prov == 'stripe' && st == 'pending_gateway';

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _paymentKindLabelUi(kind),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          Text(
                            _moneyLabel(amt),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.isAr ? 'الحالة:' : 'Status:'} $st · ${widget.isAr ? 'الدور:' : 'Role:'} $role · $prov',
                        style:
                            TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                      Text(
                        timeStr,
                        style:
                            TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                      ),
                      if (pendingStripe)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () async {
                              final r = await ListingPaymentService
                                  .openStripeCheckoutIfAvailable(
                                paymentEventId: id,
                              );
                              if (!mounted) return;
                              _snack(
                                widget.isAr ? r.messageAr : r.messageEn,
                                isError: !r.ok,
                              );
                              await _loadPaymentEvents();
                            },
                            icon: const Icon(Icons.open_in_new, size: 18),
                            label: Text(
                              widget.isAr
                                  ? 'دفع عبر Stripe'
                                  : 'Pay with Stripe',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildAuctionBidsCard(ColorScheme cs) {
    final opening = _property.currentBid ?? _property.price;
    final openNum = opening.toDouble();
    final nextMin = PropertyAuctionService.minimumNextBid(openNum);
    final inc = PropertyAuctionService.suggestedMinimumIncrement(openNum);
    final sessionBlocksBid =
        _openAuctionSession != null && _auctionSessionTimeEnded;
    final canBid = !_isGuest &&
        !_isListingOwner &&
        !_isPublishingMarketer &&
        !sessionBlocksBid;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.gavel_outlined, color: Colors.orange.shade800),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.isAr ? 'المزايدة' : 'Bidding',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildAuctionSessionPanel(cs),
          _buildListingPaymentsSection(cs),
          const SizedBox(height: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isAr ? 'أعلى مزايدة حالية' : 'Current high bid',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 4),
              AppMoneyLine(
                amount: openNum,
                currencyCode: 'SAR',
                isAr: widget.isAr,
                maxFractionDigits: 0,
                symbolColor: Colors.orange.shade800,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: Colors.orange.shade900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.isAr
                    ? 'الحد الأدنى للمزايدة التالية (زيادة ≥ ${_formatNumber(inc)}):'
                    : 'Minimum next bid (increment ≥ ${_formatNumber(inc)}):',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
              ),
              const SizedBox(height: 4),
              AppMoneyLine(
                amount: nextMin,
                currencyCode: 'SAR',
                isAr: widget.isAr,
                maxFractionDigits: 0,
                symbolColor: Colors.orange.shade800,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
          if (canBid) ...[
            const SizedBox(height: 12),
            AqarTextField(
              controller: _bidAmountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: widget.isAr ? 'مبلغ المزايدة' : 'Your bid amount',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _placingBid ? null : _submitPropertyBid,
              icon: _placingBid
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: AppLogoLoading(
                        compact: true,
                        size: 18,
                      ),
                    )
                  : const Icon(Icons.arrow_upward_rounded),
              label: Text(widget.isAr ? 'إرسال المزايدة' : 'Submit bid'),
            ),
          ] else if (_isGuest) ...[
            const SizedBox(height: 8),
            Text(
              widget.isAr ? 'سجّل الدخول للمزايدة' : 'Sign in to bid',
              style: TextStyle(
                color: cs.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              widget.isAr
                  ? 'عرض السجل فقط (المالك/المسوّق المنشّر لا يمزايدان)'
                  : 'View only (owner / publishing marketer cannot bid)',
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            widget.isAr ? 'آخر المزايدات' : 'Recent bids',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          if (_loadingAuctionBids)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: AppLogoLoading(compact: true, size: 28),
              ),
            )
          else if (_auctionBids.isEmpty)
            Text(
              widget.isAr ? 'لا توجد مزايدات مسجّلة بعد' : 'No bids yet',
              style: TextStyle(color: cs.onSurfaceVariant),
            )
          else
            ..._auctionBids.asMap().entries.map((e) {
              final idx = e.key;
              final row = e.value;
              final rank = idx + 1;
              final rawAmt = row['amount'];
              final amt = rawAmt is num
                  ? rawAmt.toDouble()
                  : double.tryParse('${rawAmt ?? ''}') ?? 0;
              final created = row['created_at']?.toString() ?? '';
              final dt = DateTime.tryParse(created);
              final timeStr = dt != null ? _fmtDateTime(dt.toLocal()) : created;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: Color.alphaBlend(
                    Colors.orange.withValues(alpha: 0.08),
                    cs.surfaceContainerHighest.withValues(alpha: 0.4),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: Colors.orange.shade800.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor:
                              Colors.orange.shade100.withValues(alpha: 0.9),
                          child: Text(
                            '$rank',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: Colors.orange.shade900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.isAr ? 'مزايد $rank' : 'Bidder $rank',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 4),
                              AppMoneyLine(
                                amount: amt,
                                currencyCode: 'SAR',
                                isAr: widget.isAr,
                                maxFractionDigits: 0,
                                symbolColor: Colors.orange.shade800,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _copyToClipboard(
    String text, {
    String? successMessage,
  }) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;

    _snack(successMessage ?? (widget.isAr ? 'تم النسخ' : 'Copied'));
  }

  Future<void> _hideListingFromHomeFeed() async {
    await UserListingPreferencesService.addHiddenProperty(_property.id);
    if (!mounted) return;
    widget.onVisitorListingPreferenceChanged?.call();
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      _snack(l10n.propertyDetailsHiddenFromYourHomeSnack);
    }
  }

  Future<void> _restoreListingToHomeFeed() async {
    // لا أثر له إن لم تكن البطاقة مخفية بسبب سحب عرض سابق.
    await saveDealReappearance(_sb, 'listing', _property.id, true);
    await UserListingPreferencesService.removeHiddenProperty(_property.id);
    if (!mounted) return;
    widget.onVisitorListingPreferenceChanged?.call();
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      _snack(l10n.propertyDetailsShownOnHomeAgainSnack);
    }
  }

  Future<void> _withdrawMyPendingReport() async {
    await UserListingPreferencesService.withdrawPendingPropertyReport(
      _sb,
      _property.id,
    );
    if (!mounted) return;
    widget.onVisitorListingPreferenceChanged?.call();
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      _snack(l10n.propertyDetailsReportWithdrawnSnack);
    }
  }

  Future<void> _openListingReportSheet() async {
    await showPropertyListingReportSheet(
      context,
      sb: _sb,
      property: _property,
      onDone: widget.onVisitorListingPreferenceChanged,
    );
    if (mounted) widget.onVisitorListingPreferenceChanged?.call();
  }

  Future<void> _openSystemShare() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final subject = widget.isAr
          ? 'إعلان عقار — ${_property.title}'
          : 'Property listing — ${_property.title}';
      await shareListingRich(
        text: _shareBodyWithLinkAndBrand,
        imageHttpUrl: _shareImageUrlForRichShare,
        subject: subject,
      );
    } catch (e) {
      if (mounted) {
        _snack(e.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  bool get _hasVideo {
    final raw = (_property.displayVideoUrl ?? '').trim();
    if (!ListingMediaUrls.looksLikePlayableVideoRef(raw)) return false;
    return ListingMediaUrls.isPlayableHttpUrl(_resolveVideoPlayableUrl(raw));
  }

  bool get _hasVirtualTour =>
      _property.hasInAppVirtualTour ||
      ListingMediaUrls.looksLikePlayableTourUrl(_property.virtualTourUrl);

  Future<void> _openVideoSheet() async {
    if (!_hasVideo || _openingVideo) return;

    setState(() => _openingVideo = true);
    try {
      final raw = _property.displayVideoUrl!.trim();
      final url = _resolveVideoPlayableUrl(raw);
      if (!ListingMediaUrls.isPlayableHttpUrl(url)) return;

      await PropertyVideoSheet.open(
        context,
        isAr: widget.isAr,
        title: _property.title,
        videoUrl: url,
      );
    } finally {
      if (mounted) {
        setState(() => _openingVideo = false);
      }
    }
  }

  Future<void> _openVirtualTourOverlay() async {
    final inApp = InAppTour.fromGuidance(_property.listingGuidance);
    final tours = [
      if (inApp != null && inApp.isNotEmpty) inApp,
      ..._property.photographerTours,
    ];
    if (tours.isNotEmpty && mounted) {
      var selected = tours.first;
      if (tours.length > 1) {
        final index = await showAppDialog<int>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(widget.isAr ? 'اختر الجولة' : 'Choose a tour'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < tours.length; i++)
                  ListTile(
                    leading: Icon(
                      i == 0 && inApp != null
                          ? Icons.explore_outlined
                          : Icons.photo_camera_outlined,
                    ),
                    title: Text(
                      i == 0 && inApp != null
                          ? (widget.isAr ? 'جولة الإعلان' : 'Listing tour')
                          : (widget.isAr
                              ? 'جولة المصور ${i + 1}'
                              : 'Photographer tour ${i + 1}'),
                    ),
                    onTap: () => Navigator.pop(ctx, i),
                  ),
              ],
            ),
          ),
        );
        if (index == null || !mounted) return;
        selected = tours[index];
      }
      await openInAppTourViewer(
        context: context,
        tour: selected,
        isAr: widget.isAr,
        photographerCreditForMedia: _property.photographerAttributionForMedia,
      );
      return;
    }
    final url = (_property.virtualTourUrl ?? '').trim();
    if (!ListingMediaUrls.isPlayableHttpUrl(url) || !mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: widget.isAr ? 'إغلاق' : 'Close',
      barrierColor: Colors.black.withValues(alpha: 0.78),
      useRootNavigator: true,
      pageBuilder: (ctx, _, __) {
        return Material(
          color: Colors.black,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ShortsTourPane(
                    url: url,
                    isAr: widget.isAr,
                    active: true,
                  ),
                ),
                PositionedDirectional(
                  top: 4,
                  start: 4,
                  child: AppPageCloseButton(
                    isArabic: widget.isAr,
                    color: Colors.white,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _rateDeliveredPhotographer() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final shots = await PhotographerService(Supabase.instance.client)
          .myShootsAsRequester();
      final mine = shots.where(
        (s) => s.propertyId == _property.id && s.status == 'delivered',
      );
      if (mine.isEmpty) {
        if (!mounted) return;
        AppNotice.offer(context, 
          SnackBar(
            content: Text(
              widget.isAr
                  ? 'لا توجد جلسة تصوير مسلَّمة لهذا الإعلان.'
                  : 'No delivered shoot for this listing.',
            ),
          ),
        );
        return;
      }
      var stars = 5;
      final comment = TextEditingController();
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setLocal) {
              return AlertDialog(
                title: Text(
                  widget.isAr ? 'تقييم المصور' : 'Rate photographer',
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 1; i <= 5; i++)
                          IconButton(
                            onPressed: () => setLocal(() => stars = i),
                            icon: Icon(
                              i <= stars ? Icons.star : Icons.star_border,
                              color: const Color(0xFFDFB230),
                            ),
                          ),
                      ],
                    ),
                    AqarTextField(
                      controller: comment,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: widget.isAr ? 'تعليق' : 'Comment',
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(l10n.photographerDialogCancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(l10n.photographerDialogSave),
                  ),
                ],
              );
            },
          );
        },
      );
      if (ok != true) return;
      await PhotographerService(Supabase.instance.client).rate(
        requestId: mine.first.id,
        stars: stars,
        comment: comment.text.trim(),
      );
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(
          content: Text(widget.isAr ? 'تم حفظ التقييم' : 'Rating saved'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppNotice.offer(context, 
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  /// شريط ذكي يظهر فقط ما دام طلب التصوير قائماً، ويختفي تلقائياً بعد التسليم.
  Widget _buildPhotographerStatusStrip() {
    if (!_property.needsPhotographerShoot) return const SizedBox.shrink();
    final st = _property.photoShootStatus;
    final text = switch (st) {
      'open' => widget.isAr
          ? 'يحتاج مصوّراً — بانتظار عروض المصوّرين، وستُضاف الصور بعد الاتفاق'
          : 'Needs a photographer — awaiting offers; media will be added after agreement',
      'pending' => widget.isAr
          ? 'بانتظار ردّ المصوّر على طلب التصوير'
          : 'Waiting for the photographer to respond',
      'pending_review' => widget.isAr
          ? 'وصلت وسائط جديدة وبانتظار اعتماد الناشر'
          : 'New media delivered, awaiting publisher approval',
      _ => widget.isAr
          ? 'جاري التصوير — ستظهر الصور والفيديو هنا قريباً'
          : 'Shoot in progress — photos and video will appear here soon',
    };
    return Container(
      width: double.infinity,
      color: const Color(0xFF0F766E).withValues(alpha: 0.10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(
            Icons.photo_camera_outlined,
            size: 20,
            color: Color(0xFF0F766E),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                color: Color(0xFF0F766E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnerManageCard() {
    final cs = Theme.of(context).colorScheme;
    final busy = _runningOwnerAction || _loadingDeleteMeta;
    final canOwnerEditBody =
        ListingEditPermissions.ownerMayEditListingBody(_property);

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.manage_accounts_outlined,
                color: Color(0xFF0F766E),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.isAr ? 'إدارة الإعلان' : 'Manage listing',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_deleteRequested) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _deleteApproved
                        ? (widget.isAr
                            ? 'تمت الموافقة على طلب الحذف'
                            : 'Deletion request approved')
                        : (widget.isAr
                            ? 'طلب الحذف قيد مراجعة الإدارة'
                            : 'Deletion request is under admin review'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (_deleteRequestedAt != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.isAr
                          ? 'تاريخ الطلب: ${_fmtDateTime(_deleteRequestedAt!)}'
                          : 'Requested at: ${_fmtDateTime(_deleteRequestedAt!)}',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if ((_deleteRequestReason ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.isAr
                          ? 'سبب الحذف: $_deleteRequestReason'
                          : 'Deletion reason: $_deleteRequestReason',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (!_deleteApproved) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.isAr
                          ? 'لن يتم حذف الإعلان إلا بعد موافقة الإدارة.'
                          : 'The listing will not be deleted until admin approval.',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (!canOwnerEditBody) ...[
            Text(
              widget.isAr
                  ? 'التعديل متاح حتى قبل مرحلة إصدار التصاريح، وبحد أقصى 3 تعديلات حسب النظام.'
                  : 'Editing is allowed until the permit stage, with up to 3 edits per policy.',
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed:
                      busy || !canOwnerEditBody ? null : _handleEditProperty,
                  icon: busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: AppLogoLoading(compact: true, size: 20),
                        )
                      : const Icon(Icons.edit_outlined),
                  label: Text(widget.isAr ? 'تعديل' : 'Edit'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed:
                      busy || _deleteRequested ? null : _handleDeleteRequest,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(
                    _deleteRequested
                        ? (widget.isAr ? 'تم إرسال الطلب' : 'Request sent')
                        : (widget.isAr ? 'طلب حذف' : 'Request delete'),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: cs.error,
                    side: BorderSide(color: cs.error.withValues(alpha: 0.45)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: busy
                ? null
                : () async {
                    final loc = PropertyListingDisplay.addressLine(
                      _property,
                      isAr: widget.isAr,
                      separator: ' · ',
                    );
                    await Navigator.of(context).push<Object?>(
                      MaterialPageRoute<Object?>(
                        builder: (_) => PhotoShootBookPage(
                          lang: widget.isAr ? 'ar' : 'en',
                          propertyId: _property.id,
                          locationText: loc,
                          latitude: _property.latitude,
                          longitude: _property.longitude,
                        ),
                      ),
                    );
                  },
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(
              _property.needsPhotographerShoot
                  ? (widget.isAr
                      ? 'طلب التصوير قائم — بانتظار الطرفين'
                      : 'Shoot request is open — waiting on both sides')
                  : (widget.isAr
                      ? 'طلب تصوير عقاري (سعر ثم موافقة المصور)'
                      : 'Request a property shoot (quote then photographer accept)'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarketerRegaAlignCard() {
    final cs = Theme.of(context).colorScheme;
    final busy = _runningOwnerAction;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.gavel_outlined, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.isAr ? 'مطابقة بيانات الهيئة' : 'Align with REGA data',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            widget.isAr
                ? 'بعد إصدار التصريح وقبل النشر يمكنك تعديل الحقول لتتوافق مع بيانات الهيئة العامة للعقار.'
                : 'After the permit is issued and before publish, you may adjust fields to match REGA.',
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : _handleMarketerRegaAlignEdit,
            icon: busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: AppLogoLoading(compact: true, size: 20),
                  )
                : Icon(appGlyph(Icons.edit_note_outlined)),
            label: Text(widget.isAr ? 'تعديل للمطابقة' : 'Edit to align'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// قسم الدلائلية من `listing_guidance` (عناصر label/value بالعربية أو الإنجليزية).
  List<Widget> _buildListingGuidanceSection(ColorScheme cs) {
    final g = _property.listingGuidance;
    if (g == null || g.isEmpty) return const [];
    final raw = g['items'];
    if (raw is! List || raw.isEmpty) return const [];

    final children = <Widget>[
      const SizedBox(height: 8),
      _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.explore_outlined, size: 22, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  widget.isAr ? 'دلائلية العقار' : 'Property guidance',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: cs.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...raw.map<Widget>((e) {
              if (e is! Map) return const SizedBox.shrink();
              final m = Map<String, dynamic>.from(e);
              final label = widget.isAr
                  ? (m['label_ar'] ?? m['label'] ?? '').toString().trim()
                  : (m['label_en'] ?? m['label'] ?? '').toString().trim();
              final value = widget.isAr
                  ? (m['value_ar'] ?? m['value'] ?? '').toString().trim()
                  : (m['value_en'] ?? m['value'] ?? '').toString().trim();
              if (label.isEmpty && value.isEmpty) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (label.isNotEmpty)
                      Text(
                        label,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: cs.primary,
                          fontSize: 13,
                        ),
                      ),
                    if (value.isNotEmpty) ...[
                      if (label.isNotEmpty) const SizedBox(height: 4),
                      Text(
                        value,
                        style: TextStyle(
                          height: 1.35,
                          color: cs.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    ];
    return children;
  }

  Widget _buildGallery() {
    final cs = Theme.of(context).colorScheme;
    final imgs = _galleryUrls;
    final hasVideo = _hasVideo;
    final videoFirst = _videoAsGalleryLead;
    final videoIndex = videoFirst ? 0 : imgs.length;
    final tourIndex = imgs.length + (hasVideo ? 1 : 0);
    final total = imgs.length + (hasVideo ? 1 : 0) + (_hasVirtualTour ? 1 : 0);

    bool isVideoSlide(int index) => hasVideo && index == videoIndex;
    bool isTourSlide(int index) => _hasVirtualTour && index == tourIndex;

    int imageIndexForSlide(int index) =>
        hasVideo && index > videoIndex ? index - 1 : index;

    Widget tourThumbnail() => SizedBox(
          width: 72,
          height: 56,
          child: Tooltip(
            message: widget.isAr ? 'فتح الجولة' : 'Open tour',
            child: Material(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _page.animateToPage(
                  tourIndex,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.threed_rotation_outlined,
                        size: 21, color: cs.primary),
                    Text(
                      widget.isAr ? 'جولة' : 'Tour',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    if (total == 0) {
      if (_hasVirtualTour) {
        return Align(
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920, maxHeight: 420),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Material(
                color: cs.surfaceContainerHighest,
                child: InkWell(
                  onTap: () => unawaited(_openVirtualTourOverlay()),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.threed_rotation_outlined,
                            size: 52, color: cs.primary),
                        const SizedBox(height: 8),
                        Text(widget.isAr ? 'فتح الجولة' : 'Open tour'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return Align(
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920, maxHeight: 360),
          child: ColoredBox(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            child: const AspectRatio(
              aspectRatio: 16 / 9,
              child: BrandingLogoImage(
                fillFrame: true,
                errorIcon: Icons.image_not_supported_outlined,
              ),
            ),
          ),
        ),
      );
    }

    // صورة فقط: استخدم معرض الصور مع الأسهم والتكبير.
    if (!hasVideo) {
      final idShort = _property.id.trim();
      final wmTrace =
          idShort.length <= 8 ? idShort : idShort.substring(idShort.length - 8);
      return Align(
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920, maxHeight: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListingMediaGallery(
                key: ValueKey<String>('property-gallery-${_property.id}'),
                imageUrls: imgs,
                isAr: widget.isAr,
                aspectRatio: 16 / 9,
                maxHeight: 420,
                borderRadius: 0,
                initialIndex: 0,
                mediaOwnerKey: _property.id,
                tourUrl: _property.virtualTourUrl,
                onOpenTour: _hasVirtualTour
                    ? () => unawaited(_openVirtualTourOverlay())
                    : null,
                watermarkBuilder: (context, index) {
                  final source = index < imgs.length ? imgs[index] : '';
                  final isPhotographerMedia =
                      _property.isPhotographerMediaPath(source);
                  return ListingWatermarkOverlay(
                    traceId: wmTrace,
                    isAr: widget.isAr,
                    headline: isPhotographerMedia
                        ? (widget.isAr
                            ? 'حقوق الصورة: ${_property.photographerAttributionForMedia(source)}'
                            : 'Photo credit: ${_property.photographerAttributionForMedia(source)}')
                        : null,
                  );
                },
              ),
            ],
          ),
        ),
      );
    }

    final safeIndex = _imgIndex >= total ? 0 : _imgIndex;
    if (safeIndex != _imgIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _imgIndex = safeIndex);
      });
    }

    final idShort = _property.id.trim();
    final wmTrace =
        idShort.length <= 8 ? idShort : idShort.substring(idShort.length - 8);
    final activeMediaSource = isVideoSlide(safeIndex)
        ? (_property.displayVideoUrl ?? '')
        : isTourSlide(safeIndex)
            ? ''
            : imgs[imageIndexForSlide(safeIndex)];
    final activeMediaIsPhotographerOwned =
        _property.isPhotographerMediaPath(activeMediaSource);

    void go(int delta) {
      if (total <= 1) return;
      final next = (_imgIndex + delta).clamp(0, total - 1);
      _page.animateToPage(
        next,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }

    final frame = Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920, maxHeight: 420),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _page,
                  itemCount: total,
                  onPageChanged: (i) => setState(() => _imgIndex = i),
                  itemBuilder: (_, i) {
                    if (isTourSlide(i)) {
                      return Material(
                        color: cs.surfaceContainerHighest,
                        child: InkWell(
                          onTap: () => unawaited(_openVirtualTourOverlay()),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.threed_rotation_outlined,
                                    size: 52, color: cs.primary),
                                const SizedBox(height: 8),
                                Text(widget.isAr ? 'فتح الجولة' : 'Open tour'),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    if (isVideoSlide(i)) {
                      final raw = _property.displayVideoUrl!.trim();
                      final url = _resolveVideoPlayableUrl(raw);
                      return ClipRect(
                        child: InlinePropertyVideoPlayer(
                          videoUrl: url,
                          isAr: widget.isAr,
                        ),
                      );
                    }
                    final imgIndex = imageIndexForSlide(i);
                    final imageUrl = imgs[imgIndex];
                    return GestureDetector(
                      onTap: () {
                        // فتح معرض الصور فقط (تخطي شريحة الفيديو).
                        showAppDialog<void>(
                          context: context,
                          barrierColor: Colors.black.withValues(alpha: 0.92),
                          builder: (_) => ListingImageLightbox(
                            urls: imgs,
                            initialIndex: imgIndex.clamp(0, imgs.length - 1),
                            isAr: widget.isAr,
                          ),
                        );
                      },
                      child: CrystalListingMedia(
                        url: imageUrl,
                        fit: BoxFit.cover,
                        error: ColoredBox(
                          color:
                              cs.surfaceContainerHighest.withValues(alpha: 0.6),
                          child: const Center(
                            child: BrandingLogoImage(
                              fit: BoxFit.contain,
                              errorIcon: Icons.broken_image_outlined,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (!isTourSlide(safeIndex))
                  ListingWatermarkOverlay(
                    traceId: wmTrace,
                    isAr: widget.isAr,
                    headline: activeMediaIsPhotographerOwned
                        ? (widget.isAr
                            ? 'حقوق الصورة: ${_property.photographerAttributionForMedia(activeMediaSource)}'
                            : 'Photo credit: ${_property.photographerAttributionForMedia(activeMediaSource)}')
                        : null,
                  ),
                PositionedDirectional(
                  top: 10,
                  start: 10,
                  child: _Pill(
                    text: '${safeIndex + 1} / $total',
                    icon: isTourSlide(safeIndex)
                        ? Icons.threed_rotation_outlined
                        : isVideoSlide(safeIndex)
                            ? Icons.videocam_outlined
                            : Icons.photo_library_outlined,
                  ),
                ),
                if (total > 1) ...[
                  Positioned(
                    left: 6,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Material(
                        color: Colors.black54,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => go(-1),
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Icon(Icons.chevron_left_rounded,
                                color: Colors.white, size: 26),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Material(
                        color: Colors.black54,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => go(1),
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Icon(Icons.chevron_right_rounded,
                                color: Colors.white, size: 26),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: frame,
          ),
          if (total > 1 || _hasVirtualTour) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (var index = 0; index < total; index++)
                    if (isVideoSlide(index))
                      GestureDetector(
                        onTap: () => _page.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        ),
                        child: Container(
                          width: 72,
                          margin: const EdgeInsetsDirectional.only(end: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              width: index == _imgIndex ? 2.2 : 1,
                              color: index == _imgIndex
                                  ? const Color(0xFF0F766E)
                                  : cs.outlineVariant.withValues(alpha: 0.75),
                            ),
                            color: Colors.black87,
                          ),
                          child: Icon(appGlyph(Icons.play_arrow_rounded),
                              color: Colors.white, size: 28),
                        ),
                      )
                    else if (isTourSlide(index))
                      tourThumbnail()
                    else
                      Builder(
                        builder: (_) {
                          final imageIndex = imageIndexForSlide(index);
                          final selected = index == _imgIndex;
                          return GestureDetector(
                            onTap: () => _page.animateToPage(
                              index,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            ),
                            child: Container(
                              width: 72,
                              margin: const EdgeInsetsDirectional.only(end: 8),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  width: selected ? 2.2 : 1,
                                  color: selected
                                      ? const Color(0xFF0F766E)
                                      : cs.outlineVariant
                                          .withValues(alpha: 0.75),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: CachedNetworkImage(
                                imageUrl: imgs[imageIndex],
                                fit: BoxFit.cover,
                                memCacheWidth: 220,
                                memCacheHeight: 160,
                                errorWidget: (_, __, ___) => ColoredBox(
                                  color: cs.surfaceContainerHighest,
                                  child: Icon(
                                    Icons.image_not_supported_outlined,
                                    size: 16,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openFocusedPropertyMap() async {
    final la = lat ?? _property.latitude;
    final lo = lng ?? _property.longitude;
    if (la == null || lo == null) return;
    final focused = _property.copyWith(latitude: la, longitude: lo);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PropertyMapDiscoveryPage(
          isAr: widget.isAr,
          properties: <Property>[focused],
          focusProperty: focused,
        ),
      ),
    );
  }

  Future<void> _openExternalPropertyMap() async {
    final la = lat ?? _property.latitude;
    final lo = lng ?? _property.longitude;
    if (la == null || lo == null) return;
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$la,$lo',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildCoordsCard() {
    final cs = Theme.of(context).colorScheme;

    if (_loadingCoords) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: AppLogoLoading(compact: true, size: 40),
        ),
      );
    }

    if (lat == null || lng == null) {
      return Text(
        widget.isAr ? 'لا توجد إحداثيات' : 'No coordinates',
        style: TextStyle(color: cs.onSurfaceVariant),
      );
    }

    final lat0 = lat!;
    final lng0 = lng!;
    final staticUrl = staticMapUrlForPosition(lat: lat0, lng: lng0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: _openFocusedPropertyMap,
          borderRadius: BorderRadius.circular(16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              alignment: Alignment.center,
              children: [
                CachedNetworkImage(
                  imageUrl: staticUrl,
                  height: 210,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  memCacheWidth: kIsWeb ? 900 : 1200,
                  memCacheHeight: kIsWeb ? 420 : 560,
                  errorWidget: (_, __, ___) => Container(
                    height: 210,
                    color: cs.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.map_outlined, color: cs.primary, size: 34),
                        const SizedBox(height: 8),
                        Text(
                          widget.isAr
                              ? 'تعذر تحميل صورة الخريطة'
                              : 'Could not load map preview',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.10),
                          Colors.black.withValues(alpha: 0.36),
                        ],
                      ),
                    ),
                  ),
                ),
                const Icon(
                  Icons.location_pin,
                  size: 48,
                  color: AqarBrandColors.primary,
                ),
                PositionedDirectional(
                  start: 12,
                  top: 12,
                  end: 88,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AqarBrandColors.primary,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AqarBrandColors.gold.withValues(alpha: 0.7),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppMoneyLine(
                            amount: _property.price.toDouble(),
                            currencyCode: _currencyCode,
                            isAr: widget.isAr,
                            maxFractionDigits: 0,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                            symbolColor: Colors.white,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            PropertyListingDisplay.detailsHeadline(
                              _property,
                              widget.isAr,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.95),
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                          if (PropertyListingDisplay.addressLine(
                            _property,
                            isAr: widget.isAr,
                          ).trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              PropertyListingDisplay.addressLine(
                                _property,
                                isAr: widget.isAr,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.82),
                                fontWeight: FontWeight.w600,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  end: 12,
                  bottom: 12,
                  child: FilledButton.tonalIcon(
                    onPressed: _openFocusedPropertyMap,
                    icon: const Icon(Icons.zoom_out_map_outlined, size: 18),
                    label: Text(widget.isAr ? 'تكبير الموقع' : 'Zoom'),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            widget.isAr
                ? 'اضغط الخريطة لفتح الموقع مع وصف الدبوس على الخريطة'
                : 'Tap the map to open the location with a rich pin description',
            style: TextStyle(
              fontSize: 10,
              color: cs.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MonoBox(
                label: 'Lat',
                value: lat!.toStringAsFixed(6),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MonoBox(
                label: 'Lng',
                value: lng!.toStringAsFixed(6),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _openExternalPropertyMap,
          icon: const Icon(Icons.near_me_outlined),
          label: Text(
            widget.isAr ? 'فتح في خرائط Google' : 'Open in Google Maps',
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _copyToClipboard(
            '${lat!.toStringAsFixed(6)}, ${lng!.toStringAsFixed(6)}',
            successMessage:
                widget.isAr ? 'تم نسخ الإحداثيات' : 'Coordinates copied',
          ),
          icon: const Icon(Icons.copy_outlined),
          label: Text(
            widget.isAr ? 'نسخ الإحداثيات' : 'Copy coordinates',
          ),
        ),
      ],
    );
  }

  Future<void> _hydrateSpecDetails() async {
    final id = _property.id.trim();
    if (id.isEmpty) return;
    try {
      final row = await _sb
          .from('properties')
          .select('extra_details, listing_guidance')
          .eq('id', id)
          .maybeSingle();
      if (!mounted || row == null) return;
      final g = Map<String, dynamic>.from(_property.listingGuidance ?? {});
      final fresh = row['listing_guidance'];
      if (fresh is Map) {
        g.addAll(Map<String, dynamic>.from(fresh));
      }
      final extra = row['extra_details'];
      if (extra is Map && extra.isNotEmpty) {
        g['extra_details'] = Map<String, dynamic>.from(extra);
      }
      setState(() => _property = _property.copyWith(listingGuidance: g));
    } catch (_) {}
  }

  List<Widget> _enteredListingFacts() {
    final isAr = widget.isAr;
    final p = _property;
    final g = p.listingGuidance ?? const <String, dynamic>{};
    final rows = <Widget>[];

    void row(IconData icon, String title, String? raw) {
      final value = (raw ?? '').trim();
      if (value.isEmpty || value == '—' || value == '-') return;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 10));
      rows.add(_InfoRow(icon: icon, title: title, value: value));
    }

    String pick(dynamic v) => (v ?? '').toString().trim();

    row(
      Icons.schedule_outlined,
      isAr ? 'تاريخ إنشاء الإعلان' : 'Listing created',
      _fmtDateTime(p.createdAt),
    );
    row(Icons.map_outlined, isAr ? 'المنطقة' : 'Region', p.region);
    row(
      Icons.account_balance_outlined,
      isAr ? 'المحافظة' : 'Governorate',
      p.province,
    );
    row(
      Icons.location_city_outlined,
      isAr ? 'المدينة' : 'City',
      PropertyListingDisplay.mainCityLabel(p),
    );
    row(Icons.place_outlined, isAr ? 'الحي' : 'District', p.location);

    if (p.area > 0) {
      row(
        Icons.square_foot_outlined,
        isAr ? 'المساحة' : 'Area',
        isAr
            ? '${p.area.toStringAsFixed(0)} م²'
            : '${p.area.toStringAsFixed(0)} m²',
      );
    }
    if (p.bedrooms != null && p.bedrooms! > 0) {
      row(Icons.bed_outlined, isAr ? 'عدد الغرف' : 'Bedrooms', '${p.bedrooms}');
    }
    if (p.bathrooms != null && p.bathrooms! > 0) {
      row(
        Icons.bathtub_outlined,
        isAr ? 'دورات المياه' : 'Bathrooms',
        '${p.bathrooms}',
      );
    }
    if (p.parkingSpots != null && p.parkingSpots! > 0) {
      row(
        Icons.local_parking_outlined,
        isAr ? 'عدد المواقف' : 'Parking spaces',
        '${p.parkingSpots}',
      );
    }
    if (p.floor != null) {
      row(Icons.layers_outlined, isAr ? 'الدور' : 'Floor', '${p.floor}');
    }
    if (p.totalFloors != null && p.totalFloors! > 0) {
      row(
        Icons.domain_outlined,
        isAr ? 'عدد الأدوار' : 'Floors',
        '${p.totalFloors}',
      );
    }
    final built = p.yearBuilt;
    if (built != null && built >= 1900 && built <= DateTime.now().year + 1) {
      row(Icons.event_outlined, isAr ? 'سنة البناء' : 'Year built', '$built');
      final ageYears = DateTime.now().year - built;
      row(
        Icons.hourglass_bottom_outlined,
        isAr ? 'عمر المبنى' : 'Building age',
        ageYears <= 0
            ? (isAr ? 'هذا العام' : 'This year')
            : (isAr ? '$ageYears سنة' : '$ageYears years'),
      );
    }

    if (p.furnished != null) {
      row(
        Icons.chair_outlined,
        isAr ? 'الأثاث' : 'Furnishing',
        p.furnished!
            ? (isAr ? 'مفروش' : 'Furnished')
            : (isAr ? 'غير مفروش' : 'Unfurnished'),
      );
    }
    final deal = g['deal_style'];
    final age = pick(
      g['property_age_bucket'] ??
          (deal is Map ? deal['property_age_bucket'] : null),
    );
    final ageLabel = switch (age) {
      'new' => isAr ? 'جديد' : 'New',
      'used' => isAr ? 'غير جديد' : 'Not new',
      'under_construction' => isAr ? 'تحت الإنشاء' : 'Under construction',
      '1_5' => isAr ? 'من سنة إلى 5 سنوات' : '1 to 5 years',
      '6_10' => isAr ? 'من 6 إلى 10 سنوات' : '6 to 10 years',
      '11_20' => isAr ? 'من 11 إلى 20 سنة' : '11 to 20 years',
      '20_plus' => isAr ? 'أكثر من 20 سنة' : 'More than 20 years',
      _ => age,
    };
    row(Icons.auto_awesome_outlined, isAr ? 'عمر العقار' : 'Property age', ageLabel);

    final bounds = g['parcel_boundaries'];
    if (bounds is Map) {
      final parts = <String>[];
      void side(String key, String ar, String en) {
        final v = pick(bounds[key]);
        if (v.isNotEmpty) parts.add(isAr ? '$ar: $v' : '$en: $v');
      }
      side('north', 'شمال', 'North');
      side('south', 'جنوب', 'South');
      side('east', 'شرق', 'East');
      side('west', 'غرب', 'West');
      if (parts.isNotEmpty) {
        row(
          Icons.crop_square_outlined,
          isAr ? 'حدود القطعة' : 'Plot boundaries',
          parts.join(isAr ? ' · ' : ' · '),
        );
      }
    }

    final address = g['national_address'];
    if (address is Map) {
      final bits = <String>[
        pick(address['short_address']),
        pick(address['building_number']).isEmpty
            ? ''
            : (isAr
                ? 'مبنى ${pick(address['building_number'])}'
                : 'Bldg ${pick(address['building_number'])}'),
        pick(address['postal_code']).isEmpty
            ? ''
            : (isAr
                ? 'بريد ${pick(address['postal_code'])}'
                : 'Postal ${pick(address['postal_code'])}'),
        pick(address['additional_number']).isEmpty
            ? ''
            : (isAr
                ? 'إضافي ${pick(address['additional_number'])}'
                : 'Extra ${pick(address['additional_number'])}'),
      ].where((s) => s.isNotEmpty).toList();
      row(
        Icons.pin_drop_outlined,
        isAr ? 'العنوان الوطني' : 'National address',
        bits.join(isAr ? ' · ' : ' · '),
      );
    }

    final notes = pick(g['extended_usage_notes']);
    row(Icons.notes_outlined, isAr ? 'ملاحظات الاستخدام' : 'Use notes', notes);

    final extra = g['extra_details'];
    if (extra is Map) {
      _appendExtraDetails(row, Map<String, dynamic>.from(extra), isAr);
    }
    _appendDealFacts(row, g, isAr);
    return rows;
  }

  void _appendExtraDetails(
    void Function(IconData icon, String title, String? raw) row,
    Map<String, dynamic> extra,
    bool isAr,
  ) {
    String text(dynamic v) {
      if (v == null || v == false) return '';
      if (v == true) return isAr ? 'نعم' : 'Yes';
      if (v is List) {
        return v
            .map((e) => '$e'.trim())
            .where((e) => e.isNotEmpty && e != '0')
            .map((e) => isAr ? '$e م' : '$e m')
            .join(isAr ? ' · ' : ' · ');
      }
      final s = '$v'.trim();
      if (s.isEmpty || s == '0' || s == 'null' || s == 'false') return '';
      return s;
    }

    void one(String key, IconData icon, String ar, String en) {
      row(icon, isAr ? ar : en, text(extra[key]));
    }

    one('living_rooms', Icons.weekend_outlined, 'غرف المعيشة', 'Living rooms');
    one('kitchens', Icons.kitchen_outlined, 'المطابخ', 'Kitchens');
    one('majlis_count', Icons.chair_alt_outlined, 'المجالس', 'Majlis');
    one('annex_count', Icons.home_outlined, 'الملحقات', 'Annexes');
    one('units_count', Icons.apartment_outlined, 'عدد الوحدات', 'Units');
    one('floors_count', Icons.domain_outlined, 'عدد الأدوار', 'Floors');
    one('street_count', Icons.signpost_outlined, 'عدد الشوارع', 'Streets');
    one('street_widths', Icons.straighten_outlined, 'عرض الشوارع', 'Street widths');
    one('facade', Icons.explore_outlined, 'الواجهة', 'Facade');
    one('land_use', Icons.landscape_outlined, 'استخدام الأرض', 'Land use');
    one('plan_number', Icons.tag_outlined, 'رقم المخطط', 'Plan number');
    one('parcel_number', Icons.pin_outlined, 'رقم القطعة', 'Parcel number');
    one('plot_area', Icons.square_foot_outlined, 'مساحة الأرض', 'Plot area');
    one('project_type', Icons.domain_add_outlined, 'نوع المشروع', 'Project type');
    one('is_corner', Icons.turn_right_outlined, 'قطعة زاوية', 'Corner plot');
    one('has_pool', Icons.pool_outlined, 'مسبح', 'Pool');
    one('has_garden', Icons.yard_outlined, 'حديقة', 'Garden');
    one('has_courtyard', Icons.deck_outlined, 'فناء', 'Courtyard');
    one('has_elevator', Icons.elevator_outlined, 'مصعد', 'Elevator');
    one('independent_entrance', Icons.door_front_door_outlined, 'مدخل مستقل', 'Private entrance');
    one('has_central_ac', Icons.ac_unit_outlined, 'تكييف مركزي', 'Central A/C');
    one('has_split_ac', Icons.air_outlined, 'تكييف سبليت', 'Split A/C');
    one('car_entrance', Icons.garage_outlined, 'مدخل سيارة', 'Car entrance');
    one('internal_stair', Icons.stairs_outlined, 'درج داخلي', 'Internal stair');
    one('separate_apartment', Icons.meeting_room_outlined, 'شقة مستقلة', 'Separate apartment');
    one('has_driver_room', Icons.person_outline, 'غرفة سائق', 'Driver room');
    one('has_maid_room', Icons.person_outline, 'غرفة خادمة', 'Maid room');
    one('has_storage_room', Icons.inventory_2_outlined, 'مستودع داخلي', 'Storage room');
    one('has_loading_dock', Icons.local_shipping_outlined, 'رصيف تحميل', 'Loading dock');
    one('has_crane', Icons.precision_manufacturing_outlined, 'رافعة', 'Crane');
  }

  void _appendDealFacts(
    void Function(IconData icon, String title, String? raw) row,
    Map<String, dynamic> g,
    bool isAr,
  ) {
    String pick(dynamic v) => (v ?? '').toString().trim();
    final deal = g['deal_style'];
    if (deal is Map && deal['location_is_approximate'] == true) {
      row(
        Icons.my_location_outlined,
        isAr ? 'دقة الموقع' : 'Location precision',
        isAr ? 'موقع تقريبي' : 'Approximate location',
      );
    }
    if (deal is Map && deal['no_legal_obstacles'] == true) {
      row(
        Icons.gavel_outlined,
        isAr ? 'الوضع النظامي' : 'Legal status',
        isAr ? 'لا توجد عوائق قانونية' : 'No legal obstacles',
      );
    }
    final obligations = g['property_obligations'];
    if (obligations is Map && obligations['has_obligations'] == true) {
      final detail = pick(obligations['detail']);
      row(
        Icons.report_outlined,
        isAr ? 'الالتزامات' : 'Obligations',
        detail.isEmpty ? (isAr ? 'يوجد التزام' : 'Has an obligation') : detail,
      );
    }
    final rent = pick(g['rent_term']);
    if (rent.isNotEmpty) {
      final count = switch (rent) {
        'daily' => pick(g['rent_days']),
        'weekly' => pick(g['rent_weeks']),
        'monthly' => pick(g['rent_months']),
        'yearly' => pick(g['rent_years']),
        _ => '',
      };
      final label = switch (rent) {
        'daily' => isAr ? 'إيجار يومي' : 'Daily rent',
        'weekly' => isAr ? 'إيجار أسبوعي' : 'Weekly rent',
        'monthly' => isAr ? 'إيجار شهري' : 'Monthly rent',
        'yearly' => isAr ? 'إيجار سنوي' : 'Yearly rent',
        _ => rent,
      };
      row(
        Icons.calendar_month_outlined,
        isAr ? 'مدة الإيجار' : 'Rent term',
        count.isEmpty ? label : '$label · $count',
      );
    }
    final ejar = g['ejar'];
    if (ejar is Map) {
      final bits = <String>[
        pick(ejar['contract_no']).isEmpty
            ? ''
            : (isAr
                ? 'عقد ${pick(ejar['contract_no'])}'
                : 'Contract ${pick(ejar['contract_no'])}'),
        pick(ejar['unit_number']).isEmpty
            ? ''
            : (isAr
                ? 'وحدة ${pick(ejar['unit_number'])}'
                : 'Unit ${pick(ejar['unit_number'])}'),
        pick(ejar['floor_number']).isEmpty
            ? ''
            : (isAr
                ? 'دور ${pick(ejar['floor_number'])}'
                : 'Floor ${pick(ejar['floor_number'])}'),
      ].where((s) => s.isNotEmpty).join(' · ');
      row(Icons.article_outlined, isAr ? 'عقد إيجار' : 'Ejar contract', bits);
    }
  }

  Widget _buildAmenities() {
    final a = _property.amenities ?? const <String, bool>{};

    final keys = a.keys.where((k) => a[k] == true).toList();
    if (keys.isEmpty) return const SizedBox.shrink();

    String label(String k) {
      switch (k) {
        case 'pool':
          return widget.isAr ? 'مسبح' : 'Pool';
        case 'gym':
          return widget.isAr ? 'نادي' : 'Gym';
        case 'elevator':
          return widget.isAr ? 'مصعد' : 'Elevator';
        case 'security':
          return widget.isAr ? 'أمن' : 'Security';
        case 'garden':
          return widget.isAr ? 'حديقة' : 'Garden';
        case 'balcony':
          return widget.isAr ? 'شرفة' : 'Balcony';
        case 'ac':
          return widget.isAr ? 'مكيف' : 'AC';
        case 'parking':
          return widget.isAr ? 'مواقف' : 'Parking';
        case 'wifi':
          return widget.isAr ? 'واي فاي' : 'Wi-Fi';
        case 'maid_room':
          return widget.isAr ? 'غرفة خادمة' : 'Maid room';
        case 'driver_room':
          return widget.isAr ? 'غرفة سائق' : 'Driver room';
        case 'storage':
          return widget.isAr ? 'مستودع' : 'Storage';
        case 'roof':
          return widget.isAr ? 'سطح' : 'Roof';
        case 'kitchen':
          return widget.isAr ? 'مطبخ' : 'Kitchen';
        case 'majlis':
          return widget.isAr ? 'مجلس' : 'Majlis';
        case 'yard':
          return widget.isAr ? 'حوش' : 'Yard';
        default:
          return k;
      }
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: keys
          .map(
            (k) => _Tag(
              text: label(k),
              color: const Color(0xFF0F766E),
            ),
          )
          .toList(),
    );
  }

  String _typeLabel() {
    final k = _property.listingTypeKey.trim().isNotEmpty
        ? _property.listingTypeKey
        : _property.type.name;
    return PropertyTypeCatalog.label(k, widget.isAr);
  }

  String _fmtDateTime(DateTime dt) {
    return WorkflowDisplayTexts.formatDateTime(dt, widget.isAr);
  }

  bool get _hasEffectiveMapPin {
    final la = lat ?? _property.latitude;
    final lo = lng ?? _property.longitude;
    return la != null && lo != null;
  }

  bool get _shouldShowDeedMapTrustBanner {
    if (!_hasEffectiveMapPin) return false;
    if (_hasDeedInfo) return true;
    return _licenseField('deed_or_benefit_doc_number').isNotEmpty;
  }

  Widget _buildDeedMapTrustBanner(BuildContext context) {
    if (!_shouldShowDeedMapTrustBanner) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cs.secondaryContainer.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.map_outlined, color: cs.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.isAr
                      ? 'تأكد من مطابقة موقع الخريطة لوصف الموقع في الصك أو ترخيص الإعلان قبل المعاينة أو التعاقد.'
                      : 'Verify the map pin matches the location description on the deed or ad license before a visit or contract.',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.35,
                    color: cs.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPublisherHelpSheet() async {
    final cs = Theme.of(context).colorScheme;
    final published = _isPublishedLikeListing;
    final lines = <String>[
      if (published)
        widget.isAr
            ? 'المراسلة داخل التطبيق تكون مع ناشر الإعلان (المسوّق المعتمد). لا يُعرض رقم المالك على الإعلان العلني.'
            : 'In-app chat is with the listing publisher (the licensed marketer). The owner\'s phone is not shown on the public listing.',
      if (published)
        widget.isAr
            ? 'يمكن للمسوّق إشراك المالك في المحادثة إن رغب. تظهر «مراسلة المسوّق» بعد موافقة المالك على صفقتك في «صفقاتي»، ما دام الإعلان غير مباع أو مغلق.'
            : 'The marketer may include the owner in chat. «Message marketer» appears after the owner accepts your deal in My deals, unless the listing is sold or closed.',
      if (!published)
        widget.isAr
            ? 'قبل النشر: يمكن للمسوّقين المعنيين مراسلة المالك من هذه الصفحة. بعد النشر يقتصر التواصل الظاهر للجميع على المسوّق المرخّص.'
            : 'Before publishing, involved marketers can message the owner from this page. After publishing, public-facing contact is through the licensed marketer.',
    ];
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          alignment: Alignment.center,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
          contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          title: Row(
            children: [
              Icon(Icons.info_outline_rounded, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.isAr ? 'عن الناشر والمراسلة' : 'Publisher & chat',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
              AppPageCloseButton(
                tooltip: widget.isAr ? 'إغلاق' : 'Close',
                onPressed: () => Navigator.of(ctx).maybePop(),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < lines.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    Text(
                      lines[i],
                      style: TextStyle(
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).maybePop(),
              child: Text(widget.isAr ? 'حسناً' : 'OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openRegaListingVerify() async {
    final src = _licenseField('rega_source_url').trim();
    final license = _licenseField('rega_ad_license_number').trim();
    Uri? u;
    if (src.isNotEmpty) u = Uri.tryParse(src);
    u ??= Uri.tryParse(
      license.isNotEmpty
          ? 'https://eservicesredp.rega.gov.sa/public/OfficesBroker/ElanDetails/$license'
          : 'https://rega.gov.sa',
    );
    if (u == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => GovernmentInAppWebViewPage(
          uri: u!,
          title: widget.isAr ? 'الهيئة العامة للعقار' : 'REGA',
        ),
      ),
    );
  }

  Widget _detailsActionButton({
    required VoidCallback? onPressed,
    required IconData icon,
    required String label,
    Widget? leading,
    bool filled = false,
    bool tonal = false,
    Color? background,
    Color? foreground,
  }) {
    final Color? labelColor = tonal
        ? null
        : (foreground ?? (filled ? Colors.white : const Color(0xFF0F766E)));
    final Color iconColor = labelColor ?? const Color(0xFF0F766E);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const pad = EdgeInsets.symmetric(horizontal: 12, vertical: 12);
    const min = Size(0, 48);
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        leading ?? Icon(icon, size: 18, color: tonal ? null : iconColor),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            softWrap: true,
            overflow: TextOverflow.fade,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontFamily: 'Cairo',
              height: 1.25,
              fontSize: 13,
              color: labelColor,
            ),
          ),
        ),
      ],
    );
    if (tonal) {
      return FilledButton.tonal(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: min,
          padding: pad,
          shape: shape,
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        child: child,
      );
    }
    if (filled) {
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: min,
          padding: pad,
          backgroundColor: background ?? const Color(0xFF0F766E),
          foregroundColor: labelColor ?? Colors.white,
          shape: shape,
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        child: child,
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: min,
        padding: pad,
        foregroundColor: labelColor ?? const Color(0xFF0F766E),
        side: BorderSide(color: labelColor ?? const Color(0xFF0F766E)),
        shape: shape,
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      child: child,
    );
  }

  Widget _identityField({
    required String label,
    required String value,
    IconData? icon,
  }) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
        color: cs.surfaceContainerHighest.withValues(alpha: 0.28),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 18, color: const Color(0xFF0F766E)),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: cs.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPublisherIdentityCard({
    required ColorScheme cs,
    required bool showOwnerIdentity,
    required String ownerName,
    required String marketerLine,
    required bool publishedLike,
    required bool showQuadToMarketerPrePublish,
    required bool showAdvertiserByLine,
    required String marketerBrandUrl,
  }) {
    final publisherName = marketerLine.isNotEmpty
        ? marketerLine
        : (widget.isAr ? 'مسوّق معتمد' : 'Licensed marketer');
    final hasMap = lat != null || _property.latitude != null;
    final chatBusy = _openingChat
        ? const SizedBox(
            width: 18,
            height: 18,
            child: AppLogoLoading(compact: true, size: 16),
          )
        : null;

    Widget actionsPair(Widget a, Widget b, bool stack) {
      if (stack) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            a,
            const SizedBox(height: 8),
            b,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 8),
          Expanded(child: b),
        ],
      );
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  publishedLike
                      ? _publisherRoleHeading
                      : (widget.isAr ? 'الناشر' : 'Publisher'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: cs.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
              IconButton(
                tooltip: widget.isAr ? 'معلومات' : 'Info',
                visualDensity: VisualDensity.compact,
                onPressed: () => unawaited(_openPublisherHelpSheet()),
                icon: Icon(
                  Icons.info_outline_rounded,
                  color: cs.primary,
                ),
              ),
            ],
          ),
          Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.55)),
          const SizedBox(height: 10),
          if (publishedLike) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor:
                      const Color(0xFF0F766E).withValues(alpha: 0.12),
                  backgroundImage: marketerBrandUrl.isNotEmpty
                      ? NetworkImage(marketerBrandUrl)
                      : null,
                  child: marketerBrandUrl.isEmpty
                      ? const Icon(
                          Icons.apartment_outlined,
                          color: Color(0xFF0F766E),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    publisherName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, c) {
                final stack = c.maxWidth < 520;
                final verifyBtn = _detailsActionButton(
                  onPressed: () => unawaited(_openRegaListingVerify()),
                  icon: Icons.verified_outlined,
                  label: widget.isAr
                      ? 'التحقق من الإعلان في الهيئة'
                      : 'Verify listing on REGA',
                  tonal: true,
                );
                final mapBtn = _detailsActionButton(
                  onPressed: hasMap
                      ? () => unawaited(_openExternalPropertyMap())
                      : null,
                  icon: Icons.map_outlined,
                  label: widget.isAr ? 'الموقع على الخريطة' : 'Open on map',
                );
                return actionsPair(verifyBtn, mapBtn, stack);
              },
            ),
          ],
          if (_showIdentityChatActions) ...[
            const SizedBox(height: 12),
            Divider(
                height: 1, color: cs.outlineVariant.withValues(alpha: 0.55)),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, c) {
                final stack = c.maxWidth < 520 ||
                    (_showMarketerChatButton &&
                        (!_isListingOwner || _ownerOffersCount > 0) &&
                        _canOpenListingOwnerChat);
                final marketerChat = _showMarketerChatButton &&
                        (!_isListingOwner || _ownerOffersCount > 0)
                    ? _detailsActionButton(
                        onPressed: _openingChat
                            ? null
                            : () async {
                                if (!_canOpenMarketerChat) {
                                  _snack(
                                    widget.isAr
                                        ? 'لا يوجد مسوّق مسؤول عن هذا الإعلان للمراسلة بعد.'
                                        : 'No marketer is assigned for chat yet.',
                                    isError: true,
                                  );
                                  return;
                                }
                                await _openChatWithMarketer();
                              },
                        icon: Icons.chat_bubble_outline,
                        label:
                            widget.isAr ? 'مراسلة المسوّق' : 'Message marketer',
                        filled: true,
                        leading: chatBusy,
                      )
                    : null;
                final ownerChat = _canOpenListingOwnerChat
                    ? _detailsActionButton(
                        onPressed:
                            _openingChat ? null : _openChatWithListingOwner,
                        icon: Icons.person_outline,
                        label: widget.isAr ? 'مراسلة المالك' : 'Message owner',
                        leading: chatBusy,
                      )
                    : null;
                if (marketerChat != null && ownerChat != null) {
                  return actionsPair(marketerChat, ownerChat, stack);
                }
                return marketerChat ?? ownerChat ?? const SizedBox.shrink();
              },
            ),
          ],
          if (showOwnerIdentity ||
              showQuadToMarketerPrePublish ||
              (showAdvertiserByLine &&
                  ownerName.trim() != publisherName.trim())) ...[
            const SizedBox(height: 12),
            Divider(
                height: 1, color: cs.outlineVariant.withValues(alpha: 0.55)),
            const SizedBox(height: 12),
            _identityField(
              icon: Icons.person_outline,
              label: showOwnerIdentity
                  ? (widget.isAr
                      ? 'المعلن (أنت) · المالك'
                      : 'Advertiser (you) · Owner')
                  : (widget.isAr ? 'المالك' : 'Owner'),
              value: ownerName,
            ),
          ] else if (!publishedLike && !showQuadToMarketerPrePublish) ...[
            const SizedBox(height: 12),
            Text(
              widget.isAr
                  ? 'بعد اعتماد المسوّق يظهر ناشر الإعلان هنا.'
                  : 'The publishing marketer will appear here once assigned.',
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
          if (publishedLike && !showOwnerIdentity && _isPublishingMarketer) ...[
            const SizedBox(height: 4),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _includeOwnerInChat,
              onChanged: (v) {
                unawaited(_setIncludeOwnerInChat(v));
              },
              title: Text(
                widget.isAr
                    ? 'السماح للمالك بالاطلاع على الصفقة والمحادثة'
                    : 'Let the owner follow the deal and the chat',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
          if (publishedLike &&
              (_property.publishedByMarketerId ?? '').trim().isNotEmpty &&
              (_property.publishedByMarketerId ?? '').trim() !=
                  _property.ownerId &&
              widget.currentUserId == _property.ownerId) ...[
            const SizedBox(height: 4),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _ownerRequestsDealView,
              onChanged: (v) {
                unawaited(_setOwnerRequestsDealView(v));
              },
              title: Text(
                AppLocalizations.of(context)?.ownerRequestDealView ??
                    (widget.isAr
                        ? 'طلب الاطلاع على صفقات هذا الإعلان'
                        : 'Ask to follow this listing’s deals'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final showOwnerIdentity = widget.canManageProperty;
    final publicShown = _property.visibleAdvertiserName;
    final ownerNameRaw = (showOwnerIdentity
            ? (((widget.ownerUsername?.trim().isNotEmpty ?? false)
                        ? widget.ownerUsername
                        : _property.ownerDisplayName)
                    ?.trim() ??
                '')
            : publicShown)
        .trim();
    final ownerName = ownerNameRaw.isNotEmpty
        ? ownerNameRaw
        : (widget.isAr ? 'معلن' : 'Owner');
    final marketerLine = (_marketerPublicLine ?? '').trim();
    final publishedLike = _isPublishedLikeListing;
    final showQuadToMarketerPrePublish =
        widget.showOwnerLegalNameToViewer && !publishedLike;
    final hideOwnerForMarketerHub = !showOwnerIdentity &&
        !widget.showOwnerLegalNameToViewer &&
        (widget.allowMarketingOffer ||
            (widget.marketerHubPhase ?? '').trim().isNotEmpty);
    // لا تُعرض هوية المعلن من السوق إلا إذا اختار الناشر إظهار الاسم.
    final showAdvertiserByLine = !showOwnerIdentity &&
        !hideOwnerForMarketerHub &&
        ownerNameRaw.isNotEmpty &&
        publishedLike &&
        _property.canShowAdvertiserName;
    final marketerBrandUrl =
        (_property.marketerBrandImagePublicUrl ?? '').trim();

    return Directionality(
      textDirection: widget.isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: cs.surface,
        appBar: AppBar(
          // عند الفتح داخل لوحة الداشبورد: الشريط العلوي يعرض X للإغلاق
          // الموحَّد، فنخفي السهم الداخلي. عند الفتح من رابط مباشر يظهر X للرجوع.
          automaticallyImplyLeading: false,
          leading: widget.embedAppBar
              ? null
              : AppPageCloseButton(
                  isArabic: widget.isAr,
                  onPressed:
                      widget.onClose ?? () => SafeOverlayPop.pop(context),
                ),
          title: Text(
            widget.isAr ? 'تفاصيل العقار' : 'Property details',
          ),
          actions: [
            Opacity(
              opacity: _isGuest ? 0.5 : 1,
              child: IconButton(
                tooltip: widget.isAr ? 'مفضلة' : 'Favorite',
                icon: Icon(
                  widget.isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: widget.isFavorite ? cs.primary : cs.onSurface,
                ),
                onPressed: _isGuest
                    ? _snackLoginRequired
                    : () async => widget.onToggleFavorite(),
              ),
            ),
            if (_showVisitorListingPublicMenu)
              ListingPublicActionsMenuButton(
                property: _property,
                colorScheme: cs,
                useAppBarStyle: true,
                homeFeedShowsHiddenOnly: widget.homeFeedShowsHiddenOnly,
                onShare: _openSystemShare,
                onHideFromHome: _offerPublicHomeMutations
                    ? _hideListingFromHomeFeed
                    : null,
                onReport: _offerPublicHomeMutations &&
                        ListingPermissionsHelper.shouldOfferPublicListingReport(
                          _property,
                        )
                    ? _openListingReportSheet
                    : null,
                onRestoreToHome: widget.homeFeedShowsHiddenOnly
                    ? _restoreListingToHomeFeed
                    : null,
                onWithdrawReport: widget.homeFeedShowsHiddenOnly
                    ? _withdrawMyPendingReport
                    : null,
              ),
          ],
        ),
        body: ListView(
          children: [
            _buildGallery(),
            _buildPhotographerStatusStrip(),
            _buildDeedMapTrustBanner(context),
            LayoutBuilder(
              builder: (context, _) {
                final sw = MediaQuery.sizeOf(context).width;
                final mosaic = kIsWeb && sw >= 1040;
                final tileW = ((sw - 32 - 16) / 2).clamp(300.0, 620.0);
                return Padding(
                  padding: EdgeInsets.all(mosaic ? 24 : 16),
                  child: _DetailsFlow(
                    mosaic: mosaic,
                    tileWidth: tileW,
                    children: [
                      if (_isOwnerManager) ...[
                        _buildOwnerManageCard(),
                        const SizedBox(height: 12),
                      ],
                      ..._buildPhotographerReviewCards(),
                      if (_showMarketerRegaEdit) ...[
                        _buildMarketerRegaAlignCard(),
                        const SizedBox(height: 12),
                      ],
                      _Card(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                PropertyListingDisplay.detailsHeadline(
                                  _property,
                                  widget.isAr,
                                ),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width < 400
                                          ? 16
                                          : 18,
                                  fontWeight: FontWeight.w900,
                                  height: 1.35,
                                ),
                              ),
                            ),
                            if (_property.isAuction)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 8,
                                ),
                                child: _Tag(
                                  text: widget.isAr ? 'مزاد' : 'Auction',
                                  color: Colors.orange,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_property.city.trim().isNotEmpty &&
                          _property.listingTypeKey.trim().isNotEmpty)
                        RegaOfficialBenchCard(
                          isAr: widget.isAr,
                          city: _property.city,
                          typeCode: _property.listingTypeKey,
                          isRent: PropertyListingDisplay.purposeFilterKey(
                                _property,
                              ) ==
                              'rent',
                        ),
                      if (_showPropertyViewingRequest)
                        PropertyViewingPanel(
                          key: ValueKey('viewing_${_property.id}'),
                          propertyId: _property.id,
                          ownerId: _property.ownerId,
                          currentUserId: widget.currentUserId,
                          isAr: widget.isAr,
                        ),
                      if (_hasDeedInfo) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                widget.isAr
                                    ? 'بيانات الصك'
                                    : 'Deed information',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (_deedNumberDisplay.isNotEmpty)
                                _InfoRow(
                                  icon: appGlyph(Icons.numbers_outlined),
                                  title:
                                      widget.isAr ? 'رقم الصك' : 'Deed number',
                                  value: _deedNumberDisplay,
                                ),
                              if (_deedDateDisplay.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.calendar_today_outlined,
                                  title:
                                      widget.isAr ? 'تاريخ الصك' : 'Deed date',
                                  value: _deedDateDisplay,
                                ),
                              ],
                              if (_deedIssuerDisplay.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.account_balance_outlined,
                                  title: widget.isAr
                                      ? 'الجهة المصدرة'
                                      : 'Issuing authority',
                                  value: _deedIssuerDisplay,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      ..._buildListingGuidanceSection(cs),
                      const SizedBox(height: 12),
                      _buildPublisherIdentityCard(
                        cs: cs,
                        showOwnerIdentity: showOwnerIdentity,
                        ownerName: ownerName,
                        marketerLine: marketerLine,
                        publishedLike: publishedLike,
                        showQuadToMarketerPrePublish:
                            showQuadToMarketerPrePublish,
                        showAdvertiserByLine: showAdvertiserByLine,
                        marketerBrandUrl: marketerBrandUrl,
                      ),
                      const SizedBox(height: 12),
                      if (_isOwnerManager &&
                          (_hasVideo || _hasVirtualTour)) ...[
                        _Card(
                          child: OutlinedButton.icon(
                            onPressed: _rateDeliveredPhotographer,
                            icon: const Icon(Icons.star_outline),
                            label: Text(
                              widget.isAr
                                  ? 'تقييم المصور'
                                  : 'Rate photographer',
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              widget.isAr ? 'الموقع' : 'Location',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (PropertyListingDisplay.addressLine(
                              _property,
                              isAr: widget.isAr,
                            ).trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _InfoRow(
                                icon: Icons.location_on_outlined,
                                title: widget.isAr ? 'العنوان' : 'Address',
                                value: PropertyListingDisplay.addressLine(
                                  _property,
                                  isAr: widget.isAr,
                                ),
                                copyValue: PropertyListingDisplay.addressLine(
                                  _property,
                                  isAr: widget.isAr,
                                ).trim(),
                                copiedMessage: widget.isAr
                                    ? 'تم نسخ العنوان'
                                    : 'Address copied',
                              ),
                            ],
                            if ((_property.buildingNumber ?? '')
                                .trim()
                                .isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _InfoRow(
                                icon: Icons.home_work_outlined,
                                title:
                                    widget.isAr ? 'رقم المبنى' : 'Building no.',
                                value: _property.buildingNumber!.trim(),
                                copyValue: _property.buildingNumber!.trim(),
                                copiedMessage: widget.isAr
                                    ? 'تم نسخ رقم المبنى'
                                    : 'Building number copied',
                              ),
                            ],
                            if ((_property.addressLine ?? '')
                                .trim()
                                .isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _InfoRow(
                                icon: Icons.map_outlined,
                                title: widget.isAr
                                    ? 'العنوان الوطني'
                                    : 'National address',
                                value: _property.addressLine!.trim(),
                                copyValue: _property.addressLine!.trim(),
                                copiedMessage: widget.isAr
                                    ? 'تم نسخ العنوان الوطني'
                                    : 'National address copied',
                              ),
                            ],
                            const SizedBox(height: 10),
                            _buildCoordsCard(),
                          ],
                        ),
                      ),
                      if (_hasMarketingLicenseInfo) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                widget.isAr
                                    ? 'بيانات ترخيص الهيئة العامة للعقار (REGA)'
                                    : 'REGA ad-license data',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                widget.isAr
                                    ? 'تُعرض البيانات التي أدخلها المسوق/المكتب عند تقديم التصاريح، ويمكن تحديثها لاحقًا عند التكامل مع الهيئة.'
                                    : 'Shown from marketer-submitted permit data; may be updated when authority integration is live.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: cs.onSurfaceVariant,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (_licenseField('rega_ad_license_number')
                                  .isNotEmpty)
                                _InfoRow(
                                  icon: Icons.badge_outlined,
                                  title: widget.isAr
                                      ? 'رقم ترخيص الإعلان'
                                      : 'Ad license no.',
                                  value:
                                      _licenseField('rega_ad_license_number'),
                                  copyValue:
                                      _licenseField('rega_ad_license_number'),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              if (_licenseField('rega_issue_date')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.event_available_outlined,
                                  title: widget.isAr
                                      ? 'تاريخ الإصدار'
                                      : 'Issue date',
                                  value: DateHelper.fmtCivilDateRaw(
                                    _licenseField('rega_issue_date'),
                                    isAr: widget.isAr,
                                    fallback: _licenseField('rega_issue_date'),
                                  ),
                                  copyValue: DateHelper.fmtCivilDateRaw(
                                    _licenseField('rega_issue_date'),
                                    isAr: widget.isAr,
                                    fallback: _licenseField('rega_issue_date'),
                                  ),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField('rega_expiry_date')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.event_busy_outlined,
                                  title: widget.isAr
                                      ? 'تاريخ الانتهاء'
                                      : 'Expiry date',
                                  value: DateHelper.fmtCivilDateRaw(
                                    _licenseField('rega_expiry_date'),
                                    isAr: widget.isAr,
                                    fallback: _licenseField('rega_expiry_date'),
                                  ),
                                  copyValue: DateHelper.fmtCivilDateRaw(
                                    _licenseField('rega_expiry_date'),
                                    isAr: widget.isAr,
                                    fallback: _licenseField('rega_expiry_date'),
                                  ),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField('fal_broker_license_number')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.verified_user_outlined,
                                  title: widget.isAr
                                      ? 'رقم ترخيص الوساطة (فال)'
                                      : 'FAL broker license',
                                  value: _licenseField(
                                      'fal_broker_license_number'),
                                  copyValue: _licenseField(
                                      'fal_broker_license_number'),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField('deed_or_benefit_doc_number')
                                      .isNotEmpty &&
                                  _licenseField('deed_or_benefit_doc_number') !=
                                      _deedNumberDisplay) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.description_outlined,
                                  title: widget.isAr
                                      ? 'رقم الصك / مستند المنفعة'
                                      : 'Deed / benefit doc no.',
                                  value: _licenseField(
                                      'deed_or_benefit_doc_number'),
                                  copyValue: _licenseField(
                                      'deed_or_benefit_doc_number'),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField(
                                      'rega_advertiser_unified_number')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: appGlyph(Icons.numbers_outlined),
                                  title: widget.isAr
                                      ? 'الرقم الموحّد للمعلن'
                                      : 'Advertiser unified number',
                                  value: _licenseField(
                                      'rega_advertiser_unified_number'),
                                  copyValue: _licenseField(
                                      'rega_advertiser_unified_number'),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField('rega_ad_responsible_name')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.person_outline,
                                  title: widget.isAr
                                      ? 'اسم المسؤول الإعلاني'
                                      : 'Ad responsible name',
                                  value:
                                      _licenseField('rega_ad_responsible_name'),
                                  copyValue:
                                      _licenseField('rega_ad_responsible_name'),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField('rega_ad_responsible_mobile')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.phone_android_outlined,
                                  title: widget.isAr
                                      ? 'جوال المسؤول الإعلاني'
                                      : 'Ad responsible mobile',
                                  value: _licenseField(
                                      'rega_ad_responsible_mobile'),
                                  copyValue: _licenseField(
                                      'rega_ad_responsible_mobile'),
                                  copiedMessage: widget.isAr
                                      ? 'تم نسخ رقم الجوال'
                                      : 'Phone copied',
                                ),
                              ],
                              if (_licenseField('rega_ad_purpose')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.flag_outlined,
                                  title: widget.isAr
                                      ? 'غرض الإعلان (الهيئة)'
                                      : 'REGA ad purpose',
                                  value: _licenseField('rega_ad_purpose'),
                                  copyValue: _licenseField('rega_ad_purpose'),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField('rega_unit_price')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.attach_money_outlined,
                                  title: widget.isAr
                                      ? 'سعر الوحدة (الهيئة)'
                                      : 'REGA unit price',
                                  value: _licenseField('rega_unit_price'),
                                  copyValue: _licenseField('rega_unit_price'),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField('notes').isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _InfoRow(
                                  icon: Icons.notes_outlined,
                                  title: widget.isAr ? 'ملاحظات' : 'Notes',
                                  value: _licenseField('notes'),
                                  copyValue: _licenseField('notes'),
                                  copiedMessage:
                                      widget.isAr ? 'تم النسخ' : 'Copied',
                                ),
                              ],
                              if (_licenseField('rega_source_url')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Align(
                                  alignment: widget.isAr
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: () async {
                                      final u = Uri.tryParse(
                                        _licenseField('rega_source_url'),
                                      );
                                      if (u == null) return;
                                      if (!context.mounted) return;
                                      await Navigator.of(context).push<void>(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              GovernmentInAppWebViewPage(
                                            uri: u,
                                            title: widget.isAr
                                                ? 'الهيئة العامة للعقار'
                                                : 'REGA',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.verified_outlined),
                                    label: Text(
                                      widget.isAr
                                          ? 'عرض صفحة الترخيص (داخل التطبيق)'
                                          : 'View license page (in-app)',
                                    ),
                                  ),
                                ),
                              ],
                              if (_licenseQrImageSrc().isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(
                                  widget.isAr
                                      ? 'رمز الاستجابة السريعة للهيئة (QR)'
                                      : 'REGA QR code',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (_licenseField('rega_source_url')
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    widget.isAr
                                        ? 'اضغط على الرمز لعرض الصفحة الرسمية داخل التطبيق دون الخروج.'
                                        : 'Tap the QR to view the official page inside the app.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: _licenseField('rega_source_url')
                                            .isNotEmpty
                                        ? () async {
                                            final u = Uri.tryParse(
                                              _licenseField('rega_source_url'),
                                            );
                                            if (u == null) return;
                                            if (!context.mounted) return;
                                            await Navigator.of(context)
                                                .push<void>(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    GovernmentInAppWebViewPage(
                                                  uri: u,
                                                  title: widget.isAr
                                                      ? 'الهيئة العامة للعقار'
                                                      : 'REGA',
                                                ),
                                              ),
                                            );
                                          }
                                        : null,
                                    borderRadius: BorderRadius.circular(10),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: CachedNetworkImage(
                                        imageUrl: _normalizeImageUrl(
                                            _licenseQrImageSrc()),
                                        height: 180,
                                        fit: BoxFit.contain,
                                        memCacheWidth: 360,
                                        memCacheHeight: 360,
                                        errorWidget: (_, __, ___) => Text(
                                          widget.isAr
                                              ? 'تعذر تحميل الصورة'
                                              : 'Could not load image',
                                          style: TextStyle(color: cs.error),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (_cleanDescription.isNotEmpty)
                      _Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              widget.isAr ? 'الوصف' : 'Description',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _cleanDescription,
                              style: TextStyle(
                                fontSize: 15,
                                color: cs.onSurface,
                                fontWeight: FontWeight.w600,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_showMarketingTrackingEntry) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                widget.isAr
                                    ? 'تتبّع مسار التسويق'
                                    : 'Marketing journey',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                widget.isAr
                                    ? 'عرض دعوات وعروض وعقود والمراحل دون الخروج من صفحة العقار.'
                                    : 'Invites, offers, contracts, and stages in one place.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 10),
                              FilledButton.tonalIcon(
                                onPressed: () =>
                                    unawaited(_openMarketingTrackingSheet()),
                                icon: Icon(appGlyph(Icons.route_outlined)),
                                label: Text(
                                  _isListingOwner
                                      ? (widget.isAr
                                          ? 'تتبّع طلب التسويق'
                                          : 'Track marketing request')
                                      : (widget.isAr
                                          ? 'تتبّع عرضي التسويقي'
                                          : 'Track my marketing offer'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_ownerMarketingDeskEligible) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                widget.isAr
                                    ? 'إدارة طلب التسويق'
                                    : 'Manage marketing request',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (_loadingWorkflowSidecars)
                                const AppLogoLoading(compact: true, size: 24)
                              else ...[
                                if (_ownerOffersChoiceLocked)
                                  Text(
                                    widget.isAr
                                        ? 'الإعلان في مرحلة متقدمة'
                                        : 'The listing is in a later stage',
                                    style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                      fontWeight: FontWeight.w800,
                                      height: 1.35,
                                    ),
                                  ),
                                if (_ownerShowsOffersEntry)
                                  FilledButton.icon(
                                    onPressed: _openOwnerOffersFromDetails,
                                    icon:
                                        const Icon(Icons.local_offer_outlined),
                                    label: Text(
                                      widget.isAr
                                          ? (_ownerOffersCount > 0
                                              ? 'عروض المسوقين ($_ownerOffersCount)'
                                              : 'عروض المسوقين')
                                          : (_ownerOffersCount > 0
                                              ? 'Marketer offers ($_ownerOffersCount)'
                                              : 'Marketer offers'),
                                    ),
                                  ),
                                if (_ownerShowsOffersEntry &&
                                    _showMarketerChatButton)
                                  const SizedBox(height: 8),
                                if (_showMarketerChatButton &&
                                    _isListingOwner &&
                                    (_chatMarketerId ?? '').isNotEmpty &&
                                    _ownerOffersCount > 0)
                                  OutlinedButton.icon(
                                    onPressed: _openingChat
                                        ? null
                                        : () {
                                            unawaited(_openChatWithMarketer());
                                          },
                                    icon: const Icon(Icons.chat_outlined),
                                    label: Text(
                                      widget.isAr
                                          ? 'المراسلة مع المسوّق'
                                          : 'Message marketer',
                                    ),
                                  ),
                                if (_ownerShowsContractDeskEntry) ...[
                                  if (_ownerShowsOffersEntry ||
                                      (_showMarketerChatButton &&
                                          _isListingOwner))
                                    const SizedBox(height: 8),
                                  FilledButton.icon(
                                    onPressed: () => unawaited(
                                        _openMarketingListingStatusPage()),
                                    icon: Icon(appGlyph(Icons.draw_outlined)),
                                    label: Text(
                                      widget.isAr
                                          ? 'توقيع العقد أو إلغاؤه'
                                          : 'Sign or cancel contract',
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (_showMarketerMarketingHubCard &&
                          _marketingHubCardHasActions) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                widget.isAr
                                    ? 'متابعة التسويق والتصريح'
                                    : 'Marketing & permit tracking',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (_loadingWorkflowSidecars)
                                const AppLogoLoading(compact: true, size: 24)
                              else ...[
                                if (_showMarketerSubmitOfferButton)
                                  FilledButton.icon(
                                    onPressed: _submitMarketingOfferFromDetails,
                                    icon: Icon(appGlyph(Icons.edit_note_outlined)),
                                    label: Text(
                                      widget.isAr
                                          ? 'إرسال طلب تسويق'
                                          : 'Send marketing request',
                                    ),
                                  ),
                                if (_offerSentThisRound &&
                                    !_marketerWorkflowBlocksNewOffer) ...[
                                  if (_showMarketerSubmitOfferButton)
                                    const SizedBox(height: 8),
                                  // بدل النص القصير القديم — بطاقة سياسة كاملة
                                  // تشرح للمسوّق المسار من العرض إلى النشر
                                  // ومنع التواصل المباشر مع المالك قبل التعاقد.
                                  MarketerPolicyNoticeCard(
                                    isAr: widget.isAr,
                                    stageHint: MarketerPolicyStage.afterOffer,
                                  ),
                                ],
                                if (_effectiveMarketerHubPhase == 'accepted' ||
                                    (_effectiveMarketerHubPhase == 'contract' &&
                                        MarketingWorkflowUiConfig
                                            .contractsSigningEnabled))
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: MarketerPolicyNoticeCard(
                                      isAr: widget.isAr,
                                      stageHint:
                                          MarketerPolicyStage.contractPending,
                                    ),
                                  ),
                                if (_effectiveMarketerHubPhase == 'signed')
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: MarketerPolicyNoticeCard(
                                      isAr: widget.isAr,
                                      stageHint:
                                          MarketerPolicyStage.permitWindow,
                                    ),
                                  ),
                                if (_effectiveMarketerHubPhase ==
                                    'accepted') ...[
                                  if (_showMarketerSubmitOfferButton ||
                                      (_offerSentThisRound &&
                                          !_marketerWorkflowBlocksNewOffer))
                                    const SizedBox(height: 8),
                                  if (_showMarketerPublish72Countdown) ...[
                                    _MarketerPublish72Countdown(
                                      startAt: _resolvedContractStartedAt!,
                                      isAr: widget.isAr,
                                      supabase: _sb,
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  FilledButton.icon(
                                    onPressed: () => unawaited(
                                        _openMarketingListingStatusPage()),
                                    icon: const Icon(
                                      MarketingWorkflowUiConfig
                                              .contractsSigningEnabled
                                          ? Icons.description_outlined
                                          : Icons.verified_user_outlined,
                                    ),
                                    label: Text(
                                      MarketingWorkflowUiConfig
                                              .contractsSigningEnabled
                                          ? (widget.isAr
                                              ? 'إنشاء العقد'
                                              : 'Create contract')
                                          : (widget.isAr
                                              ? 'متابعة التصريح والنشر'
                                              : 'Continue permit and publishing'),
                                    ),
                                  ),
                                ],
                                if (_effectiveMarketerHubPhase == 'contract' &&
                                    MarketingWorkflowUiConfig
                                        .contractsSigningEnabled) ...[
                                  const SizedBox(height: 8),
                                  OutlinedButton.icon(
                                    onPressed: () => unawaited(
                                        _openMarketerListingContractDetails()),
                                    icon: const Icon(Icons.article_outlined),
                                    label: Text(
                                      widget.isAr
                                          ? 'تفاصيل العقد (قراءة)'
                                          : 'Contract details (read-only)',
                                    ),
                                  ),
                                ],
                                if (_hubOpenedFromPermitTab) ...[
                                  const SizedBox(height: 8),
                                  FilledButton.icon(
                                    onPressed: () =>
                                        unawaited(_openRegaBrokerFromDetails()),
                                    icon: const Icon(
                                        Icons.open_in_browser_outlined),
                                    label: Text(
                                      widget.isAr
                                          ? 'إصدار إعلان عقاري'
                                          : 'Issue REGA listing',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  FilledButton.icon(
                                    onPressed: widget.onPublishMarketingListing ==
                                            null
                                        ? null
                                        : () => unawaited(
                                              widget
                                                  .onPublishMarketingListing!(),
                                            ),
                                    icon: const Icon(Icons.public_outlined),
                                    label: Text(
                                      widget.isAr
                                          ? 'نشر الإعلان العقاري'
                                          : 'Publish real-estate ad',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: widget
                                                .onReportLicenseMismatch ==
                                            null
                                        ? null
                                        : () => unawaited(
                                              widget
                                                  .onReportLicenseMismatch!(),
                                            ),
                                    icon: const Icon(
                                        Icons.report_gmailerrorred_outlined),
                                    label: Text(
                                      widget.isAr
                                          ? 'بلاغ عدم مطابقة (فال/REGA)'
                                          : 'Report license mismatch',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  OutlinedButton.icon(
                                    onPressed: () => unawaited(
                                        _openSubmitPermitsFromDetails()),
                                    icon: const Icon(Icons.edit_outlined),
                                    label: Text(
                                      ListingWorkflowCopy.btnEnterPermitDetails(
                                        widget.isAr,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              widget.isAr ? 'تفاصيل العقار' : 'Details',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _Chip(
                                  icon: Icons.home_outlined,
                                  label: _typeLabel(),
                                ),
                                if (_property.usageSuitableResidential)
                                  _Chip(
                                    icon: Icons.home_work_outlined,
                                    label: widget.isAr
                                        ? 'سكني ✓'
                                        : 'Residential ✓',
                                  ),
                                if (_property.usageSuitableCommercial)
                                  _Chip(
                                    icon: Icons.storefront_outlined,
                                    label: widget.isAr
                                        ? 'تجاري ✓'
                                        : 'Commercial ✓',
                                  ),
                                if ((_partyDistanceLine ?? '').trim().isNotEmpty)
                                  _Chip(
                                    icon: Icons.social_distance_outlined,
                                    label: _partyDistanceLine!.trim(),
                                  ),
                                _Chip(
                                  icon: Icons.remove_red_eye_outlined,
                                  label: '${_property.views}',
                                  onTap: () => PropertyViewService.showSheet(
                                    context: context,
                                    sb: _sb,
                                    propertyId: _property.id,
                                    viewsCount: _property.views,
                                    isOwner: _isListingOwner,
                                    isPublishingMarketer: _isPublishingMarketer,
                                    isAr: widget.isAr,
                                    listingRequestId:
                                        _effectiveMarketingRequestId.trim(),
                                    currentUserId: _isGuest
                                        ? null
                                        : widget.currentUserId.trim(),
                                  ),
                                ),
                                if (_property.negotiable)
                                  _Chip(
                                    icon: appGlyph(Icons.handshake_outlined),
                                    label: widget.isAr
                                        ? 'قابل للتفاوض'
                                        : 'Negotiable',
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _buildAmenities(),
                            const SizedBox(height: 12),
                            if ((_property.listingPublicCode ?? '')
                                .trim()
                                .isNotEmpty)
                              _InfoRow(
                                icon: Icons.tag_outlined,
                                title: widget.isAr
                                    ? 'رقم الإعلان'
                                    : 'Listing code',
                                value: DisplayIds.tenDigit(
                                  _property.listingPublicCode,
                                ),
                                copyValue: DisplayIds.tenDigit(
                                  _property.listingPublicCode,
                                ),
                                copiedMessage: widget.isAr
                                    ? 'تم نسخ رقم الإعلان'
                                    : 'Listing code copied',
                              ),
                            if (_localizedListingStatusLine().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              _InfoRow(
                                icon: Icons.verified_outlined,
                                title: widget.isAr
                                    ? 'حالة الإعلان'
                                    : 'Listing status',
                                value: _localizedListingStatusLine(),
                              ),
                            ],
                            ..._enteredListingFacts(),
                            if (_property.availabilityDate != null) ...[
                              const SizedBox(height: 10),
                              _InfoRow(
                                icon: Icons.event_available_outlined,
                                title: widget.isAr
                                    ? 'تاريخ الإتاحة'
                                    : 'Available from',
                                value: _fmtDateTime(
                                  _property.availabilityDate!,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              widget.isAr
                                  ? 'الأسعار والرسوم (الفاتورة)'
                                  : 'Pricing & invoice',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 10),
                            // — تفصيل الفاتورة الموحّد (مشترك مع شاشة الإضافة
                            //   والتعديل والمعاينة الحيّة).
                            ListingPricingBreakdown(
                              invoice: _invoice,
                              isAr: widget.isAr,
                              showTitle: false,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_property.isAuction && _isPublishedLikeListing) ...[
                        _buildAuctionBidsCard(cs),
                        const SizedBox(height: 12),
                      ],
                      if (_licensedMarketerPhone.isNotEmpty &&
                          _selectedPartiesMaySeeContact) ...[
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.verified_outlined,
                                    color: cs.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      widget.isAr
                                          ? 'تواصل المسوّق (من بيانات ترخيص الهيئة)'
                                          : 'Marketer contact (from REGA license)',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                widget.isAr
                                    ? 'لا يُعرض رقم المالك على الإعلان. الرقم أدناه مرتبط بالمسوّق المرخّص حسب التصريح.'
                                    : 'The owner\'s private number is not shown. The number below is the licensed marketer from the permit record.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 10),
                              _InfoRow(
                                icon: Icons.phone_android_outlined,
                                title: widget.isAr
                                    ? 'جوال المسوّق'
                                    : 'Marketer mobile',
                                value: _licensedMarketerPhone,
                                copyValue: _licensedMarketerPhone,
                                copiedMessage: widget.isAr
                                    ? 'تم نسخ رقم الجوال'
                                    : 'Phone copied',
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      final raw = _licensedMarketerPhone
                                          .replaceAll(RegExp(r'[\s\-]'), '');
                                      final u = Uri.parse('tel:$raw');
                                      try {
                                        await launchUrl(u);
                                      } catch (_) {}
                                    },
                                    icon: const Icon(Icons.call_outlined),
                                    label: Text(widget.isAr ? 'اتصال' : 'Call'),
                                  ),
                                  if (_showMarketerChatButton)
                                    FilledButton.icon(
                                      onPressed: _openingChat
                                          ? null
                                          : () async {
                                              await _openChatWithMarketer();
                                            },
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF25D366),
                                        foregroundColor: Colors.white,
                                      ),
                                      icon: _openingChat
                                          ? const SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: AppLogoLoading(
                                                compact: true,
                                                size: 20,
                                              ),
                                            )
                                          : const Icon(Icons.chat_rounded),
                                      label: Text(
                                        widget.isAr
                                            ? 'دردشة (مثل واتساب داخل التطبيق)'
                                            : 'Chat (in-app, WhatsApp-style)',
                                      ),
                                    ),
                                  OutlinedButton.icon(
                                    onPressed: () => _copyToClipboard(
                                      _licensedMarketerPhone,
                                      successMessage: widget.isAr
                                          ? 'تم نسخ الرقم'
                                          : 'Number copied',
                                    ),
                                    icon: const Icon(Icons.copy_outlined),
                                    label: Text(widget.isAr ? 'نسخ' : 'Copy'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      var digits = _licensedMarketerPhone
                                          .replaceAll(RegExp(r'\D'), '');
                                      if (digits.startsWith('00')) {
                                        digits = digits.substring(2);
                                      } else if (digits.startsWith('05') &&
                                          digits.length == 10) {
                                        digits = '966${digits.substring(1)}';
                                      } else if (digits.startsWith('5') &&
                                          digits.length == 9) {
                                        digits = '966$digits';
                                      }
                                      final uri =
                                          Uri.parse('https://wa.me/$digits');
                                      final ok = await launchUrl(
                                        uri,
                                        mode: LaunchMode.externalApplication,
                                      );
                                      if (!ok && mounted) {
                                        AppNotice.offer(context, 
                                          SnackBar(
                                            content: Text(
                                              widget.isAr
                                                  ? 'تعذّر فتح واتساب.'
                                                  : 'Could not open WhatsApp.',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.chat_rounded,
                                      color: Color(0xFF25D366),
                                    ),
                                    label: Text(
                                      widget.isAr ? 'واتساب' : 'WhatsApp',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _Card(
                        child: InkWell(
                          onTap: () => unawaited(_openPublisherHelpSheet()),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    widget.isAr
                                        ? 'عن الناشر والمراسلة داخل التطبيق'
                                        : 'About the publisher and in-app chat',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 14,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            FilledButton.icon(
                              onPressed: _sharing ? null : _openSystemShare,
                              icon: _sharing
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: AppLogoLoading(
                                        compact: true,
                                        size: 20,
                                      ),
                                    )
                                  : Icon(appGlyph(Icons.share_rounded)),
                              label: Text(
                                widget.isAr
                                    ? 'مشاركة الإعلان'
                                    : 'Share listing',
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0F766E),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () => _copyToClipboard(
                                _shareBodyWithLinkAndBrand,
                                successMessage: widget.isAr
                                    ? 'تم نسخ النص والرابط'
                                    : 'Text and link copied',
                              ),
                              icon: const Icon(Icons.copy_outlined),
                              label: Text(
                                widget.isAr
                                    ? 'نسخ النص والرابط'
                                    : 'Copy text & link',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        bottomNavigationBar: _showGuestCompleteDealBar
            ? _guestParticipationBottomBar(context)
            : _showBuyerCompleteDealBar
                ? _buyerCompleteDealBottomBar(context)
                : null,
      ),
    );
  }
}

/// على الويب العريض: بطاقات بشكل شبكي (Wrap) مع حواف مميّزة لموثوق لاين العقارية.
class _DetailsFlow extends StatelessWidget {
  final bool mosaic;
  final double tileWidth;
  final List<Widget> children;

  const _DetailsFlow({
    required this.mosaic,
    required this.tileWidth,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (!mosaic || c.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        }
        final cards = <Widget>[];
        for (final w in children) {
          if (w is SizedBox &&
              w.child == null &&
              w.height != null &&
              w.height! >= 8 &&
              w.height! <= 16) {
            continue;
          }
          cards.add(w);
        }
        if (cards.isEmpty) {
          return const SizedBox.shrink();
        }
        // أول بطاقة بعرض كامل (العنوان)، ثم عمودان مستقلان بلا فراغ صفّ الشبكة.
        final lead = cards.first;
        final rest = cards.length > 1 ? cards.sublist(1) : const <Widget>[];
        final left = <Widget>[];
        final right = <Widget>[];
        for (var i = 0; i < rest.length; i++) {
          final tile = Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: rest[i],
          );
          if (i.isEven) {
            left.add(tile);
          } else {
            right.add(tile);
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            lead,
            if (rest.isNotEmpty) const SizedBox(height: 16),
            if (rest.isNotEmpty)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: left,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: right,
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final w = MediaQuery.sizeOf(context).width;
    final wideWeb = kIsWeb && w >= 1040;
    final compact = w < 720;
    const accent = Color(0xFF0F766E);
    return Container(
      padding: EdgeInsets.all(compact ? 12 : (wideWeb ? 16 : 14)),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(wideWeb ? 20 : 16),
        border: Border.all(
          color: wideWeb
              ? accent.withValues(alpha: 0.28)
              : cs.outlineVariant.withValues(alpha: 0.4),
          width: wideWeb ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: wideWeb
                ? accent.withValues(alpha: 0.07)
                : cs.shadow.withValues(alpha: 0.06),
            blurRadius: wideWeb ? 14 : 10,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String? copyValue;
  final String? copiedMessage;

  const _InfoRow({
    required this.icon,
    required this.title,
    required this.value,
    this.copyValue,
    this.copiedMessage,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final narrow = MediaQuery.sizeOf(context).width < 720;
    final showCopy = (copyValue ?? '').trim().isNotEmpty;
    final valueColor = cs.onSurface;
    final titleColor = cs.onSurface;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.5),
        ),
        color: cs.surfaceContainerHighest.withValues(alpha: 0.22),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 20, color: const Color(0xFF0F766E)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: titleColor,
                      fontSize: narrow ? 13 : 14,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    textAlign: rtl ? TextAlign.right : TextAlign.left,
                    style: TextStyle(
                      color: valueColor,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                      fontSize: narrow ? 14.5 : 14,
                    ),
                  ),
                ],
              ),
            ),
            if (showCopy) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: rtl ? 'نسخ' : 'Copy',
                visualDensity: VisualDensity.compact,
                constraints:
                    const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
                iconSize: 16,
                icon: Icon(Icons.copy_rounded, color: cs.primary),
                onPressed: () async {
                  final v = copyValue!.trim();
                  await Clipboard.setData(ClipboardData(text: v));
                  if (!context.mounted) return;
                  AppNotice.offer(context, 
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      content:
                          Text(copiedMessage ?? (rtl ? 'تم النسخ' : 'Copied')),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _Chip({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final child = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF0F766E)),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );

    if (onTap == null) return child;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: child,
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;

  const _Tag({
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w900,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final IconData icon;

  const _Pill({
    required this.text,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _MarketerPublish72Countdown extends StatefulWidget {
  const _MarketerPublish72Countdown({
    required this.startAt,
    required this.isAr,
    required this.supabase,
  });

  final DateTime startAt;
  final bool isAr;
  final SupabaseClient supabase;

  @override
  State<_MarketerPublish72Countdown> createState() =>
      _MarketerPublish72CountdownState();
}

class _MarketerPublish72CountdownState
    extends State<_MarketerPublish72Countdown> {
  late DateTime _deadline;
  Timer? _t;
  bool _syncedAfterExpiry = false;

  @override
  void initState() {
    super.initState();
    _deadline = widget.startAt.toLocal().add(const Duration(hours: 72));
    _t = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
      if (!_syncedAfterExpiry && DateTime.now().isAfter(_deadline)) {
        _syncedAfterExpiry = true;
        unawaited(
          MarketingFlowService(widget.supabase)
              .syncExpiredContractCreationWindows(),
        );
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  String _fmtRemaining(Duration d) {
    if (d.isNegative) return widget.isAr ? '٠' : '0';
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    if (widget.isAr) {
      return '$hس $mد';
    }
    return '${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final left = _deadline.difference(now);
    final expired = left.isNegative;

    return Material(
      color: expired
          ? cs.errorContainer.withValues(alpha: 0.45)
          : cs.primaryContainer.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              expired ? Icons.timer_off_outlined : Icons.timer_outlined,
              color: expired ? cs.error : cs.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                expired
                    ? (widget.isAr
                        ? 'انتهت مهلة ٧٢ ساعة للتصريح والنشر. يُغلق التواصل مع المسوّق المختار، ويمكن للمعلن إعادة الطلب للسوق أو منح فرصة جديدة.'
                        : 'The 72-hour permit and publication window has ended. Contact with the selected marketer closes, and the owner can relist or grant another chance.')
                    : (widget.isAr
                        ? 'المتبقي للتصريح والنشر: ${_fmtRemaining(left)} (مهلة ٧٢ ساعة من موافقة المعلن).'
                        : 'Time left for permit and publication: ${_fmtRemaining(left)} (72h from owner approval).'),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  height: 1.35,
                  color: expired ? cs.onErrorContainer : cs.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonoBox extends StatelessWidget {
  final String label;
  final String value;

  const _MonoBox({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: 'Monospace',
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _PriceRow extends StatelessWidget {
  final String title;
  final double value;
  final String currencyCode;
  final bool isAr;
  final bool bold;
  final bool big;
  final bool highlight;

  const _PriceRow({
    required this.title,
    required this.value,
    required this.currencyCode,
    required this.isAr,
    this.bold = false,
    this.big = false,
    this.highlight = false,
  });

  String _fmt(num v) {
    final s = v.toStringAsFixed(0);
    final b = StringBuffer();

    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }

    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final valueStyle = TextStyle(
      color: const Color(0xFF0F766E),
      fontWeight: bold ? FontWeight.w900 : FontWeight.w800,
      fontSize: big ? 18 : 14,
    );

    final trailing = currencyCode.trim().toUpperCase() == 'SAR'
        ? AppMoneyLine(
            amount: value,
            currencyCode: 'SAR',
            isAr: isAr,
            maxFractionDigits: 0,
            style: valueStyle,
          )
        : Text(
            '${_fmt(value)} $currencyCode',
            style: valueStyle,
          );

    final row = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          flex: 5,
          child: Text(
            title,
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              fontSize: big ? 16 : 14,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(flex: 6, child: trailing),
      ],
    );

    if (!highlight) return row;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF0F766E).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF0F766E).withValues(alpha: 0.22),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: row,
      ),
    );
  }
}
