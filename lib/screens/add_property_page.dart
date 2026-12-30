// ignore_for_file: unused_element, unused_element_parameter, unused_field, unused_local_variable

import 'dart:async';
import 'dart:convert';

import 'package:aqar_user/core/gestures/app_keyboard_popups.dart';
// lib/screens/add_property_page.dart
import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:aqar_user/widgets/app_notice.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/forms/active_form_guard.dart';
import '../core/forms/publish_content_fingerprint_store.dart';
import '../core/forms/wizard_form_draft.dart';
import '../core/forms/wizard_step_navigation.dart';
import '../core/gestures/app_keyboard_inset.dart';
import '../core/gestures/app_outside_unfocus.dart';
import '../core/input/input_normalizers.dart';
import '../core/input/saudi_input_formatters.dart';
import '../core/listing/deed_number_integrity.dart';
import '../core/listing/in_app_tour.dart';
import '../core/listing/listing_area_unit.dart';
import '../core/listing/listing_media_hydration.dart';
import '../core/listing/listing_media_seal.dart';
import '../core/listing/listing_media_urls.dart';
import '../core/listing/listing_storage_paths.dart';
import '../core/listing/marketing_add_property_flow_config.dart';
import '../core/listing/post_publish_nav_result.dart';
import '../core/listing/property_listing_display.dart';
import '../core/listing/property_type_catalog.dart';
import '../core/listing/property_type_custom_registry.dart';
import '../core/market/market_request_rent_schedule.dart';
import '../core/navigation/post_auth_navigation.dart';
import '../core/navigation/safe_overlay_pop.dart';
import '../core/permissions/runtime_permission_helper.dart';
import '../core/profile/publisher_identity_prefs.dart';
import '../core/session/account_role_cache.dart';
import '../core/session/app_session.dart';
import '../core/subscription/marketing_subscription_resume_intent.dart';
import '../core/utils/app_money.dart';
import '../core/utils/date_helper.dart';
import '../core/utils/display_ids.dart';
import '../core/workflow/app_role_helper.dart';
import '../l10n/app_localizations.dart';
import '../main.dart' show suspendAutoLock;
import '../services/fal_license_service.dart';
import '../services/listing_image_similarity_service.dart';
import '../services/location_hierarchy_service.dart';
import '../services/marketing_flow_service.dart';
import '../services/org_activity_service.dart';
import '../services/photographer_service.dart';
import '../services/profile_compliance_service.dart';
import '../services/rega_open_indicators_service.dart';
import '../services/saudi_districts_service.dart';
import '../services/saudi_locations_service.dart';
import '../services/subscription_service.dart';
import '../utils/video_duration_check.dart';
import '../widgets/ad_license_entry_gate.dart';
import '../widgets/adaptive_post_publish_dialog.dart';
import '../widgets/app_logo_loading.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/budget_text_field.dart';
import '../widgets/composer_step_constellation.dart';
import '../widgets/deed_civil_hijri_date_text.dart';
import '../widgets/deed_date_calendar_dialog.dart';
import '../widgets/equal_option_tile_grid.dart';
import '../widgets/field_group_frame.dart';
import '../widgets/form_exit_confirm_dialog.dart';
import '../widgets/in_app_tour_builder_sheet.dart';
import '../widgets/listing_pricing_breakdown.dart';
import '../core/tax/real_estate_tax_engine.dart';
import '../widgets/property_type_hierarchy_picker.dart';
import '../widgets/publisher_identity_options_card.dart';
import '../widgets/rega_official_bench_card.dart';
import '../widgets/rent_term_schedule_fields.dart';
import '../widgets/saudi_riyal_symbol_icon.dart';
import '../widgets/searchable_select_field.dart';
import '../widgets/smart_count_field.dart';
import '../widgets/stable_select_chip.dart';
import '../widgets/terms_acceptance_checkbox.dart';
import '../widgets/wizard_under_keyboard_bar.dart';
import '../widgets/year_built_picker_field.dart';
import 'listing_request_status_page.dart';
import 'national_address_picker_screen.dart';
import 'photo_shoot_book_page.dart';
import 'platform_policies_screen.dart';
import 'rega_ad_license_import_page.dart';
import 'subscriptions/subscriptions_root_screen.dart';

/// مصدر رخصة الإعلان (الخطوة الأولى من المعالج).
enum _AdLicenseSource { unset, inApp, external, none }

class AddPropertyPage extends StatefulWidget {
  final String userId;
  final String lang;

  /// بيانات مستخرجة من بوابة الهيئة بعد التحقق من فال (للمسوّقين/المنشآت).
  final Map<String, dynamic>? initialRegaPayload;

  /// مسار مسوّق/منشأة من [MarketingListingEntryPage].
  final MarketingAddPropertyFlowConfig? marketingFlow;

  /// عند `true`: لا يُعرض سهم الرجوع الداخلي — يعتمد على شريط لوحة الداشبورد.
  final bool embedAppBar;

  const AddPropertyPage({
    super.key,
    required this.userId,
    required this.lang,
    this.initialRegaPayload,
    this.marketingFlow,
    this.embedAppBar = false,
  });

  @override
  State<AddPropertyPage> createState() => _AddPropertyPageState();
}

enum _PickSource { files, gallery, camera }

const String _kManualOptionValue = '__manual__';

/// شرائح النموذج داخل معالج الخطوات (كل شريحة لها [Form] مستقل للتحقق).
enum AddPropertyFormSlice {
  classification,
  location,
  pricing,
  details,
}

String _formSliceTitle(AddPropertyFormSlice s, bool isAr) {
  switch (s) {
    case AddPropertyFormSlice.classification:
      return isAr ? 'التصنيف' : 'Classification';
    case AddPropertyFormSlice.location:
      return isAr ? 'الموقع' : 'Location';
    case AddPropertyFormSlice.pricing:
      return isAr ? 'السعر والصك' : 'Price & deed';
    case AddPropertyFormSlice.details:
      return isAr ? 'تفاصيل العقار' : 'Property details';
  }
}

String _formSliceHint(AddPropertyFormSlice s, bool isAr) {
  switch (s) {
    case AddPropertyFormSlice.classification:
      return isAr
          ? 'اختر بيع أو إيجار ثم نوع العقار؛ تظهر الحقول المناسبة تلقائياً.'
          : 'Pick sale or rent, then the type; matching fields appear automatically.';
    case AddPropertyFormSlice.location:
      return isAr
          ? 'تُعبّأ المنطقة والمدينة والحي تلقائياً بعد تحديد الموقع على الخريطة.'
          : 'Region, city and district are filled automatically from the map pin.';
    case AddPropertyFormSlice.pricing:
      return isAr
          ? 'السعر والمساحة والصك للبيع. طريقة التسعير في خطوة لاحقة.'
          : 'Price, area and deed for sales. Pricing method is a later step.';
    case AddPropertyFormSlice.details:
      return isAr
          ? 'الغرف والمرافق تظهر حسب نوع العقار فقط.'
          : 'Rooms and amenities show only when relevant to the type.';
  }
}

Color _purposeAccentColor(String code) {
  switch (code) {
    case 'sale':
      return const Color(0xFF0F766E);
    case 'rent':
    case 'daily_rent':
    case 'weekly_rent':
    case 'monthly_rent':
    case 'yearly_rent':
      return const Color(0xFF2563EB);
    case 'auction':
      return const Color(0xFFEA580C);
    case 'investment':
      return const Color(0xFF7C3AED);
    default:
      return Colors.blueGrey;
  }
}

class _AddPropertyPageState extends State<AddPropertyPage> {
  static const int _kMaxVideoSeconds = 120;
  static const int _kMaxVideoBytes = 50 * 1024 * 1024;

  final _sb = Supabase.instance.client;
  final _formKeyClassification = GlobalKey<FormState>();
  final _formKeyLocation = GlobalKey<FormState>();
  final _formKeyPricing = GlobalKey<FormState>();
  final _formKeyDetails = GlobalKey<FormState>();
  final _formKeyCoords = GlobalKey<FormState>();
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _listingMediaKey = GlobalKey();
  final GlobalKey _coordsKey = GlobalKey();
  final GlobalKey _regaCardKey = GlobalKey();
  final GlobalKey _formCardKey = GlobalKey();

  bool _picking = false;

  // الحقول الأساسية
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _region = TextEditingController();
  final _governorate = TextEditingController();
  final _city = TextEditingController();
  final _location = TextEditingController();
  final _addressLine = TextEditingController();
  final _buildingNumber = TextEditingController();
  final _nationalAddressCode = TextEditingController();
  final _postalCode = TextEditingController();
  String? _nationalAddressAdditionalNumber;
  final _deedNumber = TextEditingController();
  final _deedIssuer = TextEditingController();
  final _area = TextEditingController();
  final _price = TextEditingController();

  // العملة والتفاوض والمزاد
  String _currency = 'SAR';
  bool _negotiable = false;

  /// على السوم (بدون سعر ثابت محدد).
  bool _priceOnSum = false;

  /// قبول التمويل العقاري.
  bool _acceptsMortgageFinance = false;

  /// إقرار: لا مانع من التصرف/الانتفاع.
  bool _noLegalObstacles = false;

  /// صفة المعلن: owner | broker | authorized
  String _advertiserRole = 'owner';

  /// موقع تقريبي (لا يُعرض بدقة على خريطة الإعلانات).
  bool _locationIsApproximate = false;

  /// إظهار اسم/صفة المعلن مع التوثيق على بطاقات الرئيسية (اختياري — مغلق افتراضياً).
  bool _showOwnerNameOnCards = false;
  PublicNameSource _pubNameSource = PublicNameSource.official;
  PublicPhoneSource _pubPhoneSource = PublicPhoneSource.hidden;
  bool _publishPresenceOnCards = false;
  String _officialNameCached = '';
  String _displayAliasCached = '';
  String _primaryPhoneCached = '';
  String _secondaryPhoneCached = '';

  /// عمر العقار كفئة واجهة: new | 1_5 | 6_10 | 11_20 | 20_plus
  String? _propertyAgeBucket;
  bool _isAuction = false;
  final _currentBid = TextEditingController();

  // --- فوترة الإعلان: ضريبة القيمة المضافة 5% + عمولة التسويق العقاري ---
  // — `null` يعني أن المعلن لم يجب بعد على السؤال الأول (واجب قبل النشر).
  bool? _priceIncludesVat;
  // — `none` افتراضياً؛ يتحوّل إلى `percent` (2.5%) أو `fixed` (مبلغ مقطوع).
  String _commissionKind = '';
  final TextEditingController _commissionFixedCtrl = TextEditingController();
  static const double _kMarketingCommissionRate = 0.025;
  // — قفل النشر: يبقى مرفوعاً حتى انتهاء حوار النجاح ورمز الإعلان كي لا يُنشر مرتين.
  bool _publishLock = false;

  /// بعد نجاح النشر: اسمح بـ pop للرئيسية حتى لو بقيت الحقول ممتلئة.
  bool _publishSucceeded = false;

  /// صف نُشئ في هذه المحاولة — أي ضغط لاحق يُكمل الربط ولا يُدخل إعلاناً جديداً.
  String? _committedRequestId;
  String? _committedPropertyId;
  String? _committedPublicCode;
  _PreparedListingMedia? _committedMedia;
  bool _termsAccepted = false;
  static const _draftNamespace = 'add_property_listing';
  AppSession? _appSession;

  // نوع العرض (بيع/إيجار/مزاد/استثمار) — الإيجار يُفصَّل يومي/أسبوعي/شهري/سنوي كما في الطلب.
  String _purpose = 'sale';
  String _rentTerm = 'monthly';
  int _rentDays = 1;
  int _rentWeeks = 1;
  int _rentMonths = 1;
  int _rentYears = 1;
  DateTime? _rentStart;

  // حقول إضافية عامة
  int? _bedrooms;
  int? _bathrooms;
  int? _parkingSpots;
  bool _furnished = false;
  int? _yearBuilt;
  int? _floor;
  int? _totalFloors;

  final _videoUrl = TextEditingController();
  final _virtualTourUrl = TextEditingController();
  InAppTour? _inAppTour;
  Map<String, dynamic>? _pendingPhotoShoot;
  bool _needsPhotographer = false;
  DateTime? _availabilityDate;
  DateTime? _deedDate;
  bool _uploadingVideo = false;
  bool _videoUploadFailed = false;

  // حقول خاصة بالشقة
  int? _livingRooms;
  int? _kitchens;
  bool _hasElevator = false;
  bool _independentEntrance = false;
  bool _hasCentralAc = false;
  bool _hasSplitAc = false;

  // حقول خاصة بالفيلا
  int? _majlisCount;
  int? _annexCount;
  bool _hasGarden = false;
  bool _hasPool = false;
  bool _hasCourtyard = false;
  bool _carEntrance = false;
  bool _internalStair = false;
  bool _separateApartment = false;
  bool _hasDriverRoom = false;
  bool _hasMaidRoom = false;
  bool _hasStorageRoom = false;

  // حقول خاصة بالبناء/المستودع/المشروع
  int? _floorsCount;
  int? _unitsCount;
  double? _plotArea;
  bool _hasLoadingDock = false;
  bool _hasCrane = false;
  String? _projectType;

  // حقول خاصة بالأرض
  String? _landUse;
  String? _facade;
  int? _streetCount;
  final _streetWidth1 = TextEditingController();
  final _streetWidth2 = TextEditingController();
  final _streetWidth3 = TextEditingController();
  final _streetWidth4 = TextEditingController();
  bool _isCornerLand = false;
  final _planNumber = TextEditingController();
  final _parcelNumber = TextEditingController();

  /// حدود القطعة (اختياري) — يُخزَّن ضمن `listing_guidance`.
  bool _parcelBoundariesEnabled = false;
  bool _nationalAddressEnabled = false;
  final _boundaryNorth = TextEditingController();
  final _boundarySouth = TextEditingController();
  final _boundaryEast = TextEditingController();
  final _boundaryWest = TextEditingController();

  // المرافق الموسعة
  final Map<String, bool> _amenities = {
    'pool': false,
    'gym': false,
    'elevator': false,
    'security': false,
    'garden': false,
    'balcony': false,
    'ac': false,
    'parking': false,
    'wifi': false,
    'maid_room': false,
    'driver_room': false,
    'storage': false,
    'roof': false,
    'kitchen': false,
    'majlis': false,
    'yard': false,
  };

  // نوع العقار الموسع
  String _type = 'villa';

  bool _saving = false;
  String? _error;

  /// 0: رخصة — 1: تصنيف/غرض — 2: خريطة+موقع — 3: صك/تسعير — 4: تفاصيل — 5: وسائط
  int _wizardStep = 0;

  /// «بيع / إيجار / شراء» في مسار المسوّق المرخّص.
  String _primaryPurposeGroup = 'sale';

  /// غرض فرعي: إيجار (يومي/شهري/سنوي) أو بيع (مزاد/استثمار).
  String? _subPurposeCode;

  int get _kWizardLastStep => 5;

  bool get _marketingFlowActive => widget.marketingFlow != null;

  bool get _marketingLicensedSplit =>
      widget.marketingFlow?.licensedSplitSteps == true;

  bool get _marketingSimplifiedForm =>
      widget.marketingFlow?.simplifiedOwnerForm == true;

  /// يُدمَج في عمود `rega_payload` عند الحفظ.
  Map<String, dynamic> _regaPayloadForInsert = {};

  // المالك الفرد يستطيع إنشاء إعلان أولي دون رخصة فال؛ المسوق يدخل عبر بوابة الهيئة.
  // لا نضع صح مسبقاً — المستخدم يختار المصدر بنفسه.
  _AdLicenseSource _adLicenseSource = _AdLicenseSource.unset;
  bool? _hasRegaAdLicense;
  bool _devComplianceCleared = false;
  bool _consentMarketNoLicense = false;
  bool _showPhoneOnMarket = false;
  final _regaAdLicenseNo = TextEditingController();
  final _ejarContractNo = TextEditingController();
  final _ejarUnitNo = TextEditingController();
  final _ejarFloorNo = TextEditingController();
  String? _licenseStepError;

  /// إلزامي: هل على العقار التزامات (قيد/اشتراط)؟
  bool? _propertyHasObligations;

  final _obligationsDetail = TextEditingController();
  final _extendedUsageNotes = TextEditingController();

  /// مسار تخزين PDF رخصة الإعلان (عند اختيار رخصة خارج التطبيق).
  String? _licensePdfStoragePath;
  bool _uploadingLicensePdf = false;

  /// وحدة إدخال المساحة في النموذج (يُحوَّل للم² عند الحفظ).
  ListingAreaUnit _areaUnit = ListingAreaUnit.m2;

  /// اسم العرض لمسوّق موثّق (سطر «نشر بواسطة»).
  String? _marketerPublishName;

  /// رقم رخصة فال/الوساطة (10 أرقام) للتحقق عبر الهيئة.
  final _regaFalLicenseNo = TextEditingController();
  Timer? _regaDebounce;
  Timer? _deedDupDebounce;
  String? _deedDuplicateWarning;
  String? _deedLookupNote;
  String? _classificationFieldError;
  bool _wizardNavBusy = false;
  bool _regaChecking = false;
  String? _regaVerifyBanner;
  bool? _regaVerifyOk;

  // الصور
  final List<_PickedImage> _images = [];

  /// عند وجود فيديو + صور: ما يُعرض أولاً في المعرض (فيديو أو أول صورة بعد الترتيب).
  bool _coverHeroIsVideo = true;

  /// تصنيف الاستخدام المستنتج من نوع العقار، محفوظ للتوافق مع بيانات الإعلان.
  bool _usageResidential = true;
  bool _usageCommercial = false;

  // الإحداثيات
  bool _useMapCoords = true;
  double? _lat;
  double? _lng;
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();

  // اسم المالك
  String? _ownerFirstName;
  String? _ownerLastName;

  // بيانات المناطق/المدن
  bool _locationsLoading = false;
  final List<String> _regionOptions = [];
  final Map<String, List<String>> _governoratesByRegion = {};
  final Map<String, List<String>> _citiesByGovernorate = {};
  bool _regionManual = false;
  bool _governorateManual = false;
  bool _cityManual = false;
  String? _selectedRegion;
  String? _selectedGovernorate;
  String? _selectedCity;

  Map<String, List<String>> _districtsByCity = {};
  bool _districtManual = false;
  String? _selectedDistrict;

  bool get _isAr => widget.lang == 'ar';

  String get _resolvedAccountType {
    final fromFlow = (widget.marketingFlow?.accountType ?? '').trim();
    if (fromFlow.isNotEmpty) return fromFlow;
    final cached = (AccountRoleCache.snapshot?.accountType ?? '').trim();
    if (cached.isNotEmpty) return cached;
    return 'user';
  }

  Future<void> _onAdLicenseAnswer(bool? v) async {
    if (v == true) {
      final marketing =
          AppRoleHelper.isMarketingAccountType(_resolvedAccountType);
      if (!marketing) {
        var name = '';
        try {
          final row = await ProfileComplianceService.loadProfileRow(_sb);
          name = (row?['full_name_ar'] ??
                  row?['full_name'] ??
                  row?['full_name_en'] ??
                  '')
              .toString();
        } catch (_) {}
        if (!mounted) return;
        await showOwnerFalUpgradeDialog(
          context: context,
          isAr: _isAr,
          accountType: _resolvedAccountType,
          fullName: name,
        );
        if (!mounted) return;
        setState(() {
          _hasRegaAdLicense = null;
          _adLicenseSource = _AdLicenseSource.unset;
        });
        return;
      }
      var gate = await runMarketerAdLicenseGate(
        context: context,
        isAr: _isAr,
        accountType: _resolvedAccountType,
        devComplianceCleared: _devComplianceCleared,
      );
      if (!mounted) return;
      if (gate == MarketerLicenseGate.needsPlan) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => SubscriptionsRootScreen(
              lang: widget.lang,
              accountType: _resolvedAccountType,
              resumeAfterPurchase: const MarketingSubscriptionResumeIntent(
                kind: MarketingSubscriptionResumeKind.addPropertyListing,
              ),
            ),
          ),
        );
        if (!mounted) return;
        gate = await runMarketerAdLicenseGate(
          context: context,
          isAr: _isAr,
          accountType: _resolvedAccountType,
          devComplianceCleared: _devComplianceCleared,
        );
      }
      if (gate != MarketerLicenseGate.proceed) {
        setState(() {
          _hasRegaAdLicense = null;
          _adLicenseSource = _AdLicenseSource.unset;
        });
        return;
      }
      _devComplianceCleared = true;
    }
    if (!mounted) return;
    setState(() {
      _hasRegaAdLicense = v;
      _licenseStepError = null;
      _error = null;
      if (v == true) {
        _adLicenseSource = _AdLicenseSource.inApp;
        _consentMarketNoLicense = false;
      } else if (v == false) {
        _adLicenseSource = _AdLicenseSource.none;
        _regaVerifyOk = null;
        _regaVerifyBanner = null;
      } else {
        _adLicenseSource = _AdLicenseSource.unset;
      }
    });
  }

  String get _advertiserRoleLabel => SubscriptionService.planAudienceLabel(
        isAr: _isAr,
        accountType: _resolvedAccountType,
      );

  /// قيم الحفظ: owner للمالك/العام، broker لأي دور تسويقي/منشأة.
  String get _advertiserRoleCode {
    final k = AppRoleHelper.fromAccountType(_resolvedAccountType);
    return AppRoleHelper.isMarketingRole(k) ? 'broker' : 'owner';
  }

  List<String> get _currentDistrictOptions {
    final city = (_selectedCity ?? _city.text).trim();
    if (city.isEmpty) return const [];
    final list = _districtsByCity[city];
    if (list != null && list.isNotEmpty) return list;
    return const [];
  }

  List<String> get _currentGovernorateOptions {
    final key = (_selectedRegion ?? '').trim();
    if (key.isEmpty) return const [];
    return _governoratesByRegion[key] ?? const [];
  }

  List<String> get _currentCityOptions {
    final key = (_selectedGovernorate ?? '').trim();
    if (key.isEmpty) return const [];
    return _citiesByGovernorate[key] ?? const [];
  }

  bool get _isLand => PropertyTypeCatalog.isLandLikeEffective(_type);

  bool get _isApartmentLike => PropertyTypeCatalog.isApartmentLike(_type);

  bool get _isVillaLike => PropertyTypeCatalog.isVillaLike(_type);

  bool get _isBuilding =>
      _type == 'building' ||
      _type == 'commercial_building' ||
      _type == 'apartment_building';
  bool get _isWarehouse => _type == 'warehouse';
  bool get _isProject => _type == 'project';
  bool get _isOther => _type == 'other';

  /// البيع يتطلب بيانات الصك
  bool get _requiresDeed => _purpose == 'sale';

  /// توافق الحفظ مع النوع المخصص والمجموعة.
  bool get _roomStatsForSave =>
      PropertyTypeCatalog.showsResidentialRoomBedCountsEffective(_type) &&
      !_isProject;

  bool get _showResidentialBedBath =>
      PropertyTypeCatalog.showsResidentialRoomBedCountsEffective(_type) &&
      !_isProject;

  bool get _showParkingYearRow =>
      PropertyTypeCatalog.showsParkingYearRowEffective(_type);

  bool get _showFurnishedRow =>
      PropertyTypeCatalog.showsFurnishedRowEffective(_type);

  bool get _showFloorFieldsRow =>
      PropertyTypeCatalog.showsFloorFieldsEffective(_type);

  bool get _showFloorFields =>
      PropertyTypeCatalog.showsFloorFieldsEffective(_type);

  static String normalizeDeedNumber(String raw) =>
      DeedNumberIntegrity.normalize(raw);

  final List<Map<String, String>> _purposeTypes = [
    {'code': 'sale', 'ar': 'بيع', 'en': 'Sale'},
    {'code': 'rent', 'ar': 'إيجار', 'en': 'Rent'},
  ];

  bool get _purposeIsRent => _purpose == 'rent' || _purpose.contains('rent');

  DateTime? get _rentEndComputed => _rentStart == null || !_purposeIsRent
      ? null
      : MarketRequestRentSchedule.endOf(
          term: _rentTerm,
          start: _rentStart!,
          days: _rentDays,
          weeks: _rentWeeks,
          months: _rentMonths,
          years: _rentYears,
        );

  void _applyPurposeGroup(String code) {
    if (code == 'rent') {
      if (_rentTerm.isEmpty) _rentTerm = 'monthly';
      _purpose = '${_rentTerm}_rent';
      _rentStart ??= MarketRequestRentSchedule.dateOnly(DateTime.now());
      return;
    }
    _purpose = code;
  }

  void _applyListingRentTerm(String term) {
    var next = term;
    var years = _rentYears;
    var months = _rentMonths;
    if (term == 'monthly' && _rentMonths >= 12) {
      next = 'yearly';
      years = 1;
      months = 1;
    }
    _rentTerm = next;
    _rentYears = years;
    _rentMonths = months;
    _purpose = '${next}_rent';
  }

  void _setListingRentMonths(int n) {
    if (n >= 12) {
      _rentTerm = 'yearly';
      _rentYears = 1;
      _rentMonths = 12;
    } else {
      _rentMonths = n.clamp(1, 11);
      _rentTerm = 'monthly';
    }
    _purpose = '${_rentTerm}_rent';
  }

  Future<void> _pickListingRentStart() async {
    final picked = await showDeedDateCalendarDialog(
      context: context,
      isAr: _isAr,
      initialDate: _rentStart ?? DateTime.now(),
    );
    if (picked == null || !mounted) return;
    setState(() => _rentStart = MarketRequestRentSchedule.dateOnly(picked));
  }

  Widget _listingRentSchedule({required bool busy}) {
    return RentTermScheduleFields(
      isAr: _isAr,
      busy: busy,
      rentTerm: _rentTerm,
      rentDays: _rentDays,
      rentWeeks: _rentWeeks,
      rentMonths: _rentMonths,
      rentYears: _rentYears,
      rentStart: _rentStart,
      rentEnd: _rentEndComputed,
      onTerm: (t) => setState(() => _applyListingRentTerm(t)),
      onDays: (n) => setState(() => _rentDays = n),
      onWeeks: (n) => setState(() => _rentWeeks = n),
      onMonths: (n) => setState(() => _setListingRentMonths(n)),
      onYears: (n) => setState(() => _rentYears = n),
      onPickStart: () => unawaited(_pickListingRentStart()),
    );
  }

  AddPropertyFormSlice _sliceForPane(int pane) {
    switch (pane) {
      case 1:
      case 12:
        return AddPropertyFormSlice.classification;
      case 2:
      case 23:
        return AddPropertyFormSlice.location;
      case 3:
      case 4:
      case 45:
        return AddPropertyFormSlice.pricing;
      case 5:
        return AddPropertyFormSlice.details;
      default:
        return AddPropertyFormSlice.classification;
    }
  }

  @override
  void initState() {
    super.initState();
    final uid = _sb.auth.currentUser?.id ?? '';
    if (uid.isEmpty ||
        (widget.userId.trim().isNotEmpty && widget.userId.trim() != uid)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppNotice.offer(
          context,
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              _isAr
                  ? 'غير مصرح لك بفتح هذه الصفحة'
                  : 'Not allowed to open this page',
            ),
          ),
        );
        Navigator.pop(context);
      });
      return;
    }
    _loadSaudiLocations();
    unawaited(RegaOpenIndicatorsService.instance.ensureLoaded());
    _loadOwnerName();
    _advertiserRole = _advertiserRoleCode;
    _wireAddPropertyNumericListeners();
    _deedNumber.addListener(_scheduleDeedDuplicateCheck);
    _price.addListener(_onPriceOrAreaChanged);
    _area.addListener(_onPriceOrAreaChanged);
    _regaAdLicenseNo.addListener(_scheduleRegaLicenseVerify);
    _regaFalLicenseNo.addListener(_scheduleRegaLicenseVerify);
    _applyInitialRegaPayload();
    _applyMarketingFlowBootstrap();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncAdvertiserRoleFromAccount();
      _appSession = context.read<AppSession>();
      _appSession?.addListener(_onConnectivityForDraft);
      ActiveFormGuard.instance.register(
        ActiveFormGuardHandle(
          id: 'add_property_listing',
          hasUnsavedInput: _hasUnsavedWizardInput,
          isPublishing: () => _saving || _publishLock,
          onSaveDraft: () => _persistListingDraft(showSnack: false),
          onDiscard: _clearListingDraftAndForm,
          leaveTitleAr: 'هل تريد إغلاق الإعلان؟',
          leaveTitleEn: 'Leave this listing?',
        ),
      );
      unawaited(_restoreListingDraftIfAny());
    });
  }

  void _syncAdvertiserRoleFromAccount() {
    final next = _advertiserRoleCode;
    if (_advertiserRole == next) return;
    if (mounted) {
      setState(() => _advertiserRole = next);
    } else {
      _advertiserRole = next;
    }
  }

  void _onConnectivityForDraft() {
    if (!_hasUnsavedWizardInput()) return;
    if (_appSession?.hasInternet == false) {
      unawaited(_persistListingDraft(showSnack: false));
    }
  }

  bool _hasUnsavedWizardInput() {
    if (_publishSucceeded) return false;
    return _title.text.trim().isNotEmpty ||
        _desc.text.trim().isNotEmpty ||
        _region.text.trim().isNotEmpty ||
        _city.text.trim().isNotEmpty ||
        _price.text.trim().isNotEmpty ||
        _area.text.trim().isNotEmpty ||
        _images.isNotEmpty;
  }

  /// إغلاق نموذج الإضافة والعودة للوحة على تبويب الرئيسية (بدون إعادة بناء الويب).
  Future<void> _popToDashboardHomeAfterPublish(
    PostPublishNavResult result,
  ) async {
    _publishSucceeded = true;
    if (mounted) setState(() => _publishLock = false);
    ActiveFormGuard.instance.unregister('add_property_listing');
    final uid = _sb.auth.currentUser?.id ?? '';
    if (uid.isNotEmpty) {
      unawaited(
        WizardFormDraft.clear(namespace: _draftNamespace, userId: uid),
      );
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop(result);
      return;
    }
    await PostAuthNavigation.openDashboard(context);
  }

  Map<String, dynamic> _snapshotListingDraft() {
    return {
      'wizard_step': _wizardStep,
      'wizard_v': 3,
      'title': _title.text,
      'desc': _desc.text,
      'region': _region.text,
      'governorate': _governorate.text,
      'city': _city.text,
      'location': _location.text,
      'address_line': _addressLine.text,
      'building_number': _buildingNumber.text,
      'national_address_code': _nationalAddressCode.text,
      'postal_code': _postalCode.text,
      'national_address_additional_number': _nationalAddressAdditionalNumber,
      'parcel_boundaries_enabled': _parcelBoundariesEnabled,
      'national_address_enabled': _nationalAddressEnabled,
      'boundary_north': _boundaryNorth.text,
      'boundary_south': _boundarySouth.text,
      'boundary_east': _boundaryEast.text,
      'boundary_west': _boundaryWest.text,
      'deed_number': _deedNumber.text,
      'deed_issuer': _deedIssuer.text,
      'deed_date': _deedDate?.toIso8601String(),
      'price': _price.text,
      'area': _area.text,
      'current_bid': _currentBid.text,
      'commission_fixed': _commissionFixedCtrl.text,
      'video_url': _videoUrl.text,
      'virtual_tour_url': _virtualTourUrl.text,
      'in_app_tour': _inAppTour?.toJson(),
      'pending_photo_shoot': _pendingPhotoShoot,
      'needs_photographer': _needsPhotographer,
      'lat': _latCtrl.text,
      'lng': _lngCtrl.text,
      'plan_number': _planNumber.text,
      'parcel_number': _parcelNumber.text,
      'obligations_detail': _obligationsDetail.text,
      'extended_usage_notes': _extendedUsageNotes.text,
      'rega_fal_license_no': _regaFalLicenseNo.text,
      'purpose': _purpose,
      'rent_term': _rentTerm,
      'rent_days': _rentDays,
      'rent_weeks': _rentWeeks,
      'rent_months': _rentMonths,
      'rent_years': _rentYears,
      'rent_start': _rentStart?.toIso8601String(),
      'type': _type,
      'currency': _currency,
      'commission_kind': _commissionKind,
      'selected_region': _selectedRegion,
      'selected_governorate': _selectedGovernorate,
      'usage_residential': _usageResidential,
      'usage_commercial': _usageCommercial,
      'negotiable': _negotiable,
      'price_on_sum': _priceOnSum,
      'accepts_mortgage_finance': _acceptsMortgageFinance,
      'no_legal_obstacles': _noLegalObstacles,
      'advertiser_role': _advertiserRole,
      'location_is_approximate': _locationIsApproximate,
      'property_age_bucket': _propertyAgeBucket,
      'is_auction': _isAuction,
      'furnished': _furnished,
      'use_map_coords': _useMapCoords,
      'price_includes_vat': _priceIncludesVat,
      'property_has_obligations': _propertyHasObligations,
      'ad_license_source': _adLicenseSource.name,
      'has_rega_ad_license': _hasRegaAdLicense,
      'consent_market_no_license': _consentMarketNoLicense,
      'show_phone_on_market': _showPhoneOnMarket,
      'rega_ad_license_no': _regaAdLicenseNo.text,
      'ejar_contract_no': _ejarContractNo.text,
      'ejar_unit_no': _ejarUnitNo.text,
      'ejar_floor_no': _ejarFloorNo.text,
      'bedrooms': _bedrooms,
      'bathrooms': _bathrooms,
      'parking_spots': _parkingSpots,
      'year_built': _yearBuilt,
      'amenities': {
        for (final e in _amenities.entries)
          if (e.value) e.key: true,
      },
      'image_meta': _images
          .map((e) => {
                'name': e.name,
                'size': e.bytes.length,
              })
          .toList(),
      'image_b64': _images.length <= 4 &&
              _images.fold<int>(0, (s, e) => s + e.bytes.length) < 1200000
          ? _images
              .map((e) => {
                    'name': e.name,
                    'data': base64Encode(e.bytes),
                  })
              .toList()
          : null,
    };
  }

  void _applyListingDraft(Map<String, dynamic> d) {
    final savedStep = (d['wizard_step'] as num?)?.toInt() ?? 0;
    final v = d['wizard_v'];
    final int migratedStep;
    if (v == 3) {
      migratedStep = savedStep;
    } else if (v == 2) {
      if (savedStep <= 1) {
        migratedStep = savedStep;
      } else if (savedStep == 2) {
        migratedStep = 1;
      } else if (savedStep == 3) {
        migratedStep = 2;
      } else {
        migratedStep = 5;
      }
    } else {
      migratedStep = savedStep >= 5 ? 5 : savedStep;
    }
    _wizardStep = migratedStep.clamp(0, _kWizardLastStep);
    _title.text = '${d['title'] ?? ''}';
    _desc.text = '${d['desc'] ?? ''}';
    _region.text = '${d['region'] ?? ''}';
    _governorate.text = '${d['governorate'] ?? ''}';
    _city.text = '${d['city'] ?? ''}';
    _location.text = '${d['location'] ?? ''}';
    _addressLine.text = '${d['address_line'] ?? ''}';
    _buildingNumber.text = '${d['building_number'] ?? ''}';
    _nationalAddressCode.text = '${d['national_address_code'] ?? ''}';
    _postalCode.text = '${d['postal_code'] ?? ''}';
    _nationalAddressAdditionalNumber =
        d['national_address_additional_number']?.toString();
    _boundaryNorth.text = '${d['boundary_north'] ?? ''}';
    _boundarySouth.text = '${d['boundary_south'] ?? ''}';
    _boundaryEast.text = '${d['boundary_east'] ?? ''}';
    _boundaryWest.text = '${d['boundary_west'] ?? ''}';
    _parcelBoundariesEnabled = d['parcel_boundaries_enabled'] == true ||
        _boundaryNorth.text.trim().isNotEmpty ||
        _boundarySouth.text.trim().isNotEmpty ||
        _boundaryEast.text.trim().isNotEmpty ||
        _boundaryWest.text.trim().isNotEmpty;
    _nationalAddressEnabled = d['national_address_enabled'] == true ||
        _nationalAddressCode.text.trim().isNotEmpty ||
        _buildingNumber.text.trim().isNotEmpty ||
        _postalCode.text.trim().isNotEmpty;
    _deedNumber.text = '${d['deed_number'] ?? ''}';
    _deedIssuer.text = '${d['deed_issuer'] ?? ''}';
    _deedDate = DateTime.tryParse('${d['deed_date'] ?? ''}');
    _price.text = '${d['price'] ?? ''}';
    _area.text = '${d['area'] ?? ''}';
    _currentBid.text = '${d['current_bid'] ?? ''}';
    _commissionFixedCtrl.text = '${d['commission_fixed'] ?? ''}';
    _videoUrl.text = '${d['video_url'] ?? ''}';
    _virtualTourUrl.text = '${d['virtual_tour_url'] ?? ''}';
    _inAppTour = InAppTour.fromRaw(d['in_app_tour']);
    final shoot = d['pending_photo_shoot'];
    _pendingPhotoShoot = shoot is Map ? Map<String, dynamic>.from(shoot) : null;
    _needsPhotographer =
        d['needs_photographer'] == true || _pendingPhotoShoot != null;
    _latCtrl.text = '${d['lat'] ?? ''}';
    _lngCtrl.text = '${d['lng'] ?? ''}';
    _planNumber.text = '${d['plan_number'] ?? ''}';
    _parcelNumber.text = '${d['parcel_number'] ?? ''}';
    _obligationsDetail.text = '${d['obligations_detail'] ?? ''}';
    _extendedUsageNotes.text = '${d['extended_usage_notes'] ?? ''}';
    _regaFalLicenseNo.text = '${d['rega_fal_license_no'] ?? ''}';
    _purpose = '${d['purpose'] ?? _purpose}';
    // لا مزاد ولا استثمار في المنصة: أي مسودة قديمة تُحوَّل إلى بيع.
    if (_purpose == 'auction' || _purpose == 'investment') _purpose = 'sale';
    if (_purpose.contains('rent')) {
      _primaryPurposeGroup = 'rent';
    } else {
      _primaryPurposeGroup = 'sale';
      _subPurposeCode = null;
    }
    _rentTerm = '${d['rent_term'] ?? _rentTerm}';
    if (_purpose.contains('rent') && _rentTerm.isEmpty) {
      if (_purpose.startsWith('daily')) {
        _rentTerm = 'daily';
      } else if (_purpose.startsWith('weekly')) {
        _rentTerm = 'weekly';
      } else if (_purpose.startsWith('yearly')) {
        _rentTerm = 'yearly';
      } else {
        _rentTerm = 'monthly';
      }
    }
    _rentDays = (d['rent_days'] as num?)?.toInt().clamp(1, 6) ?? _rentDays;
    _rentWeeks = (d['rent_weeks'] as num?)?.toInt().clamp(1, 3) ?? _rentWeeks;
    _rentMonths =
        (d['rent_months'] as num?)?.toInt().clamp(1, 12) ?? _rentMonths;
    _rentYears = (d['rent_years'] as num?)?.toInt().clamp(1, 10) ?? _rentYears;
    final rs = '${d['rent_start'] ?? ''}';
    if (rs.isNotEmpty) {
      _rentStart = DateTime.tryParse(rs);
    }
    _type = '${d['type'] ?? _type}';
    _syncUsageFromType();
    _currency = '${d['currency'] ?? _currency}';
    _commissionKind = '${d['commission_kind'] ?? ''}';
    _selectedRegion = d['selected_region']?.toString();
    _selectedGovernorate = d['selected_governorate']?.toString();
    _negotiable = d['negotiable'] == true;
    _priceOnSum = d['price_on_sum'] == true;
    _acceptsMortgageFinance = d['accepts_mortgage_finance'] == true;
    _noLegalObstacles = d['no_legal_obstacles'] == true;
    _advertiserRole = (d['advertiser_role'] ?? 'owner').toString().trim();
    if (_advertiserRole.isEmpty) _advertiserRole = 'owner';
    // بعد المسودة: اضبط صفة المعلن من نوع الحساب الفعلي (لا تعتمد على مسودة قديمة).
    _advertiserRole = _advertiserRoleCode;
    _locationIsApproximate = d['location_is_approximate'] == true;
    _propertyAgeBucket = d['property_age_bucket']?.toString();
    _isAuction = false;
    _furnished = d['furnished'] == true;
    _useMapCoords = d['use_map_coords'] == true;
    _priceIncludesVat = d['price_includes_vat'] as bool?;
    _propertyHasObligations = d['property_has_obligations'] as bool?;
    final als = '${d['ad_license_source'] ?? ''}';
    if (als.isNotEmpty) {
      try {
        _adLicenseSource = _AdLicenseSource.values.byName(als);
      } catch (_) {}
    }
    if (d.containsKey('has_rega_ad_license')) {
      _hasRegaAdLicense = d['has_rega_ad_license'] as bool?;
    }
    _consentMarketNoLicense = d['consent_market_no_license'] == true;
    _showPhoneOnMarket = d['show_phone_on_market'] == true;
    _regaAdLicenseNo.text =
        '${d['rega_ad_license_no'] ?? _regaAdLicenseNo.text}';
    _ejarContractNo.text = '${d['ejar_contract_no'] ?? ''}';
    _ejarUnitNo.text = '${d['ejar_unit_no'] ?? ''}';
    _ejarFloorNo.text = '${d['ejar_floor_no'] ?? ''}';
    _bedrooms = (d['bedrooms'] as num?)?.toInt();
    _bathrooms = (d['bathrooms'] as num?)?.toInt();
    _parkingSpots = (d['parking_spots'] as num?)?.toInt();
    _yearBuilt = (d['year_built'] as num?)?.toInt();
    for (final k in _amenities.keys) {
      _amenities[k] = false;
    }
    final draftAm = d['amenities'];
    if (draftAm is Map) {
      for (final e in draftAm.entries) {
        final k = e.key.toString();
        if (_amenities.containsKey(k) && e.value == true) {
          _amenities[k] = true;
        }
      }
    }
    _images.clear();
    final imgs = d['image_b64'];
    if (imgs is List) {
      for (final raw in imgs) {
        if (raw is! Map) continue;
        final name = '${raw['name'] ?? 'photo.jpg'}';
        final b64 = '${raw['data'] ?? ''}';
        if (b64.isEmpty) continue;
        try {
          _images.add(_PickedImage(name: name, bytes: base64Decode(b64)));
        } catch (_) {}
      }
    }
  }

  Future<void> _restoreListingDraftIfAny() async {
    final uid = _sb.auth.currentUser?.id ?? '';
    if (uid.isEmpty) return;
    final draft = await WizardFormDraft.load(
      namespace: _draftNamespace,
      userId: uid,
    );
    if (!mounted || draft == null || _hasUnsavedWizardInput()) return;
    await PropertyTypeCustomRegistry.ensureLoaded();
    if (!mounted || _hasUnsavedWizardInput()) return;
    setState(() => _applyListingDraft(draft));
    _scrollWizardStepToTop();
    AppNotice.offer(
      context,
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(_isAr
            ? 'تم استرجاع مسودة الإعلان — أكمل من حيث توقفت.'
            : 'Listing draft restored — continue where you left off.'),
      ),
    );
  }

  Future<void> _persistListingDraft({bool showSnack = true}) async {
    final uid = _sb.auth.currentUser?.id ?? '';
    if (uid.isEmpty) return;
    await WizardFormDraft.save(
      namespace: _draftNamespace,
      userId: uid,
      data: _snapshotListingDraft(),
    );
    if (showSnack && mounted) {
      final l10n = AppLocalizations.of(context);
      showFormExitNotice(
        context,
        l10n?.formExitDraftSaved ??
            (_isAr
                ? 'حُفظت البيانات التي أدخلتها كمسودة على هذا الجهاز. يمكنك العودة لآخر حقل وصلت إليه وإكمال الإدخال. المسودة لا تُرسل إلى قاعدة البيانات، وتُحذف تلقائياً عند تسجيل الخروج.'
                : 'Your entries were saved as a draft on this device. You can return to the last field you filled and continue. This draft is not stored in the database and is removed when you sign out.'),
      );
    }
  }

  Future<void> _clearListingDraftAndForm() async {
    final uid = _sb.auth.currentUser?.id ?? '';
    if (uid.isNotEmpty) {
      await WizardFormDraft.clear(namespace: _draftNamespace, userId: uid);
    }
    _title.clear();
    _desc.clear();
    _region.clear();
    _governorate.clear();
    _city.clear();
    _location.clear();
    _addressLine.clear();
    _buildingNumber.clear();
    _nationalAddressCode.clear();
    _postalCode.clear();
    _nationalAddressAdditionalNumber = null;
    _parcelBoundariesEnabled = false;
    _nationalAddressEnabled = false;
    _boundaryNorth.clear();
    _boundarySouth.clear();
    _boundaryEast.clear();
    _boundaryWest.clear();
    _lat = null;
    _lng = null;
    _latCtrl.clear();
    _lngCtrl.clear();
    _useMapCoords = false;
    _selectedRegion = null;
    _selectedGovernorate = null;
    _selectedCity = null;
    _selectedDistrict = null;
    _deedNumber.clear();
    _deedIssuer.clear();
    _deedDate = null;
    _price.clear();
    _area.clear();
    _wizardStep = 0;
    _termsAccepted = false;
    _images.clear();
    if (mounted) setState(() {});
  }

  Future<void> _onComposerClosePressed() async {
    if (_publishLock || _saving) {
      if (!mounted) return;
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(_isAr
              ? 'جاري نشر الإعلان… يرجى الانتظار حتى ظهور رقم الإعلان.'
              : 'Publishing in progress… please wait for the listing number.'),
        ),
      );
      return;
    }
    if (!_hasUnsavedWizardInput()) {
      SafeOverlayPop.pop(context, 'closed');
      return;
    }
    await _handleListingFormExit();
  }

  Future<void> _handleListingFormExit() async {
    final choice = await showFormExitConfirmDialog(
      context: context,
      isAr: _isAr,
      title: _isAr ? 'هل تريد إغلاق الإعلان؟' : 'Leave this listing?',
    );
    if (!mounted || choice == null || choice == FormExitChoice.keepEditing) {
      return;
    }
    if (choice == FormExitChoice.saveDraft) {
      await _persistListingDraft();
      if (mounted) SafeOverlayPop.pop(context, 'closed');
      return;
    }
    await _clearListingDraftAndForm();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    showFormExitNotice(
      context,
      l10n?.formExitCleared ??
          (_isAr
              ? 'مُسحت كل البيانات التي أدخلتها في الحقول. لم تُحفظ كمسودة.'
              : 'All entered data was cleared. Nothing was saved as a draft.'),
    );
    SafeOverlayPop.pop(context, 'closed');
  }

  void _applyMarketingFlowBootstrap() {
    final flow = widget.marketingFlow;
    if (flow == null) return;
    _wizardStep = 0;
    if (flow.path == MarketingListingPath.licensed) {
      _hasRegaAdLicense = true;
      _adLicenseSource = _AdLicenseSource.inApp;
      final n = (flow.initialRegaPayload?['rega_ad_license_number'] ?? '')
          .toString()
          .replaceAll(RegExp(r'\D'), '');
      if (n.length == 10) _regaAdLicenseNo.text = n;
    } else if (flow.path == MarketingListingPath.noLicenseMarket) {
      _hasRegaAdLicense = false;
      _adLicenseSource = _AdLicenseSource.none;
      _consentMarketNoLicense = true;
      _showPhoneOnMarket = flow.showOwnerPhoneOnMarket;
      _regaPayloadForInsert = {
        ..._regaPayloadForInsert,
        'no_license_market_consent': true,
        'market_without_rega_license': true,
      };
    }

    final payload = flow.initialRegaPayload ?? widget.initialRegaPayload;
    if (payload != null && payload.isNotEmpty) {
      _regaPayloadForInsert = {
        ..._regaPayloadForInsert,
        ...payload,
      };
    }
  }

  /// 0 رخصة · 12 نوع+موقع+تفاصيل · 3 سعر+صك · 4 طريقة التسعير · 5 ظهور الاسم · 6 وسائط
  int _wizardPaneKind(int step) {
    switch (step) {
      case 0:
        return 0;
      case 1:
        return 12;
      case 2:
        return 3;
      case 3:
        return 4;
      case 4:
        return 5;
      case 5:
        return 6;
      default:
        return step;
    }
  }

  void _syncPurposeFromPrimaryGroup() {
    switch (_primaryPurposeGroup) {
      case 'rent':
        _applyPurposeGroup('rent');
        break;
      case 'sale':
      default:
        _isAuction = false;
        _purpose = 'sale';
        break;
    }
  }

  void _syncUsageFromType() {
    final suitability = PropertyTypeCatalog.suitabilityForCode(_type);
    _usageResidential = suitability.residential;
    _usageCommercial = suitability.commercial;
  }

  void _refreshAutoTitle() {
    if (_marketingFlowActive) {
      final city = (_selectedCity ?? _city.text).trim();
      final typeLabel = PropertyTypeCatalog.label(_type, _isAr);
      final purposeLabel = _purposeTypes.firstWhere(
        (e) => e['code'] == _purpose,
        orElse: () => {'ar': '', 'en': ''},
      );
      final pLabel =
          _isAr ? (purposeLabel['ar'] ?? '') : (purposeLabel['en'] ?? '');
      final parts = <String>[
        if (typeLabel.isNotEmpty) typeLabel,
        if (city.isNotEmpty) city,
        if (pLabel.isNotEmpty) pLabel,
      ];
      if (parts.isEmpty) return;
      _title.text = parts.join(' · ');
      return;
    }
    _maybeSuggestSmartTitle();
  }

  void _applyInitialRegaPayload() {
    final m = widget.initialRegaPayload;
    if (m == null || m.isEmpty) return;
    _adLicenseSource = _AdLicenseSource.inApp;
    _hasRegaAdLicense = true;
    _regaPayloadForInsert = Map<String, dynamic>.from(m);
    final adNo = (m['rega_ad_license_number'] ?? '')
        .toString()
        .replaceAll(RegExp(r'\D'), '');
    if (adNo.length == 10) _regaAdLicenseNo.text = adNo;

    final pu = (m['rega_unit_price'] ?? '').toString();
    if (pu.isNotEmpty) {
      final cleaned = pu.replaceAll(',', '').replaceAll('٬', '').trim();
      final match = RegExp(r'[\d.]+').firstMatch(cleaned);
      if (match != null) _price.text = match.group(0) ?? '';
    }

    final deed = (m['deed_or_benefit_doc_number'] ?? '').toString().trim();
    if (deed.isNotEmpty) _deedNumber.text = deed;

    final pr = (m['rega_ad_purpose'] ?? '').toString();
    if (pr.isNotEmpty) {
      _purpose = _purposeFromRegaArabic(pr);
    }

    final titleHint =
        (m['marketer_entity_display_name'] ?? '').toString().trim();
    if (titleHint.isNotEmpty && _title.text.trim().isEmpty) {
      _title.text = titleHint;
    }

    final areaSqm = (m['rega_area_sqm'] ?? '').toString().trim();
    if (areaSqm.isNotEmpty) {
      final am = RegExp(r'[\d.]+')
          .firstMatch(areaSqm.replaceAll(',', '').replaceAll('٬', ''));
      if (am != null) _area.text = am.group(0) ?? '';
    }

    final rooms = (m['rega_rooms'] ?? '').toString().trim();
    if (rooms.isNotEmpty) {
      final rm = int.tryParse(
        RegExp(r'\d+').firstMatch(rooms)?.group(0) ?? '',
      );
      if (rm != null) _bedrooms = rm;
    }

    final city = (m['rega_city'] ?? '').toString().trim();
    if (city.isNotEmpty) _city.text = city;

    final reg = (m['rega_region'] ?? '').toString().trim();
    if (reg.isNotEmpty) _region.text = reg;

    final district = (m['rega_district'] ?? '').toString().trim();
    if (district.isNotEmpty) {
      _location.text = district;
    }

    final street = (m['rega_street'] ?? '').toString().trim();
    if (street.isNotEmpty) {
      _addressLine.text = street;
    }
  }

  String _purposeFromRegaArabic(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.contains('بيع') || t.contains('sale')) return 'sale';
    if (t.contains('مزاد')) return 'auction';
    if (t.contains('استثمار')) return 'investment';
    if (t.contains('يومي') || t.contains('daily')) return 'daily_rent';
    if (t.contains('شهري') || t.contains('monthly')) return 'monthly_rent';
    if (t.contains('سنوي') || t.contains('yearly')) return 'yearly_rent';
    if (t.contains('إيجار') || t.contains('rent')) return 'rent';
    return _purpose;
  }

  void _onPriceOrAreaChanged() {
    if (mounted) setState(() {});
  }

  double? _areaValueInSquareMeters() {
    final raw = double.tryParse(
      normalizeNumbers(_area.text).trim().replaceAll(',', ''),
    );
    return _areaUnit.toSquareMeters(raw);
  }

  double? _computedPricePerSqm() {
    final p = double.tryParse(
      normalizeNumbers(_price.text).trim().replaceAll(',', ''),
    );
    final a = _areaValueInSquareMeters();
    if (p == null || p <= 0 || a == null || a <= 0) return null;
    return AppMoney.roundPricePerSqm(p / a);
  }

  /// المبلغ المدخل في حقل «السعر الإجمالي» (موجب أو 0).
  double _enteredPriceValue() {
    return double.tryParse(
          normalizeNumbers(_price.text).trim().replaceAll(',', ''),
        ) ??
        0;
  }

  /// المبلغ المدخل في حقل «العمولة المقطوعة» (موجب أو 0).
  double _fixedCommissionValue() {
    return double.tryParse(
          normalizeNumbers(_commissionFixedCtrl.text)
              .trim()
              .replaceAll(',', ''),
        ) ??
        0;
  }

  /// نموذج فاتورة حيّ للمعاينة أسفل حقول السعر (يُحدَّث مع كل تغيير).
  ListingInvoiceModel _buildLiveInvoice() {
    return ListingInvoiceModel(
      enteredPrice: _enteredPriceValue(),
      priceIncludesVat: _priceIncludesVat ?? true,
      vatRate: RealEstateTaxEngine.rate,
      commissionKind: _commissionKind,
      commissionRate: _kMarketingCommissionRate,
      commissionAmount: _fixedCommissionValue(),
      currencyCode: _currency,
    );
  }

  void _scheduleRegaLicenseVerify() {
    _regaDebounce?.cancel();
    _regaDebounce = Timer(const Duration(milliseconds: 700), () async {
      final digits = _regaAdLicenseNo.text.replaceAll(RegExp(r'\D'), '');
      if (digits.length != 10) {
        if (mounted) {
          setState(() {
            _regaVerifyBanner = null;
            _regaVerifyOk = null;
          });
        }
        return;
      }
      _regaPayloadForInsert = {
        ..._regaPayloadForInsert,
        'rega_ad_license_number': digits,
      };
      if (mounted) {
        setState(() {
          _regaChecking = true;
          _regaVerifyBanner = _isAr
              ? 'جاري التحقق من الهيئة العامة للعقار… يمكنك المتابعة يدوياً إن تعذر الجلب.'
              : 'Checking REGA… you can continue with manual entry if lookup fails.';
        });
      }
      final res = await FalLicenseService(_sb).verify(digits);
      if (!mounted) return;
      setState(() {
        _regaChecking = false;
        _regaVerifyOk = res.valid;
        _regaVerifyBanner = res.valid
            ? (res.licenseStatusText ??
                (_isAr
                    ? 'تم التحقق: الرخصة سارية'
                    : 'Verified: active license'))
            : (_isAr
                ? 'تعذر الجلب من الهيئة. أكمل الحقول يدوياً ثم التالي.'
                : 'Authority lookup failed. Continue with manual fields, then Next.');
      });
      if (res.valid) {
        _regaPayloadForInsert = {
          ..._regaPayloadForInsert,
          'fal_license_verify': {
            'valid': true,
            'status': res.status,
            'license_no': res.licenseNo,
            'broker_name': res.brokerName,
            'end_date': res.endDateIso,
          },
        };
      }
    });
  }

  Future<void> _openRegaImportPage() async {
    final m = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => RegaAdLicenseImportPage(isAr: _isAr),
      ),
    );
    if (!mounted || m == null) return;
    setState(() {
      _regaPayloadForInsert = {..._regaPayloadForInsert, ...m};
      final n = (m['rega_ad_license_number'] ?? '').toString().trim();
      if (n.isNotEmpty) {
        _regaAdLicenseNo.text = n.replaceAll(RegExp(r'\D'), '');
        _regaFalLicenseNo.text = n;
      }
    });
  }

  void _wireAddPropertyNumericListeners() {
    void warnNonNumericChars(String normalized) {
      if (RegExp(r'[a-zA-Z\u0600-\u06FF]').hasMatch(normalized)) {
        if (!mounted) return;
        AppNotice.offer(
          context,
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              _isAr ? 'أدخل أرقامًا فقط' : 'Digits only',
            ),
          ),
        );
      }
    }

    void wireDigits(TextEditingController c) {
      c.addListener(() {
        if (!c.value.composing.isCollapsed) return;
        final raw = normalizeAsciiDigits(c.text);
        warnNonNumericChars(raw);
        final n = digitsOnly(raw);
        if (c.text != n) {
          c.value = TextEditingValue(
            text: n,
            selection: TextSelection.collapsed(offset: n.length),
          );
        }
      });
    }

    void wireDecimal(TextEditingController c) {
      c.addListener(() {
        if (!c.value.composing.isCollapsed) return;
        var t = normalizeAsciiDigits(c.text);
        warnNonNumericChars(t);
        t = t.replaceAll(RegExp(r'[^0-9.]'), '');
        final dot = t.indexOf('.');
        if (dot >= 0) {
          t = t.substring(0, dot + 1) +
              t.substring(dot + 1).replaceAll('.', '');
        }
        if (c.text != t) {
          c.value = TextEditingValue(
            text: t,
            selection: TextSelection.collapsed(offset: t.length),
          );
        }
      });
    }

    wireDecimal(_price);
    wireDecimal(_area);
    wireDecimal(_currentBid);
    wireDecimal(_commissionFixedCtrl);
    _commissionFixedCtrl.addListener(_onPriceOrAreaChanged);
    wireDigits(_buildingNumber);
    wireDigits(_deedNumber);
    wireDecimal(_streetWidth1);
    wireDecimal(_streetWidth2);
    wireDecimal(_streetWidth3);
    wireDecimal(_streetWidth4);
    wireDigits(_planNumber);
    wireDigits(_parcelNumber);
    wireDecimal(_latCtrl);
    wireDecimal(_lngCtrl);
  }

  @override
  void dispose() {
    ActiveFormGuard.instance.unregister('add_property_listing');
    _appSession?.removeListener(_onConnectivityForDraft);
    _title.dispose();
    _desc.dispose();
    _region.dispose();
    _governorate.dispose();
    _city.dispose();
    _location.dispose();
    _addressLine.dispose();
    _buildingNumber.dispose();
    _nationalAddressCode.dispose();
    _postalCode.dispose();
    _deedNumber.dispose();
    _deedIssuer.dispose();
    _obligationsDetail.dispose();
    _extendedUsageNotes.dispose();
    _regaDebounce?.cancel();
    _deedDupDebounce?.cancel();
    _deedNumber.removeListener(_scheduleDeedDuplicateCheck);
    _regaAdLicenseNo.removeListener(_scheduleRegaLicenseVerify);
    _regaFalLicenseNo.removeListener(_scheduleRegaLicenseVerify);
    _regaFalLicenseNo.dispose();
    _regaAdLicenseNo.dispose();
    _ejarContractNo.dispose();
    _ejarUnitNo.dispose();
    _ejarFloorNo.dispose();
    _price.removeListener(_onPriceOrAreaChanged);
    _area.removeListener(_onPriceOrAreaChanged);
    _area.dispose();
    _price.dispose();
    _commissionFixedCtrl.dispose();
    _currentBid.dispose();
    _videoUrl.dispose();
    _virtualTourUrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _streetWidth1.dispose();
    _streetWidth2.dispose();
    _streetWidth3.dispose();
    _streetWidth4.dispose();
    _planNumber.dispose();
    _parcelNumber.dispose();
    _boundaryNorth.dispose();
    _boundarySouth.dispose();
    _boundaryEast.dispose();
    _boundaryWest.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToKey(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = key.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOutCubic,
        alignment: 0.06,
      );
    });
  }

  bool get _requiresExternalLicenseBundle =>
      _adLicenseSource == _AdLicenseSource.external;

  bool get _canSubmit {
    if (!_termsAccepted) return false;
    if (!_noLegalObstacles) return false;
    if (_adLicenseSource == _AdLicenseSource.unset) return false;
    if (_hasRegaAdLicense == null) return false;
    if (_hasRegaAdLicense == true &&
        _regaAdLicenseNo.text.replaceAll(RegExp(r'\D'), '').length != 10) {
      return false;
    }
    if (_hasRegaAdLicense == false && !_consentMarketNoLicense) return false;
    if (_propertyHasObligations == null) return false;
    // — يجب الإجابة على سؤال هل المبلغ شامل ضريبة التصرفات العقارية؟ إلا عند «على السوم».
    if (_priceIncludesVat == null && !_priceOnSum) return false;
    if (_commissionKind.isNotEmpty &&
        _commissionKind != 'none' &&
        _commissionKind != 'percent' &&
        _commissionKind != 'fixed') {
      return false;
    }
    // — اختيار «مبلغ مقطوع» يستوجب إدخال قيمة موجبة.
    if (_commissionKind == 'fixed' && _fixedCommissionValue() <= 0) {
      return false;
    }
    if (_propertyHasObligations == true &&
        _obligationsDetail.text.trim().length < 3) {
      return false;
    }
    if (_requiresExternalLicenseBundle) {
      if (_images.isEmpty) return false;
      if (_videoUrl.text.trim().isEmpty) return false;
      if ((_licensePdfStoragePath ?? '').trim().isEmpty) return false;
    }
    if (_useMapCoords) {
      final lat = _parseNullableDouble(_latCtrl.text);
      final lng = _parseNullableDouble(_lngCtrl.text);
      if (lat == null || lng == null) return false;
    }
    if (_isLand && _streetCount != null && _streetCount! > 0) {
      final widths = _buildStreetWidths();
      if (widths.length < _streetCount!) return false;
    }
    if (_isAuction) {
      final bid = _parseDouble(_currentBid.text);
      if (bid <= 0) return false;
    }
    if (_requiresDeed) {
      if (normalizeDeedNumber(_deedNumber.text).isEmpty) return false;
      if (_deedDate == null) return false;
      if (_deedIssuer.text.trim().isEmpty) return false;
    }
    if (_showParkingYearRow && _yearBuilt == null) return false;
    return true;
  }

  String _wizardScreenTitle(bool isAr) {
    final pane = _wizardPaneKind(_wizardStep);
    switch (pane) {
      case 0:
        return isAr ? 'رخصة الإعلان' : 'Ad license';
      case 1:
      case 12:
        return isAr ? 'النوع والموقع والتفاصيل' : 'Type, location & details';
      case 3:
        return isAr ? 'السعر والصك' : 'Price & deed';
      case 4:
        return isAr ? 'طريقة التسعير' : 'Pricing method';
      case 5:
        return isAr ? 'الظهور في السوق' : 'Market presence';
      case 6:
        return isAr ? 'الوسائط والنشر' : 'Media & publish';
      default:
        return isAr ? 'إضافة إعلان' : 'Add listing';
    }
  }

  String _wizardStepHint(bool isAr) {
    switch (_wizardPaneKind(_wizardStep)) {
      case 0:
        return isAr
            ? 'رخصة إعلان سارية من الهيئة، أو موافقة إرسال الإعلان لسوق المسوّقين.'
            : 'A valid REGA ad license, or consent to send the listing to marketers.';
      case 12:
        return isAr
            ? 'النوع والموقع والعنوان والتفاصيل والمرافق حسب نوع العقار — دون تكرار.'
            : 'Type, location, title, specs and amenities for this property type.';
      case 3:
        return isAr
            ? 'السعر والمساحة وبيانات الصك. يُبحث عن الصك داخل المنصة الآن.'
            : 'Price, area and deed. The deed is looked up in-app for now.';
      case 4:
        return isAr
            ? 'طريقة التسعير والضريبة والعملة وقابل للتفاوض.'
            : 'Pricing mode, VAT, currency, and negotiable.';
      case 5:
        return isAr
            ? 'إظهار الاسم المستعار وحالة متصل الآن على بطاقة الإعلان.'
            : 'Show alias and online-now on the listing card.';
      case 6:
        return isAr
            ? 'الصور والفيديو والجولة التعريفية ثم النشر.'
            : 'Photos, video, the virtual tour, then publish.';
      default:
        return _formSliceHint(
            _sliceForPane(_wizardPaneKind(_wizardStep)), isAr);
    }
  }

  bool _validateLicenseStep() {
    if (_hasRegaAdLicense == null) {
      final msg = _isAr ? 'اختر نعم أو لا' : 'Choose Yes or No';
      setState(() {
        _licenseStepError = msg;
      });
      _scrollToKey(_regaCardKey);
      return false;
    }
    if (_hasRegaAdLicense == true) {
      final digits = _regaAdLicenseNo.text.replaceAll(RegExp(r'\D'), '');
      if (digits.length != 10) {
        final msg = _isAr
            ? 'أدخل رقم ترخيص الإعلان المكوّن من 10 أرقام'
            : 'Enter the 10-digit ad license number';
        setState(() {
          _licenseStepError = msg;
        });
        _scrollToKey(_regaCardKey);
        return false;
      }
      _adLicenseSource = _AdLicenseSource.inApp;
      _regaPayloadForInsert = {
        ..._regaPayloadForInsert,
        'rega_ad_license_number': digits,
        'source': 'unified_listing_license_v1',
        'manual_if_authority_unavailable': _regaVerifyOk != true,
      };
      return true;
    }
    if (!_consentMarketNoLicense) {
      final msg = _isAr
          ? 'يجب الموافقة على طرح الإعلان في السوق العقاري'
          : 'You must agree to publish the listing on the market';
      setState(() {
        _licenseStepError = msg;
      });
      _scrollToKey(_regaCardKey);
      return false;
    }
    _adLicenseSource = _AdLicenseSource.none;
    _regaPayloadForInsert = {
      ..._regaPayloadForInsert,
      'no_license_market_consent': true,
      'market_without_rega_license': true,
      'show_owner_phone_on_market': _showPhoneOnMarket,
    };
    return true;
  }

  bool _validateWizardStep(int step) {
    final pane = _wizardPaneKind(step);
    switch (pane) {
      case 0:
        return _validateLicenseStep();
      case 1:
      case 12:
        _syncPurposeFromPrimaryGroup();
        if (_propertyHasObligations == null) {
          final msg = _isAr
              ? 'حدد وجود التزامات على العقار'
              : 'Indicate if the property has obligations';
          setState(() => _classificationFieldError = msg);
          return false;
        }
        if (_propertyHasObligations == true &&
            _obligationsDetail.text.trim().length < 3) {
          final msg = _isAr
              ? 'وضّح التزامات العقار (3 أحرف على الأقل)'
              : 'Describe obligations (min. 3 characters)';
          setState(() => _classificationFieldError = msg);
          return false;
        }
        if (_purposeIsRent && _rentTerm.trim().isEmpty) {
          final msg = _isAr ? 'اختر مدة الإيجار' : 'Select a rent period';
          setState(() => _classificationFieldError = msg);
          return false;
        }
        if (!(_formKeyClassification.currentState?.validate() ?? true)) {
          setState(() => _classificationFieldError ??= _isAr
              ? 'أكمل الحقل المشار إليه في النوع أو العنوان'
              : 'Complete the marked type or title field');
          return false;
        }
        if (_useMapCoords) {
          final lat = _parseNullableDouble(_latCtrl.text);
          final lng = _parseNullableDouble(_lngCtrl.text);
          if (lat == null || lng == null) {
            setState(() {
              _classificationFieldError = _isAr
                  ? 'حدد النقطة على الخريطة أو عطّل الخيار'
                  : 'Pick a map point or turn off map';
            });
            _scrollToKey(_coordsKey);
            return false;
          }
          if (!(_formKeyCoords.currentState?.validate() ?? false)) {
            return false;
          }
        }
        if (!(_formKeyLocation.currentState?.validate() ?? true)) {
          setState(() => _classificationFieldError ??= _isAr
              ? 'أكمل حقل الموقع المشار إليه'
              : 'Complete the marked location field');
          return false;
        }
        if (_isLand && _streetCount != null && _streetCount! > 0) {
          final widths = _buildStreetWidths();
          if (widths.length < _streetCount!) {
            setState(() => _classificationFieldError =
                _isAr ? 'أدخل عرض كل شارع' : 'Enter each street width');
            return false;
          }
        }
        if (_showParkingYearRow && _yearBuilt == null) {
          setState(() => _classificationFieldError =
              _isAr ? 'سنة البناء مطلوبة' : 'Year built is required');
          return false;
        }
        if (!(_formKeyDetails.currentState?.validate() ?? true)) {
          setState(() => _classificationFieldError ??= _isAr
              ? 'أكمل حقل التفاصيل المشار إليه'
              : 'Complete the marked details field');
          return false;
        }
        _refreshAutoTitle();
        setState(() => _classificationFieldError = null);
        return true;
      case 3:
        _refreshAutoTitle();
        return _formKeyPricing.currentState?.validate() ?? true;
      case 4:
        if (_priceIncludesVat == null && !_priceOnSum) {
          setState(() => _error = _isAr
              ? 'حدد هل السعر شامل ضريبة القيمة المضافة'
              : 'Say whether the price includes VAT');
          return false;
        }
        if (_commissionKind == 'fixed' && _fixedCommissionValue() <= 0) {
          setState(() => _error =
              _isAr ? 'أدخل مبلغ العمولة' : 'Enter the commission amount');
          return false;
        }
        if (_commissionKind.isEmpty) {
          _commissionKind = 'none';
        }
        return _formKeyPricing.currentState?.validate() ?? true;
      case 6:
        if (_requiresExternalLicenseBundle) {
          if (_images.isEmpty) {
            final msg = _isAr
                ? 'أضف صور العقار (رخصة خارجية)'
                : 'Add property photos (external license)';
            setState(() => _error = msg);
            _scrollToKey(_listingMediaKey);
            return false;
          }
          if (_videoUrl.text.trim().isEmpty) {
            final msg = _isAr
                ? 'أضف فيديو (رخصة خارجية)'
                : 'Add video (external license)';
            setState(() => _error = msg);
            _scrollToKey(_listingMediaKey);
            return false;
          }
          if ((_licensePdfStoragePath ?? '').trim().isEmpty) {
            final msg = _isAr ? 'أرفع PDF الرخصة' : 'Upload license PDF';
            setState(() => _error = msg);
            _scrollToKey(_listingMediaKey);
            return false;
          }
          return true;
        }
        if (_images.isEmpty && _videoUrl.text.trim().isEmpty) {
          if (!_requiresExternalLicenseBundle) {
            return true;
          }
          final msg = _isAr ? 'أضف فيديو أو صورة' : 'Add a video or photo';
          setState(() => _error = msg);
          _scrollToKey(_listingMediaKey);
          return false;
        }
        return true;
      default:
        return true;
    }
  }

  void _scrollWizardStepToTop() {
    WizardStepNavigation.scrollToTop(_scrollCtrl);
  }

  /// بطاقة جاهزية الإعلان: تتحدّث مباشرة وتُظهر ما ينقص لرفع جودة الإعلان.
  Widget _buildReadinessCard() {
    final cs = Theme.of(context).colorScheme;
    final isAr = _isAr;
    final items = <(bool, String)>[
      (
        _type.trim().isNotEmpty,
        isAr ? 'نوع العقار والغرض' : 'Property type & purpose'
      ),
      (
        (_selectedCity ?? _city.text).trim().isNotEmpty,
        isAr ? 'المدينة والحي' : 'City & district'
      ),
      (_lat != null && _lng != null, isAr ? 'موقع الخريطة' : 'Map location'),
      (
        _parseDouble(_price.text) > 0,
        isAr ? 'السعر' : 'Price',
      ),
      (
        _parseDouble(_area.text) > 0,
        isAr ? 'المساحة' : 'Area',
      ),
      if (_requiresDeed)
        (
          normalizeDeedNumber(_deedNumber.text).isNotEmpty,
          isAr ? 'بيانات الصك' : 'Deed details'
        ),
      (_images.length >= 3, isAr ? '3 صور على الأقل' : 'At least 3 photos'),
    ];
    final done = items.where((e) => e.$1).length;
    final ratio = done / items.length;
    final missing = items.where((e) => !e.$1).toList();
    return Card(
      elevation: 0,
      color: cs.primaryContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: cs.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isAr
                        ? 'جاهزية الإعلان ${(ratio * 100).round()}%'
                        : 'Listing readiness ${(ratio * 100).round()}%',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: ratio, minHeight: 8),
            ),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                isAr
                    ? 'لرفع جودة إعلانك أضف: ${missing.map((e) => e.$2).join('، ')}'
                    : 'To improve your listing add: ${missing.map((e) => e.$2).join(', ')}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ] else ...[
              const SizedBox(height: 10),
              Text(
                isAr
                    ? 'إعلانك مكتمل وجاهز للنشر.'
                    : 'Your listing is complete and ready to publish.',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: cs.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _wizardPrev() {
    if (_wizardStep <= 0 || _wizardNavBusy) return;
    _wizardNavBusy = true;
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _wizardStep--;
        _error = null;
      });
      _scrollWizardStepToTop();
      _releaseWizardNav();
    });
  }

  void _wizardNext() {
    if (_wizardNavBusy) return;
    final step = _wizardStep;
    if (!_validateWizardStep(step)) return;
    _wizardNavBusy = true;
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (step < _kWizardLastStep) {
        setState(() {
          _wizardStep = step + 1;
          _error = null;
        });
        _scrollWizardStepToTop();
      }
      _releaseWizardNav();
    });
  }

  void _releaseWizardNav() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _wizardNavBusy = false;
    });
  }

  Widget _buildPropertyFormSlice(
    AddPropertyFormSlice slice,
    GlobalKey<FormState> formKey,
  ) {
    return _FormCard(
      isAr: _isAr,
      formKey: formKey,
      saving: _saving || _picking || _uploadingVideo || _uploadingLicensePdf,
      slice: slice,
      wizardPaneKind: _wizardPaneKind(_wizardStep),
      marketingSimplifiedForm: _marketingSimplifiedForm,
      primaryPurposeGroup: _primaryPurposeGroup,
      onPrimaryPurposeGroupChanged: (v) => setState(() {
        _primaryPurposeGroup = v;
        _subPurposeCode = null;
        _syncPurposeFromPrimaryGroup();
      }),
      subPurposeCode: _subPurposeCode,
      onSubPurposeCodeChanged: (v) => setState(() {
        _subPurposeCode = v;
        _syncPurposeFromPrimaryGroup();
      }),
      propertyHasObligations: _propertyHasObligations,
      onPropertyHasObligationsChanged: (v) =>
          setState(() => _propertyHasObligations = v),
      obligationsDetail: _obligationsDetail,
      autoFillTitle: _marketingFlowActive,
      locationsLoading: _locationsLoading,
      regionController: _region,
      governorateController: _governorate,
      cityController: _city,
      locationController: _location,
      addressLineController: _addressLine,
      nationalAddressCode: _nationalAddressCode,
      postalCode: _postalCode,
      onPickNationalAddress: () => _openMapPicker(
        kingdomOverview: _lat == null && _lng == null,
      ),
      parcelBoundariesEnabled: _parcelBoundariesEnabled,
      onParcelBoundariesEnabledChanged: (enabled) => setState(() {
        _parcelBoundariesEnabled = enabled;
        if (!enabled) {
          _boundaryNorth.clear();
          _boundarySouth.clear();
          _boundaryEast.clear();
          _boundaryWest.clear();
        }
      }),
      nationalAddressEnabled: _nationalAddressEnabled,
      onNationalAddressEnabledChanged: (enabled) => setState(() {
        _nationalAddressEnabled = enabled;
        if (!enabled) {
          _nationalAddressCode.clear();
          _buildingNumber.clear();
          _postalCode.clear();
          _nationalAddressAdditionalNumber = null;
        }
      }),
      regionManual: _regionManual,
      governorateManual: _governorateManual,
      cityManual: _cityManual,
      selectedRegion: _selectedRegion,
      selectedGovernorate: _selectedGovernorate,
      selectedCity: _selectedCity,
      regionOptions: _regionOptions,
      governorateOptions: _currentGovernorateOptions,
      cityOptions: _currentCityOptions,
      onRegionSelected: _selectRegionValue,
      onGovernorateSelected: _selectGovernorateValue,
      onCitySelected: _selectCityValue,
      onRegionManualChanged: (v) => setState(() {
        _regionManual = v;
        if (v) _selectedRegion = null;
      }),
      onGovernorateManualChanged: (v) => setState(() {
        _governorateManual = v;
        if (v) _selectedGovernorate = null;
      }),
      onCityManualChanged: (v) => setState(() {
        _cityManual = v;
        if (v) _selectedCity = null;
      }),
      type: _type,
      purpose: _purpose,
      purposeTypes: _purposeTypes,
      onTypeChanged: (v) => setState(() {
        final wasLand = _isLand;
        _type = v;
        _syncUsageFromType();
        if (wasLand && !_isLand) _clearLandOnlyFormFields();
        for (final k in _amenities.keys.toList()) {
          if (!PropertyTypeCatalog.amenityKeyRelevantForType(_type, k)) {
            _amenities[k] = false;
          }
        }
        _maybeSuggestSmartTitle();
      }),
      onPurposeChanged: (v) => setState(() {
        _applyPurposeGroup(v);
        _maybeSuggestSmartTitle();
        _scheduleDeedDuplicateCheck();
      }),
      rentSchedule: _purposeIsRent ? _listingRentSchedule(busy: _saving) : null,
      priceOnSum: _priceOnSum,
      onPriceOnSumChanged: (v) => setState(() {
        _priceOnSum = v;
        if (v) {
          _negotiable = true;
          if (_price.text.trim().isEmpty) _price.text = '0';
        }
      }),
      acceptsMortgageFinance: _acceptsMortgageFinance,
      onAcceptsMortgageFinanceChanged: (v) =>
          setState(() => _acceptsMortgageFinance = v),
      propertyAgeBucket: _propertyAgeBucket,
      onPropertyAgeBucketChanged: (v) => setState(() => _propertyAgeBucket = v),
      onSuggestSmartTitle: () => setState(() {
        _maybeSuggestSmartTitle(force: true);
      }),
      title: _title,
      desc: _desc,
      area: _area,
      price: _price,
      areaUnit: _areaUnit,
      onAreaUnitChanged: (u) => setState(() => _areaUnit = u),
      computedPricePerSqm: _computedPricePerSqm(),
      priceIncludesVat: _priceIncludesVat,
      onPriceIncludesVatChanged: (v) => setState(() => _priceIncludesVat = v),
      commissionKind: _commissionKind,
      onCommissionKindChanged: (v) => setState(() {
        _commissionKind = v;
        if (v != 'fixed') _commissionFixedCtrl.clear();
      }),
      commissionFixedCtrl: _commissionFixedCtrl,
      liveInvoice: _buildLiveInvoice(),
      currency: _currency,
      negotiable: _negotiable,
      onCurrencyChanged: (v) => setState(() => _currency = v),
      onNegotiableChanged: (v) => setState(() => _negotiable = v),
      isAuction: _isAuction,
      currentBid: _currentBid,
      onAuctionChanged: (v) => setState(() {
        _isAuction = v;
        if (!v) _currentBid.clear();
      }),
      bedrooms: _bedrooms,
      bathrooms: _bathrooms,
      parkingSpots: _parkingSpots,
      furnished: _furnished,
      yearBuilt: _yearBuilt,
      floor: _floor,
      totalFloors: _totalFloors,
      onBedroomsChanged: (v) => setState(() => _bedrooms = v),
      onBathroomsChanged: (v) => setState(() => _bathrooms = v),
      onParkingChanged: (v) => setState(() => _parkingSpots = v),
      onFurnishedChanged: (v) => setState(() => _furnished = v),
      onYearBuiltChanged: (v) => setState(() => _yearBuilt = v),
      onFloorChanged: (v) => setState(() => _floor = v),
      onTotalFloorsChanged: (v) => setState(() => _totalFloors = v),
      amenities: _amenities,
      onAmenityToggle: (k, v) => setState(() => _amenities[k] = v),
      requiresDeed: _requiresDeed,
      deedNumber: _deedNumber,
      deedIssuer: _deedIssuer,
      deedDate: _deedDate,
      deedDuplicateWarning: _deedDuplicateWarning,
      deedLookupNote: _deedLookupNote,
      classificationFieldError: _classificationFieldError,
      onPickDeedDate: _pickDeedDate,
      onClearDeedDate: () => setState(() => _deedDate = null),
      buildingNumber: _buildingNumber,
      virtualTourUrl: _virtualTourUrl,
      availabilityDate: _availabilityDate,
      onPickAvailability: _pickAvailabilityDate,
      onClearAvailability: () => setState(() => _availabilityDate = null),
      livingRooms: _livingRooms,
      kitchens: _kitchens,
      hasElevator: _hasElevator,
      independentEntrance: _independentEntrance,
      hasCentralAc: _hasCentralAc,
      hasSplitAc: _hasSplitAc,
      onLivingRoomsChanged: (v) => setState(() => _livingRooms = v),
      onKitchensChanged: (v) => setState(() => _kitchens = v),
      onHasElevatorChanged: (v) => setState(() => _hasElevator = v),
      onIndependentEntranceChanged: (v) =>
          setState(() => _independentEntrance = v),
      onHasCentralAcChanged: (v) => setState(() => _hasCentralAc = v),
      onHasSplitAcChanged: (v) => setState(() => _hasSplitAc = v),
      majlisCount: _majlisCount,
      annexCount: _annexCount,
      hasGarden: _hasGarden,
      hasPool: _hasPool,
      hasCourtyard: _hasCourtyard,
      carEntrance: _carEntrance,
      internalStair: _internalStair,
      separateApartment: _separateApartment,
      hasDriverRoom: _hasDriverRoom,
      hasMaidRoom: _hasMaidRoom,
      hasStorageRoom: _hasStorageRoom,
      onMajlisCountChanged: (v) => setState(() => _majlisCount = v),
      onAnnexCountChanged: (v) => setState(() => _annexCount = v),
      onHasGardenChanged: (v) => setState(() => _hasGarden = v),
      onHasPoolChanged: (v) => setState(() => _hasPool = v),
      onHasCourtyardChanged: (v) => setState(() => _hasCourtyard = v),
      onCarEntranceChanged: (v) => setState(() => _carEntrance = v),
      onInternalStairChanged: (v) => setState(() => _internalStair = v),
      onSeparateApartmentChanged: (v) => setState(() => _separateApartment = v),
      onHasDriverRoomChanged: (v) => setState(() => _hasDriverRoom = v),
      onHasMaidRoomChanged: (v) => setState(() => _hasMaidRoom = v),
      onHasStorageRoomChanged: (v) => setState(() => _hasStorageRoom = v),
      floorsCount: _floorsCount,
      unitsCount: _unitsCount,
      plotArea: _plotArea,
      hasLoadingDock: _hasLoadingDock,
      hasCrane: _hasCrane,
      projectType: _projectType,
      onFloorsCountChanged: (v) => setState(() => _floorsCount = v),
      onUnitsCountChanged: (v) => setState(() => _unitsCount = v),
      onPlotAreaChanged: (v) => setState(() => _plotArea = v),
      onHasLoadingDockChanged: (v) => setState(() => _hasLoadingDock = v),
      onHasCraneChanged: (v) => setState(() => _hasCrane = v),
      onProjectTypeChanged: (v) => setState(() => _projectType = v),
      landUse: _landUse,
      facade: _facade,
      streetCount: _streetCount,
      streetWidth1: _streetWidth1,
      streetWidth2: _streetWidth2,
      streetWidth3: _streetWidth3,
      streetWidth4: _streetWidth4,
      isCornerLand: _isCornerLand,
      planNumber: _planNumber,
      parcelNumber: _parcelNumber,
      onLandUseChanged: (v) => setState(() => _landUse = v),
      onFacadeChanged: (v) => setState(() => _facade = v),
      onStreetCountChanged: (v) => setState(() => _streetCount = v),
      onIsCornerLandChanged: (v) => setState(() => _isCornerLand = v),
      isLand: _isLand,
      isProject: _isProject,
      isWarehouse: _isWarehouse,
      isBuilding: _isBuilding,
      showResidentialBedBath: _showResidentialBedBath,
      showParkingYearRow: _showParkingYearRow,
      showFurnishedRow: _showFurnishedRow,
      showFloorFieldsRow: _showFloorFieldsRow,
      districtManual: _districtManual,
      selectedDistrict: _selectedDistrict,
      districtOptions: _currentDistrictOptions,
      onDistrictSelected: _selectDistrictValue,
      onDistrictManualChanged: (v) => setState(() {
        _districtManual = v;
        if (v) _selectedDistrict = null;
      }),
      boundaryNorth: _boundaryNorth,
      boundarySouth: _boundarySouth,
      boundaryEast: _boundaryEast,
      boundaryWest: _boundaryWest,
    );
  }

  static String normalizeNumbers(String input) {
    const arabicIndic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    const easternArabicIndic = [
      '۰',
      '۱',
      '۲',
      '۳',
      '۴',
      '۵',
      '۶',
      '۷',
      '۸',
      '۹'
    ];
    var out = input;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(arabicIndic[i], i.toString());
      out = out.replaceAll(easternArabicIndic[i], i.toString());
    }
    return out;
  }

  double _parseDouble(String s) {
    final v = normalizeNumbers(s).trim().replaceAll(',', '');
    return double.tryParse(v) ?? 0;
  }

  double? _parseNullableDouble(String s) {
    final v = normalizeNumbers(s).trim().replaceAll(',', '');
    if (v.isEmpty) return null;
    return double.tryParse(v);
  }

  String _resolveOwnerId() {
    final user = _sb.auth.currentUser;
    return widget.userId.trim().isNotEmpty
        ? widget.userId.trim()
        : (user?.id ?? '');
  }

  Future<void> _loadSaudiLocations() async {
    setState(() => _locationsLoading = true);
    try {
      final cascade =
          await LocationHierarchyService.instance.cascade(isAr: _isAr);
      Map<String, List<String>> distMap = {};
      try {
        distMap =
            await SaudiDistrictsService.instance.loadMergedWithCityAliases();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _regionOptions
          ..clear()
          ..addAll(cascade.regions);
        _governoratesByRegion
          ..clear()
          ..addAll(cascade.governoratesByRegion);
        _citiesByGovernorate
          ..clear()
          ..addAll(cascade.citiesByGovernorate);
        _districtsByCity = distMap;
        _locationsLoading = false;
        if (_regionOptions.isEmpty) {
          _regionManual = true;
          _governorateManual = true;
          _cityManual = true;
          _districtManual = true;
        }
        _syncLocationSelectionsFromControllers();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _locationsLoading = false;
        _regionManual = true;
        _governorateManual = true;
        _cityManual = true;
        _districtManual = true;
      });
    }
  }

  /// REGA / FAL path satisfied — enables verified marketer **direct publish** to home.
  bool _regaVerificationSatisfied() {
    final flow = widget.marketingFlow;
    if (flow != null) {
      if (flow.listingRequestOnly) return false;
      if (flow.publishToHomeFeed) return _licensedAdPayloadComplete();
      return false;
    }
    if (_regaVerifyOk == true) return true;
    final fv = _regaPayloadForInsert['fal_license_verify'];
    if (fv is Map && fv['valid'] == true) return true;
    return _licensedAdPayloadComplete();
  }

  bool _licensedAdPayloadComplete() {
    String digits(dynamic raw) => raw.toString().replaceAll(RegExp(r'\D'), '');
    final ad = digits(
      _regaPayloadForInsert['rega_ad_license_number'] ?? _regaAdLicenseNo.text,
    );
    return ad.length == 10;
  }

  bool get _forceListingRequestPath =>
      _hasRegaAdLicense == false ||
      _adLicenseSource == _AdLicenseSource.none ||
      widget.marketingFlow?.listingRequestOnly == true;

  Future<bool> _isVerifiedMarketer(String userId) async {
    // الجدول المعتمد: marketer_profiles فقط (لا marketers / is_marketer_verified).
    try {
      final m = await _sb
          .from('marketer_profiles')
          .select('is_verified')
          .eq('user_id', userId)
          .maybeSingle();
      if (m == null) return false;
      final v = m['is_verified'];
      if (v is bool) return v;
      if (v is num) return v != 0;
      if (v is String) return v.toLowerCase() == 'true' || v == '1';
    } catch (_) {}
    return false;
  }

  bool get _hasUploadedVideo => _videoUrl.text.trim().isNotEmpty;

  Future<void> _showPickImagesMenu() async {
    if (_saving || _picking || _uploadingVideo) return;
    if (kIsWeb ||
        !(defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await _pickImages(source: _PickSource.files);
      return;
    }
    if (!mounted) return;
    await showAppModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: Text(_isAr ? 'الاستديو' : 'Gallery'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImages(source: _PickSource.gallery);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: Text(_isAr ? 'الكاميرا' : 'Camera'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImages(source: _PickSource.camera);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.folder_open_outlined),
                  title: Text(_isAr ? 'اختيار من الملفات' : 'Choose files'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImages(source: _PickSource.files);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// صور + فيديو من شريط التطبيق أو كبداية الصفحة.
  Future<void> _showPickMediaMenu() async {
    if (_saving || _picking || _uploadingVideo) return;
    if (!mounted) return;

    if (kIsWeb ||
        !(defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await showAppModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: Text(_isAr ? 'صور من الملفات' : 'Images from files'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickImages(source: _PickSource.files);
                    },
                  ),
                  ListTile(
                    leading: Icon(appGlyph(Icons.video_file_outlined)),
                    title: Text(_isAr ? 'فيديو من ملف' : 'Video from file'),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (_hasUploadedVideo) {
                        AppNotice.offer(
                          context,
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              _isAr
                                  ? 'يمكن إضافة فيديو واحد فقط'
                                  : 'Only one video allowed',
                            ),
                          ),
                        );
                      } else {
                        _pickVideoFromFiles();
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      );
      return;
    }

    await showAppModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: Text(_isAr ? 'صور من المعرض' : 'Images from gallery'),
                  subtitle: Text(_isAr ? 'عدة صور' : 'Multiple images'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImages(source: _PickSource.gallery);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: Text(_isAr ? 'تصوير صورة' : 'Take photo'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImages(source: _PickSource.camera);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.folder_open_outlined),
                  title: Text(_isAr ? 'صور من الملفات' : 'Images from files'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImages(source: _PickSource.files);
                  },
                ),
                const Divider(height: 24),
                ListTile(
                  leading: const Icon(Icons.video_library_outlined),
                  title: Text(_isAr ? 'فيديو من المعرض' : 'Video from gallery'),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (_hasUploadedVideo) {
                      AppNotice.offer(
                        context,
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            _isAr
                                ? 'يمكن إضافة فيديو واحد فقط'
                                : 'Only one video allowed',
                          ),
                        ),
                      );
                    } else {
                      _pickVideoFromGallery();
                    }
                  },
                ),
                if (!kIsWeb)
                  ListTile(
                    leading: const Icon(Icons.videocam_outlined),
                    title: Text(_isAr ? 'تسجيل فيديو' : 'Record video'),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (_hasUploadedVideo) {
                        AppNotice.offer(
                          context,
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              _isAr
                                  ? 'يمكن إضافة فيديو واحد فقط'
                                  : 'Only one video allowed',
                            ),
                          ),
                        );
                      } else {
                        _pickVideoFromCamera();
                      }
                    },
                  ),
                ListTile(
                  leading: Icon(appGlyph(Icons.video_file_outlined)),
                  title: Text(_isAr ? 'فيديو من ملف' : 'Video from file'),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (_hasUploadedVideo) {
                      AppNotice.offer(
                        context,
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            _isAr
                                ? 'يمكن إضافة فيديو واحد فقط'
                                : 'Only one video allowed',
                          ),
                        ),
                      );
                    } else {
                      _pickVideoFromFiles();
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _clearUploadedVideo() => setState(() {
        _videoUrl.clear();
        _videoUploadFailed = false;
      });

  Future<void> _pickImages({required _PickSource source}) async {
    if (_saving || _picking) return;

    final nativeMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final t = AppLocalizations.of(context);
    if (nativeMobile && t != null) {
      if (source == _PickSource.gallery) {
        final ok = await RuntimePermissionHelper.ensurePhotos(context, t: t);
        if (!ok || !mounted) return;
      } else if (source == _PickSource.camera) {
        final ok = await RuntimePermissionHelper.ensureCamera(context, t: t);
        if (!ok || !mounted) return;
      }
    }

    setState(() {
      _picking = true;
      _error = null;
    });
    suspendAutoLock.value = true;
    try {
      final newOnes = <_PickedImage>[];
      if (source == _PickSource.files ||
          kIsWeb ||
          !(defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final res = await FilePicker.platform.pickFiles(
          allowMultiple: true,
          type: FileType.image,
          withData: true,
        );
        if (!mounted) return;
        if (res != null) {
          for (final f in res.files) {
            final b = f.bytes;
            final n = f.name;
            if (b != null && n.isNotEmpty) {
              newOnes.add(_PickedImage(name: n, bytes: b));
            }
          }
        }
      } else {
        final picker = ImagePicker();
        if (source == _PickSource.gallery) {
          final files = await picker.pickMultiImage(imageQuality: 90);
          if (!mounted) return;
          for (final x in files) {
            final b = await x.readAsBytes();
            final n = x.name.isNotEmpty
                ? x.name
                : 'image_${DateTime.now().millisecondsSinceEpoch}.jpg';
            newOnes.add(_PickedImage(name: n, bytes: b));
          }
        } else if (source == _PickSource.camera) {
          final x = await picker.pickImage(
            source: ImageSource.camera,
            imageQuality: 90,
          );
          if (!mounted) return;
          if (x != null) {
            final b = await x.readAsBytes();
            final n = x.name.isNotEmpty
                ? x.name
                : 'camera_${DateTime.now().millisecondsSinceEpoch}.jpg';
            newOnes.add(_PickedImage(name: n, bytes: b));
          }
        }
      }
      if (!mounted) return;
      setState(() {
        if (newOnes.isNotEmpty) _images.addAll(newOnes);
        _picking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _picking = false;
        _error = e.toString();
      });
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content:
              Text(_isAr ? 'فشل اختيار الصور: $e' : 'Image pick failed: $e'),
        ),
      );
    } finally {
      suspendAutoLock.value = false;
    }
  }

  void _removeImageAt(int i) => setState(() => _images.removeAt(i));

  void _moveImage(int from, int to) => setState(() {
        final item = _images.removeAt(from);
        _images.insert(to, item);
      });

  Future<void> _openMapPicker({bool kingdomOverview = false}) async {
    double? initialLatitude = _lat;
    double? initialLongitude = _lng;
    if (_lat == null || _lng == null) {
      final city = (_selectedCity ?? _city.text).trim();
      if (city.isNotEmpty) {
        final loc = await SaudiLocationsService.instance.findByCity(city);
        if (loc != null && loc.lat != 0 && loc.lng != 0) {
          initialLatitude = loc.lat;
          initialLongitude = loc.lng;
        }
      }
    }
    if (!mounted) return;
    final res = await NationalAddressPickerScreen.pick(
      context,
      isAr: _isAr,
      initialLatitude: initialLatitude,
      initialLongitude: initialLongitude,
      kingdomOverview: kingdomOverview && initialLatitude == null,
    );
    if (!mounted || res == null) return;
    final lat = res.latitude;
    final lng = res.longitude;
    final metaCity = (res.city ?? '').trim();
    final metaRegion = (res.region ?? '').trim();
    final metaGov = (res.governorate ?? '').trim();
    final metaDistrict = (res.district ?? '').trim();
    setState(() {
      if (lat != null && lng != null) {
        _useMapCoords = true;
        _locationIsApproximate = false;
        _lat = lat;
        _lng = lng;
        _latCtrl.text = lat.toStringAsFixed(6);
        _lngCtrl.text = lng.toStringAsFixed(6);
      }
      if ((res.shortAddress ?? '').trim().isNotEmpty) {
        _nationalAddressCode.text = res.shortAddress!.trim();
        _nationalAddressEnabled = true;
      }
      if ((res.buildingNumber ?? '').trim().isNotEmpty) {
        _buildingNumber.text = res.buildingNumber!.trim();
      }
      if ((res.postalCode ?? '').trim().isNotEmpty) {
        _postalCode.text = res.postalCode!.trim();
      }
      if ((res.street ?? '').trim().isNotEmpty) {
        _addressLine.text = res.street!.trim();
      }
      _nationalAddressAdditionalNumber = res.additionalNumber;
      _error = null;
    });
    if (_lat != null && _lng != null) {
      if (metaCity.isNotEmpty || metaRegion.isNotEmpty) {
        await _applyResolvedLocation(
          region: metaRegion,
          governorate: metaGov,
          city: metaCity,
          district: metaDistrict,
        );
      } else {
        await _fillLocationFromNearest();
      }
      _maybeSuggestSmartTitle();
      if (!mounted) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'coords_temp_${widget.userId}',
        jsonEncode({
          'lat': _lat,
          'lng': _lng,
          'approximate': _locationIsApproximate,
        }),
      );
      if (!mounted) return;
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            _isAr
                ? 'تم اعتماد الموقع ونقل الإحداثيات إلى حقول الإعلان.'
                : 'Location confirmed and coordinates copied to the listing form.',
          ),
        ),
      );
    }
  }

  Future<void> _fillLocationFromNearest() async {
    if (_lat == null || _lng == null) return;
    final info = await SaudiLocationsService.instance.findNearest(_lat!, _lng!);
    if (!mounted || info == null) return;
    final r = _isAr ? info.regionAr.trim() : info.regionEn.trim();
    final rawG =
        _isAr ? info.governorateAr?.trim() : info.governorateEn?.trim();
    final g = (rawG != null && rawG.isNotEmpty) ? rawG : '';
    final c = _isAr ? info.cityAr.trim() : info.cityEn.trim();
    await _applyResolvedLocation(
      region: r,
      governorate: g.isNotEmpty ? g : c,
      city: c,
      district: '',
    );
  }

  /// يضبط الهرم منطقة→محافظة→مدينة→حي بحيث تظهر في القوائم (لا تبقى المنطقة فقط).
  Future<void> _applyResolvedLocation({
    required String region,
    required String governorate,
    required String city,
    required String district,
  }) async {
    final r = region.trim();
    final gIn = governorate.trim();
    final c = city.trim();
    final d = district.trim();
    if (!mounted) return;

    setState(() {
      _regionManual = false;
      _governorateManual = false;
      _cityManual = false;
      _districtManual = false;

      if (r.isNotEmpty) {
        _selectedRegion = r;
        _region.text = r;
      }

      final govList = r.isEmpty
          ? const <String>[]
          : (_governoratesByRegion[r] ?? const <String>[]);
      var g = gIn;
      if (g.isEmpty && govList.length == 1) {
        g = govList.first;
      }
      if (g.isNotEmpty) {
        if (govList.contains(g)) {
          _selectedGovernorate = g;
          _governorate.text = g;
        } else {
          _governorateManual = true;
          _selectedGovernorate = null;
          _governorate.text = g;
        }
      }

      final govKey = (_selectedGovernorate ?? _governorate.text).trim();
      final cityList = govKey.isEmpty
          ? const <String>[]
          : (_citiesByGovernorate[govKey] ?? const <String>[]);
      if (c.isNotEmpty) {
        if (cityList.contains(c)) {
          _selectedCity = c;
          _city.text = c;
        } else {
          // أظهر المدينة كنص حتى لو لم تكن في القائمة بعد.
          _cityManual = true;
          _selectedCity = null;
          _city.text = c;
        }
      }

      _selectedDistrict = null;
      _location.clear();
      _syncLocationSelectionsFromControllers();
    });

    final cityKey = (_selectedCity ?? _city.text).trim();
    if (cityKey.isEmpty) return;

    List<String> districts = _districtsByCity[cityKey] ?? const [];
    if (districts.isEmpty) {
      districts =
          await SaudiDistrictsService.instance.districtsForCity(cityKey);
      if (!mounted) return;
      if (districts.isNotEmpty) {
        setState(() {
          _districtsByCity = Map<String, List<String>>.from(_districtsByCity)
            ..[cityKey] = districts;
        });
      }
    }

    if (d.isNotEmpty) {
      String? match;
      for (final x in districts) {
        if (x == d || x.contains(d) || d.contains(x)) {
          match = x;
          break;
        }
      }
      if (match != null) {
        await _selectDistrictValue(match);
      } else {
        setState(() {
          _districtManual = true;
          _selectedDistrict = null;
          _location.text = d;
        });
      }
    } else if (districts.length == 1) {
      await _selectDistrictValue(districts.first);
    }
  }

  /// عنوان إعلان ذكي من النوع + الغرض + المدينة/الحي (عندما يكون العنوان فارغاً).
  void _maybeSuggestSmartTitle({bool force = false}) {
    if (!force && _title.text.trim().isNotEmpty) return;
    final typeLabel = PropertyTypeCatalog.label(_type, _isAr);
    final purpose = _purpose.trim().toLowerCase();
    final purposeBit = purpose.contains('rent')
        ? (_isAr ? 'للإيجار' : 'for rent')
        : (purpose.contains('auction')
            ? (_isAr ? 'للمزاد' : 'for auction')
            : (_isAr ? 'للبيع' : 'for sale'));
    final city = (_selectedCity ?? _city.text).trim();
    final district = (_selectedDistrict ?? _location.text).trim();
    final suggested = PropertyListingDisplay.composeListingHeadline(
      typeLabel: typeLabel,
      purposeBit: purposeBit,
      city: city,
      district: district.isNotEmpty && district != city ? district : null,
      isAr: _isAr,
      includeCity: false,
    );
    if (suggested.trim().isEmpty) return;
    _title.text = suggested.trim();
  }

  Future<void> _selectDistrictValue(String? value) async {
    if (value == null) return;
    if (value == _kManualOptionValue) {
      setState(() {
        _districtManual = true;
        _selectedDistrict = null;
        _location.clear();
      });
      return;
    }
    setState(() {
      _districtManual = false;
      _selectedDistrict = value;
      _location.text = value;
      _maybeSuggestSmartTitle();
    });
  }

  Future<bool> _videoPassesUploadPolicy({
    String? path,
    Uint8List? bytes,
  }) async {
    if (bytes != null && bytes.length > _kMaxVideoBytes) {
      if (mounted) {
        AppNotice.offer(
          context,
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              _isAr
                  ? 'حجم الفيديو يتجاوز الحد المسموح (50 م.ب)'
                  : 'Video exceeds maximum size (50 MB)',
            ),
          ),
        );
      }
      return false;
    }
    if (!kIsWeb && path != null && path.isNotEmpty) {
      final dur = await readVideoDurationFromPath(path);
      if (dur != null && dur.inSeconds > _kMaxVideoSeconds) {
        if (mounted) {
          AppNotice.offer(
            context,
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                _isAr
                    ? 'مدة الفيديو يجب ألا تتجاوز دقيقتين'
                    : 'Video must be at most 2 minutes',
              ),
            ),
          );
        }
        return false;
      }
    }
    return true;
  }

  void _onLatChanged(String value) =>
      setState(() => _lat = _parseNullableDouble(value));

  void _onLngChanged(String value) =>
      setState(() => _lng = _parseNullableDouble(value));

  Future<void> _loadOwnerName() async {
    try {
      final ownerId = _resolveOwnerId();
      if (ownerId.isEmpty) return;
      final up = await _sb
          .from('users_profiles')
          .select(
              'first_name_ar, fourth_name_ar, first_name_en, fourth_name_en, username, email')
          .eq('user_id', ownerId)
          .maybeSingle();
      if (up != null) {
        if (_isAr) {
          _ownerFirstName = (up['first_name_ar'] as String?)?.trim();
          _ownerLastName = (up['fourth_name_ar'] as String?)?.trim();
        } else {
          _ownerFirstName = (up['first_name_en'] as String?)?.trim();
          _ownerLastName = (up['fourth_name_en'] as String?)?.trim();
        }
        if ((_ownerFirstName == null || _ownerFirstName!.isEmpty) &&
            (_ownerLastName == null || _ownerLastName!.isEmpty)) {
          _ownerFirstName = (up['username'] as String?)?.trim();
          if (_ownerFirstName == null || _ownerFirstName!.isEmpty) {
            _ownerFirstName = (up['email'] as String?)?.trim();
          }
        }
      }
      if (_ownerFirstName == null || _ownerFirstName!.isEmpty) {
        Map<String, dynamic>? p;
        try {
          p = await _sb
              .from('profiles')
              .select('full_name, phone')
              .eq('user_id', ownerId)
              .maybeSingle();
        } catch (_) {
          try {
            p = await _sb
                .from('profiles')
                .select('full_name, phone')
                .eq('id', ownerId)
                .maybeSingle();
          } catch (_) {
            p = null;
          }
        }
        if (p != null) {
          final name = (p['full_name'] ?? p['phone'])?.toString();
          if (name != null && name.trim().isNotEmpty) {
            _ownerFirstName = name.trim();
          }
        }
      }

      _marketerPublishName = null;
      final verified = await _isVerifiedMarketer(ownerId);
      if (verified) {
        try {
          final mp = await _sb
              .from('marketer_profiles')
              .select('full_name_ar, full_name_en, full_name')
              .eq('user_id', ownerId)
              .maybeSingle();
          if (mp != null) {
            final n = _isAr
                ? (mp['full_name_ar'] ?? mp['full_name_en'] ?? mp['full_name'])
                : (mp['full_name_en'] ?? mp['full_name_ar'] ?? mp['full_name']);
            final t = n?.toString().trim();
            if (t != null && t.isNotEmpty) {
              _marketerPublishName = t;
            }
          }
        } catch (_) {}
      }

      if (mounted) setState(() {});
      unawaited(_loadPublisherIdentityPrefs());
    } catch (_) {}
  }

  Future<void> _loadPublisherIdentityPrefs() async {
    try {
      await PublisherIdentityPrefs.instance.ensureLoaded();
      if (!mounted) return;
      final id = PublisherIdentityPrefs.instance;
      setState(() {
        _pubNameSource = id.nameSource;
        _pubPhoneSource = PublicPhoneSource.hidden;
        _publishPresenceOnCards = false;
        _officialNameCached = id.officialName(isAr: _isAr);
        _displayAliasCached = id.aliasName(isAr: _isAr);
        _primaryPhoneCached = id.primaryPhone;
        _secondaryPhoneCached = id.secondaryPhone;
      });
    } catch (_) {}
  }

  /// عمود location = الحي فقط (المحافظة في عمود governorate)
  String _composeLocationForDb() => _location.text.trim();

  /// يطابق القيم المخزّنة في الحقول مع عناصر القوائم بعد تحميل JSON (يصلح ظهور قوائم فارغة).
  void _syncLocationSelectionsFromControllers() {
    final r = _region.text.trim();
    if (r.isNotEmpty && _regionOptions.contains(r)) {
      _regionManual = false;
      _selectedRegion = r;
    }
    final regKey = (_selectedRegion ?? _region.text).trim();
    if (regKey.isEmpty) return;
    final govList = _governoratesByRegion[regKey] ?? const [];
    final g = _governorate.text.trim();
    if (g.isNotEmpty && govList.contains(g)) {
      _governorateManual = false;
      _selectedGovernorate = g;
    }
    final govKey = (_selectedGovernorate ?? _governorate.text).trim();
    if (govKey.isEmpty) return;
    final cityList = _citiesByGovernorate[govKey] ?? const [];
    final c = _city.text.trim();
    if (c.isNotEmpty && cityList.contains(c)) {
      _cityManual = false;
      _selectedCity = c;
    }
  }

  Future<void> _selectRegionValue(String? value) async {
    if (value == null) return;
    if (value == _kManualOptionValue) {
      setState(() {
        _regionManual = true;
        _selectedRegion = null;
        _region.clear();
        _selectedGovernorate = null;
        _governorate.clear();
        _governorateManual = true;
        _selectedCity = null;
        _city.clear();
        _cityManual = true;
        _selectedDistrict = null;
        _districtManual = false;
        _location.clear();
      });
      return;
    }
    setState(() {
      _regionManual = false;
      _selectedRegion = value;
      _region.text = value;
      _selectedGovernorate = null;
      _governorate.clear();
      _governorateManual = false;
      _selectedCity = null;
      _city.clear();
      _cityManual = false;
      _selectedDistrict = null;
      _districtManual = false;
      _location.clear();
    });
    final opts = _governoratesByRegion[value] ?? const [];
    if (opts.length == 1) {
      await _selectGovernorateValue(opts.first);
    }
  }

  Future<void> _selectGovernorateValue(String? value) async {
    if (value == null) return;
    if (value == _kManualOptionValue) {
      setState(() {
        _governorateManual = true;
        _selectedGovernorate = null;
        _governorate.clear();
        _selectedCity = null;
        _city.clear();
        _cityManual = true;
        _selectedDistrict = null;
        _districtManual = false;
        _location.clear();
      });
      return;
    }
    setState(() {
      _governorateManual = false;
      _selectedGovernorate = value;
      _governorate.text = value;
      _selectedCity = null;
      _city.clear();
      _cityManual = false;
      _selectedDistrict = null;
      _districtManual = false;
      _location.clear();
    });
    final cities = _citiesByGovernorate[value] ?? const [];
    if (cities.length == 1) {
      await _selectCityValue(cities.first);
    }
  }

  Future<void> _selectCityValue(String? value) async {
    if (value == null) return;
    if (value == _kManualOptionValue) {
      setState(() {
        _cityManual = true;
        _selectedCity = null;
        _city.clear();
        _selectedDistrict = null;
        _districtManual = false;
        _location.clear();
      });
      return;
    }
    setState(() {
      _cityManual = false;
      _selectedCity = value;
      _city.text = value;
      _selectedDistrict = null;
      _districtManual = false;
      _location.clear();
      _maybeSuggestSmartTitle();
    });

    final info = await SaudiLocationsService.instance.findByCity(value);
    if (!mounted || info == null) return;

    final regionValue = _isAr ? info.regionAr.trim() : info.regionEn.trim();
    if (_region.text.trim().isEmpty && regionValue.isNotEmpty) {
      setState(() {
        _regionManual = false;
        _selectedRegion = regionValue;
        _region.text = regionValue;
      });
    }

    final governorateValue =
        _isAr ? info.governorateAr?.trim() : info.governorateEn?.trim();
    if (governorateValue != null &&
        governorateValue.isNotEmpty &&
        _governorate.text.trim().isEmpty) {
      setState(() {
        _governorateManual = false;
        _selectedGovernorate = governorateValue;
        _governorate.text = governorateValue;
      });
    }

    if (!_useMapCoords) {
      final lat = info.lat;
      final lng = info.lng;
      if (lat != 0.0 || lng != 0.0) {
        setState(() {
          _lat = lat;
          _lng = lng;
          _latCtrl.text = lat.toStringAsFixed(6);
          _lngCtrl.text = lng.toStringAsFixed(6);
        });
      }
    }
  }

  Future<void> _tryAutoFillRegionAndCoordsFromCity() async {
    final cityValue = _city.text.trim();
    if (cityValue.isEmpty) return;
    final info = await SaudiLocationsService.instance.findByCity(cityValue);
    if (!mounted || info == null) return;

    final regionValue = _isAr ? info.regionAr.trim() : info.regionEn.trim();
    if (_region.text.trim().isEmpty && regionValue.isNotEmpty) {
      setState(() {
        _region.text = regionValue;
        _selectedRegion = regionValue;
        _regionManual = false;
      });
    }

    final governorateValue =
        _isAr ? info.governorateAr?.trim() : info.governorateEn?.trim();
    if (governorateValue != null &&
        governorateValue.isNotEmpty &&
        _governorate.text.trim().isEmpty) {
      setState(() {
        _governorate.text = governorateValue;
        _selectedGovernorate = governorateValue;
        _governorateManual = false;
      });
    }

    if (!_useMapCoords && (_lat == null || _lng == null)) {
      setState(() {
        _lat = info.lat;
        _lng = info.lng;
        _latCtrl.text = info.lat.toStringAsFixed(6);
        _lngCtrl.text = info.lng.toStringAsFixed(6);
      });
    }
  }

  Future<void> _showSuccessChoice({
    String? listingPublicCode,
    String? propertyId,
  }) async {
    _publishSucceeded = true;
    final code = (listingPublicCode ?? '').trim();
    final t = AppLocalizations.of(context);
    final choice = await showAdaptivePostPublishDialog(
      context: context,
      isAr: _isAr,
      leadingIcon: Icons.home_rounded,
      accentColor: const Color(0xFF0F766E),
      title: t?.listingPublishLiveSuccessTitle ??
          (_isAr ? 'تم إرسال الطلب إلى الرئيسية' : 'Sent to Home'),
      body: t?.listingPublishLiveSuccessBody ??
          (_isAr
              ? 'إعلانك منشور ومعتمد ومرتبط بالبيانات الحكومية. يظهر رقم الإعلان على البطاقة، والرئيسية تُحدَّث فوراً وتفتح عليه في الأعلى.'
              : 'Your listing is live, verified, and linked to official records. The listing number appears on the card, and Home refreshes instantly to open on it at the top.'),
      statusChip: t?.listingPublishLiveStatusChip ??
          (_isAr ? 'منشور في الرئيسية' : 'Live on Home'),
      codeLine: code.isEmpty
          ? null
          : (_isAr
              ? 'رقم الإعلان: ${DisplayIds.tenDigit(code)}'
              : 'Listing no.: ${DisplayIds.tenDigit(code)}'),
      actions: [
        AdaptivePostPublishAction(
          id: 'back',
          label: _isAr ? 'الرئيسية' : 'Home',
          icon: Icons.home_outlined,
          outlined: true,
        ),
        AdaptivePostPublishAction(
          id: 'again',
          label: t?.listingPublishNewListingAction ??
              (_isAr ? 'إعلان جديد' : 'New listing'),
          icon: Icons.add,
          filled: true,
        ),
      ],
    );
    if (!mounted) return;
    if (choice == 'again') {
      setState(() {
        _publishLock = false;
        _publishSucceeded = false;
      });
      _resetForm();
      final uid = _sb.auth.currentUser?.id ?? '';
      if (uid.isNotEmpty) {
        unawaited(
          WizardFormDraft.clear(namespace: _draftNamespace, userId: uid),
        );
      }
      return;
    }
    await _popToDashboardHomeAfterPublish(
      PostPublishNavResult.liveHome(
        propertyId: propertyId,
        listingPublicCode: code.isEmpty ? null : code,
      ),
    );
  }

  Future<void> _showRequestSuccess({
    required String requestId,
    String? listingRequestPublicCode,
  }) async {
    final code = (listingRequestPublicCode ?? '').trim();
    final t = AppLocalizations.of(context);
    _publishSucceeded = true;
    final choice = await showAdaptivePostPublishDialog(
      context: context,
      isAr: _isAr,
      leadingIcon: appGlyph(Icons.handshake_outlined),
      accentColor: const Color(0xFF0F766E),
      title: t?.listingPublishMarketingSuccessTitle ??
          (_isAr ? 'تم إرسال طلب التسويق' : 'Marketing request sent'),
      body: t?.listingPublishMarketingSuccessBody ??
          (_isAr
              ? 'سيُراجع الطلب ويُعيَّن له مسوّق معتمد. لا يظهر في الرئيسية حتى يُعتمد ويُربط بالتصريح الحكومي. تابع الحالة من «متابعة الطلب».'
              : 'Your request will be reviewed and assigned to a licensed marketer. It will not appear on Home until it is approved and linked to the official permit. Track it from Follow request.'),
      statusChip: t?.listingPublishMarketingStatusChip ??
          (_isAr ? 'بانتظار مسوّق معتمد' : 'Waiting for a marketer'),
      codeLine: code.isEmpty
          ? null
          : (_isAr
              ? 'رقم طلب التسويق: ${DisplayIds.tenDigit(code)}'
              : 'Marketing request no.: ${DisplayIds.tenDigit(code)}'),
      actions: [
        AdaptivePostPublishAction(
          id: 'home',
          label: _isAr ? 'الرئيسية' : 'Home',
          icon: Icons.home_outlined,
          outlined: true,
        ),
        AdaptivePostPublishAction(
          id: 'again',
          label: t?.listingPublishNewListingAction ??
              (_isAr ? 'إعلان جديد' : 'New listing'),
          icon: Icons.add,
          filled: true,
        ),
        AdaptivePostPublishAction(
          id: 'status',
          label: _isAr ? 'متابعة الطلب' : 'Follow request',
        ),
      ],
    );
    if (!mounted) return;
    if (choice == 'again') {
      setState(() {
        _publishLock = false;
        _publishSucceeded = false;
      });
      _resetForm();
      final uid = _sb.auth.currentUser?.id ?? '';
      if (uid.isNotEmpty) {
        unawaited(
          WizardFormDraft.clear(namespace: _draftNamespace, userId: uid),
        );
      }
      return;
    }
    if (choice == 'status') {
      setState(() {
        _publishLock = false;
        _publishSucceeded = true;
      });
      ActiveFormGuard.instance.unregister('add_property_listing');
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              ListingRequestStatusPage(requestId: requestId, lang: widget.lang),
        ),
      );
      if (!mounted) return;
      await _popToDashboardHomeAfterPublish(
        PostPublishNavResult.marketingDesk(listingRequestId: requestId),
      );
      return;
    }
    await _popToDashboardHomeAfterPublish(
      PostPublishNavResult.marketingDesk(listingRequestId: requestId),
    );
  }

  void _resetForm() {
    setState(() {
      _title.clear();
      _desc.clear();
      _region.clear();
      _governorate.clear();
      _city.clear();
      _location.clear();
      _addressLine.clear();
      _buildingNumber.clear();
      _nationalAddressCode.clear();
      _postalCode.clear();
      _nationalAddressAdditionalNumber = null;
      _deedNumber.clear();
      _deedIssuer.clear();
      _deedDate = null;
      _selectedRegion = null;
      _selectedGovernorate = null;
      _selectedCity = null;
      _regionManual = false;
      _governorateManual = false;
      _cityManual = false;
      _area.clear();
      _price.clear();
      _commissionFixedCtrl.clear();
      _priceIncludesVat = null;
      _commissionKind = '';
      _usedDefaultCover = false;
      _committedRequestId = null;
      _committedPropertyId = null;
      _committedPublicCode = null;
      _committedMedia = null;
      _currentBid.clear();
      _type = 'villa';
      _syncUsageFromType();
      _purpose = 'sale';
      _isAuction = false;
      _images.clear();
      _useMapCoords = false;
      _lat = null;
      _lng = null;
      _latCtrl.clear();
      _lngCtrl.clear();
      _currency = 'SAR';
      _negotiable = false;
      _priceOnSum = false;
      _acceptsMortgageFinance = false;
      _noLegalObstacles = false;
      _advertiserRole = _advertiserRoleCode;
      _locationIsApproximate = false;
      _showOwnerNameOnCards = false;
      _propertyAgeBucket = null;
      _bedrooms = null;
      _bathrooms = null;
      _parkingSpots = null;
      _furnished = false;
      _yearBuilt = null;
      _floor = null;
      _totalFloors = null;
      _videoUrl.clear();
      _videoUploadFailed = false;
      _virtualTourUrl.clear();
      _availabilityDate = null;
      _livingRooms = null;
      _kitchens = null;
      _hasElevator = false;
      _independentEntrance = false;
      _hasCentralAc = false;
      _hasSplitAc = false;
      _majlisCount = null;
      _annexCount = null;
      _hasGarden = false;
      _hasPool = false;
      _hasCourtyard = false;
      _carEntrance = false;
      _internalStair = false;
      _separateApartment = false;
      _hasDriverRoom = false;
      _hasMaidRoom = false;
      _hasStorageRoom = false;
      _floorsCount = null;
      _unitsCount = null;
      _plotArea = null;
      _hasLoadingDock = false;
      _hasCrane = false;
      _projectType = null;
      _landUse = null;
      _facade = null;
      _streetCount = null;
      _streetWidth1.clear();
      _streetWidth2.clear();
      _streetWidth3.clear();
      _streetWidth4.clear();
      _isCornerLand = false;
      _planNumber.clear();
      _parcelNumber.clear();
      _boundaryNorth.clear();
      _boundarySouth.clear();
      _boundaryEast.clear();
      _boundaryWest.clear();
      _parcelBoundariesEnabled = false;
      _nationalAddressEnabled = false;
      _selectedDistrict = null;
      _districtManual = false;
      for (final k in _amenities.keys) {
        _amenities[k] = false;
      }
      _adLicenseSource = _AdLicenseSource.unset;
      _propertyHasObligations = null;
      _obligationsDetail.clear();
      _extendedUsageNotes.clear();
      _licensePdfStoragePath = null;
      _uploadingLicensePdf = false;
      _areaUnit = ListingAreaUnit.m2;
      _regaFalLicenseNo.clear();
      _regaChecking = false;
      _regaVerifyBanner = null;
      _regaVerifyOk = null;
      _error = null;
      _termsAccepted = false;
      _wizardStep = 0;
      _hasRegaAdLicense = null;
      _consentMarketNoLicense = false;
      _showPhoneOnMarket = false;
      _licenseStepError = null;
      _regaAdLicenseNo.clear();
      _ejarContractNo.clear();
      _ejarUnitNo.clear();
      _ejarFloorNo.clear();
    });
  }

  Map<String, dynamic>? _amenitiesPayloadOrNull() {
    final selected = <String, bool>{};
    _amenities.forEach((k, v) {
      if (v) {
        if (_isLand) {
          const landAmenities = ['security', 'parking', 'wifi'];
          if (landAmenities.contains(k)) selected[k] = true;
        } else {
          selected[k] = true;
        }
      }
    });
    return selected.isEmpty ? null : selected;
  }

  List<double> _buildStreetWidths() {
    final raw = [
      _streetWidth1.text,
      _streetWidth2.text,
      _streetWidth3.text,
      _streetWidth4.text,
    ];
    final out = <double>[];
    for (final item in raw) {
      final d = _parseNullableDouble(item);
      if (d != null && d > 0) out.add(d);
    }
    return out;
  }

  Map<String, dynamic>? _buildExtraDetails() {
    final map = <String, dynamic>{};
    if (_isLand) {
      map.addAll({
        'land_use': _landUse,
        'facade': _facade,
        'street_count': _streetCount,
        'street_widths': _buildStreetWidths(),
        'is_corner': _isCornerLand,
        'plan_number': _planNumber.text.trim(),
        'parcel_number': _parcelNumber.text.trim(),
      });
    } else if (_isApartmentLike) {
      map.addAll({
        'living_rooms': _livingRooms,
        'kitchens': _kitchens,
        'has_elevator': _hasElevator,
        'independent_entrance': _independentEntrance,
        'has_central_ac': _hasCentralAc,
        'has_split_ac': _hasSplitAc,
      });
    } else if (_isVillaLike) {
      map.addAll({
        'living_rooms': _livingRooms,
        'kitchens': _kitchens,
        'majlis_count': _majlisCount,
        'annex_count': _annexCount,
        'has_garden': _hasGarden,
        'has_pool': _hasPool,
        'has_courtyard': _hasCourtyard,
        'car_entrance': _carEntrance,
        'internal_stair': _internalStair,
        'separate_apartment': _separateApartment,
        'has_driver_room': _hasDriverRoom,
        'has_maid_room': _hasMaidRoom,
        'has_storage_room': _hasStorageRoom,
      });
    } else if (_isBuilding) {
      map.addAll({
        'floors_count': _totalFloors ?? _floorsCount,
        'units_count': _unitsCount,
        'has_elevator': _hasElevator,
        'independent_entrance': _independentEntrance,
      });
    } else if (_isWarehouse) {
      map.addAll({
        'has_loading_dock': _hasLoadingDock,
        'has_crane': _hasCrane,
        'parking_spots': _parkingSpots,
      });
    } else if (_isProject) {
      map.addAll({
        'project_type': _projectType,
        'plot_area': _plotArea,
        'units_count': _unitsCount,
      });
    } else if (_isOther) {
      map.addAll({'custom_type': _type});
    }
    map.removeWhere((k, v) =>
        v == null ||
        (v is String && v.trim().isEmpty) ||
        (v is List && v.isEmpty));
    return map.isEmpty ? null : map;
  }

  Map<String, dynamic> _listingGuidanceForInsert() {
    final hasV = _videoUrl.text.trim().isNotEmpty;
    final hasI = _images.isNotEmpty;
    final cover = (!hasV || !hasI)
        ? (hasV ? 'video' : 'image')
        : (_coverHeroIsVideo ? 'video' : 'image');
    final boundaries = <String, String>{};
    void putB(String k, TextEditingController c) {
      final t = c.text.trim();
      if (t.isNotEmpty) boundaries[k] = t;
    }

    if (_parcelBoundariesEnabled) {
      putB('north', _boundaryNorth);
      putB('south', _boundarySouth);
      putB('east', _boundaryEast);
      putB('west', _boundaryWest);
    }

    final nationalAddress = <String, dynamic>{};
    if (_nationalAddressEnabled) {
      nationalAddress['short_address'] = _nationalAddressCode.text.trim();
      nationalAddress['postal_code'] = _postalCode.text.trim();
      nationalAddress['additional_number'] = _nationalAddressAdditionalNumber;
      nationalAddress['building_number'] = _buildingNumber.text.trim();
    }
    nationalAddress.removeWhere(
      (key, value) =>
          value == null || (value is String && value.trim().isEmpty),
    );

    final out = <String, dynamic>{
      'cover_primary': cover,
      'usage': {
        'residential': _usageResidential,
        'commercial': _usageCommercial,
      },
      'ad_license_source': _adLicenseSource.name,
      'property_obligations': {
        'has_obligations': _propertyHasObligations,
        'detail': _obligationsDetail.text.trim(),
      },
      // — نسخة احتياطية لخيارات الفوترة داخل listing_guidance JSONB
      //   (مرآة للأعمدة الجديدة في الجدول؛ تُساعد عند قراءة سجلات قديمة أو نسخ احتياطية).
      'pricing': {
        'price_includes_vat': _priceIncludesVat ?? true,
        'vat_rate': RealEstateTaxEngine.rate,
        'marketing_commission_kind': _commissionKind,
        'marketing_commission_rate': _kMarketingCommissionRate,
        'marketing_commission_amount':
            _commissionKind == 'fixed' ? _fixedCommissionValue() : 0,
        'price_on_sum': _priceOnSum,
        'negotiable': _negotiable,
        'accepts_mortgage_finance': _acceptsMortgageFinance,
      },
      'deal_style': {
        'no_legal_obstacles': _noLegalObstacles,
        'advertiser_role': _advertiserRole,
        'location_is_approximate': _locationIsApproximate,
        'property_age_bucket': _propertyAgeBucket,
      },
    };
    final ext = _extendedUsageNotes.text.trim();
    if (ext.isNotEmpty) {
      out['extended_usage_notes'] = ext;
    }
    final pdf = _licensePdfStoragePath?.trim();
    if (pdf != null && pdf.isNotEmpty) {
      out['ad_license_pdf_path'] = pdf;
    }
    final ppm = _computedPricePerSqm();
    if (ppm != null && ppm > 0) {
      out['price_per_sqm'] = ppm;
    }
    if (boundaries.isNotEmpty) {
      out['parcel_boundaries'] = boundaries;
    }
    if (nationalAddress.isNotEmpty) {
      out['national_address'] = nationalAddress;
    }
    if (_inAppTour != null && _inAppTour!.isNotEmpty) {
      out['in_app_tour'] = _inAppTour!.toJson();
    }
    if (_purposeIsRent) {
      out['rent_term'] = _rentTerm;
      out['rent_days'] = _rentDays;
      out['rent_weeks'] = _rentWeeks;
      out['rent_months'] = _rentMonths;
      out['rent_years'] = _rentYears;
      if (_rentStart != null) {
        out['rent_start'] = _rentStart!.toIso8601String();
      }
      final end = _rentEndComputed;
      if (end != null) {
        out['rent_end'] = end.toIso8601String();
      }
    }
    final ejarNo = _ejarContractNo.text.replaceAll(RegExp(r'\D'), '');
    if (ejarNo.isNotEmpty) {
      out['ejar'] = {
        'contract_no': ejarNo,
        'unit_number': _ejarUnitNo.text.trim(),
        'floor_number': _ejarFloorNo.text.trim(),
        'source': 'manual_pending_authority',
      };
    }
    return out;
  }

  Map<String, dynamic> _listingGuidanceWithBoundMedia(
    _PreparedListingMedia? media,
  ) {
    final out = _listingGuidanceForInsert();
    if (media != null && media.imagePaths.isNotEmpty) {
      out['image_paths'] = List<String>.from(media.imagePaths);
    }
    final v = (media?.videoPath ?? _videoUrl.text).trim();
    if (v.isNotEmpty) out['video_path'] = v;
    final tour = _virtualTourUrl.text.trim();
    if (tour.isNotEmpty) out['virtual_tour_url'] = tour;
    if (_inAppTour != null && _inAppTour!.isNotEmpty) {
      final mapped = (media != null && media.imagePaths.isNotEmpty)
          ? _inAppTour!.remapped(media.imagePaths)
          : _inAppTour!;
      out['in_app_tour'] = mapped.toJson();
    }
    return out;
  }

  String _storageFileName(String path) {
    final p = path.trim().replaceAll('\\', '/');
    final i = p.lastIndexOf('/');
    return i >= 0 ? p.substring(i + 1) : p;
  }

  Future<void> _patchTableStripUnknown({
    required String table,
    required String id,
    required Map<String, dynamic> patch,
  }) async {
    var body = Map<String, dynamic>.from(patch);
    for (var i = 0; i < 14 && body.isNotEmpty; i++) {
      try {
        await _sb.from(table).update(body).eq('id', id);
        return;
      } catch (e) {
        final col = _postgrestUnknownColumn(e);
        if (col != null && body.containsKey(col)) {
          body.remove(col);
          continue;
        }
        rethrow;
      }
    }
    if (body.isNotEmpty) {
      throw StateError('Could not persist listing media metadata');
    }
  }

  Future<void> _bindPropertyListingMedia({
    required String propertyId,
    required _PreparedListingMedia media,
  }) async {
    final g = _listingGuidanceWithBoundMedia(media);
    final first = media.imagePaths.isNotEmpty ? media.imagePaths.first : null;
    final video = (media.videoPath ?? _videoUrl.text).trim();
    final tour = _virtualTourUrl.text.trim();
    await _patchTableStripUnknown(
      table: 'properties',
      id: propertyId,
      patch: {
        'listing_guidance': g,
        'default_cover_used': !(media.hasRealMedia || tour.isNotEmpty),
        if (video.isNotEmpty) 'video_url': video,
        if (tour.isNotEmpty) 'virtual_tour_url': tour,
        if (first != null) 'image_url': first,
      },
    );
  }

  Future<void> _publishDirectListingAfterMedia(String propertyId) async {
    final publishedAt = DateTime.now().toUtc().toIso8601String();
    final row = await _sb
        .from('properties')
        .update({
          'status': 'published',
          'workflow_stage': 'published',
          'published_at': publishedAt,
          'home_feed_suppressed': false,
        })
        .eq('id', propertyId)
        .select('id,status,workflow_stage,home_feed_suppressed')
        .single();
    if (row['status'] != 'published' ||
        row['workflow_stage'] != 'published' ||
        row['home_feed_suppressed'] != false) {
      throw StateError('Listing could not be released after media binding');
    }
  }

  Future<void> _removeUploadedListingImages(
    _PreparedListingMedia media,
  ) async {
    if (media.imagePaths.isEmpty) return;
    try {
      await _sb.storage.from('property-images').remove(media.imagePaths);
    } catch (_) {}
  }

  Future<void> _insertPropertyMediaRows({
    required String propertyId,
    required _PreparedListingMedia media,
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < media.imagePaths.length; i++) {
      final p = media.imagePaths[i];
      rows.add({
        'property_id': propertyId,
        'path': p,
        'file_name': _storageFileName(p),
        'sort_order': i,
      });
    }
    final video = (media.videoPath ?? '').trim();
    if (video.isNotEmpty) {
      rows.add({
        'property_id': propertyId,
        'path': video,
        'file_name': _storageFileName(video),
        'media_type': 'video',
        'sort_order': rows.length,
      });
    }
    if (rows.isEmpty) return;

    try {
      await _sb.from('property_images').insert(rows);
      return;
    } catch (_) {}
    try {
      await _sb.from('property_images').insert([
        for (final r in rows)
          {
            'property_id': r['property_id'],
            'path': r['path'],
            'file_name': r['file_name'],
            'sort_order': r['sort_order'],
          },
      ]);
      return;
    } catch (_) {}
    await _sb.from('property_images').insert([
      for (final r in rows)
        {
          'property_id': r['property_id'],
          'path': r['path'],
          'sort_order': r['sort_order'],
        },
    ]);
  }

  Future<void> _rollbackCreatedListing({
    String? propertyId,
    String? requestId,
  }) async {
    final property = (propertyId ?? '').trim();
    final request = (requestId ?? '').trim();
    Object? rollbackError;
    StackTrace? rollbackStack;
    void recordRollbackError(Object error, StackTrace stack) {
      rollbackError ??= error;
      rollbackStack ??= stack;
    }

    final propertiesToRemove = <String>{if (property.isNotEmpty) property};
    if (request.isNotEmpty) {
      try {
        final row = await _sb
            .from('listing_requests')
            .select('preview_property_id')
            .eq('id', request)
            .maybeSingle();
        final previewProperty =
            (row?['preview_property_id'] ?? '').toString().trim();
        if (previewProperty.isNotEmpty) {
          propertiesToRemove.add(previewProperty);
        }
      } catch (e, stack) {
        recordRollbackError(e, stack);
      }
    }

    for (final id in propertiesToRemove) {
      try {
        await _sb.from('property_images').delete().eq('property_id', id);
      } catch (e, stack) {
        recordRollbackError(e, stack);
      }
      try {
        await _sb.from('properties').delete().eq('id', id);
      } catch (e, stack) {
        recordRollbackError(e, stack);
      }
    }
    if (request.isNotEmpty) {
      try {
        await _sb.from('listing_requests').delete().eq('id', request);
      } catch (e, stack) {
        recordRollbackError(e, stack);
      }
    }
    if (rollbackError != null) {
      Error.throwWithStackTrace(
        StateError('Could not roll back listing: $rollbackError'),
        rollbackStack!,
      );
    }
  }

  Map<String, dynamic> _buildPayload({
    required String ownerId,
    required bool hasLocationColumn,
    bool marketerDirectPublish = false,
  }) {
    final lat = _useMapCoords ? _parseNullableDouble(_latCtrl.text) : _lat;
    final lng = _useMapCoords ? _parseNullableDouble(_lngCtrl.text) : _lng;
    final areaStoredM2 = _areaValueInSquareMeters() ?? _parseDouble(_area.text);
    final payload = <String, dynamic>{
      'owner_id': ownerId,
      'title': _title.text.trim(),
      'description': _desc.text.trim(),
      'region': _region.text.trim(),
      'governorate': _governorate.text.trim(),
      'city': _city.text.trim(),
      'type': _type,
      'area': areaStoredM2,
      'price': _parseDouble(_price.text),
      'price_includes_vat': _priceIncludesVat ?? true,
      'vat_rate': RealEstateTaxEngine.rate,
      'marketing_commission_kind': _commissionKind,
      'marketing_commission_rate': _kMarketingCommissionRate,
      'marketing_commission_amount':
          _commissionKind == 'fixed' ? _fixedCommissionValue() : 0,
      'default_cover_used': _usedDefaultCover,
      'currency': _currency,
      'negotiable': _negotiable,
      'is_auction': _isAuction,
      'current_bid': _isAuction ? _parseDouble(_currentBid.text) : null,
      'views': 0,
      if (marketerDirectPublish) ...<String, dynamic>{
        'status': 'draft',
        'workflow_stage': 'draft',
        'published_by_marketer_id': ownerId,
        'home_feed_suppressed': true,
      } else ...<String, dynamic>{
        'status': 'waiting_mediator',
        'workflow_stage': 'waiting_marketers',
        'home_feed_suppressed': true,
      },
      'latitude': lat,
      'longitude': lng,
      'video_url': _videoUrl.text.trim().isEmpty ? null : _videoUrl.text.trim(),
      'listing_guidance': _listingGuidanceForInsert(),
      'virtual_tour_url': _virtualTourUrl.text.trim().isEmpty
          ? null
          : _virtualTourUrl.text.trim(),
      'availability_date': _availabilityDate == null
          ? null
          : DateTime(
              _availabilityDate!.year,
              _availabilityDate!.month,
              _availabilityDate!.day,
            ).toIso8601String().substring(0, 10),
      'amenities': _amenitiesPayloadOrNull(),
      'address_line':
          _addressLine.text.trim().isEmpty ? null : _addressLine.text.trim(),
      'show_advertiser_name': _showOwnerNameOnCards,
      'owner_requests_public_name': _showOwnerNameOnCards,
      'publisher_public_name_source': _displayAliasCached.trim().isEmpty
          ? PublicNameSource.official.name
          : _pubNameSource.name,
      'publisher_public_phone_source': PublicPhoneSource.hidden.name,
      'publisher_publish_presence': _publishPresenceOnCards,
      if (_showOwnerNameOnCards)
        'advertiser_public_name':
            PublisherIdentityPrefs.instance.resolvedPublicName(isAr: _isAr),
    };
    final deedNorm = normalizeDeedNumber(_deedNumber.text);
    payload['deed_number'] = deedNorm.isEmpty ? null : deedNorm;
    payload['deed_date'] = _deedDate == null
        ? null
        : DateTime(_deedDate!.year, _deedDate!.month, _deedDate!.day)
            .toIso8601String()
            .substring(0, 10);
    payload['deed_issuer'] =
        _deedIssuer.text.trim().isEmpty ? null : _deedIssuer.text.trim();
    final bn = _buildingNumber.text.trim();
    payload['building_number'] = bn.isEmpty ? null : bn;
    if (hasLocationColumn) payload['location'] = _composeLocationForDb();
    if (_isProject) {
      payload['area'] = _plotArea ?? areaStoredM2;
    }
    if (_roomStatsForSave) {
      payload['bedrooms'] = _bedrooms;
      payload['bathrooms'] = _bathrooms;
    } else {
      payload['bedrooms'] = null;
      payload['bathrooms'] = null;
    }
    if (_showParkingYearRow) {
      payload['parking_spots'] = _parkingSpots;
      payload['year_built'] = _yearBuilt;
    } else {
      payload['parking_spots'] = null;
      payload['year_built'] = null;
    }
    if (_showFurnishedRow) {
      payload['furnished'] = _furnished;
    } else {
      payload['furnished'] = null;
    }
    if (_showFloorFields) {
      payload['floor'] = _floor;
      payload['total_floors'] = _totalFloors;
    } else {
      payload['floor'] = null;
      payload['total_floors'] = null;
    }
    payload['purpose'] = _purpose;
    if (_regaPayloadForInsert.isNotEmpty) {
      payload['rega_payload'] = _regaPayloadForInsert;
    }
    return payload;
  }

  Map<String, dynamic> _buildRequestPayload({
    required String ownerId,
    _PreparedListingMedia? media,
  }) {
    final lat = _useMapCoords ? _parseNullableDouble(_latCtrl.text) : _lat;
    final lng = _useMapCoords ? _parseNullableDouble(_lngCtrl.text) : _lng;
    final areaStoredM2 = _areaValueInSquareMeters() ?? _parseDouble(_area.text);
    final details = <String, dynamic>{
      'owner_id': ownerId,
      'title': _title.text.trim(),
      'description': _desc.text.trim(),
      'region': _region.text.trim(),
      'governorate': _governorate.text.trim(),
      'city': _city.text.trim(),
      'location': _location.text.trim(),
      'address_line': _addressLine.text.trim(),
      'type': _type,
      'purpose': _purpose,
      'area': areaStoredM2,
      'price': _parseDouble(_price.text),
      'price_includes_vat': _priceIncludesVat ?? true,
      'vat_rate': RealEstateTaxEngine.rate,
      'marketing_commission_kind': _commissionKind,
      'marketing_commission_rate': _kMarketingCommissionRate,
      'marketing_commission_amount':
          _commissionKind == 'fixed' ? _fixedCommissionValue() : 0,
      'currency': _currency,
      'negotiable': _negotiable,
      'price_on_sum': _priceOnSum,
      'accepts_mortgage_finance': _acceptsMortgageFinance,
      'no_legal_obstacles': _noLegalObstacles,
      'advertiser_role': _advertiserRole,
      'location_is_approximate': _locationIsApproximate,
      'property_age_bucket': _propertyAgeBucket,
      'is_auction': _isAuction,
      'current_bid': _isAuction ? _parseDouble(_currentBid.text) : null,
      'latitude': lat,
      'longitude': lng,
      'video_url': () {
        final v = (media?.videoPath ?? _videoUrl.text).trim();
        return v.isEmpty ? null : v;
      }(),
      'listing_guidance': _listingGuidanceWithBoundMedia(media),
      'virtual_tour_url': _virtualTourUrl.text.trim().isEmpty
          ? null
          : _virtualTourUrl.text.trim(),
      'availability_date': _availabilityDate == null
          ? null
          : DateTime(_availabilityDate!.year, _availabilityDate!.month,
                  _availabilityDate!.day)
              .toIso8601String()
              .substring(0, 10),
      'amenities': _amenitiesPayloadOrNull(),
      'extra_details': _buildExtraDetails(),
      'show_advertiser_name': _showOwnerNameOnCards,
      'owner_requests_public_name': _showOwnerNameOnCards,
      'publisher_public_name_source': _displayAliasCached.trim().isEmpty
          ? PublicNameSource.official.name
          : _pubNameSource.name,
      'publisher_public_phone_source': PublicPhoneSource.hidden.name,
      'publisher_publish_presence': _publishPresenceOnCards,
      if (_showOwnerNameOnCards)
        'advertiser_public_name':
            PublisherIdentityPrefs.instance.resolvedPublicName(isAr: _isAr),
    };
    final dNorm = normalizeDeedNumber(_deedNumber.text);
    details['deed_number'] = dNorm.isEmpty ? null : dNorm;
    details['deed_date'] = _deedDate == null
        ? null
        : DateTime(_deedDate!.year, _deedDate!.month, _deedDate!.day)
            .toIso8601String()
            .substring(0, 10);
    details['deed_issuer'] =
        _deedIssuer.text.trim().isEmpty ? null : _deedIssuer.text.trim();
    final bNum = _buildingNumber.text.trim();
    details['building_number'] = bNum.isEmpty ? null : bNum;
    if (_isLand) {
      details['facade'] = _facade;
      details['street_count'] = _streetCount;
      details['street_widths'] = _buildStreetWidths();
      details['land_use'] = _landUse;
      details['is_corner'] = _isCornerLand;
      details['plan_number'] = _planNumber.text.trim();
      details['parcel_number'] = _parcelNumber.text.trim();
    }
    if (_isProject) {
      details['area'] = _plotArea ?? _parseDouble(_area.text);
    }
    if (_roomStatsForSave) {
      details['bedrooms'] = _bedrooms;
      details['bathrooms'] = _bathrooms;
    } else {
      details['bedrooms'] = null;
      details['bathrooms'] = null;
    }
    if (_showParkingYearRow) {
      details['parking_spots'] = _parkingSpots;
      details['year_built'] = _yearBuilt;
    } else {
      details['parking_spots'] = null;
      details['year_built'] = null;
    }
    if (_showFurnishedRow) {
      details['furnished'] = _furnished;
    } else {
      details['furnished'] = null;
    }
    details['floor'] =
        PropertyTypeCatalog.showsUnitFloorFieldEffective(_type) ? _floor : null;
    details['total_floors'] =
        PropertyTypeCatalog.showsTotalFloorsFieldEffective(_type)
            ? _totalFloors
            : null;
    details['no_rega_ad_license'] = _hasRegaAdLicense != true;
    details['market_without_rega_license'] = _hasRegaAdLicense != true;
    details['market_consent'] = _consentMarketNoLicense;
    if (_showPhoneOnMarket) {
      details['show_owner_phone_on_market'] = true;
      details['reveal_phone_from_market'] = true;
    }
    if (_regaPayloadForInsert.isNotEmpty) {
      details['rega_payload'] = _regaPayloadForInsert;
    }
    if (media != null && media.imagePaths.isNotEmpty) {
      details['request_image_paths'] = media.imagePaths;
      details['image_paths'] = media.imagePaths;
      details['image_url'] = media.imagePaths.first;
      details['cover_image'] = media.imagePaths.first;
      details['default_cover_used'] = false;
      details['media_integrity'] = media.integrity;
    }
    if (media != null && (media.videoPath ?? '').trim().isNotEmpty) {
      details['request_video_path'] = media.videoPath!.trim();
      details['video_url'] = media.videoPath!.trim();
    }
    final usedSmartCover =
        media != null && media.hasRealMedia ? false : _usedDefaultCover;
    return <String, dynamic>{
      'owner_id': ownerId,
      'title': _title.text.trim(),
      'description': _desc.text.trim(),
      'city': _city.text.trim(),
      'price': _parseDouble(_price.text),
      'price_includes_vat': _priceIncludesVat ?? true,
      'vat_rate': RealEstateTaxEngine.rate,
      'marketing_commission_kind': _commissionKind,
      'marketing_commission_rate': _kMarketingCommissionRate,
      'marketing_commission_amount':
          _commissionKind == 'fixed' ? _fixedCommissionValue() : 0,
      'default_cover_used': usedSmartCover,
      'status': 'pending',
      'workflow_stage': 'waiting_marketers',
      'no_rega_ad_license': true,
      'market_without_rega_license': true,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      'payload_json': details,
    };
  }

  /// عمود مذكور في PGRST204 / schema cache ولم يُنشأ في هذه البيئة.
  String? _postgrestUnknownColumn(Object e) {
    final s = e.toString();
    final m = RegExp(
      r"Could not find the '([^']+)' column",
      caseSensitive: false,
    ).firstMatch(s);
    if (m != null) return m.group(1);
    return null;
  }

  bool _isDuplicateListingError(Object e) {
    final raw = e.toString().toLowerCase();
    return raw.contains('duplicate_listing_content') ||
        (raw.contains('23505') &&
            (raw.contains('duplicate') || raw.contains('unique')));
  }

  String _friendlyListingRequestSaveError(Object e) {
    final raw = e.toString().toLowerCase();
    if (_isDuplicateListingError(e)) {
      final l10n = mounted ? AppLocalizations.of(context) : null;
      return l10n?.listingPublishDuplicateBlocked ??
          (_isAr
              ? 'هذا الإعلان مرفوع سابقاً بنفس البيانات. راجع صفحتك أو أضف إعلاناً جديداً ببيانات مختلفة.'
              : 'This listing was already submitted with the same details. Check My Page or change the data before publishing.');
    }
    final col = _postgrestUnknownColumn(e);
    if (col != null) {
      return _isAr
          ? 'تعذر حفظ طلب التسويق (عمود غير موجود في قاعدة البيانات). أُعيدت المحاولة بدون ذلك العمود.'
          : 'Could not save the marketing request (unknown database column). Retrying without it.';
    }
    if (e is PostgrestException) {
      final m = e.message.trim();
      if (m.toLowerCase().contains('row-level security')) {
        return _isAr
            ? 'تعذر حفظ الطلب بسبب صلاحيات قاعدة البيانات.'
            : 'Could not save the request because of database permissions.';
      }
      return m.isNotEmpty
          ? m
          : (_isAr
              ? 'تعذر حفظ طلب التسويق.'
              : 'Could not save the marketing request.');
    }
    return _isAr
        ? 'تعذر حفظ طلب التسويق.'
        : 'Could not save the marketing request.';
  }

  String _listingMediaUploadError(Object e) {
    if (e is PostgrestException || _postgrestUnknownColumn(e) != null) {
      return _friendlyListingRequestSaveError(e);
    }
    final s = e.toString().toLowerCase();
    final network = s.contains('socket') ||
        s.contains('failed host lookup') ||
        s.contains('network') ||
        s.contains('offline') ||
        s.contains('timed out') ||
        s.contains('timeout') ||
        s.contains('clientexception') ||
        s.contains('xmlhttprequest');
    if (network) {
      return _isAr
          ? 'تعذّر رفع الصور أو الفيديو. تحقق من الاتصال وأعد المحاولة.'
          : 'Could not upload photos or video. Check your connection and retry.';
    }
    if (s.contains('413') ||
        s.contains('payload too large') ||
        s.contains('entity too large') ||
        s.contains('maximum allowed')) {
      return _isAr
          ? 'الملف أكبر من الحد المسموح. اختر صورة أو فيديو أصغر.'
          : 'The file is larger than allowed. Pick a smaller photo or video.';
    }
    if (s.contains('bucket') ||
        s.contains('storage') ||
        s.contains('row-level security') ||
        s.contains('unauthorized') ||
        s.contains('403')) {
      return _isAr
          ? 'تعذّر رفع الملف إلى التخزين. تحقق من صلاحية الرفع ثم أعد المحاولة.'
          : 'Could not upload to storage. Check upload permission and retry.';
    }
    return _isAr
        ? 'تعذّر رفع الصور أو الفيديو. أعد المحاولة.'
        : 'Could not upload photos or video. Please retry.';
  }

  Future<_PreparedListingMedia> _prepareAndUploadListingMedia({
    required String ownerId,
    String? requestId,
    String? propertyId,
  }) async {
    if (_images.isEmpty) {
      final vPath = _videoUrl.text.trim();
      return _PreparedListingMedia(
        imagePaths: const [],
        imageHashes: const [],
        videoPath: vPath.isEmpty ? null : vPath,
      );
    }
    final batch = const Uuid().v4();
    final folder = ListingStoragePaths.listingImagesFolder(
      ownerId: ownerId,
      propertyId: propertyId,
      requestId: requestId,
      batchId: batch,
    );
    final bucket = _sb.storage.from('property-images');
    final paths = <String>[];
    final hashes = <String>[];
    final sealedForSimilarity = <({Uint8List bytes, String sha256})>[];
    Object? lastErr;
    for (final picked in _images) {
      var uploaded = false;
      final sealed = ListingMediaSeal.preserve(picked.bytes, name: picked.name);
      final fileName = '${const Uuid().v4()}.${sealed.ext}';
      final candidates = <String>[
        '$folder/$fileName',
        ListingStoragePaths.ownerRootFile(
          ownerId: ownerId,
          fileName: fileName,
        ),
      ];
      for (final path in candidates) {
        if (uploaded) break;
        for (var attempt = 0; attempt < 2 && !uploaded; attempt++) {
          try {
            await bucket
                .uploadBinary(
                  path,
                  sealed.bytes,
                  // الاسم فريد، وupsert يتطلب صلاحية قراءة على التخزين فيُرفض بـ 403.
                  fileOptions: FileOptions(
                    upsert: false,
                    contentType: sealed.mime,
                  ),
                )
                .timeout(const Duration(seconds: 45));
            paths.add(path);
            hashes.add(sealed.sha256Hex);
            sealedForSimilarity
                .add((bytes: sealed.bytes, sha256: sealed.sha256Hex));
            uploaded = true;
          } catch (e) {
            // انتهت مهلة المحاولة السابقة لكن الملف وصل فعلاً.
            if (ListingStoragePaths.looksLikeAlreadyUploaded(e)) {
              paths.add(path);
              hashes.add(sealed.sha256Hex);
              sealedForSimilarity
                  .add((bytes: sealed.bytes, sha256: sealed.sha256Hex));
              uploaded = true;
              continue;
            }
            lastErr = e;
            if (ListingStoragePaths.looksLikePermissionDenied(e)) {
              break;
            }
            if (attempt == 0) {
              await Future<void>.delayed(const Duration(milliseconds: 400));
            }
          }
        }
      }
    }
    if (paths.length != _images.length) {
      if (paths.isNotEmpty) {
        try {
          await bucket.remove(paths);
        } catch (_) {}
      }
      throw lastErr ?? StateError('Not all listing media uploaded');
    }
    final vPath = _videoUrl.text.trim();
    unawaited(
      ListingImageSimilarityService.register(
        images: sealedForSimilarity,
        propertyId: propertyId,
        requestId: requestId,
      ),
    );
    return _PreparedListingMedia(
      imagePaths: paths,
      imageHashes: hashes,
      videoPath: vPath.isEmpty ? null : vPath,
    );
  }

  Future<List<String>> _uploadRequestImages({
    required String ownerId,
    required String requestId,
  }) async {
    final prepared = await _prepareAndUploadListingMedia(
      ownerId: ownerId,
      requestId: requestId,
    );
    await _mergeRequestPayloadJson(requestId, {
      if (prepared.imagePaths.isNotEmpty)
        'request_image_paths': prepared.imagePaths,
      if ((prepared.videoPath ?? '').isNotEmpty)
        'request_video_path': prepared.videoPath,
      'media_integrity': prepared.integrity,
      if (prepared.hasRealMedia) 'default_cover_used': false,
    });
    return prepared.imagePaths;
  }

  /// يحفظ مسارات الصور داخل `payload_json` بمعزل عن أعمدة اختيارية قد تفشل التحديث.
  Future<void> _mergeRequestPayloadJson(
    String requestId,
    Map<String, dynamic> patch,
  ) async {
    Map<String, dynamic> decodePayload(dynamic value) {
      if (value is Map) return Map<String, dynamic>.from(value);
      if (value == null || value.toString().trim().isEmpty) return {};
      if (value is String) {
        final decoded = jsonDecode(value);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw const FormatException(
          'Listing request payload must be an object',
        );
      }
      throw const FormatException('Listing request payload must be an object');
    }

    bool sameJsonValue(dynamic a, dynamic b) {
      if (a is Map && b is Map) {
        return a.length == b.length &&
            a.keys.every(
              (key) => b.containsKey(key) && sameJsonValue(a[key], b[key]),
            );
      }
      if (a is List && b is List) {
        if (a.length != b.length) return false;
        for (var i = 0; i < a.length; i++) {
          if (!sameJsonValue(a[i], b[i])) return false;
        }
        return true;
      }
      return a == b;
    }

    final row = await _sb
        .from('listing_requests')
        .select('payload_json')
        .eq('id', requestId)
        .maybeSingle();
    if (row == null) {
      throw StateError('Listing request $requestId was not found');
    }

    final merged = decodePayload(row['payload_json']);
    merged.addAll(patch);
    if (patch['request_image_paths'] is List &&
        (patch['request_image_paths'] as List).isNotEmpty) {
      merged['default_cover_used'] = false;
    }
    try {
      await _sb.from('listing_requests').update({
        'payload_json': merged,
      }).eq('id', requestId);
    } catch (objectEncodingError, objectEncodingStack) {
      try {
        await _sb.from('listing_requests').update({
          'payload_json': jsonEncode(merged),
        }).eq('id', requestId);
      } catch (_) {
        Error.throwWithStackTrace(
          objectEncodingError,
          objectEncodingStack,
        );
      }
    }

    final savedRow = await _sb
        .from('listing_requests')
        .select('payload_json')
        .eq('id', requestId)
        .maybeSingle();
    if (savedRow == null) {
      throw StateError('Listing request $requestId was not found after update');
    }
    final savedPayload = decodePayload(savedRow['payload_json']);
    for (final entry in patch.entries) {
      if (!sameJsonValue(savedPayload[entry.key], entry.value)) {
        throw StateError(
          'Listing request metadata was not persisted: ${entry.key}',
        );
      }
    }

    if ((patch['request_image_paths'] as List?)?.isNotEmpty == true ||
        patch['default_cover_used'] == false) {
      try {
        final result = await _sb
            .from('listing_requests')
            .update({'default_cover_used': false})
            .eq('id', requestId)
            .select('id')
            .maybeSingle();
        if (result == null) {
          throw StateError(
            'Listing request default cover flag was not persisted',
          );
        }
      } catch (e) {
        if (_postgrestUnknownColumn(e) != 'default_cover_used') rethrow;
      }
    }
  }

  bool _rowStillListedForSaleLike(Map<String, dynamic> row) =>
      DeedNumberIntegrity.stillListedForSaleLike(row);

  void _scheduleDeedDuplicateCheck() {
    _deedDupDebounce?.cancel();
    _deedDupDebounce = Timer(const Duration(milliseconds: 480), () {
      unawaited(_refreshDeedDuplicateWarning());
    });
  }

  Future<void> _refreshDeedDuplicateWarning() async {
    final msg = await _blockingDuplicateSaleDeedMessage();
    if (!mounted) return;
    final deed = normalizeDeedNumber(_deedNumber.text);
    String? note;
    if (deed.isNotEmpty) {
      final facts = await DeedNumberIntegrity.lookupLocalDeedFacts(
        client: _sb,
        deedNumber: deed,
      );
      if (!mounted) return;
      if (facts != null) {
        if (_deedDate == null && facts.date != null) {
          _deedDate = facts.date;
        }
        if (_deedIssuer.text.trim().isEmpty && facts.issuer.isNotEmpty) {
          _deedIssuer.text = facts.issuer;
        }
        note = _isAr
            ? 'عُثر على بيانات الصك داخل المنصة (التاريخ والجهة). الربط مع ناجز لاحقاً.'
            : 'Deed date and issuer were filled from in-app records. Najiz linking comes later.';
      } else {
        note = _isAr
            ? 'لا توجد بيانات صك محفوظة في المنصة لهذا الرقم. سيُربط البحث بناجز لاحقاً.'
            : 'No in-app deed record for this number. Najiz lookup will be wired later.';
      }
    }
    if (msg == _deedDuplicateWarning && note == _deedLookupNote) return;
    setState(() {
      _deedDuplicateWarning = msg;
      _deedLookupNote = note;
    });
  }

  Future<String?> _blockingDuplicateSaleDeedMessage() async {
    if (!DeedNumberIntegrity.isSaleLikePurpose(_purpose)) {
      return null;
    }
    final deed = normalizeDeedNumber(_deedNumber.text);
    final deedDate = _deedDate == null
        ? null
        : DateTime(_deedDate!.year, _deedDate!.month, _deedDate!.day)
            .toIso8601String()
            .substring(0, 10);
    if (deed.isEmpty) return null;
    await DeedNumberIntegrity.verifyWithAuthority(deedNumber: deed);
    final hit = await DeedNumberIntegrity.findActiveSaleLikeDuplicate(
      client: _sb,
      deedNumber: deed,
    );
    if (hit == null) return null;
    unawaited(
      DeedNumberIntegrity.notifyProjectOps(
        deedNumber: deed,
        reason: 'active_sale_like_duplicate',
      ),
    );
    final l10n = mounted ? AppLocalizations.of(context) : null;
    final base = l10n?.deedDuplicateActive ??
        (_isAr
            ? 'رقم الصك هذا مستخدم في إعلان بيع ما زال قائماً ولم تُنهَ صفقته. لا يُسمح بإعلان ثانٍ بنفس الصك حتى إغلاق الصفقة السابقة.'
            : 'This deed number is already on an active sale, auction, or investment listing whose deal is not finished. A second listing with the same deed is not allowed until that deal is closed.');
    final t = hit.title;
    if (t.isEmpty) return base;
    return _isAr ? '$base\n($t)' : '$base\n($t)';
  }

  /// يمنع إعادة نشر نفس المحتوى فوراً (خصائص + طلبات تسويق خلال 24 ساعة).
  String? _lastSuccessfulPublishFingerprint;

  String _currentPublishFingerprint() {
    return PublishContentFingerprintStore.build(
      title: _title.text,
      city: _city.text,
      price: _parseDouble(_price.text),
      area: _parseDouble(_area.text),
      deed: normalizeDeedNumber(_deedNumber.text),
      purpose: _purpose,
    );
  }

  Future<String?> _blockingRecentIdenticalContentMessage(String ownerId) async {
    final title = _title.text.trim();
    final city = _city.text.trim();
    if (title.isEmpty || city.isEmpty) return null;
    final price = _parseDouble(_price.text);
    final area = _parseDouble(_area.text);
    final deed = normalizeDeedNumber(_deedNumber.text);
    final deedDate = _deedDate == null
        ? null
        : DateTime(_deedDate!.year, _deedDate!.month, _deedDate!.day)
            .toIso8601String()
            .substring(0, 10);
    final fingerprint = _currentPublishFingerprint();
    final memHit = _lastSuccessfulPublishFingerprint == fingerprint;
    final stored = await PublishContentFingerprintStore.readIfFresh();
    if (memHit || stored == fingerprint) {
      return _isAr
          ? 'لقد نشرت للتو إعلاناً بنفس البيانات. راجع «صفحتي» أو غيّر البيانات قبل إعادة النشر.'
          : 'You just published an identical listing. Check My Page or change the data before publishing again.';
    }
    try {
      final since = DateTime.now()
          .toUtc()
          .subtract(PublishContentFingerprintStore.window)
          .toIso8601String();
      final res = await _sb
          .from('properties')
          .select(
            'id,title,city,price,area,deed_number,deed_date,created_at,deleted_by_user',
          )
          .eq('owner_id', ownerId)
          .gte('created_at', since)
          .limit(40);
      final list = (res as List).cast<Map<String, dynamic>>();
      for (final row in list) {
        if (row['deleted_by_user'] == true) continue;
        if (_rowMatchesCurrentListingContent(
          row,
          title,
          city,
          price,
          area,
          deed,
          deedDate,
        )) {
          return _isAr
              ? 'يبدو أنك نشرت إعلاناً مطابقاً خلال الـ 24 ساعة الماضية. راجع «صفحتي» قبل إعادة النشر.'
              : 'An identical listing was published in the last 24 hours. Check My Page before publishing again.';
        }
      }
    } catch (_) {}
    try {
      final since = DateTime.now()
          .toUtc()
          .subtract(PublishContentFingerprintStore.window)
          .toIso8601String();
      final res = await _sb
          .from('listing_requests')
          .select(
            'id,title,city,price,created_at,status,payload_json,payload,'
            'listing_request_public_code,preview_property_id',
          )
          .eq('owner_id', ownerId)
          .gte('created_at', since)
          .limit(40);
      final list = (res as List).cast<Map<String, dynamic>>();
      for (final row in list) {
        final st = (row['status'] ?? '').toString().toLowerCase();
        if (st.contains('cancel') || st.contains('reject') || st == 'deleted') {
          continue;
        }
        if (_rowMatchesCurrentListingContent(
          row,
          title,
          city,
          price,
          area,
          deed,
          deedDate,
        )) {
          return _isAr
              ? 'طلب تسويق مطابق قُدِّم منذ قليل. راجع «صفحتي» قبل إعادة الإرسال.'
              : 'An identical marketing request was submitted recently. Check My Page before sending again.';
        }
      }
    } catch (_) {}
    return null;
  }

  Map<String, dynamic> _payloadMapFromRow(Map<String, dynamic> row) {
    return <String, dynamic>{
      ...?ListingMediaHydration.guidanceMap(row['payload']),
      ...?ListingMediaHydration.guidanceMap(row['payload_json']),
    };
  }

  bool _rowMatchesCurrentListingContent(
    Map<String, dynamic> row,
    String title,
    String city,
    double price,
    double area,
    String deed,
    String? deedDate,
  ) {
    final payload = _payloadMapFromRow(row);
    final sameTitle = (row['title'] ?? payload['title'] ?? '')
            .toString()
            .trim()
            .toLowerCase() ==
        title.toLowerCase();
    final sameCity = (row['city'] ?? payload['city'] ?? '')
            .toString()
            .trim()
            .toLowerCase() ==
        city.toLowerCase();
    final rowPrice = (row['price'] as num?)?.toDouble() ??
        (payload['price'] as num?)?.toDouble() ??
        double.tryParse('${payload['price'] ?? ''}') ??
        -1;
    final rowArea = (row['area'] as num?)?.toDouble() ??
        (payload['area'] as num?)?.toDouble() ??
        double.tryParse('${payload['area'] ?? ''}') ??
        -1;
    final samePrice = (rowPrice - price).abs() < 0.01;
    final sameArea = area <= 0 || rowArea < 0 || (rowArea - area).abs() < 0.01;
    if (!(sameTitle && sameCity && samePrice && sameArea)) return false;
    if (deed.isEmpty) return true;
    final rowDeed = normalizeDeedNumber(
      (row['deed_number'] ?? payload['deed_number'] ?? '').toString(),
    );
    if (rowDeed.isEmpty) return true;
    if (rowDeed != deed) return false;
    if (deedDate == null) return true;
    final rowDate =
        (row['deed_date'] ?? payload['deed_date'] ?? '').toString().trim();
    return rowDate.isEmpty || rowDate == deedDate;
  }

  /// عند عدم رفع أي وسائط، نُعلّم الغلاف الذكي في قاعدة البيانات
  /// ([default_cover_used]) — يُعرض محلياً حسب المنصة (ويب/تطبيق) في كل الشاشات.
  bool _usedDefaultCover = false;

  void _markSmartDefaultCoverIfNoMedia() {
    _usedDefaultCover = _images.isEmpty &&
        _videoUrl.text.trim().isEmpty &&
        _virtualTourUrl.text.trim().isEmpty &&
        !(_inAppTour?.isNotEmpty ?? false);
  }

  void _rememberPublishFingerprint() {
    final fp = _currentPublishFingerprint();
    _lastSuccessfulPublishFingerprint = fp;
    unawaited(PublishContentFingerprintStore.save(fp));
  }

  Future<Map<String, dynamic>?> _findRecentIdenticalListingRequest(
    String ownerId,
  ) async {
    final title = _title.text.trim();
    final city = _city.text.trim();
    final price = _parseDouble(_price.text);
    final area = _parseDouble(_area.text);
    final deed = normalizeDeedNumber(_deedNumber.text);
    final deedDate = _deedDate == null
        ? null
        : DateTime(_deedDate!.year, _deedDate!.month, _deedDate!.day)
            .toIso8601String()
            .substring(0, 10);
    try {
      final since = DateTime.now()
          .toUtc()
          .subtract(PublishContentFingerprintStore.window)
          .toIso8601String();
      final res = await _sb
          .from('listing_requests')
          .select(
            'id,title,city,price,created_at,status,payload_json,payload,'
            'listing_request_public_code,preview_property_id',
          )
          .eq('owner_id', ownerId)
          .gte('created_at', since)
          .limit(40);
      for (final row in (res as List).cast<Map<String, dynamic>>()) {
        final st = (row['status'] ?? '').toString().toLowerCase();
        if (st.contains('cancel') || st.contains('reject') || st == 'deleted') {
          continue;
        }
        if (_rowMatchesCurrentListingContent(
          row,
          title,
          city,
          price,
          area,
          deed,
          deedDate,
        )) {
          return row;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>?> _findRecentIdenticalProperty(
    String ownerId,
  ) async {
    final title = _title.text.trim();
    final city = _city.text.trim();
    final price = _parseDouble(_price.text);
    final area = _parseDouble(_area.text);
    final deed = normalizeDeedNumber(_deedNumber.text);
    final deedDate = _deedDate == null
        ? null
        : DateTime(_deedDate!.year, _deedDate!.month, _deedDate!.day)
            .toIso8601String()
            .substring(0, 10);
    try {
      final since = DateTime.now()
          .toUtc()
          .subtract(PublishContentFingerprintStore.window)
          .toIso8601String();
      final res = await _sb
          .from('properties')
          .select(
            'id,title,city,price,area,deed_number,deed_date,created_at,'
            'deleted_by_user,listing_public_code',
          )
          .eq('owner_id', ownerId)
          .gte('created_at', since)
          .limit(40);
      for (final row in (res as List).cast<Map<String, dynamic>>()) {
        if (row['deleted_by_user'] == true) continue;
        if (_rowMatchesCurrentListingContent(
          row,
          title,
          city,
          price,
          area,
          deed,
          deedDate,
        )) {
          return row;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _bindRequestMediaToPreview({
    required String requestId,
    required _PreparedListingMedia media,
  }) async {
    final row = await _sb
        .from('listing_requests')
        .select('preview_property_id')
        .eq('id', requestId)
        .maybeSingle();
    final pid = (row?['preview_property_id'] ?? '').toString().trim();
    if (pid.isEmpty) return;
    await _insertPropertyMediaRows(propertyId: pid, media: media);
    await _bindPropertyListingMedia(propertyId: pid, media: media);
  }

  Future<void> _attachMediaToCommittedRequest({
    required String requestId,
    required _PreparedListingMedia media,
  }) async {
    final tour = _virtualTourUrl.text.trim();
    await _mergeRequestPayloadJson(requestId, {
      if (media.imagePaths.isNotEmpty) 'request_image_paths': media.imagePaths,
      if (media.imagePaths.isNotEmpty) 'image_paths': media.imagePaths,
      if (media.imagePaths.isNotEmpty) 'image_url': media.imagePaths.first,
      if (media.imagePaths.isNotEmpty) 'cover_image': media.imagePaths.first,
      if ((media.videoPath ?? '').trim().isNotEmpty)
        'request_video_path': media.videoPath,
      if ((media.videoPath ?? '').trim().isNotEmpty)
        'video_url': media.videoPath,
      if (tour.isNotEmpty) 'virtual_tour_url': tour,
      'listing_guidance': _listingGuidanceWithBoundMedia(media),
      'media_integrity': media.integrity,
      if (media.hasRealMedia || tour.isNotEmpty) 'default_cover_used': false,
    });
    try {
      await _bindRequestMediaToPreview(requestId: requestId, media: media);
    } catch (_) {}
    if (_pendingPhotoShoot != null) {
      try {
        await _persistPendingPhotoShoot(listingRequestId: requestId);
      } catch (_) {}
    }
  }

  Future<void> _persistPendingPhotoShoot({
    String? propertyId,
    String? listingRequestId,
  }) async {
    final pending = _pendingPhotoShoot;
    if (pending == null) return;
    final kinds = pending['shoot_kinds'] is List
        ? [
            for (final value in pending['shoot_kinds'] as List)
              value.toString(),
          ]
        : const <String>['photos'];
    final service = PhotographerService(_sb);
    var linkedPropertyId = propertyId;
    final requestId = listingRequestId?.trim() ?? '';
    if ((linkedPropertyId ?? '').trim().isEmpty && requestId.isNotEmpty) {
      final request = await _sb
          .from('listing_requests')
          .select('preview_property_id')
          .eq('id', requestId)
          .maybeSingle();
      linkedPropertyId =
          (request?['preview_property_id'] ?? '').toString().trim();
      if (linkedPropertyId.trim().isEmpty) {
        throw StateError(
          'Listing request $requestId has no linked preview property',
        );
      }
    }
    if (pending['marketplace'] == true) {
      await service.createMarketShoot(
        propertyId: linkedPropertyId,
        listingRequestId: listingRequestId,
        fulfillmentMode:
            (pending['fulfillment_mode'] ?? 'independent_market').toString(),
        kinds: kinds,
        locationText: (pending['location_text'] ?? '').toString(),
        latitude: (pending['latitude'] as num?)?.toDouble(),
        longitude: (pending['longitude'] as num?)?.toDouble(),
        preferredAt: DateTime.tryParse('${pending['preferred_at'] ?? ''}'),
        maxPhotos: (pending['max_photos'] as num?)?.toInt() ?? 30,
        maxVideos: (pending['max_videos'] as num?)?.toInt() ?? 1,
        includeTour: pending['include_tour'] == true,
        ownerMediaConsent: pending['owner_media_consent'] == true,
        ownerCoverChangeConsent: pending['owner_cover_change_consent'] == true,
        ownerReplaceMediaConsent:
            pending['owner_replace_media_consent'] == true,
      );
      return;
    }

    await service.createShoot(
      photographerId: (pending['photographer_id'] ?? '').toString(),
      propertyId: linkedPropertyId,
      listingRequestId: listingRequestId,
      kinds: kinds,
      locationText: (pending['location_text'] ?? '').toString(),
      latitude: (pending['latitude'] as num?)?.toDouble(),
      longitude: (pending['longitude'] as num?)?.toDouble(),
      preferredAt: DateTime.tryParse('${pending['preferred_at'] ?? ''}'),
      quotedAmountSar: (pending['quoted_amount_sar'] as num?)?.toDouble(),
      maxPhotos: (pending['max_photos'] as num?)?.toInt() ?? 30,
      maxVideos: (pending['max_videos'] as num?)?.toInt() ?? 1,
      includeTour: pending['include_tour'] == true,
      ownerMediaConsent: pending['owner_media_consent'] == true,
      ownerCoverChangeConsent: pending['owner_cover_change_consent'] == true,
      ownerReplaceMediaConsent: pending['owner_replace_media_consent'] == true,
    );
  }

  Future<void> _submit() async {
    if (_publishSucceeded) return;
    if (_saving) return;
    if (_picking || _uploadingVideo || _uploadingLicensePdf) {
      setState(() => _error = _isAr
          ? 'انتظر حتى يكتمل رفع الملف قبل نشر الإعلان.'
          : 'Wait for the file upload to finish before publishing.');
      return;
    }
    setState(() => _error = null);
    if (_needsPhotographer && _pendingPhotoShoot == null) {
      setState(() => _error = _isAr
          ? 'أكمل تفاصيل طلب التصوير أو ألغِ خيار الحاجة إلى مصوّر.'
          : 'Complete the photography request details or turn off the photographer option.');
      _scrollToKey(_listingMediaKey);
      return;
    }
    if (!_termsAccepted) {
      setState(() => _error = _isAr
          ? 'يجب الموافقة على الشروط والأحكام قبل النشر.'
          : 'You must accept the terms before publishing.');
      return;
    }
    if (!_noLegalObstacles) {
      setState(() => _error = _isAr
          ? 'يجب تأكيد أن العقار خالٍ مما يمنع التصرف أو الانتفاع.'
          : 'Confirm there is nothing preventing disposal or use of the property.');
      return;
    }
    if (_commissionKind.isEmpty) {
      _commissionKind = 'none';
    }
    if (_priceIncludesVat == null && !_priceOnSum) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _wizardStep = 3;
        _error = _isAr
            ? 'حدد هل السعر شامل ضريبة القيمة المضافة قبل النشر.'
            : 'Say whether the price includes VAT before publishing.';
      });
      _scrollToKey(_formCardKey);
      return;
    }
    if (_commissionKind == 'fixed' && _fixedCommissionValue() <= 0) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _wizardStep = 3;
        _error = _isAr
            ? 'أدخل مبلغ العمولة قبل النشر.'
            : 'Enter the commission amount before publishing.';
      });
      _scrollToKey(_formCardKey);
      return;
    }
    if (_commissionKind != 'none' &&
        _commissionKind != 'percent' &&
        _commissionKind != 'fixed') {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _wizardStep = 3;
        _error = _isAr
            ? 'اختر نوع عمولة التسويق قبل النشر.'
            : 'Choose a marketing commission before publishing.';
      });
      _scrollToKey(_formCardKey);
      return;
    }
    if (!_canSubmit) {
      FocusManager.instance.primaryFocus?.unfocus();
      for (var step = 0; step <= _kWizardLastStep; step++) {
        if (!_validateWizardStep(step)) {
          final hint = (_classificationFieldError ?? _error ?? '').trim();
          setState(() {
            _wizardStep = step;
            if (hint.isNotEmpty) _error = hint;
          });
          _scrollToKey(_formCardKey);
          return;
        }
      }
    }
    _maybeSuggestSmartTitle();
    final user = _sb.auth.currentUser;
    if (user == null) {
      setState(() =>
          _error = _isAr ? 'يجب تسجيل الدخول أولاً' : 'You must sign in first');
      return;
    }
    final ownerId = _resolveOwnerId();
    if (ownerId.isEmpty || ownerId != user.id) {
      setState(() => _error = _isAr ? 'غير مصرح' : 'Not allowed');
      return;
    }
    final tourUrl = _virtualTourUrl.text.trim();
    if (tourUrl.isNotEmpty &&
        !ListingMediaUrls.looksLikePlayableTourUrl(tourUrl)) {
      setState(() => _error = _isAr
          ? 'رابط الجولة التعريفية غير صالح. أدخل رابط جولة يمكن فتحه.'
          : 'The tour link is invalid. Enter a playable virtual-tour URL.');
      _scrollToKey(_listingMediaKey);
      return;
    }
    if ((_inAppTour?.isNotEmpty ?? false) && _images.isEmpty) {
      setState(() => _error = _isAr
          ? 'الجولة الداخلية تحتاج صورة واحدة على الأقل لتثبيت نقاطها.'
          : 'An in-app tour needs at least one photo for its tour points.');
      _scrollToKey(_listingMediaKey);
      return;
    }
    final hasCoverMedia = _images.isNotEmpty ||
        _videoUrl.text.trim().isNotEmpty ||
        tourUrl.isNotEmpty;
    if (_videoUploadFailed && !hasCoverMedia) {
      setState(() => _error = _listingMediaUploadError(
            StateError('A previously selected video did not finish uploading'),
          ));
      _scrollToKey(_listingMediaKey);
      return;
    }
    setState(() {
      _markSmartDefaultCoverIfNoMedia();
      _error = null;
    });
    await _tryAutoFillRegionAndCoordsFromCity();
    if (_useMapCoords) {
      final lat = _parseNullableDouble(_latCtrl.text);
      final lng = _parseNullableDouble(_lngCtrl.text);
      if (lat == null || lng == null) {
        setState(() => _error = _isAr
            ? 'الإحداثيات إلزامية عند تفعيل خيار الخريطة'
            : 'Coordinates are required when map option is enabled');
        _scrollToKey(_coordsKey);
        return;
      }
      _lat = lat;
      _lng = lng;
    }
    if (_isLand && _streetCount != null && _streetCount! > 0) {
      final widths = _buildStreetWidths();
      if (widths.length < _streetCount!) {
        setState(() => _error = _isAr
            ? 'يجب إدخال عرض الشارع لكل شارع'
            : 'Please enter street width for each street');
        _scrollToKey(_formCardKey);
        return;
      }
    }
    final classificationOk =
        _formKeyClassification.currentState?.validate() ?? true;
    final locationOk = _formKeyLocation.currentState?.validate() ?? true;
    final pricingOk = _formKeyPricing.currentState?.validate() ?? true;
    final detailsOk = _formKeyDetails.currentState?.validate() ?? true;
    if (!classificationOk || !locationOk || !detailsOk) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _wizardStep = 1;
        _error = _isAr
            ? 'أكمل حقول النوع والموقع والتفاصيل قبل النشر.'
            : 'Complete type, location, and detail fields before publishing.';
      });
      _scrollToKey(_formCardKey);
      return;
    }
    if (!pricingOk) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _wizardStep = 2;
        _error = _isAr
            ? 'أكمل السعر والصك قبل النشر.'
            : 'Complete the price and deed before publishing.';
      });
      _scrollToKey(_formCardKey);
      return;
    }
    if (_useMapCoords) {
      final coordsOk = _formKeyCoords.currentState?.validate() ?? false;
      if (!coordsOk) {
        _scrollToKey(_coordsKey);
        return;
      }
    }
    if (_requiresDeed) {
      if (normalizeDeedNumber(_deedNumber.text).isEmpty) {
        setState(() => _error = _isAr
            ? 'رقم الصك مطلوب لهذا الغرض'
            : 'Deed number is required for this purpose');
        _scrollToKey(_formCardKey);
        return;
      }
      if (_deedDate == null) {
        setState(() =>
            _error = _isAr ? 'تاريخ الصك مطلوب' : 'Deed date is required');
        _scrollToKey(_formCardKey);
        return;
      }
      if (_deedIssuer.text.trim().isEmpty) {
        setState(() => _error =
            _isAr ? 'الجهة المصدرة للصك مطلوبة' : 'Deed issuer is required');
        _scrollToKey(_formCardKey);
        return;
      }
    }
    if (_showParkingYearRow && _yearBuilt == null) {
      setState(() =>
          _error = _isAr ? 'سنة البناء مطلوبة' : 'Year built is required');
      _scrollToKey(_formCardKey);
      return;
    }
    _advertiserRole = _advertiserRoleCode;
    final dupMsg = await _blockingDuplicateSaleDeedMessage();
    if (dupMsg != null) {
      if (!mounted) return;
      setState(() => _error = dupMsg);
      _scrollToKey(_formCardKey);
      await showAppDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_isAr ? 'تنبيه' : 'Notice'),
          content: Text(dupMsg),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_isAr ? 'حسنًا' : 'OK'),
            ),
          ],
        ),
      );
      return;
    }
    if (_committedRequestId == null && _committedPropertyId == null) {
      final identicalMsg =
          await _blockingRecentIdenticalContentMessage(ownerId);
      if (identicalMsg != null) {
        // لا نمنع الحوار: نربط الوسائط بالصف الموجود ونظهر نجاح النشر.
        final existingReq = await _findRecentIdenticalListingRequest(ownerId);
        if (existingReq != null) {
          _committedRequestId = (existingReq['id'] ?? '').toString();
          _committedPublicCode =
              (existingReq['listing_request_public_code'] ?? '').toString();
        } else {
          final existingProp = await _findRecentIdenticalProperty(ownerId);
          if (existingProp != null) {
            _committedPropertyId = (existingProp['id'] ?? '').toString();
            _committedPublicCode =
                (existingProp['listing_public_code'] ?? '').toString();
          } else {
            if (!mounted) return;
            setState(() => _error = identicalMsg);
            _scrollToKey(_formCardKey);
            return;
          }
        }
      }
    }
    setState(() {
      _saving = true;
      _publishLock = true;
    });
    try {
      final verified = await _isVerifiedMarketer(ownerId);
      if (!verified ||
          _forceListingRequestPath ||
          (_committedRequestId ?? '').isNotEmpty) {
        // فرد أو مسوّق بدون ترخيص REGA: طلب تسويق — لا يظهر في الرئيسية.
        _PreparedListingMedia media;
        try {
          media = _committedMedia ??
              await _prepareAndUploadListingMedia(ownerId: ownerId);
          _committedMedia = media;
        } catch (e) {
          if (!mounted) return;
          setState(() {
            _saving = false;
            _publishLock = false;
            _error = _listingMediaUploadError(e);
          });
          return;
        }
        Future<Map<String, dynamic>> insertListingRequest(
          Map<String, dynamic> payload,
        ) async {
          try {
            final ins = await _sb
                .from('listing_requests')
                .insert(payload)
                .select('id,listing_request_public_code')
                .single();
            return Map<String, dynamic>.from(ins as Map);
          } catch (e) {
            if (_isDuplicateListingError(e)) rethrow;
            final unknown = _postgrestUnknownColumn(e);
            if (unknown != null && payload.containsKey(unknown)) {
              payload.remove(unknown);
              return insertListingRequest(payload);
            }
            final msg = e.toString().toLowerCase();
            if (payload['payload_json'] is Map &&
                (msg.contains('invalid input') ||
                    msg.contains('json') ||
                    msg.contains('character varying') ||
                    msg.contains('type'))) {
              payload['payload_json'] = jsonEncode(payload['payload_json']);
              return insertListingRequest(payload);
            }
            var changed = false;
            for (final col in const [
              'price_includes_vat',
              'vat_rate',
              'marketing_commission_kind',
              'marketing_commission_rate',
              'marketing_commission_amount',
              'default_cover_used',
              'no_rega_ad_license',
              'market_without_rega_license',
            ]) {
              if (payload.containsKey(col) &&
                  (msg.contains(col)) &&
                  (msg.contains('does not exist') ||
                      msg.contains('could not find') ||
                      msg.contains('schema cache') ||
                      msg.contains('pgrst204'))) {
                payload.remove(col);
                changed = true;
              }
            }
            if (changed) {
              return insertListingRequest(payload);
            }
            if (msg.contains('listing_request_public_code') &&
                (msg.contains('column') ||
                    msg.contains('schema') ||
                    msg.contains('could not find'))) {
              final ins = await _sb
                  .from('listing_requests')
                  .insert(payload)
                  .select('id')
                  .single();
              return Map<String, dynamic>.from(ins as Map);
            }
            rethrow;
          }
        }

        var requestId = (_committedRequestId ?? '').trim();
        var reqPub = (_committedPublicCode ?? '').trim();
        if (requestId.isEmpty) {
          try {
            final insertedReq = await insertListingRequest(
              Map<String, dynamic>.from(
                _buildRequestPayload(ownerId: ownerId, media: media),
              ),
            );
            requestId = (insertedReq['id'] ?? '').toString();
            reqPub = (insertedReq['listing_request_public_code'] ?? '')
                .toString()
                .trim();
          } catch (e) {
            if (_isDuplicateListingError(e)) {
              final existing =
                  await _findRecentIdenticalListingRequest(ownerId);
              requestId = (existing?['id'] ?? '').toString();
              reqPub = (existing?['listing_request_public_code'] ?? '')
                  .toString()
                  .trim();
            }
            if (requestId.isEmpty) {
              await _removeUploadedListingImages(media);
              if (!mounted) return;
              setState(() {
                _saving = false;
                _publishLock = false;
                _error = _friendlyListingRequestSaveError(e);
              });
              return;
            }
          }
          _committedRequestId = requestId;
          _committedPublicCode = reqPub;
          _rememberPublishFingerprint();
        }
        try {
          await _attachMediaToCommittedRequest(
            requestId: requestId,
            media: media,
          );
        } catch (_) {}
        if (!mounted) return;
        OrgActivityService.logListingRequestCreated(requestId);
        try {
          await MarketingFlowService(_sb).notifyOwnerListingRequestSubmitted(
            ownerId: ownerId,
            requestId: requestId,
            titleHint: _title.text.trim(),
          );
        } catch (_) {}
        _rememberPublishFingerprint();
        await _showRequestSuccess(
          requestId: requestId,
          listingRequestPublicCode: reqPub.isEmpty ? null : reqPub,
        );
        return;
      }
      if (widget.marketingFlow?.publishToHomeFeed == true &&
          !_licensedAdPayloadComplete()) {
        if (!mounted) return;
        setState(() {
          _error = _isAr
              ? 'لا يمكن النشر في الرئيسية دون ترخيص إعلان REGA مكتمل والتحقق منه.'
              : 'Home publish requires a complete verified REGA ad license.';
          _saving = false;
          _publishLock = false;
        });
        return;
      }
      final marketerDirectPublish = _forceListingRequestPath
          ? false
          : (widget.marketingFlow?.publishToHomeFeed == true
              ? _licensedAdPayloadComplete()
              : _regaVerificationSatisfied());
      _PreparedListingMedia media;
      try {
        media = _committedMedia ??
            await _prepareAndUploadListingMedia(
              ownerId: ownerId,
              propertyId: _committedPropertyId,
            );
        _committedMedia = media;
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _publishLock = false;
          _error = _listingMediaUploadError(e);
        });
        return;
      }
      bool hasLocationColumn = true;
      Map<String, dynamic> payload = _buildPayload(
        ownerId: ownerId,
        hasLocationColumn: hasLocationColumn,
        marketerDirectPublish: marketerDirectPublish,
      );
      payload['listing_guidance'] = _listingGuidanceWithBoundMedia(media);
      if (media.imagePaths.isNotEmpty) {
        payload['image_url'] = media.imagePaths.first;
        payload['default_cover_used'] = false;
      }
      if ((media.videoPath ?? '').trim().isNotEmpty) {
        payload['video_url'] = media.videoPath!.trim();
        payload['default_cover_used'] = false;
      }
      var propertyId = (_committedPropertyId ?? '').trim();
      var pub = (_committedPublicCode ?? '').trim();
      if (propertyId.isEmpty) {
        Map<String, dynamic>? inserted;
        try {
          inserted = await _sb
              .from('properties')
              .insert(payload)
              .select('id,listing_public_code')
              .single();
        } catch (e) {
          if (_isDuplicateListingError(e)) {
            final existing = await _findRecentIdenticalProperty(ownerId);
            if (existing != null) {
              inserted = existing;
            }
          }
          if (inserted == null) {
            final msg = e.toString().toLowerCase();
            final unknown = _postgrestUnknownColumn(e);
            if (unknown != null && payload.containsKey(unknown)) {
              payload.remove(unknown);
            }
            if (msg.contains('contact_phone') &&
                msg.contains('does not exist')) {
              payload.remove('contact_phone');
            }
            for (final col in [
              'workflow_stage',
              'purpose',
              'waiting_marketers_since',
              'extra_details',
              'facade',
              'street_count',
              'street_widths',
              'deed_number',
              'deed_date',
              'deed_issuer',
              'building_number',
              'listing_guidance',
              'rega_payload',
              'published_at',
              'published_by_marketer_id',
              'price_includes_vat',
              'vat_rate',
              'marketing_commission_kind',
              'marketing_commission_rate',
              'marketing_commission_amount',
              'default_cover_used',
              'publisher_public_name_source',
              'publisher_public_phone_source',
              'publisher_publish_presence',
              'advertiser_public_name',
              'contact_phone',
            ]) {
              if (msg.contains(col) && msg.contains('does not exist')) {
                payload.remove(col);
              }
            }
            if (msg.contains('location') && msg.contains('does not exist')) {
              hasLocationColumn = false;
              payload = _buildPayload(
                ownerId: ownerId,
                hasLocationColumn: hasLocationColumn,
                marketerDirectPublish: marketerDirectPublish,
              );
              payload['listing_guidance'] =
                  _listingGuidanceWithBoundMedia(media);
              if (media.imagePaths.isNotEmpty) {
                payload['image_url'] = media.imagePaths.first;
                payload['default_cover_used'] = false;
              }
            }
            inserted = await _sb
                .from('properties')
                .insert(payload)
                .select('id,listing_public_code')
                .single();
          }
        }
        propertyId = (inserted['id'] ?? '').toString();
        pub = (inserted['listing_public_code'] ?? '').toString().trim();
        _committedPropertyId = propertyId;
        _committedPublicCode = pub;
        _rememberPublishFingerprint();
      }
      try {
        await _insertPropertyMediaRows(
          propertyId: propertyId,
          media: media,
        );
      } catch (_) {}
      try {
        await _bindPropertyListingMedia(
          propertyId: propertyId,
          media: media,
        );
      } catch (_) {}
      if (_pendingPhotoShoot != null) {
        try {
          await _persistPendingPhotoShoot(propertyId: propertyId);
        } catch (_) {}
      }
      if (marketerDirectPublish) {
        await _publishDirectListingAfterMedia(propertyId);
      }
      if (!mounted) return;
      OrgActivityService.logListingCreated(propertyId);
      try {
        await MarketingFlowService(_sb).notifyOwnerPropertyListed(
          ownerId: ownerId,
          propertyId: propertyId,
          titleHint: _title.text.trim(),
        );
      } catch (_) {}
      _rememberPublishFingerprint();
      await _showSuccessChoice(
        listingPublicCode: pub.isEmpty ? null : pub,
        propertyId: propertyId,
      );
    } catch (e) {
      if (!mounted) return;
      if (_isDuplicateListingError(e)) {
        final existingReq = await _findRecentIdenticalListingRequest(ownerId);
        if (existingReq != null) {
          _committedRequestId = (existingReq['id'] ?? '').toString();
          _rememberPublishFingerprint();
          await _showRequestSuccess(
            requestId: _committedRequestId!,
            listingRequestPublicCode:
                (existingReq['listing_request_public_code'] ?? '').toString(),
          );
          return;
        }
        final existingProp = await _findRecentIdenticalProperty(ownerId);
        if (existingProp != null) {
          _committedPropertyId = (existingProp['id'] ?? '').toString();
          _rememberPublishFingerprint();
          await _showSuccessChoice(
            listingPublicCode:
                (existingProp['listing_public_code'] ?? '').toString(),
            propertyId: _committedPropertyId,
          );
          return;
        }
      }
      setState(() {
        _error = _postgrestUnknownColumn(e) != null || e is PostgrestException
            ? _friendlyListingRequestSaveError(e)
            : e.toString();
        _publishLock = false;
      });
    } finally {
      // — `_saving` يُعاد لـ `false` فوراً ليرفع شاشة الحفظ، أمّا `_publishLock`
      //   فيُعاد فقط عند الفشل أو بعد إغلاق حوار النجاح (داخل _showSuccessChoice /
      //   _showRequestSuccess) لمنع نشر الإعلان مرتين عبر الضغط المتكرر.
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickAvailabilityDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _availabilityDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
      helpText:
          _isAr ? 'تاريخ التوفر (اختياري)' : 'Availability date (optional)',
      cancelText: _isAr ? 'إلغاء' : 'Cancel',
      confirmText: _isAr ? 'اختيار' : 'Select',
    );
    if (!mounted) return;
    if (picked == null) return;
    setState(() => _availabilityDate = picked);
  }

  Future<void> _pickDeedDate() async {
    final picked = await showDeedDateCalendarDialog(
      context: context,
      isAr: _isAr,
      initialDate: _deedDate,
    );
    if (!mounted) return;
    if (picked == null) return;
    setState(() => _deedDate = picked);
  }

  Future<void> _pickAndUploadLicensePdf() async {
    final user = _sb.auth.currentUser;
    if (user == null) return;
    setState(() => _uploadingLicensePdf = true);
    suspendAutoLock.value = true;
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true,
      );
      if (!mounted) return;
      if (res == null || res.files.isEmpty) {
        setState(() => _uploadingLicensePdf = false);
        suspendAutoLock.value = false;
        return;
      }
      final f = res.files.single;
      final bytes = f.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() => _uploadingLicensePdf = false);
        suspendAutoLock.value = false;
        return;
      }
      final uuid = const Uuid().v4();
      final path = ListingStoragePaths.licensePdfPath(
        ownerId: user.id.trim(),
        fileId: uuid,
      );
      await _sb.storage.from('property-images').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              upsert: false,
              contentType: 'application/pdf',
            ),
          );
      if (!mounted) return;
      setState(() {
        _licensePdfStoragePath = path;
        _uploadingLicensePdf = false;
      });
      suspendAutoLock.value = false;
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(_isAr ? 'تم رفع ملف الرخصة' : 'License PDF uploaded'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingLicensePdf = false);
      suspendAutoLock.value = false;
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(_isAr ? 'تعذر رفع PDF' : 'PDF upload failed'),
        ),
      );
    }
  }

  void _clearLicensePdf() {
    setState(() => _licensePdfStoragePath = null);
  }

  Future<void> _showExtendedUsesDialog() async {
    final ctrl = TextEditingController(text: _extendedUsageNotes.text);
    await showAppDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            _isAr ? 'استخدامات موسّعة وتفاصيل إضافية' : 'Extended uses & notes',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          content: SingleChildScrollView(
            child: AqarTextField(
              controller: ctrl,
              maxLines: 6,
              decoration: InputDecoration(
                hintText: _isAr
                    ? 'مثال: واجهتان تجاريتان، أهلية سكنية، إلخ.'
                    : 'e.g. dual commercial frontage, residential eligibility…',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_isAr ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () {
                setState(() => _extendedUsageNotes.text = ctrl.text);
                Navigator.pop(ctx);
              },
              child: Text(_isAr ? 'حفظ' : 'Save'),
            ),
          ],
        );
      },
    );
    ctrl.dispose();
  }

  void _clearLandOnlyFormFields() {
    _landUse = null;
    _facade = null;
    _streetCount = null;
    _streetWidth1.clear();
    _streetWidth2.clear();
    _streetWidth3.clear();
    _streetWidth4.clear();
    _isCornerLand = false;
    _planNumber.clear();
    _parcelNumber.clear();
    _boundaryNorth.clear();
    _boundarySouth.clear();
    _boundaryEast.clear();
    _boundaryWest.clear();
  }

  String _guessVideoMime(String ext) {
    switch (ext.toLowerCase()) {
      case 'mov':
        return 'video/quicktime';
      case 'mkv':
        return 'video/x-matroska';
      case 'webm':
        return 'video/webm';
      case 'mp4':
      default:
        return 'video/mp4';
    }
  }

  Future<void> _uploadVideoBytes(Uint8List bytes, String ext) async {
    final user = _sb.auth.currentUser;
    if (user == null) return;
    setState(() => _uploadingVideo = true);
    suspendAutoLock.value = true;
    try {
      final uuid = const Uuid().v4();
      final path = '${user.id.trim()}/$uuid.${ext.toLowerCase()}';
      await _sb.storage.from('property-videos').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              upsert: false,
              contentType: _guessVideoMime(ext),
            ),
          );
      if (!mounted) return;
      setState(() {
        _videoUrl.text = path;
        _videoUploadFailed = false;
      });
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(_isAr ? 'تم رفع الفيديو' : 'Video uploaded'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _videoUrl.clear();
        _videoUploadFailed = true;
      });
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(_listingMediaUploadError(e)),
        ),
      );
    } finally {
      suspendAutoLock.value = false;
      if (mounted) setState(() => _uploadingVideo = false);
    }
  }

  Future<void> _pickVideoFromFiles() async {
    if (_saving || _picking || _uploadingVideo) return;
    setState(() => _picking = true);
    suspendAutoLock.value = true;
    try {
      final res = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        type: FileType.video,
        withData: true,
      );
      if (!mounted || res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      if (bytes == null) {
        AppNotice.offer(
          context,
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(_isAr ? 'تعذر قراءة الملف' : 'Could not read file'),
          ),
        );
        return;
      }
      final path = f.path;
      if (!await _videoPassesUploadPolicy(
        path: (path != null && path.isNotEmpty) ? path : null,
        bytes: bytes,
      )) {
        return;
      }
      final ext = (f.extension ?? 'mp4').toLowerCase();
      await _uploadVideoBytes(bytes, ext);
    } finally {
      suspendAutoLock.value = false;
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickVideoFromGallery() async {
    if (_saving || _picking || _uploadingVideo) return;
    final t = AppLocalizations.of(context);
    if (t != null &&
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      final ok = await RuntimePermissionHelper.ensurePhotos(context, t: t);
      if (!ok || !mounted) return;
    }
    setState(() => _picking = true);
    suspendAutoLock.value = true;
    try {
      final picker = ImagePicker();
      final x = await picker.pickVideo(source: ImageSource.gallery);
      if (!mounted || x == null) return;
      final path = x.path;
      final bytes = await x.readAsBytes();
      if (!await _videoPassesUploadPolicy(
        path: path.isNotEmpty ? path : null,
        bytes: bytes,
      )) {
        return;
      }
      final name = x.name.toLowerCase();
      final ext = name.contains('.') ? name.split('.').last : 'mp4';
      await _uploadVideoBytes(bytes, ext);
    } catch (e) {
      if (!mounted) return;
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(_isAr ? 'تعذر اختيار الفيديو' : 'Could not pick video'),
        ),
      );
    } finally {
      suspendAutoLock.value = false;
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickVideoFromCamera() async {
    if (_saving || _picking || _uploadingVideo) return;
    final t = AppLocalizations.of(context);
    if (t != null &&
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      final ok = await RuntimePermissionHelper.ensureCamera(context, t: t);
      if (!ok || !mounted) return;
    }
    setState(() => _picking = true);
    suspendAutoLock.value = true;
    try {
      final picker = ImagePicker();
      final x = await picker.pickVideo(source: ImageSource.camera);
      if (!mounted || x == null) return;
      final path = x.path;
      final bytes = await x.readAsBytes();
      if (!await _videoPassesUploadPolicy(
        path: path.isNotEmpty ? path : null,
        bytes: bytes,
      )) {
        return;
      }
      final name = x.name.toLowerCase();
      final ext = name.contains('.') ? name.split('.').last : 'mp4';
      await _uploadVideoBytes(bytes, ext);
    } catch (e) {
      if (!mounted) return;
      AppNotice.offer(
        context,
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content:
              Text(_isAr ? 'تعذر التقاط الفيديو' : 'Could not record video'),
        ),
      );
    } finally {
      suspendAutoLock.value = false;
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _showVideoPickMenu() async {
    if (_saving || _uploadingVideo) return;
    final choice = await showAppModalBottomSheet<String>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(appGlyph(Icons.video_file_outlined)),
                title: Text(_isAr ? 'ملف فيديو' : 'Video file'),
                onTap: () => Navigator.pop(ctx, 'file'),
              ),
              ListTile(
                leading: const Icon(Icons.video_library_outlined),
                title: Text(_isAr ? 'معرض الوسائط' : 'Gallery'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              if (!kIsWeb)
                ListTile(
                  leading: const Icon(Icons.videocam_outlined),
                  title: Text(_isAr ? 'الكاميرا' : 'Camera'),
                  onTap: () => Navigator.pop(ctx, 'camera'),
                ),
            ],
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'file':
        await _pickVideoFromFiles();
        break;
      case 'gallery':
        await _pickVideoFromGallery();
        break;
      case 'camera':
        await _pickVideoFromCamera();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pane = _wizardPaneKind(_wizardStep);
    final stepCount = _kWizardLastStep + 1;
    final displayStep = _wizardStep + 1;
    final keyboardOpen = AppKeyboardInset.isOpen(context);
    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
        canPop: _publishSucceeded ||
            (!_publishLock && !_saving && !_hasUnsavedWizardInput()),
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop || !mounted) return;
          if (_publishSucceeded) {
            Navigator.of(context).pop(true);
            return;
          }
          if (_publishLock || _saving) {
            AppNotice.offer(
              context,
              SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(_isAr
                    ? 'جاري نشر الإعلان… يرجى الانتظار حتى ظهور رقم الإعلان.'
                    : 'Publishing in progress… please wait for the listing number.'),
              ),
            );
            return;
          }
          await _handleListingFormExit();
        },
        child: Scaffold(
          backgroundColor: cs.surface,
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: (!_publishLock && !_saving)
                ? AppPageCloseButton(
                    isArabic: _isAr,
                    onPressed: () => unawaited(_onComposerClosePressed()),
                  )
                : null,
            title: Text(_isAr ? 'إضافة إعلان' : 'Add Listing'),
            actions: [
              IconButton(
                tooltip: _isAr ? 'حفظ المسودة' : 'Save draft',
                onPressed: (_saving || _publishLock)
                    ? null
                    : () => unawaited(_persistListingDraft()),
                icon: const Icon(Icons.save_outlined),
              ),
              if (pane == 6)
                IconButton(
                  tooltip: _isAr ? 'إضافة صور أو فيديو' : 'Add images or video',
                  icon: (_picking || _uploadingVideo)
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: AppLogoLoading(compact: true, size: 22),
                        )
                      : const Icon(Icons.perm_media_outlined),
                  onPressed: (_saving || _picking || _uploadingVideo)
                      ? null
                      : _showPickMediaMenu,
                ),
            ],
          ),
          body: AppKeyboardPad(
            extra: 8,
            child: AppOutsideUnfocus(
              child: Stack(
                children: [
                  SafeArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _scrollCtrl,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.manual,
                            padding: EdgeInsets.fromLTRB(
                              12,
                              12,
                              12,
                              88 +
                                  AppKeyboardInset.scrollContentBottomOf(
                                      context),
                            ),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 980),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _HeaderCard(
                                      isAr: _isAr,
                                      marketerPublishName: _marketerPublishName,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _isAr
                                          ? 'الخطوة $displayStep من $stepCount · ${_wizardScreenTitle(_isAr)}'
                                          : 'Step $displayStep of $stepCount · ${_wizardScreenTitle(_isAr)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _wizardStepHint(_isAr),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontWeight: FontWeight.w500,
                                          ),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 12),
                                    ComposerStepConstellation(
                                      step: displayStep,
                                      total: stepCount,
                                      accent:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                    const SizedBox(height: 12),
                                    KeyedSubtree(
                                      key: _formCardKey,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Visibility(
                                            visible: pane == 0,
                                            maintainState: true,
                                            child: KeyedSubtree(
                                              key: _regaCardKey,
                                              child: _AdLicenseStepCard(
                                                isAr: _isAr,
                                                hasRegaAdLicense:
                                                    _hasRegaAdLicense,
                                                onHasRegaAdLicenseChanged:
                                                    (v) => unawaited(
                                                  _onAdLicenseAnswer(v),
                                                ),
                                                licenseController:
                                                    _regaAdLicenseNo,
                                                consentMarket:
                                                    _consentMarketNoLicense,
                                                onConsentMarketChanged: (v) =>
                                                    setState(() {
                                                  _consentMarketNoLicense = v;
                                                  _licenseStepError = null;
                                                  _error = null;
                                                }),
                                                showPhoneOnMarket:
                                                    _showPhoneOnMarket,
                                                onShowPhoneOnMarketChanged:
                                                    (v) => setState(() =>
                                                        _showPhoneOnMarket = v),
                                                fieldError: _licenseStepError,
                                                regaChecking: _regaChecking,
                                                regaVerifyBanner:
                                                    _regaVerifyBanner,
                                                regaVerifyOk: _regaVerifyOk,
                                                onVerify:
                                                    _scheduleRegaLicenseVerify,
                                                onOpenRegaImport:
                                                    _openRegaImportPage,
                                              ),
                                            ),
                                          ),
                                          Visibility(
                                            visible: pane == 1 || pane == 12,
                                            maintainState: true,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                _buildPropertyFormSlice(
                                                  AddPropertyFormSlice
                                                      .classification,
                                                  _formKeyClassification,
                                                ),
                                                const SizedBox(height: 8),
                                                OutlinedButton.icon(
                                                  onPressed: _saving
                                                      ? null
                                                      : _showExtendedUsesDialog,
                                                  icon: const Icon(
                                                      Icons.open_in_new,
                                                      size: 20),
                                                  label: Text(
                                                    _isAr
                                                        ? 'استخدامات موسّعة وتفاصيل إضافية'
                                                        : 'Extended uses & extra detail',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Visibility(
                                            visible: pane == 2 ||
                                                pane == 23 ||
                                                pane == 12,
                                            maintainState: true,
                                            child: KeyedSubtree(
                                              key: _coordsKey,
                                              child: _CoordsCard(
                                                isAr: _isAr,
                                                saving: _saving,
                                                enabled: _useMapCoords,
                                                latController: _latCtrl,
                                                lngController: _lngCtrl,
                                                lat: _lat,
                                                lng: _lng,
                                                formKey: _formKeyCoords,
                                                onToggle: (v) {
                                                  if (!v) {
                                                    setState(() {
                                                      _useMapCoords = false;
                                                      _lat = null;
                                                      _lng = null;
                                                      _latCtrl.clear();
                                                      _lngCtrl.clear();
                                                    });
                                                    return;
                                                  }
                                                  setState(() {
                                                    _useMapCoords = true;
                                                    _lat = null;
                                                    _lng = null;
                                                    _latCtrl.clear();
                                                    _lngCtrl.clear();
                                                    _error = null;
                                                  });
                                                  WidgetsBinding.instance
                                                      .addPostFrameCallback(
                                                          (_) {
                                                    if (mounted) {
                                                      _openMapPicker(
                                                          kingdomOverview:
                                                              true);
                                                    }
                                                  });
                                                },
                                                onPick: () => _openMapPicker(
                                                  kingdomOverview:
                                                      _lat == null &&
                                                          _lng == null &&
                                                          _useMapCoords,
                                                ),
                                                onLatChanged: _onLatChanged,
                                                onLngChanged: _onLngChanged,
                                              ),
                                            ),
                                          ),
                                          Visibility(
                                            visible: pane == 12 || pane == 23,
                                            maintainState: true,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                _buildPropertyFormSlice(
                                                  AddPropertyFormSlice.location,
                                                  _formKeyLocation,
                                                ),
                                                if (_purposeIsRent) ...[
                                                  const SizedBox(height: 12),
                                                  _EjarOptionalFieldsCard(
                                                    isAr: _isAr,
                                                    saving: _saving,
                                                    contractCtrl:
                                                        _ejarContractNo,
                                                    unitCtrl: _ejarUnitNo,
                                                    floorCtrl: _ejarFloorNo,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          Visibility(
                                            visible: pane == 3 ||
                                                pane == 4 ||
                                                pane == 45,
                                            maintainState: true,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                _buildPropertyFormSlice(
                                                  AddPropertyFormSlice.pricing,
                                                  _formKeyPricing,
                                                ),
                                                if (pane == 3)
                                                  RegaOfficialBenchCard(
                                                    isAr: _isAr,
                                                    city: (_selectedCity ??
                                                            _city.text)
                                                        .trim(),
                                                    typeCode: _type,
                                                    isRent: _purposeIsRent,
                                                  ),
                                              ],
                                            ),
                                          ),
                                          Visibility(
                                            visible: pane == 12 || pane == 45,
                                            maintainState: true,
                                            child: _buildPropertyFormSlice(
                                              AddPropertyFormSlice.details,
                                              _formKeyDetails,
                                            ),
                                          ),
                                          Visibility(
                                            visible: pane == 6,
                                            maintainState: true,
                                            child: KeyedSubtree(
                                              key: _listingMediaKey,
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  if (_requiresExternalLicenseBundle) ...[
                                                    _ExternalLicenseMediaBanner(
                                                        isAr: _isAr),
                                                    const SizedBox(height: 12),
                                                  ],
                                                  _buildReadinessCard(),
                                                  const SizedBox(height: 12),
                                                  _ListingMediaCard(
                                                    isAr: _isAr,
                                                    images: _images,
                                                    saving: _saving,
                                                    picking: _picking,
                                                    uploadingVideo:
                                                        _uploadingVideo,
                                                    hasVideo: _hasUploadedVideo,
                                                    showCoverHeroPicker:
                                                        _images.isNotEmpty &&
                                                            _videoUrl.text
                                                                .trim()
                                                                .isNotEmpty,
                                                    coverHeroIsVideo:
                                                        _coverHeroIsVideo,
                                                    onCoverHeroIsVideoChanged:
                                                        (v) => setState(() =>
                                                            _coverHeroIsVideo =
                                                                v),
                                                    onPickImages:
                                                        _showPickImagesMenu,
                                                    onPickVideo:
                                                        _showVideoPickMenu,
                                                    onClearVideo:
                                                        _clearUploadedVideo,
                                                    onRemoveImage:
                                                        _removeImageAt,
                                                    onMoveImage: _moveImage,
                                                  ),
                                                  const SizedBox(height: 12),
                                                  AqarTextFormField(
                                                    controller: _virtualTourUrl,
                                                    enabled: !_saving,
                                                    decoration: InputDecoration(
                                                      labelText: _isAr
                                                          ? 'رابط الجولة التعريفية (اختياري)'
                                                          : 'Virtual tour URL (optional)',
                                                      border:
                                                          const OutlineInputBorder(),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 10),
                                                  OutlinedButton.icon(
                                                    onPressed: _saving
                                                        ? null
                                                        : () async {
                                                            final refs = [
                                                              for (var i = 0;
                                                                  i <
                                                                      _images
                                                                          .length;
                                                                  i++)
                                                                '$i',
                                                            ];
                                                            final bytes =
                                                                <String,
                                                                    Uint8List>{
                                                              for (var i = 0;
                                                                  i <
                                                                      _images
                                                                          .length;
                                                                  i++)
                                                                '$i': _images[i]
                                                                    .bytes,
                                                            };
                                                            final tour =
                                                                await showInAppTourBuilderSheet(
                                                              context: context,
                                                              isAr: _isAr,
                                                              imageRefs: refs,
                                                              initial:
                                                                  _inAppTour,
                                                              previewBytes:
                                                                  bytes,
                                                            );
                                                            if (tour != null &&
                                                                mounted) {
                                                              setState(() =>
                                                                  _inAppTour =
                                                                      tour);
                                                            }
                                                          },
                                                    icon: const Icon(Icons
                                                        .threed_rotation_outlined),
                                                    label: Text(
                                                      AppLocalizations.of(
                                                              context)!
                                                          .inAppTourBuild,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    AppLocalizations.of(
                                                            context)!
                                                        .inAppTourEngineHint,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                      height: 1.35,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 8),
                                                  CheckboxListTile(
                                                    contentPadding:
                                                        EdgeInsets.zero,
                                                    value: _needsPhotographer,
                                                    title: Text(_isAr
                                                        ? 'بحاجة إلى مصوّر عقاري'
                                                        : 'I need a property photographer'),
                                                    subtitle: Text(_isAr
                                                        ? 'اطلب عروض تصوير مرتبطة بهذا الإعلان واختر العرض المناسب.'
                                                        : 'Request photo offers linked to this listing and choose the best one.'),
                                                    onChanged: _saving
                                                        ? null
                                                        : (value) =>
                                                            setState(() {
                                                              _needsPhotographer =
                                                                  value ??
                                                                      false;
                                                              if (!_needsPhotographer) {
                                                                _pendingPhotoShoot =
                                                                    null;
                                                              }
                                                            }),
                                                  ),
                                                  FilledButton.tonalIcon(
                                                    onPressed: _saving ||
                                                            !_needsPhotographer
                                                        ? null
                                                        : () async {
                                                            final loc = [
                                                              _city.text.trim(),
                                                              _location.text
                                                                  .trim(),
                                                            ]
                                                                .where((s) => s
                                                                    .isNotEmpty)
                                                                .join(' · ');
                                                            await Navigator.of(
                                                                    context)
                                                                .push<Object?>(
                                                              MaterialPageRoute<
                                                                  Object?>(
                                                                builder: (_) =>
                                                                    PhotoShootBookPage(
                                                                  lang: widget
                                                                      .lang,
                                                                  marketplaceMode:
                                                                      true,
                                                                  allowMarketerBundle:
                                                                      _forceListingRequestPath,
                                                                  locationText:
                                                                      loc,
                                                                  latitude: double
                                                                      .tryParse(_latCtrl
                                                                          .text
                                                                          .trim()),
                                                                  longitude: double
                                                                      .tryParse(_lngCtrl
                                                                          .text
                                                                          .trim()),
                                                                  onQueued: (d) =>
                                                                      setState(
                                                                          () {
                                                                    _pendingPhotoShoot =
                                                                        d;
                                                                    _needsPhotographer =
                                                                        true;
                                                                  }),
                                                                ),
                                                              ),
                                                            );
                                                          },
                                                    icon: const Icon(Icons
                                                        .photo_camera_outlined),
                                                    label: Text(
                                                      AppLocalizations.of(
                                                              context)!
                                                          .photographerRequestFromMedia,
                                                    ),
                                                  ),
                                                  if (_requiresExternalLicenseBundle) ...[
                                                    const SizedBox(height: 14),
                                                    _LicensePdfUploadRow(
                                                      isAr: _isAr,
                                                      storagePath:
                                                          _licensePdfStoragePath,
                                                      uploading:
                                                          _uploadingLicensePdf,
                                                      busy: _saving ||
                                                          _picking ||
                                                          _uploadingVideo ||
                                                          _uploadingLicensePdf,
                                                      onPick:
                                                          _pickAndUploadLicensePdf,
                                                      onClear: _clearLicensePdf,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (_error != null)
                                      _ErrorBox(text: _error!, isAr: _isAr),
                                    if (pane == 5) ...[
                                      const SizedBox(height: 12),
                                      Text(
                                        _isAr ? 'إظهار اسمي' : 'Show my name',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          height: 1.25,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          StableSelectChip(
                                            label: _isAr
                                                ? 'إظهار الاسم'
                                                : 'Show name',
                                            selected: _showOwnerNameOnCards,
                                            enabled: !(_saving || _publishLock),
                                            onSelected: (on) => setState(() =>
                                                _showOwnerNameOnCards = on),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      PublisherIdentityOptionsCard(
                                        isAr: _isAr,
                                        compact: true,
                                        enabled: !(_saving || _publishLock),
                                        hidePhoneOptions: true,
                                        marketContactLocked: true,
                                        nameSource: _pubNameSource,
                                        phoneSource: _pubPhoneSource,
                                        publishPresence:
                                            _publishPresenceOnCards,
                                        officialName: _officialNameCached,
                                        displayAlias: _displayAliasCached,
                                        primaryPhone: _primaryPhoneCached,
                                        secondaryPhone: _secondaryPhoneCached,
                                        onNameSourceChanged: (v) async {
                                          await PublisherIdentityPrefs.instance
                                              .setNameSource(v);
                                          if (!mounted) return;
                                          setState(() => _pubNameSource = v);
                                        },
                                        onPublishPresenceChanged: (v) async {
                                          await PublisherIdentityPrefs.instance
                                              .setPublishPresenceOnCards(v);
                                          if (!mounted) return;
                                          setState(() =>
                                              _publishPresenceOnCards = v);
                                        },
                                      ),
                                    ],
                                    if (_wizardStep >= _kWizardLastStep) ...[
                                      const SizedBox(height: 12),
                                      _DealPublishExtrasCard(
                                        isAr: _isAr,
                                        saving: _saving || _publishLock,
                                        noLegalObstacles: _noLegalObstacles,
                                        onNoLegalObstaclesChanged: (v) =>
                                            setState(
                                                () => _noLegalObstacles = v),
                                        advertiserRoleLabel:
                                            _advertiserRoleLabel,
                                      ),
                                      const SizedBox(height: 12),
                                      TermsAcceptanceCheckbox(
                                        isAr: _isAr,
                                        value: _termsAccepted,
                                        onChanged: (_saving || _publishLock)
                                            ? null
                                            : (v) => setState(() =>
                                                _termsAccepted = v == true),
                                        onOpenTerms: () {
                                          Navigator.of(context).push<void>(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  PlatformPoliciesScreen(
                                                      isAr: _isAr),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                    if (kIsWeb && pane == 6) ...[
                                      const SizedBox(height: 12),
                                      Text(
                                        _isAr
                                            ? 'على الويب: اختر الملفات من جهازك للرفع.'
                                            : 'On web: pick files from your device to upload.',
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                                color: cs.onSurfaceVariant),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: WizardUnderKeyboardBar(
                      child: Material(
                        elevation: 8,
                        color: cs.surface,
                        shadowColor: Colors.black26,
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                            child: LayoutBuilder(
                              builder: (context, _) {
                                final nextBtn = _wizardStep < _kWizardLastStep
                                    ? FilledButton(
                                        onPressed: (_saving ||
                                                _publishLock ||
                                                _picking ||
                                                _uploadingVideo ||
                                                _uploadingLicensePdf)
                                            ? null
                                            : _wizardNext,
                                        child: Text(_isAr ? 'التالي' : 'Next'),
                                      )
                                    : FilledButton(
                                        onPressed: (_saving ||
                                                _picking ||
                                                _uploadingVideo ||
                                                _uploadingLicensePdf)
                                            ? null
                                            : _submit,
                                        child: _saving
                                            ? Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const SizedBox(
                                                    width: 22,
                                                    height: 22,
                                                    child: AppLogoLoading(
                                                        compact: true,
                                                        size: 20),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Flexible(
                                                    child: Text(
                                                      _isAr
                                                          ? 'جاري مراجعة التفاصيل والنشر…'
                                                          : 'Reviewing details & publishing…',
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              )
                                            : Text(_isAr
                                                ? 'نشر الإعلان'
                                                : 'Publish listing'),
                                      );
                                final backBtn = OutlinedButton(
                                  onPressed: (_wizardStep > 0 && !_saving)
                                      ? _wizardPrev
                                      : null,
                                  child: Text(_isAr ? 'السابق' : 'Back'),
                                );
                                return Row(
                                  children: [
                                    Expanded(child: backBtn),
                                    const SizedBox(width: 12),
                                    Expanded(flex: 2, child: nextBtn),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_saving)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.35),
                        child: Center(
                          child: Material(
                            elevation: 8,
                            borderRadius: BorderRadius.circular(16),
                            color: cs.surface,
                            child: Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(28, 22, 28, 22),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const AppLogoLoading(compact: true, size: 44),
                                  const SizedBox(height: 14),
                                  Text(
                                    _isAr
                                        ? 'جاري مراجعة التفاصيل والنشر'
                                        : 'Reviewing details & publishing',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =======================
// Widgets الفرعية
// =======================

class _AdLicenseStepCard extends StatelessWidget {
  final bool isAr;
  final bool? hasRegaAdLicense;
  final ValueChanged<bool?> onHasRegaAdLicenseChanged;
  final TextEditingController licenseController;
  final bool consentMarket;
  final ValueChanged<bool> onConsentMarketChanged;
  final bool showPhoneOnMarket;
  final ValueChanged<bool> onShowPhoneOnMarketChanged;
  final String? fieldError;
  final bool regaChecking;
  final String? regaVerifyBanner;
  final bool? regaVerifyOk;
  final VoidCallback onVerify;
  final VoidCallback onOpenRegaImport;

  const _AdLicenseStepCard({
    required this.isAr,
    required this.hasRegaAdLicense,
    required this.onHasRegaAdLicenseChanged,
    required this.licenseController,
    required this.consentMarket,
    required this.onConsentMarketChanged,
    required this.showPhoneOnMarket,
    required this.onShowPhoneOnMarketChanged,
    required this.fieldError,
    required this.regaChecking,
    required this.regaVerifyBanner,
    required this.regaVerifyOk,
    required this.onVerify,
    required this.onOpenRegaImport,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final digits = licenseController.text.replaceAll(RegExp(r'\D'), '');
    final showVerifyBtn = hasRegaAdLicense == true && digits.length == 10;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isAr
              ? 'هل لديك رقم ترخيص إعلان عقاري صادر من الهيئة العامة للعقار؟'
              : 'Do you have a REGA real-estate ad license number?',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                height: 1.35,
              ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _LicenseAnswerTile(
                label: isAr ? 'نعم' : 'Yes',
                selected: hasRegaAdLicense == true,
                onTap: () => onHasRegaAdLicenseChanged(true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _LicenseAnswerTile(
                label: isAr ? 'لا' : 'No',
                selected: hasRegaAdLicense == false,
                onTap: () => onHasRegaAdLicenseChanged(false),
              ),
            ),
          ],
        ),
        if (hasRegaAdLicense == true) ...[
          const SizedBox(height: 20),
          AqarTextField(
            controller: licenseController,
            keyboardType: TextInputType.number,
            inputFormatters: latinDigitsOnlyFormatters(maxLength: 10),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              labelText:
                  isAr ? 'أدخل رقم ترخيص الإعلان' : 'Enter ad license number',
              hintText: isAr
                  ? 'رقم ترخيص الإعلان المكون من 10 أرقام'
                  : '10-digit ad license number',
              counterText: '',
            ),
          ),
          if (regaChecking) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 3),
          ],
          if (regaVerifyBanner != null &&
              regaVerifyBanner!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              regaVerifyBanner!,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: regaVerifyOk == true
                    ? const Color(0xFF0F766E)
                    : cs.onSurfaceVariant,
              ),
            ),
          ],
          if (showVerifyBtn) ...[
            const SizedBox(height: 12),
            Center(
              child: FilledButton(
                onPressed: regaChecking ? null : onVerify,
                child: Text(isAr ? 'تحقق' : 'Verify'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onOpenRegaImport,
            icon: const Icon(Icons.link, size: 18),
            label: Text(
              isAr
                  ? 'ربط من صفحة الهيئة إن توفرت'
                  : 'Link from REGA page if available',
            ),
          ),
        ],
        if (hasRegaAdLicense == false) ...[
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.errorContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.error.withValues(alpha: 0.35)),
            ),
            child: Text(
              isAr
                  ? 'سيتم إرسال الإعلان العقاري إلى السوق العقاري للبحث عن مسوّق معتمد لعدم وجود ترخيص إعلان من الهيئة العامة للعقار.'
                  : 'Your listing will be sent to the real-estate market to find a certified marketer because you do not have a REGA ad license.',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: consentMarket,
            onChanged: (v) => onConsentMarketChanged(v == true),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              isAr
                  ? 'نعم، أوافق على طرح الإعلان العقاري في السوق العقاري لعدم وجود ترخيص إعلان من الهيئة العامة للعقار'
                  : 'Yes, I agree to publish my listing on the market due to no REGA ad license',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
          CheckboxListTile(
            value: showPhoneOnMarket,
            onChanged: (v) => onShowPhoneOnMarketChanged(v == true),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              isAr
                  ? 'إظهار رقم جوالي للمسوّقين من بطاقة السوق قبل الموافقة على عرض (اختياري)'
                  : 'Show my phone on market cards before offer acceptance (optional)',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
        if (fieldError != null && fieldError!.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            fieldError!,
            style: TextStyle(
              color: cs.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}

class _LicenseAnswerTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _LicenseAnswerTile({
    required this.label,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? const Color(0xFF0F766E).withValues(alpha: 0.12)
          : cs.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? const Color(0xFF0F766E)
                  : cs.outlineVariant.withValues(alpha: 0.6),
              width: selected ? 2 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: selected ? const Color(0xFF0F766E) : cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _EjarOptionalFieldsCard extends StatelessWidget {
  final bool isAr;
  final bool saving;
  final TextEditingController contractCtrl;
  final TextEditingController unitCtrl;
  final TextEditingController floorCtrl;

  const _EjarOptionalFieldsCard({
    required this.isAr,
    required this.saving,
    required this.contractCtrl,
    required this.unitCtrl,
    required this.floorCtrl,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: FieldGroupTheme.boxDecoration(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isAr
                ? 'عقد إيجار / عنوان وطني (اختياري)'
                : 'Ejar contract / national address (optional)',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
          ),
          const SizedBox(height: 6),
          Text(
            isAr
                ? 'يُحفظ يدوياً الآن لربط مستقبلي مع خدمات إيجار والعنوان الوطني عند توفر الاعتماد.'
                : 'Stored manually now for a future Ejar and national-address link when credentials are available.',
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              height: 1.3,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 12),
          AqarTextField(
            controller: contractCtrl,
            enabled: !saving,
            keyboardType: TextInputType.number,
            inputFormatters: latinDigitsOnlyFormatters(maxLength: 11),
            decoration: InputDecoration(
              labelText: isAr ? 'رقم عقد إيجار' : 'Ejar contract number',
              hintText: isAr ? 'حتى 11 رقماً' : 'Up to 11 digits',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AqarTextField(
                  controller: unitCtrl,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: latinDigitsOnlyFormatters(maxLength: 12),
                  decoration: InputDecoration(
                    labelText: isAr ? 'رقم الوحدة' : 'Unit number',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AqarTextField(
                  controller: floorCtrl,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: latinDigitsOnlyFormatters(maxLength: 8),
                  decoration: InputDecoration(
                    labelText: isAr ? 'الدور' : 'Floor',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExternalLicenseMediaBanner extends StatelessWidget {
  final bool isAr;

  const _ExternalLicenseMediaBanner({required this.isAr});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: cs.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isAr
                  ? 'رخصة خارج التطبيق: يجب إرفاق صور للعقار، وفيديو، وملف PDF للرخصة.'
                  : 'External license: you must attach photos, a video, and a PDF of the license.',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LicensePdfUploadRow extends StatelessWidget {
  final bool isAr;
  final String? storagePath;
  final bool uploading;
  final bool busy;
  final VoidCallback onPick;
  final VoidCallback onClear;

  const _LicensePdfUploadRow({
    required this.isAr,
    required this.storagePath,
    required this.uploading,
    required this.busy,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final has = (storagePath ?? '').trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: FieldGroupTheme.boxDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isAr ? 'ملف PDF لرخصة الإعلان *' : 'Ad license PDF *',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (has)
            Row(
              children: [
                Icon(Icons.picture_as_pdf, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    storagePath!.split('/').last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: busy ? null : onClear,
                  child: Text(isAr ? 'إزالة' : 'Remove'),
                ),
              ],
            )
          else
            Text(
              isAr
                  ? 'اختر ملف PDF من الجهاز (يُفضَّل من الكمبيوتر رفع الملف مباشرة).'
                  : 'Pick a PDF file (on desktop, uploading the file is preferred).',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: (busy || uploading) ? null : onPick,
            icon: uploading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.upload_file_outlined),
            label: Text(
              uploading
                  ? (isAr ? 'جاري الرفع…' : 'Uploading…')
                  : (isAr ? 'رفع PDF' : 'Upload PDF'),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  final bool isAr;
  final String? marketerPublishName;

  const _HeaderCard({
    required this.isAr,
    required this.marketerPublishName,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = (marketerPublishName ?? '').trim();

    final base = FieldGroupTheme.boxDecoration(context);
    return Container(
      decoration: BoxDecoration(
        color: base.color,
        borderRadius: base.borderRadius,
        border: base.border,
        boxShadow: [
          BoxShadow(
            blurRadius: 8,
            offset: const Offset(0, 4),
            color: cs.shadow.withValues(alpha: 0.1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: const Color(0xFF0F766E).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              appGlyph(Icons.add_home_work_outlined),
              color: const Color(0xFF0F766E),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: name.isEmpty
                ? Text(
                    isAr ? 'إضافة إعلان' : 'Add listing',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAr ? 'أُنشئ الإعلان بواسطة:' : 'Listing created by:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ListingMediaCard extends StatelessWidget {
  final bool isAr;
  final List<_PickedImage> images;
  final bool saving;
  final bool picking;
  final bool uploadingVideo;
  final bool hasVideo;
  final bool showCoverHeroPicker;
  final bool coverHeroIsVideo;
  final ValueChanged<bool> onCoverHeroIsVideoChanged;
  final VoidCallback onPickImages;
  final VoidCallback onPickVideo;
  final VoidCallback onClearVideo;
  final void Function(int i) onRemoveImage;
  final void Function(int from, int to) onMoveImage;

  const _ListingMediaCard({
    required this.isAr,
    required this.images,
    required this.saving,
    required this.picking,
    required this.uploadingVideo,
    required this.hasVideo,
    required this.showCoverHeroPicker,
    required this.coverHeroIsVideo,
    required this.onCoverHeroIsVideoChanged,
    required this.onPickImages,
    required this.onPickVideo,
    required this.onClearVideo,
    required this.onRemoveImage,
    required this.onMoveImage,
  });

  bool get _busy => saving || picking || uploadingVideo;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF0F766E).withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            blurRadius: 12,
            offset: const Offset(0, 4),
            color: const Color(0xFF0F766E).withValues(alpha: 0.08),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.collections_outlined, color: Color(0xFF0F766E)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAr ? 'ابدأ بالوسائط' : 'Start with media',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isAr
                          ? 'أضف صورة واحدة على الأقل أو فيديو، ثم أكمل بقية الحقول أدناه.'
                          : 'Add at least one image or a video, then fill the rest of the form below.',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, c) {
              final narrow = c.maxWidth < 520;
              final imgBtn = FilledButton.icon(
                onPressed: _busy ? null : onPickImages,
                icon: picking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: AppLogoLoading(compact: true, size: 16),
                      )
                    : const Icon(Icons.add_photo_alternate_outlined),
                label: Text(isAr ? 'إضافة صور' : 'Add images'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                ),
              );
              final vidBtn = OutlinedButton.icon(
                onPressed: (_busy || uploadingVideo) ? null : onPickVideo,
                icon: uploadingVideo
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: AppLogoLoading(compact: true, size: 16),
                      )
                    : const Icon(Icons.video_library_outlined),
                label: Text(isAr ? 'إضافة فيديو' : 'Add video'),
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    imgBtn,
                    const SizedBox(height: 8),
                    vidBtn,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: imgBtn),
                  const SizedBox(width: 10),
                  Expanded(child: vidBtn),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          if (hasVideo || uploadingVideo)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.play_circle_outline,
                    color: cs.primary,
                    size: 28,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      uploadingVideo
                          ? (isAr ? 'جارٍ رفع الفيديو…' : 'Uploading video…')
                          : (isAr
                              ? 'تم إرفاق فيديو للإعلان (فيديو واحد كحد أقصى).'
                              : 'A listing video is attached (max one).'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  if (hasVideo && !_busy)
                    TextButton(
                      onPressed: onClearVideo,
                      child: Text(isAr ? 'إزالة' : 'Remove'),
                    ),
                ],
              ),
            ),
          if (hasVideo || uploadingVideo) const SizedBox(height: 12),
          if (images.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: cs.outlineVariant.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.image_outlined, color: cs.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isAr
                          ? 'لا توجد صور بعد — يمكنك الاعتماد على الفيديو فقط أو إضافة صور.'
                          : 'No images yet — you can use video only or add photos.',
                      style:
                          TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                    ),
                  ),
                ],
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(images.length, (i) {
                  return _ImageThumb(
                    bytes: images[i].bytes,
                    index: i,
                    total: images.length,
                    isAr: isAr,
                    onRemove: _busy ? null : () => onRemoveImage(i),
                    onMoveLeft:
                        _busy || i == 0 ? null : () => onMoveImage(i, i - 1),
                    onMoveRight: _busy || i == images.length - 1
                        ? null
                        : () => onMoveImage(i, i + 1),
                  );
                }),
              ),
            ),
          if (images.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              isAr
                  ? 'الصورة الأولى في القائمة هي غلاف الإعلان (ما لم تختر الفيديو كغلاف عند وجوده).'
                  : 'The first image is the cover (unless you choose video as cover when both exist).',
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
            ),
          ],
          if (showCoverHeroPicker) ...[
            const SizedBox(height: 14),
            Text(
              isAr ? 'ما يظهر أولاً في المعرض' : 'Gallery lead',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: true,
                  label: Text(isAr ? 'فيديو' : 'Video'),
                  icon: const Icon(Icons.play_circle_outline, size: 18),
                ),
                ButtonSegment<bool>(
                  value: false,
                  label: Text(isAr ? 'صورة' : 'Image'),
                  icon: const Icon(Icons.image_outlined, size: 18),
                ),
              ],
              selected: <bool>{coverHeroIsVideo},
              onSelectionChanged: (Set<bool> next) {
                if (_busy || next.isEmpty) return;
                onCoverHeroIsVideoChanged(next.first);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _ImageThumb extends StatelessWidget {
  final Uint8List bytes;
  final int index;
  final int total;
  final bool isAr;
  final VoidCallback? onRemove;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;

  const _ImageThumb({
    required this.bytes,
    required this.index,
    required this.total,
    required this.isAr,
    this.onRemove,
    this.onMoveLeft,
    this.onMoveRight,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      width: 140,
      margin: const EdgeInsets.only(right: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Image.memory(bytes, fit: BoxFit.cover),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    index == 0 ? (isAr ? 'غلاف' : 'Cover') : '${index + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: isAr ? 'يسار' : 'Left',
                onPressed: onMoveLeft,
                icon: const Icon(Icons.chevron_left),
                iconSize: 20,
              ),
              IconButton(
                tooltip: isAr ? 'حذف' : 'Remove',
                onPressed: onRemove,
                icon: Icon(Icons.delete_outline, color: cs.error),
                iconSize: 20,
              ),
              IconButton(
                tooltip: isAr ? 'يمين' : 'Right',
                onPressed: onMoveRight,
                icon: const Icon(Icons.chevron_right),
                iconSize: 20,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CoordsCard extends StatelessWidget {
  final bool isAr;
  final bool saving;
  final bool enabled;
  final TextEditingController latController;
  final TextEditingController lngController;
  final double? lat;
  final double? lng;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPick;
  final ValueChanged<String> onLatChanged;
  final ValueChanged<String> onLngChanged;
  final GlobalKey<FormState>? formKey;

  const _CoordsCard({
    required this.isAr,
    required this.saving,
    required this.enabled,
    required this.latController,
    required this.lngController,
    required this.lat,
    required this.lng,
    required this.onToggle,
    required this.onPick,
    required this.onLatChanged,
    required this.onLngChanged,
    this.formKey,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final has = lat != null && lng != null;

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isAr ? 'الموقع من الخريطة' : 'Map location',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Switch(value: enabled, onChanged: saving ? null : onToggle),
          ],
        ),
        if (enabled) ...[
          const SizedBox(height: 4),
          Text(
            isAr
                ? 'بعد النقطة: تُملأ المنطقة والمدينة في الخطوة التالية (قابلة للتعديل).'
                : 'After the point: region/city fill in the next step (editable).',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: cs.onSurfaceVariant,
              height: 1.25,
            ),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: (!enabled || saving) ? null : onPick,
            icon: const Icon(Icons.map_outlined),
            label: Text(
              has
                  ? (isAr ? 'تعديل النقطة على الخريطة' : 'Adjust map point')
                  : (isAr ? 'اختر نقطة على الخريطة' : 'Pick on map'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
            ),
          ),
        ),
        if (enabled) ...[
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final narrow = c.maxWidth < 560;

              final latField = AqarTextFormField(
                controller: latController,
                enabled: !saving,
                onChanged: onLatChanged,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: isAr ? 'N (°)' : 'N (°)',
                ),
                validator: (v) {
                  if (!enabled) return null;
                  final s =
                      _AddPropertyPageState.normalizeNumbers(v ?? '').trim();
                  if (s.isEmpty) {
                    return isAr ? 'مطلوب' : 'Required';
                  }
                  if (double.tryParse(s) == null) {
                    return isAr ? 'رقم غير صحيح' : 'Invalid number';
                  }
                  return null;
                },
              );

              final lngField = AqarTextFormField(
                controller: lngController,
                enabled: !saving,
                onChanged: onLngChanged,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: isAr ? 'E (°)' : 'E (°)',
                ),
                validator: (v) {
                  if (!enabled) return null;
                  final s =
                      _AddPropertyPageState.normalizeNumbers(v ?? '').trim();
                  if (s.isEmpty) {
                    return isAr ? 'مطلوب' : 'Required';
                  }
                  if (double.tryParse(s) == null) {
                    return isAr ? 'رقم غير صحيح' : 'Invalid number';
                  }
                  return null;
                },
              );

              if (narrow) {
                return Column(
                  children: [
                    latField,
                    const SizedBox(height: 10),
                    lngField,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: latField),
                  const SizedBox(width: 10),
                  Expanded(child: lngField),
                ],
              );
            },
          ),
        ],
      ],
    );

    return Container(
      decoration: FieldGroupTheme.boxDecoration(context),
      padding: const EdgeInsets.all(16),
      child: formKey != null
          ? Form(
              key: formKey,
              child: column,
            )
          : column,
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String text;
  final bool isAr;

  const _ErrorBox({
    required this.text,
    required this.isAr,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.errorContainer.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.error.withValues(alpha: 0.3)),
      ),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: cs.error),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: cs.onErrorContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreparedListingMedia {
  const _PreparedListingMedia({
    required this.imagePaths,
    required this.imageHashes,
    this.videoPath,
  });

  final List<String> imagePaths;
  final List<String> imageHashes;
  final String? videoPath;

  bool get hasRealMedia =>
      imagePaths.isNotEmpty || (videoPath ?? '').trim().isNotEmpty;

  Map<String, dynamic> get integrity => ListingMediaSeal.integrityPayload(
        imageHashes: imageHashes,
        videoPath: videoPath,
      );
}

class _PickedImage {
  final String name;
  final Uint8List bytes;

  const _PickedImage({
    required this.name,
    required this.bytes,
  });
}

// =======================
// Form Card - النموذج الرئيسي
// =======================

/// إقرار قانوني + صفة المعلن الفعلية (من نوع الحساب) قبل الموافقة على الشروط.
class _DealPublishExtrasCard extends StatelessWidget {
  final bool isAr;
  final bool saving;
  final bool noLegalObstacles;
  final ValueChanged<bool> onNoLegalObstaclesChanged;
  final String advertiserRoleLabel;

  const _DealPublishExtrasCard({
    required this.isAr,
    required this.saving,
    required this.noLegalObstacles,
    required this.onNoLegalObstaclesChanged,
    required this.advertiserRoleLabel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: FieldGroupTheme.boxDecoration(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isAr ? 'تأكيدات قبل النشر' : 'Confirmations before publish',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          CheckboxListTile(
            value: noLegalObstacles,
            onChanged:
                saving ? null : (v) => onNoLegalObstaclesChanged(v == true),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              isAr
                  ? 'أقر بأن العقار خالٍ مما يمنع التصرف أو الانتفاع به'
                  : 'I confirm nothing prevents disposal or use of the property',
              style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isAr ? 'صفة مقدم الإعلان' : 'Advertiser capacity',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          InputDecorator(
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
            ),
            child: Row(
              children: [
                Icon(Icons.badge_outlined, color: cs.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    advertiserRoleLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _yesNoTrailingRow({
  required String label,
  required String yes,
  required String no,
  required bool value,
  required bool enabled,
  required ValueChanged<bool> onChanged,
}) {
  return Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      const SizedBox(width: 8),
      StableSelectChip(
        label: yes,
        selected: value,
        enabled: enabled,
        onSelected: (_) => onChanged(true),
      ),
      const SizedBox(width: 8),
      StableSelectChip(
        label: no,
        selected: !value,
        enabled: enabled,
        onSelected: (_) => onChanged(false),
      ),
    ],
  );
}

class _FormCard extends StatelessWidget {
  final bool isAr;
  final GlobalKey<FormState> formKey;
  final bool saving;
  final AddPropertyFormSlice slice;
  final int wizardPaneKind;
  final bool marketingSimplifiedForm;
  final String primaryPurposeGroup;
  final ValueChanged<String> onPrimaryPurposeGroupChanged;
  final String? subPurposeCode;
  final ValueChanged<String?> onSubPurposeCodeChanged;
  final bool? propertyHasObligations;
  final ValueChanged<bool?> onPropertyHasObligationsChanged;
  final TextEditingController obligationsDetail;
  final bool autoFillTitle;

  static void _noopPurposeGroup(String _) {}
  static void _noopSubPurpose(String? _) {}
  static void _noopObligations(bool? _) {}

  final bool locationsLoading;
  final TextEditingController regionController;
  final TextEditingController governorateController;
  final TextEditingController cityController;
  final TextEditingController locationController;
  final TextEditingController addressLineController;
  final TextEditingController nationalAddressCode;
  final TextEditingController postalCode;
  final VoidCallback onPickNationalAddress;
  final bool parcelBoundariesEnabled;
  final ValueChanged<bool> onParcelBoundariesEnabledChanged;
  final bool nationalAddressEnabled;
  final ValueChanged<bool> onNationalAddressEnabledChanged;

  final bool regionManual;
  final bool governorateManual;
  final bool cityManual;
  final bool districtManual;
  final String? selectedDistrict;
  final List<String> districtOptions;
  final Future<void> Function(String?) onDistrictSelected;
  final ValueChanged<bool> onDistrictManualChanged;
  final String? selectedRegion;
  final String? selectedGovernorate;
  final String? selectedCity;
  final List<String> regionOptions;
  final List<String> governorateOptions;
  final List<String> cityOptions;
  final Future<void> Function(String?) onRegionSelected;
  final Future<void> Function(String?) onGovernorateSelected;
  final Future<void> Function(String?) onCitySelected;
  final ValueChanged<bool> onRegionManualChanged;
  final ValueChanged<bool> onGovernorateManualChanged;
  final ValueChanged<bool> onCityManualChanged;

  final TextEditingController boundaryNorth;
  final TextEditingController boundarySouth;
  final TextEditingController boundaryEast;
  final TextEditingController boundaryWest;

  final String type;
  final String purpose;
  final List<Map<String, String>> purposeTypes;
  final ValueChanged<String> onTypeChanged;
  final ValueChanged<String> onPurposeChanged;
  final Widget? rentSchedule;
  final TextEditingController title;
  final TextEditingController desc;
  final TextEditingController area;
  final TextEditingController price;
  final ListingAreaUnit areaUnit;
  final ValueChanged<ListingAreaUnit> onAreaUnitChanged;
  final double? computedPricePerSqm;

  // ----- فوترة: ضريبة 5% + عمولة تسويق -----
  final bool? priceIncludesVat;
  final ValueChanged<bool?> onPriceIncludesVatChanged;
  final String commissionKind; // none | percent | fixed
  final ValueChanged<String> onCommissionKindChanged;
  final TextEditingController commissionFixedCtrl;
  final ListingInvoiceModel liveInvoice;

  final String currency;
  final bool negotiable;
  final ValueChanged<String> onCurrencyChanged;
  final ValueChanged<bool> onNegotiableChanged;

  final bool isAuction;
  final TextEditingController currentBid;
  final ValueChanged<bool> onAuctionChanged;

  final int? bedrooms;
  final int? bathrooms;
  final int? parkingSpots;
  final bool furnished;
  final int? yearBuilt;
  final int? floor;
  final int? totalFloors;

  final ValueChanged<int?> onBedroomsChanged;
  final ValueChanged<int?> onBathroomsChanged;
  final ValueChanged<int?> onParkingChanged;
  final ValueChanged<bool> onFurnishedChanged;
  final ValueChanged<int?> onYearBuiltChanged;
  final ValueChanged<int?> onFloorChanged;
  final ValueChanged<int?> onTotalFloorsChanged;

  final Map<String, bool> amenities;
  final void Function(String, bool) onAmenityToggle;

  final bool requiresDeed;
  final TextEditingController deedNumber;
  final TextEditingController deedIssuer;
  final DateTime? deedDate;
  final String? deedDuplicateWarning;
  final String? deedLookupNote;
  final String? classificationFieldError;
  final VoidCallback onPickDeedDate;
  final VoidCallback onClearDeedDate;
  final TextEditingController buildingNumber;
  final TextEditingController virtualTourUrl;
  final DateTime? availabilityDate;
  final VoidCallback onPickAvailability;
  final VoidCallback onClearAvailability;

  final int? livingRooms;
  final int? kitchens;
  final bool hasElevator;
  final bool independentEntrance;
  final bool hasCentralAc;
  final bool hasSplitAc;
  final ValueChanged<int?> onLivingRoomsChanged;
  final ValueChanged<int?> onKitchensChanged;
  final ValueChanged<bool> onHasElevatorChanged;
  final ValueChanged<bool> onIndependentEntranceChanged;
  final ValueChanged<bool> onHasCentralAcChanged;
  final ValueChanged<bool> onHasSplitAcChanged;

  final int? majlisCount;
  final int? annexCount;
  final bool hasGarden;
  final bool hasPool;
  final bool hasCourtyard;
  final bool carEntrance;
  final bool internalStair;
  final bool separateApartment;
  final bool hasDriverRoom;
  final bool hasMaidRoom;
  final bool hasStorageRoom;
  final ValueChanged<int?> onMajlisCountChanged;
  final ValueChanged<int?> onAnnexCountChanged;
  final ValueChanged<bool> onHasGardenChanged;
  final ValueChanged<bool> onHasPoolChanged;
  final ValueChanged<bool> onHasCourtyardChanged;
  final ValueChanged<bool> onCarEntranceChanged;
  final ValueChanged<bool> onInternalStairChanged;
  final ValueChanged<bool> onSeparateApartmentChanged;
  final ValueChanged<bool> onHasDriverRoomChanged;
  final ValueChanged<bool> onHasMaidRoomChanged;
  final ValueChanged<bool> onHasStorageRoomChanged;

  final int? floorsCount;
  final int? unitsCount;
  final double? plotArea;
  final bool hasLoadingDock;
  final bool hasCrane;
  final String? projectType;
  final ValueChanged<int?> onFloorsCountChanged;
  final ValueChanged<int?> onUnitsCountChanged;
  final ValueChanged<double?> onPlotAreaChanged;
  final ValueChanged<bool> onHasLoadingDockChanged;
  final ValueChanged<bool> onHasCraneChanged;
  final ValueChanged<String?> onProjectTypeChanged;

  final String? landUse;
  final String? facade;
  final int? streetCount;
  final TextEditingController streetWidth1;
  final TextEditingController streetWidth2;
  final TextEditingController streetWidth3;
  final TextEditingController streetWidth4;
  final bool isCornerLand;
  final TextEditingController planNumber;
  final TextEditingController parcelNumber;
  final ValueChanged<String?> onLandUseChanged;
  final ValueChanged<String?> onFacadeChanged;
  final ValueChanged<int?> onStreetCountChanged;
  final ValueChanged<bool> onIsCornerLandChanged;

  // إضافة الخصائص الجديدة للتصنيف
  final bool isLand;
  final bool isProject;
  final bool isWarehouse;
  final bool isBuilding;
  final bool showResidentialBedBath;
  final bool showParkingYearRow;
  final bool showFurnishedRow;
  final bool showFloorFieldsRow;

  /// سعر محدد مقابل «على السوم» (أسلوب Deal).
  final bool priceOnSum;
  final ValueChanged<bool>? onPriceOnSumChanged;
  final bool acceptsMortgageFinance;
  final ValueChanged<bool>? onAcceptsMortgageFinanceChanged;
  final String? propertyAgeBucket;
  final ValueChanged<String?>? onPropertyAgeBucketChanged;
  final VoidCallback? onSuggestSmartTitle;

  /// اختيار سريع للمدن (الرياض / جدة / مكة) — يُمرَّر فقط لشريحة الموقع.
  const _FormCard({
    required this.isAr,
    required this.formKey,
    required this.saving,
    required this.slice,
    this.wizardPaneKind = 1,
    this.marketingSimplifiedForm = false,
    this.primaryPurposeGroup = 'sale',
    this.onPrimaryPurposeGroupChanged = _noopPurposeGroup,
    this.subPurposeCode,
    this.onSubPurposeCodeChanged = _noopSubPurpose,
    this.propertyHasObligations,
    this.onPropertyHasObligationsChanged = _noopObligations,
    required this.obligationsDetail,
    this.autoFillTitle = false,
    required this.locationsLoading,
    required this.regionController,
    required this.governorateController,
    required this.cityController,
    required this.locationController,
    required this.addressLineController,
    required this.nationalAddressCode,
    required this.postalCode,
    required this.onPickNationalAddress,
    required this.parcelBoundariesEnabled,
    required this.onParcelBoundariesEnabledChanged,
    required this.nationalAddressEnabled,
    required this.onNationalAddressEnabledChanged,
    required this.regionManual,
    required this.governorateManual,
    required this.cityManual,
    required this.districtManual,
    required this.selectedDistrict,
    required this.districtOptions,
    required this.onDistrictSelected,
    required this.onDistrictManualChanged,
    required this.selectedRegion,
    required this.selectedGovernorate,
    required this.selectedCity,
    required this.regionOptions,
    required this.governorateOptions,
    required this.cityOptions,
    required this.onRegionSelected,
    required this.onGovernorateSelected,
    required this.onCitySelected,
    required this.onRegionManualChanged,
    required this.onGovernorateManualChanged,
    required this.onCityManualChanged,
    required this.boundaryNorth,
    required this.boundarySouth,
    required this.boundaryEast,
    required this.boundaryWest,
    required this.type,
    required this.purpose,
    required this.purposeTypes,
    required this.onTypeChanged,
    required this.onPurposeChanged,
    this.rentSchedule,
    required this.title,
    required this.desc,
    required this.area,
    required this.price,
    required this.areaUnit,
    required this.onAreaUnitChanged,
    required this.computedPricePerSqm,
    required this.priceIncludesVat,
    required this.onPriceIncludesVatChanged,
    required this.commissionKind,
    required this.onCommissionKindChanged,
    required this.commissionFixedCtrl,
    required this.liveInvoice,
    required this.currency,
    required this.negotiable,
    required this.onCurrencyChanged,
    required this.onNegotiableChanged,
    required this.isAuction,
    required this.currentBid,
    required this.onAuctionChanged,
    required this.bedrooms,
    required this.bathrooms,
    required this.parkingSpots,
    required this.furnished,
    required this.yearBuilt,
    required this.floor,
    required this.totalFloors,
    required this.onBedroomsChanged,
    required this.onBathroomsChanged,
    required this.onParkingChanged,
    required this.onFurnishedChanged,
    required this.onYearBuiltChanged,
    required this.onFloorChanged,
    required this.onTotalFloorsChanged,
    required this.amenities,
    required this.onAmenityToggle,
    required this.requiresDeed,
    required this.deedNumber,
    required this.deedIssuer,
    required this.deedDate,
    this.deedDuplicateWarning,
    this.deedLookupNote,
    this.classificationFieldError,
    required this.onPickDeedDate,
    required this.onClearDeedDate,
    required this.buildingNumber,
    required this.virtualTourUrl,
    required this.availabilityDate,
    required this.onPickAvailability,
    required this.onClearAvailability,
    required this.livingRooms,
    required this.kitchens,
    required this.hasElevator,
    required this.independentEntrance,
    required this.hasCentralAc,
    required this.hasSplitAc,
    required this.onLivingRoomsChanged,
    required this.onKitchensChanged,
    required this.onHasElevatorChanged,
    required this.onIndependentEntranceChanged,
    required this.onHasCentralAcChanged,
    required this.onHasSplitAcChanged,
    required this.majlisCount,
    required this.annexCount,
    required this.hasGarden,
    required this.hasPool,
    required this.hasCourtyard,
    required this.carEntrance,
    required this.internalStair,
    required this.separateApartment,
    required this.hasDriverRoom,
    required this.hasMaidRoom,
    required this.hasStorageRoom,
    required this.onMajlisCountChanged,
    required this.onAnnexCountChanged,
    required this.onHasGardenChanged,
    required this.onHasPoolChanged,
    required this.onHasCourtyardChanged,
    required this.onCarEntranceChanged,
    required this.onInternalStairChanged,
    required this.onSeparateApartmentChanged,
    required this.onHasDriverRoomChanged,
    required this.onHasMaidRoomChanged,
    required this.onHasStorageRoomChanged,
    required this.floorsCount,
    required this.unitsCount,
    required this.plotArea,
    required this.hasLoadingDock,
    required this.hasCrane,
    required this.projectType,
    required this.onFloorsCountChanged,
    required this.onUnitsCountChanged,
    required this.onPlotAreaChanged,
    required this.onHasLoadingDockChanged,
    required this.onHasCraneChanged,
    required this.onProjectTypeChanged,
    required this.landUse,
    required this.facade,
    required this.streetCount,
    required this.streetWidth1,
    required this.streetWidth2,
    required this.streetWidth3,
    required this.streetWidth4,
    required this.isCornerLand,
    required this.planNumber,
    required this.parcelNumber,
    required this.onLandUseChanged,
    required this.onFacadeChanged,
    required this.onStreetCountChanged,
    required this.onIsCornerLandChanged,
    required this.isLand,
    required this.isProject,
    required this.isWarehouse,
    required this.isBuilding,
    required this.showResidentialBedBath,
    required this.showParkingYearRow,
    required this.showFurnishedRow,
    required this.showFloorFieldsRow,
    this.priceOnSum = false,
    this.onPriceOnSumChanged,
    this.acceptsMortgageFinance = false,
    this.onAcceptsMortgageFinanceChanged,
    this.propertyAgeBucket,
    this.onPropertyAgeBucketChanged,
    this.onSuggestSmartTitle,
  });

  String _label(Map<String, String> item) =>
      isAr ? (item['ar'] ?? '') : (item['en'] ?? '');

  List<DropdownMenuItem<String>> _menuFromOptions(List<String> items) {
    return items
        .map((e) => DropdownMenuItem<String>(
              value: e,
              child: Text(e),
            ))
        .toList();
  }

  List<DropdownMenuItem<int>> _intItems(int from, int to) {
    return List.generate(
      to - from + 1,
      (i) => from + i,
    )
        .map((e) => DropdownMenuItem<int>(
              value: e,
              child: Text('$e'),
            ))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
        );

    const kLocSearch = 6;

    final regionDropdownItems = _menuFromOptions(regionOptions);

    final governorateDropdownItems = _menuFromOptions(governorateOptions);

    final cityDropdownItems = _menuFromOptions(cityOptions);

    final districtDropdownItems = _menuFromOptions(districtOptions);

    const kDistrictSearch = 15;

    return Container(
      decoration: FieldGroupTheme.boxDecoration(context),
      padding: const EdgeInsets.all(16),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              slice == AddPropertyFormSlice.pricing && wizardPaneKind == 4
                  ? (isAr ? 'طريقة التسعير' : 'Pricing method')
                  : _formSliceTitle(slice, isAr),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              slice == AddPropertyFormSlice.pricing && wizardPaneKind == 4
                  ? (isAr
                      ? 'ضريبة القيمة المضافة وعمولة التسويق والعملة.'
                      : 'VAT, marketing commission, and currency.')
                  : _formSliceHint(slice, isAr),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: cs.primary,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 14),
            if (slice == AddPropertyFormSlice.classification) ...[
              Text(
                isAr ? 'الغرض' : 'Purpose',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                    value: 'sale',
                    label: Text(isAr ? 'بيع' : 'Sale'),
                  ),
                  ButtonSegment(
                    value: 'rent',
                    label: Text(isAr ? 'إيجار' : 'Rent'),
                  ),
                ],
                selected: {
                  primaryPurposeGroup == 'rent' ? 'rent' : 'sale',
                },
                onSelectionChanged: saving
                    ? null
                    : (s) => onPrimaryPurposeGroupChanged(s.first),
              ),
              if (primaryPurposeGroup == 'rent' && rentSchedule != null)
                rentSchedule!,
              const SizedBox(height: 14),
              PropertyTypeHierarchyPicker(
                value: type,
                isAr: isAr,
                saving: saving,
                onChanged: onTypeChanged,
              ),
              const SizedBox(height: 12),
              Text(
                isAr ? 'هل على العقار التزامات؟' : 'Property obligations?',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  StableSelectChip(
                    label: isAr ? 'نعم' : 'Yes',
                    selected: propertyHasObligations == true,
                    enabled: !saving,
                    onSelected: (on) =>
                        onPropertyHasObligationsChanged(on ? true : null),
                  ),
                  StableSelectChip(
                    label: isAr ? 'لا' : 'No',
                    selected: propertyHasObligations == false,
                    enabled: !saving,
                    onSelected: (on) =>
                        onPropertyHasObligationsChanged(on ? false : null),
                  ),
                ],
              ),
              if (propertyHasObligations == true) ...[
                const SizedBox(height: 8),
                AqarTextFormField(
                  controller: obligationsDetail,
                  enabled: !saving,
                  minLines: 2,
                  maxLines: 4,
                  decoration: deco(
                    isAr ? 'تفاصيل الالتزامات' : 'Obligation details',
                  ).copyWith(
                    errorText: (classificationFieldError ?? '')
                            .contains(isAr ? 'التزامات' : 'obligat')
                        ? classificationFieldError
                        : null,
                  ),
                ),
              ],
              if ((classificationFieldError ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  classificationFieldError!.trim(),
                  style: TextStyle(
                    color: cs.error,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              AqarTextFormField(
                controller: title,
                enabled: !saving,
                decoration: deco(
                  isAr
                      ? (autoFillTitle
                          ? 'عنوان الإعلان (يُعبّأ تلقائياً)'
                          : 'عنوان الإعلان')
                      : (autoFillTitle ? 'Title (auto-filled)' : 'Title'),
                ).copyWith(
                  suffixIcon: onSuggestSmartTitle == null
                      ? null
                      : IconButton(
                          tooltip:
                              isAr ? 'اقتراح عنوان ذكي' : 'Suggest smart title',
                          onPressed: saving ? null : onSuggestSmartTitle,
                          icon: const Icon(Icons.auto_awesome_outlined),
                        ),
                ),
                validator: (v) {
                  if ((v ?? '').trim().isEmpty) {
                    return isAr ? 'مطلوب' : 'Required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              AqarTextFormField(
                controller: desc,
                enabled: !saving,
                maxLines: 4,
                decoration:
                    deco(isAr ? 'الوصف (اختياري)' : 'Description (optional)'),
                validator: (_) => null,
              ),
              const SizedBox(height: 12),
            ],
            if (slice == AddPropertyFormSlice.location) ...[
              if (locationsLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(),
                ),

              // 5. المنطقة
              LayoutBuilder(
                builder: (context, c) {
                  final narrow = c.maxWidth < 700;

                  final Widget regionField;
                  if (regionManual) {
                    regionField = AqarTextFormField(
                      controller: regionController,
                      enabled: !saving,
                      decoration: deco(isAr ? 'المنطقة' : 'Region'),
                      validator: (v) {
                        if ((v ?? '').trim().isEmpty) {
                          return isAr ? 'مطلوب' : 'Required';
                        }
                        return null;
                      },
                    );
                  } else if (regionOptions.length > kLocSearch) {
                    regionField = FormField<String>(
                      validator: (_) => regionController.text.trim().isEmpty
                          ? (isAr ? 'مطلوب' : 'Required')
                          : null,
                      builder: (state) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SearchableSelectField(
                              label: isAr ? 'المنطقة' : 'Region',
                              items: regionOptions,
                              selected: selectedRegion,
                              isAr: isAr,
                              enabled: !saving,
                              allowClear: false,
                              onSelected: (v) async {
                                if (v != null) {
                                  await onRegionSelected(v);
                                }
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  state.validate();
                                });
                              },
                              onManualEntry: () {
                                unawaited(
                                    onRegionSelected(_kManualOptionValue));
                              },
                            ),
                            if (state.hasError)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                    top: 6, start: 12),
                                child: Text(
                                  state.errorText!,
                                  style: TextStyle(
                                    color: Theme.of(state.context)
                                        .colorScheme
                                        .error,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  } else {
                    regionField = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: selectedRegion != null &&
                                  regionOptions.contains(selectedRegion)
                              ? selectedRegion
                              : null,
                          items: regionDropdownItems,
                          onChanged: saving
                              ? null
                              : (v) {
                                  if (v != null) {
                                    unawaited(onRegionSelected(v));
                                  }
                                },
                          decoration: deco(isAr ? 'المنطقة' : 'Region'),
                          validator: (_) {
                            if ((regionController.text).trim().isEmpty) {
                              return isAr ? 'مطلوب' : 'Required';
                            }
                            return null;
                          },
                        ),
                        Align(
                          alignment: isAr
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: TextButton(
                            onPressed: saving
                                ? null
                                : () => unawaited(
                                      onRegionSelected(_kManualOptionValue),
                                    ),
                            child: Text(
                              isAr ? 'إدخال يدوي للمنطقة' : 'Manual region',
                            ),
                          ),
                        ),
                      ],
                    );
                  }

                  if (narrow) {
                    return Column(
                      children: [
                        regionField,
                      ],
                    );
                  }

                  return regionField;
                },
              ),
              const SizedBox(height: 12),

              // 6. المحافظة
              LayoutBuilder(
                builder: (context, c) {
                  final narrow = c.maxWidth < 700;

                  final Widget governorateField;
                  if (governorateManual) {
                    governorateField = AqarTextFormField(
                      controller: governorateController,
                      enabled: !saving,
                      decoration: deco(isAr ? 'المحافظة' : 'Governorate'),
                      validator: (v) {
                        if ((v ?? '').trim().isEmpty) {
                          return isAr ? 'مطلوب' : 'Required';
                        }
                        return null;
                      },
                    );
                  } else if (governorateOptions.length > kLocSearch) {
                    governorateField = FormField<String>(
                      validator: (_) =>
                          governorateController.text.trim().isEmpty
                              ? (isAr ? 'مطلوب' : 'Required')
                              : null,
                      builder: (state) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SearchableSelectField(
                              label: isAr ? 'المحافظة' : 'Governorate',
                              items: governorateOptions,
                              selected: selectedGovernorate,
                              isAr: isAr,
                              enabled: !saving,
                              allowClear: false,
                              onSelected: (v) async {
                                if (v != null) {
                                  await onGovernorateSelected(v);
                                }
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  state.validate();
                                });
                              },
                              onManualEntry: () {
                                unawaited(
                                  onGovernorateSelected(_kManualOptionValue),
                                );
                              },
                            ),
                            if (state.hasError)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                    top: 6, start: 12),
                                child: Text(
                                  state.errorText!,
                                  style: TextStyle(
                                    color: Theme.of(state.context)
                                        .colorScheme
                                        .error,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  } else {
                    governorateField = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: selectedGovernorate != null &&
                                  governorateOptions
                                      .contains(selectedGovernorate)
                              ? selectedGovernorate
                              : null,
                          items: governorateDropdownItems,
                          onChanged: saving
                              ? null
                              : (v) {
                                  if (v != null) {
                                    unawaited(onGovernorateSelected(v));
                                  }
                                },
                          decoration: deco(isAr ? 'المحافظة' : 'Governorate'),
                          validator: (_) {
                            if ((governorateController.text).trim().isEmpty) {
                              return isAr ? 'مطلوب' : 'Required';
                            }
                            return null;
                          },
                        ),
                        Align(
                          alignment: isAr
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: TextButton(
                            onPressed: saving
                                ? null
                                : () => unawaited(
                                      onGovernorateSelected(
                                        _kManualOptionValue,
                                      ),
                                    ),
                            child: Text(
                              isAr
                                  ? 'إدخال يدوي للمحافظة'
                                  : 'Manual governorate',
                            ),
                          ),
                        ),
                      ],
                    );
                  }

                  if (narrow) {
                    return Column(
                      children: [
                        governorateField,
                      ],
                    );
                  }

                  return governorateField;
                },
              ),
              const SizedBox(height: 12),

              // 7. المدينة
              LayoutBuilder(
                builder: (context, c) {
                  final narrow = c.maxWidth < 700;

                  final Widget cityField;
                  if (cityManual) {
                    cityField = AqarTextFormField(
                      controller: cityController,
                      enabled: !saving,
                      decoration: deco(isAr ? 'المدينة' : 'City'),
                      validator: (v) {
                        if ((v ?? '').trim().isEmpty) {
                          return isAr ? 'مطلوب' : 'Required';
                        }
                        return null;
                      },
                    );
                  } else if (cityOptions.length > kLocSearch) {
                    cityField = FormField<String>(
                      validator: (_) => cityController.text.trim().isEmpty
                          ? (isAr ? 'مطلوب' : 'Required')
                          : null,
                      builder: (state) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SearchableSelectField(
                              label: isAr ? 'المدينة' : 'City',
                              items: cityOptions,
                              selected: selectedCity,
                              isAr: isAr,
                              enabled: !saving,
                              allowClear: false,
                              onSelected: (v) async {
                                if (v != null) {
                                  await onCitySelected(v);
                                }
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  state.validate();
                                });
                              },
                              onManualEntry: () {
                                unawaited(onCitySelected(_kManualOptionValue));
                              },
                            ),
                            if (state.hasError)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                    top: 6, start: 12),
                                child: Text(
                                  state.errorText!,
                                  style: TextStyle(
                                    color: Theme.of(state.context)
                                        .colorScheme
                                        .error,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  } else {
                    cityField = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: selectedCity != null &&
                                  cityOptions.contains(selectedCity)
                              ? selectedCity
                              : null,
                          items: cityDropdownItems,
                          onChanged: saving
                              ? null
                              : (v) {
                                  if (v != null) {
                                    unawaited(onCitySelected(v));
                                  }
                                },
                          decoration: deco(isAr ? 'المدينة' : 'City'),
                          validator: (_) {
                            if ((cityController.text).trim().isEmpty) {
                              return isAr ? 'مطلوب' : 'Required';
                            }
                            return null;
                          },
                        ),
                        Align(
                          alignment: isAr
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: TextButton(
                            onPressed: saving
                                ? null
                                : () => unawaited(
                                      onCitySelected(_kManualOptionValue),
                                    ),
                            child: Text(
                              isAr ? 'إدخال يدوي للمدينة' : 'Manual city',
                            ),
                          ),
                        ),
                      ],
                    );
                  }

                  if (narrow) {
                    return Column(
                      children: [
                        cityField,
                      ],
                    );
                  }

                  return cityField;
                },
              ),
              const SizedBox(height: 12),

              // 8. الحي
              Text(
                isAr ? 'الحي' : 'District',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              if (districtOptions.isEmpty)
                AqarTextFormField(
                  controller: locationController,
                  enabled: !saving,
                  decoration: deco(
                    isAr
                        ? 'اسم الحي (اختياري — أدخل يدوياً)'
                        : 'District (optional — type manually)',
                  ),
                )
              else if (districtManual)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AqarTextFormField(
                      controller: locationController,
                      enabled: !saving,
                      decoration:
                          deco(isAr ? 'اسم الحي (يدوي)' : 'District (manual)'),
                    ),
                    Align(
                      alignment:
                          isAr ? Alignment.centerRight : Alignment.centerLeft,
                      child: TextButton(
                        onPressed: saving
                            ? null
                            : () => onDistrictManualChanged(false),
                        child: Text(isAr
                            ? 'العودة لقائمة الأحياء'
                            : 'Use district list'),
                      ),
                    ),
                  ],
                )
              else if (districtOptions.length > kDistrictSearch)
                SearchableSelectField(
                  label: isAr ? 'الحي' : 'District',
                  items: districtOptions,
                  selected: selectedDistrict,
                  isAr: isAr,
                  enabled: !saving,
                  allowClear: false,
                  onSelected: (v) async {
                    if (v != null) {
                      await onDistrictSelected(v);
                    }
                  },
                  onManualEntry: () {
                    unawaited(onDistrictSelected(_kManualOptionValue));
                  },
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedDistrict != null &&
                              districtOptions.contains(selectedDistrict)
                          ? selectedDistrict
                          : null,
                      items: districtDropdownItems,
                      onChanged: saving
                          ? null
                          : (v) {
                              if (v != null) {
                                unawaited(onDistrictSelected(v));
                              }
                            },
                      decoration: deco(isAr ? 'الحي' : 'District'),
                    ),
                    Align(
                      alignment:
                          isAr ? Alignment.centerRight : Alignment.centerLeft,
                      child: TextButton(
                        onPressed: saving
                            ? null
                            : () => unawaited(
                                  onDistrictSelected(_kManualOptionValue),
                                ),
                        child: Text(
                          isAr ? 'إدخال يدوي للحي' : 'Manual district entry',
                        ),
                      ),
                    ),
                  ],
                ),
              if (districtOptions.isNotEmpty && !districtManual) ...[
                const SizedBox(height: 6),
                Align(
                  alignment:
                      isAr ? Alignment.centerRight : Alignment.centerLeft,
                  child: TextButton(
                    onPressed:
                        saving ? null : () => onDistrictManualChanged(true),
                    child: Text(isAr
                        ? 'الحي غير موجود في القائمة'
                        : 'District not in list'),
                  ),
                ),
              ],
              const SizedBox(height: 12),

              CheckboxListTile(
                value: parcelBoundariesEnabled,
                onChanged: saving
                    ? null
                    : (enabled) =>
                        onParcelBoundariesEnabledChanged(enabled == true),
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  isAr ? 'حدود القطعة' : 'Parcel boundaries',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  isAr
                      ? 'اختياري؛ فعّل المربع لإدخال الجهات الأربع.'
                      : 'Optional; enable to enter all four sides.',
                ),
              ),
              if (parcelBoundariesEnabled) ...[
                const SizedBox(height: 4),
                Text(
                  isAr
                      ? 'إدخال الجهات الأربع إلزامي عند تفعيل حدود القطعة.'
                      : 'All four sides are required when enabled.',
                  style: TextStyle(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 560;
                    Widget field(TextEditingController ctrl, String lab) {
                      return AqarTextFormField(
                        controller: ctrl,
                        enabled: !saving,
                        decoration: deco(lab),
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? (isAr ? 'مطلوب' : 'Required')
                            : null,
                      );
                    }

                    final north = field(
                      boundaryNorth,
                      isAr ? 'يحدها من الشمال' : 'North boundary',
                    );
                    final south = field(
                      boundarySouth,
                      isAr ? 'يحدها من الجنوب' : 'South boundary',
                    );
                    final east = field(
                      boundaryEast,
                      isAr ? 'يحدها من الشرق' : 'East boundary',
                    );
                    final west = field(
                      boundaryWest,
                      isAr ? 'يحدها من الغرب' : 'West boundary',
                    );

                    if (narrow) {
                      return Column(
                        children: [
                          north,
                          const SizedBox(height: 8),
                          south,
                          const SizedBox(height: 8),
                          east,
                          const SizedBox(height: 8),
                          west,
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: north),
                            const SizedBox(width: 8),
                            Expanded(child: south),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(child: east),
                            const SizedBox(width: 8),
                            Expanded(child: west),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],

              CheckboxListTile(
                value: nationalAddressEnabled,
                onChanged: saving
                    ? null
                    : (enabled) =>
                        onNationalAddressEnabledChanged(enabled == true),
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  isAr ? 'العنوان الوطني' : 'National address',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  isAr
                      ? 'اختياري؛ فعّل المربع لإظهار حقول العنوان الوطني.'
                      : 'Optional; enable to show the national-address fields.',
                ),
              ),
              if (nationalAddressEnabled) ...[
                const SizedBox(height: 8),
                AqarTextFormField(
                  controller: nationalAddressCode,
                  enabled: !saving,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                    TextInputFormatter.withFunction(
                      (oldValue, newValue) =>
                          newValue.copyWith(text: newValue.text.toUpperCase()),
                    ),
                    LengthLimitingTextInputFormatter(8),
                  ],
                  decoration: deco(isAr
                          ? 'العنوان الوطني المختصر'
                          : 'Short national address')
                      .copyWith(
                    suffixIcon: IconButton(
                      tooltip: isAr
                          ? 'اختيار العنوان من الخريطة'
                          : 'Pick an address from the map',
                      onPressed: saving ? null : onPickNationalAddress,
                      icon: const Icon(Icons.map_outlined),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AqarTextFormField(
                  controller: buildingNumber,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: latinDigitsOnlyFormatters(maxLength: 12),
                  decoration: deco(
                    isAr ? 'رقم المبنى' : 'Building number',
                  ),
                ),
                const SizedBox(height: 12),
                AqarTextFormField(
                  controller: postalCode,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: latinDigitsOnlyFormatters(maxLength: 5),
                  decoration: deco(
                    isAr ? 'الرمز البريدي' : 'Postal code',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              AqarTextFormField(
                controller: addressLineController,
                enabled: !saving,
                decoration: deco(
                  isAr ? 'الشارع (اختياري)' : 'Street (optional)',
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (slice == AddPropertyFormSlice.pricing) ...[
              if (wizardPaneKind != 4) ...[
                Text(
                  isAr ? 'بيانات الصك' : 'Deed information',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  requiresDeed
                      ? (isAr
                          ? 'إلزامي للبيع'
                          : 'Required for sale, auction, and investment')
                      : (isAr
                          ? 'اختياري لعقود الإيجار'
                          : 'Optional for rental listings'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                AqarTextFormField(
                  controller: deedNumber,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: latinDigitsOnlyFormatters(maxLength: 32),
                  decoration: deco(isAr ? 'رقم الصك' : 'Deed number').copyWith(
                    suffixIcon: Tooltip(
                      message: AppLocalizations.of(context)
                              ?.deedNumberGovHint ??
                          (isAr
                              ? 'يُفحص الرقم الآن داخل التطبيق. لاحقاً سيُربط بالتحقق الحكومي من بيانات الصك، ويُبلَّغ مكتب إدارة المشروع عند التعارض.'
                              : 'The number is checked in-app during development. Later it will be verified with government deed data, and the project operations desk will be notified on conflicts.'),
                      child: Icon(
                        Icons.verified_user_outlined,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  validator: (v) {
                    if (!requiresDeed) return null;
                    if (_AddPropertyPageState.normalizeDeedNumber(v ?? '')
                        .isEmpty) {
                      return isAr ? 'مطلوب' : 'Required';
                    }
                    return null;
                  },
                ),
                if ((deedDuplicateWarning ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    deedDuplicateWarning!.trim(),
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      fontWeight: FontWeight.w800,
                      color: cs.error,
                    ),
                  ),
                ],
                if ((deedLookupNote ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    deedLookupNote!.trim(),
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                FormField<DateTime>(
                  key: ValueKey(
                    deedDate?.millisecondsSinceEpoch ?? 'deed-date-empty',
                  ),
                  initialValue: deedDate,
                  validator: (_) {
                    if (!requiresDeed) return null;
                    if (deedDate == null) {
                      return isAr ? 'مطلوب' : 'Required';
                    }
                    return null;
                  },
                  builder: (field) {
                    return InkWell(
                      onTap: saving ? null : onPickDeedDate,
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration:
                            deco(isAr ? 'تاريخ الصك' : 'Deed date').copyWith(
                          errorText: field.errorText,
                          hintText: isAr ? 'اختر التاريخ' : 'Select date',
                          suffixIcon: deedDate != null && !saving
                              ? IconButton(
                                  tooltip: isAr ? 'مسح' : 'Clear',
                                  onPressed: onClearDeedDate,
                                  icon: const Icon(Icons.clear),
                                )
                              : Icon(
                                  Icons.calendar_today_outlined,
                                  color: cs.onSurfaceVariant,
                                ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: deedDate == null
                              ? Text(
                                  isAr ? 'اختر التاريخ' : 'Select date',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurfaceVariant,
                                  ),
                                )
                              : DeedCivilHijriDateText(
                                  date: DateTime(
                                    deedDate!.year,
                                    deedDate!.month,
                                    deedDate!.day,
                                  ),
                                  isAr: isAr,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: saving
                                        ? cs.onSurfaceVariant
                                        : cs.onSurface,
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                AqarTextFormField(
                  controller: deedIssuer,
                  enabled: !saving,
                  decoration:
                      deco(isAr ? 'الجهة المصدرة للصك' : 'Issuing authority'),
                  validator: (v) {
                    if (!requiresDeed) return null;
                    if ((v ?? '').trim().isEmpty) {
                      return isAr ? 'مطلوب' : 'Required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                // 10. المساحة والسعر
                LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 700;

                    final unitField = DropdownButtonFormField<ListingAreaUnit>(
                      initialValue: areaUnit,
                      items: [
                        DropdownMenuItem(
                          value: ListingAreaUnit.m2,
                          child: Text(isAr ? 'م²' : 'm²'),
                        ),
                        DropdownMenuItem(
                          value: ListingAreaUnit.cm2,
                          child: Text(isAr ? 'سم²' : 'cm²'),
                        ),
                      ],
                      onChanged: saving
                          ? null
                          : (v) {
                              if (v != null) onAreaUnitChanged(v);
                            },
                      decoration: deco(isAr ? 'وحدة المساحة' : 'Area unit'),
                    );

                    final areaField = AqarTextFormField(
                      controller: area,
                      enabled: !saving,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: latinDecimalNumberFormatters(),
                      decoration: deco(isAr ? 'المساحة' : 'Area'),
                      validator: (v) {
                        final s =
                            _AddPropertyPageState.normalizeNumbers(v ?? '')
                                .trim();
                        if (s.isEmpty) return isAr ? 'مطلوب' : 'Required';
                        if (double.tryParse(s) == null) {
                          return isAr ? 'رقم غير صحيح' : 'Invalid number';
                        }
                        return null;
                      },
                    );

                    final priceField = BudgetTextField(
                      controller: price,
                      enabled: !saving && !priceOnSum,
                      isAr: isAr,
                      alignOpposite: !narrow,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: latinDecimalNumberFormatters(),
                      label: priceOnSum
                          ? (isAr ? 'السعر (على السوم)' : 'Price (on sum)')
                          : (isAr ? 'السعر الإجمالي' : 'Total price'),
                      validator: (v) {
                        if (priceOnSum) return null;
                        final s =
                            _AddPropertyPageState.normalizeNumbers(v ?? '')
                                .trim();
                        if (s.isEmpty) return isAr ? 'مطلوب' : 'Required';
                        if (double.tryParse(s) == null) {
                          return isAr ? 'رقم غير صحيح' : 'Invalid number';
                        }
                        return null;
                      },
                    );

                    final ppm = computedPricePerSqm;
                    final ppmTextStyle = TextStyle(
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    );
                    final ppmField = InputDecorator(
                      decoration: deco(
                        isAr ? 'سعر المتر (م²)' : 'Price per m²',
                      ),
                      child: ppm == null
                          ? Text('—', style: ppmTextStyle)
                          : AppMoneyLine(
                              amount: ppm,
                              currencyCode: currency,
                              isAr: isAr,
                              style: ppmTextStyle,
                            ),
                    );

                    final stackedHeader = narrow
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              areaField,
                              const SizedBox(height: 12),
                              unitField,
                              const SizedBox(height: 12),
                              priceField,
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 2, child: areaField),
                              const SizedBox(width: 10),
                              Expanded(child: unitField),
                              const SizedBox(width: 10),
                              Expanded(flex: 2, child: priceField),
                            ],
                          );

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        stackedHeader,
                        const SizedBox(height: 12),
                        ppmField,
                      ],
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    isAr
                        ? 'سعر المتر = السعر الإجمالي ÷ المساحة (بالم²).'
                        : 'Price/m² = total price ÷ area (m²).',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              if (wizardPaneKind != 3) ...[
                Text(
                  isAr ? 'طريقة التسعير' : 'Pricing mode',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                AbsorbPointer(
                  absorbing: saving || onPriceOnSumChanged == null,
                  child: SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(isAr ? 'سعر محدد' : 'Fixed price'),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(isAr ? 'على السوم' : 'On sum'),
                      ),
                    ],
                    selected: {priceOnSum},
                    onSelectionChanged: (s) =>
                        onPriceOnSumChanged?.call(s.first),
                  ),
                ),
                const SizedBox(height: 12),
                _VatInclusionQuestion(
                  isAr: isAr,
                  saving: saving,
                  value: priceIncludesVat,
                  onChanged: onPriceIncludesVatChanged,
                ),
                const SizedBox(height: 10),
                _CommissionKindQuestion(
                  isAr: isAr,
                  saving: saving,
                  value: commissionKind,
                  onChanged: onCommissionKindChanged,
                  fixedAmountCtrl: commissionFixedCtrl,
                  currencyCode: currency,
                ),
                if (price.text.trim().isNotEmpty && priceIncludesVat != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: ListingPricingBreakdown(
                      invoice: liveInvoice,
                      isAr: isAr,
                      title: isAr
                          ? 'معاينة الفاتورة (حسب اختيارك)'
                          : 'Live invoice preview',
                    ),
                  ),
                const SizedBox(height: 12),
                if (!purpose.toLowerCase().contains('rent')) ...[
                  _yesNoTrailingRow(
                    label: isAr
                        ? 'يقبل التمويل العقاري'
                        : 'Accepts mortgage finance',
                    yes: isAr ? 'نعم' : 'Yes',
                    no: isAr ? 'لا' : 'No',
                    value: acceptsMortgageFinance,
                    enabled: !saving,
                    onChanged: (v) => onAcceptsMortgageFinanceChanged?.call(v),
                  ),
                  const SizedBox(height: 8),
                ],
                _yesNoTrailingRow(
                  label: isAr ? 'قابل للتفاوض' : 'Negotiable',
                  yes: isAr ? 'نعم' : 'Yes',
                  no: isAr ? 'لا' : 'No',
                  value: negotiable,
                  enabled: !saving,
                  onChanged: onNegotiableChanged,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: currency,
                  items: [
                    DropdownMenuItem(
                      value: 'SAR',
                      child: isAr
                          ? AqarCurrencyMark(
                              isAr: true,
                              size: 14,
                              color: Theme.of(context).colorScheme.onSurface,
                            )
                          : const Text('SAR'),
                    ),
                    const DropdownMenuItem(value: 'AED', child: Text('AED')),
                    const DropdownMenuItem(value: 'USD', child: Text('USD')),
                  ],
                  onChanged: saving
                      ? null
                      : (v) {
                          if (v != null) onCurrencyChanged(v);
                        },
                  decoration: deco(isAr ? 'العملة' : 'Currency'),
                ),
                const SizedBox(height: 12),
                const SizedBox(height: 12),
              ],
            ],
            if (slice == AddPropertyFormSlice.details) ...[
              // 13. غرف النوم ودورات المياه — إدخال ذكي (أرقام + قائمة).
              if (showResidentialBedBath && !isWarehouse) ...[
                LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 700;
                    final bedroomsField = SmartCountField(
                      label: isAr ? 'غرف النوم' : 'Bedrooms',
                      value: bedrooms,
                      onChanged: saving ? (_) {} : onBedroomsChanged,
                      isAr: isAr,
                      enabled: !saving,
                      min: 0,
                      maxPreset: 12,
                    );
                    final bathroomsField = SmartCountField(
                      label: isAr ? 'دورات المياه' : 'Bathrooms',
                      value: bathrooms,
                      onChanged: saving ? (_) {} : onBathroomsChanged,
                      isAr: isAr,
                      enabled: !saving,
                      min: 0,
                      maxPreset: 12,
                    );
                    if (narrow) {
                      return Column(
                        children: [
                          bedroomsField,
                          const SizedBox(height: 10),
                          bathroomsField,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: bedroomsField),
                        const SizedBox(width: 10),
                        Expanded(child: bathroomsField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],

              // 14. مواقف السيارات وسنة البناء (سنة البناء إجبارية حتى السنة الحالية).
              if (showParkingYearRow) ...[
                LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 700;

                    final parkingField = SmartCountField(
                      label: isAr ? 'مواقف السيارات' : 'Parking spots',
                      value: parkingSpots,
                      onChanged: saving ? (_) {} : onParkingChanged,
                      isAr: isAr,
                      enabled: !saving,
                      min: 0,
                      maxPreset: 12,
                    );

                    final yearField = YearBuiltPickerField(
                      value: yearBuilt,
                      onChanged: onYearBuiltChanged,
                      enabled: !saving,
                      isAr: isAr,
                      minYear: 1950,
                      maxYear: DateTime.now().year,
                      requiredField: true,
                    );

                    if (narrow) {
                      return Column(
                        children: [
                          parkingField,
                          const SizedBox(height: 10),
                          yearField,
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: parkingField),
                        const SizedBox(width: 10),
                        Expanded(child: yearField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],

              if (showFurnishedRow && !isWarehouse) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    StableSelectChip(
                      label: isAr ? 'مفروش' : 'Furnished',
                      selected: furnished,
                      enabled: !saving,
                      onSelected: (on) => onFurnishedChanged(on),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              // 16. الطوابق — الوحدة: رقم الطابق؛ المبنى: العدد الكلي فقط (بدون تكرار).
              if (showFloorFieldsRow) ...[
                LayoutBuilder(
                  builder: (context, c) {
                    final narrow = c.maxWidth < 700;
                    final showUnitFloor =
                        PropertyTypeCatalog.showsUnitFloorFieldEffective(type);
                    final showTotal =
                        PropertyTypeCatalog.showsTotalFloorsFieldEffective(
                            type);

                    final floorField = SmartCountField(
                      label: isAr ? 'الطابق' : 'Floor',
                      value: floor,
                      onChanged: saving ? (_) {} : onFloorChanged,
                      isAr: isAr,
                      enabled: !saving,
                      min: 0,
                      maxPreset: 50,
                      allowClear: true,
                    );

                    final totalFloorsField = SmartCountField(
                      label: isAr ? 'عدد الطوابق الكلي' : 'Total floors',
                      value: totalFloors,
                      onChanged: saving ? (_) {} : onTotalFloorsChanged,
                      isAr: isAr,
                      enabled: !saving,
                      min: 1,
                      maxPreset: 50,
                      allowClear: true,
                    );

                    final fields = <Widget>[
                      if (showUnitFloor) floorField,
                      if (showTotal) totalFloorsField,
                    ];
                    if (fields.isEmpty) return const SizedBox.shrink();
                    if (narrow || fields.length == 1) {
                      return Column(
                        children: [
                          for (var i = 0; i < fields.length; i++) ...[
                            if (i > 0) const SizedBox(height: 10),
                            fields[i],
                          ],
                        ],
                      );
                    }

                    return Row(
                      children: [
                        for (var i = 0; i < fields.length; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(child: fields[i]),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],

              // 17. المرافق
              Text(
                isAr ? 'المرافق' : 'Amenities',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),

              Text(
                isAr
                    ? 'خيارات مناسبة لـ ${PropertyTypeCatalog.label(type, true)}'
                    : 'Options for ${PropertyTypeCatalog.label(type, false)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              AmenityEqualSelectGrid(
                typeCode: type,
                values: amenities,
                isAr: isAr,
                enabled: !saving,
                onToggle: onAmenityToggle,
              ),
              const SizedBox(height: 12),

              // 19. تاريخ التوفر
              Row(
                children: [
                  Expanded(
                    child: Text(
                      availabilityDate == null
                          ? (isAr
                              ? 'تاريخ التوفر: غير محدد'
                              : 'Availability date: not set')
                          : (isAr
                              ? 'تاريخ التوفر: ${DateHelper.fmtCivilDate(availabilityDate!, isAr: true)}'
                              : 'Availability date: ${DateHelper.fmtCivilDate(availabilityDate!, isAr: false)}'),
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: saving ? null : onPickAvailability,
                    child: Text(isAr ? 'اختيار' : 'Pick'),
                  ),
                  if (availabilityDate != null)
                    TextButton(
                      onPressed: saving ? null : onClearAvailability,
                      child: Text(isAr ? 'مسح' : 'Clear'),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                isAr
                    ? 'اليوم أو مضى: متاح للمسوقين بعد الموافقة. مستقبلي: يُفضّل عرضه بعد ذلك التاريخ.'
                    : 'Past/today: available to marketers after approval. Future: prefer showing after that date.',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// السؤال الأول: «هل الإجمالي شامل ضريبة القيمة المضافة 5%؟»
class _VatInclusionQuestion extends StatelessWidget {
  final bool isAr;
  final bool saving;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  const _VatInclusionQuestion({
    required this.isAr,
    required this.saving,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final missing = value == null;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: missing
            ? cs.errorContainer.withValues(alpha: 0.18)
            : cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: missing
              ? cs.error.withValues(alpha: 0.45)
              : cs.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isAr
                      ? 'هل المبلغ الذي أدخلته صافٍ أم شامل الضريبة؟'
                      : 'Is the amount you entered net, or tax-inclusive?',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StableSelectChip(
                label: isAr ? 'شامل الضريبة' : 'Tax included',
                exclusive: true,
                showLeadingCheck: false,
                selected: value == true,
                enabled: !saving,
                onSelected: (_) => onChanged(value == true ? null : true),
              ),
              StableSelectChip(
                label: isAr ? 'صافٍ بدون ضريبة' : 'Net, no tax',
                exclusive: true,
                showLeadingCheck: false,
                selected: value == false,
                enabled: !saving,
                onSelected: (_) => onChanged(value == false ? null : false),
              ),
            ],
          ),
          if (missing)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                isAr
                    ? 'الإجابة مطلوبة قبل النشر لضمان وضوح الفاتورة.'
                    : 'Answer required before publishing for invoice clarity.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: cs.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// السؤال الثاني: «هل إجمالي السعر يحوي عمولة التسويق 2.5% أم مبلغ مقطوع؟»
class _CommissionKindQuestion extends StatelessWidget {
  final bool isAr;
  final bool saving;
  final String value; // none | percent | fixed
  final ValueChanged<String> onChanged;
  final TextEditingController fixedAmountCtrl;
  final String currencyCode;

  const _CommissionKindQuestion({
    required this.isAr,
    required this.saving,
    required this.value,
    required this.onChanged,
    required this.fixedAmountCtrl,
    required this.currencyCode,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(appGlyph(Icons.percent), size: 18, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isAr
                      ? 'هل إجمالي السعر يحوي عمولة التسويق العقاري؟'
                      : 'Does the total include marketing commission?',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StableSelectChip(
                label: isAr ? 'من المسوقين' : 'From marketers',
                exclusive: true,
                showLeadingCheck: false,
                selected: value == 'none',
                enabled: !saving,
                onSelected: (_) => onChanged(value == 'none' ? '' : 'none'),
              ),
              StableSelectChip(
                label: isAr ? 'عمولة 2.5%' : '2.5% commission',
                exclusive: true,
                showLeadingCheck: false,
                selected: value == 'percent',
                enabled: !saving,
                onSelected: (_) =>
                    onChanged(value == 'percent' ? '' : 'percent'),
              ),
              StableSelectChip(
                label: isAr ? 'مبلغ مقطوع' : 'Fixed amount',
                exclusive: true,
                showLeadingCheck: false,
                selected: value == 'fixed',
                enabled: !saving,
                onSelected: (_) => onChanged(value == 'fixed' ? '' : 'fixed'),
              ),
            ],
          ),
          if (value == 'fixed') ...[
            const SizedBox(height: 8),
            AqarTextFormField(
              controller: fixedAmountCtrl,
              enabled: !saving,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: latinDecimalNumberFormatters(),
              decoration: InputDecoration(
                labelText: isAr
                    ? 'مبلغ العمولة المقطوع${currencyCode.trim().toUpperCase() == 'SAR' ? '' : ' ($currencyCode)'}'
                    : 'Fixed commission amount${currencyCode.trim().toUpperCase() == 'SAR' ? '' : ' ($currencyCode)'}',
                suffixIcon: currencyCode.trim().toUpperCase() == 'SAR'
                    ? AqarCurrencyMark(
                        isAr: isAr,
                        size: 16,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      )
                    : null,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              validator: (v) {
                if (value != 'fixed') return null;
                final s =
                    _AddPropertyPageState.normalizeNumbers(v ?? '').trim();
                if (s.isEmpty) return isAr ? 'مطلوب' : 'Required';
                final n = double.tryParse(s);
                if (n == null || n <= 0) {
                  return isAr
                      ? 'أدخل مبلغاً موجباً'
                      : 'Enter a positive amount';
                }
                return null;
              },
            ),
          ],
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              isAr
                  ? '«من المسوقين» يُبقي السعر صافياً حتى يسجّل المسوق عمولته في عرضه. 2.5٪ أو المبلغ المقطوع يدخلان في الإجمالي حسب اختيارك. ضريبة خدمة الوساطة 15٪ إن كان المسوق مسجلاً، ولا تُضاف على ثمن العقار.'
                  : '“From marketers” keeps the price net until a marketer enters a commission. 2.5% or a fixed amount joins the total only if you choose it. Brokerage-service VAT is 15% when the marketer is registered, and is not added to the property price.',
              style: TextStyle(
                fontSize: 11,
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
