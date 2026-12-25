// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get opsDeskTeamEdit => 'إدارة الصلاحيات';

  @override
  String get opsDeskTeamSave => 'حفظ الصلاحيات';

  @override
  String get opsDeskTeamHint =>
      'اختر صلاحية واحدة أو أكثر. يحتفظ الإيقاف بالاختيارات.';

  @override
  String get opsDeskTeamConfirmRevoke =>
      'هل تريد إزالة كل الصلاحيات وإيقاف وصول هذا الموظف؟';

  @override
  String get opsDeskTeamFailure =>
      'تعذّر تأكيد الصلاحيات. حدّث قائمة الفريق ثم حاول مجددًا.';

  @override
  String get opsSubTitle => 'إدارة الاشتراكات';

  @override
  String get opsSubUser => 'معرّف المستخدم، اتركه فارغًا لعرض أحدث الاشتراكات';

  @override
  String get opsSubInvalidUser => 'أدخل معرّف مستخدم صالحًا';

  @override
  String get opsSubStop => 'طلب إيقاف الاشتراك';

  @override
  String get opsSubRestore => 'طلب إعادة التفعيل';

  @override
  String get opsSubReason => 'السبب، من 4 إلى 300 حرف';

  @override
  String get opsSubApprove => 'اعتماد';

  @override
  String get opsSubReject => 'رفض';

  @override
  String get opsSubPending => 'بانتظار اعتماد موظف آخر';

  @override
  String get opsSubSubmitted => 'تم إرسال الطلب';

  @override
  String get opsSubRecorded => 'تم تسجيل القرار';

  @override
  String get opsSubFailed =>
      'تعذّر إتمام الإجراء. حدّث البيانات وتحقّق من صلاحياتك.';

  @override
  String get opsSubEmpty => 'لا توجد اشتراكات مطابقة';

  @override
  String get opsSubConfirm => 'تأكيد';

  @override
  String get opsSubClose => 'إغلاق';

  @override
  String get opsSubTerms =>
      'يؤدي إيقاف الاشتراك إلى إلغاء التجديد التلقائي. عند إعادة التفعيل يستمر الاشتراك للمدة المتبقية فقط. يتطلب الطلب اعتماد موظف آخر.';

  @override
  String get opsSubEnd => 'تاريخ الانتهاء';

  @override
  String get opsSubPendingStop => 'طلب إيقاف الاشتراك قيد المراجعة';

  @override
  String get opsSubPendingRestore => 'طلب إعادة التفعيل قيد المراجعة';

  @override
  String get opsDeskDevPaymentTitle => 'الدفع التجريبي';

  @override
  String get opsDeskDevPaymentHint =>
      'يتطلب التشغيل تفعيل بيئة الاختبار على الخادم. إخفاء البطاقات لا يحذفها.';

  @override
  String get developmentPaymentDisabled =>
      'الدفع التجريبي متوقف أو تعذّر التحقق من إعداداته.';

  @override
  String get opsDeskDevPaymentEnable => 'السماح بالدفع التجريبي';

  @override
  String get opsDeskDevPaymentCards => 'إظهار البطاقات التجريبية';

  @override
  String get opsDeskDevPaymentError =>
      'تعذّر تأكيد الإعدادات. حدّثها قبل المحاولة مجددًا.';

  @override
  String get appTitle => 'تطبيق موثوق لاين العقاري';

  @override
  String get welcomeTitle => 'مرحباً بك';

  @override
  String get welcomeTrustedAqar => 'مرحبا بكم في تطبيق موثوق لاين العقاري';

  @override
  String get signInToContinue => 'سجّل الدخول للمتابعة';

  @override
  String get userSignIn => 'تسجيل الدخول';

  @override
  String get allFieldsRequired => 'يرجى تعبئة جميع الحقول';

  @override
  String get usernameMustBe10Digits => 'اسم المستخدم يجب أن يكون 10 أرقام';

  @override
  String get passwordTooShort => 'كلمة المرور قصيرة جداً';

  @override
  String get invalidCredentials => 'بيانات الدخول غير صحيحة';

  @override
  String get rememberMe => 'ذكرني';

  @override
  String get quickLogin => 'دخول سريع';

  @override
  String get quickLoginSubtitle =>
      'افتح القفل برمز الجهاز أو البصمة أو الوجه إن فعّلت ذلك من الإعدادات.';

  @override
  String get forgotUsernameOrPassword => 'نسيت بيانات الدخول';

  @override
  String get theme => 'المظهر';

  @override
  String get themeLight => 'فاتح';

  @override
  String get themeDark => 'داكن';

  @override
  String get themeSystem => 'حسب النظام';

  @override
  String get language => 'اللغة';

  @override
  String get languageArabic => 'العربية';

  @override
  String get languageEnglish => 'English';

  @override
  String get settings => 'الإعدادات';

  @override
  String get settingsAppearanceLanguageSection => 'المظهر واللغة';

  @override
  String get settingsAppearanceHubSubtitle =>
      'اللغة والمظهر الداكن ولون التمييز — من مكان واحد.';

  @override
  String get settingsHapticsTitle => 'الاهتزاز';

  @override
  String get settingsHapticsSubtitle =>
      'اهتزاز خفيف عند التفاعل مع بعض العناصر (الجوال فقط).';

  @override
  String get settingsDarkModeSubtitle =>
      'تُحفظ مع هذا الحساب على الجهاز. لا تُنسَخ لحساب آخر بعد الخروج.';

  @override
  String get settingsThemeModeSubtitle =>
      'يتبع مظهر الجهاز (نهاري/ليلي)، بما في ذلك الوضع التلقائي حسب الوقت أو السطوع.';

  @override
  String get photographerCaptureWithCamera => 'التقاط بالكاميرا';

  @override
  String get photographerPickFromGallery => 'اختيار من المعرض';

  @override
  String get settingsInAppNotificationSoundTitle => 'صوت تنبيه الإشعارات';

  @override
  String get settingsInAppNotificationSoundSubtitle =>
      'صوت التنبيهات داخل التطبيق ولرسائل البيانات في الخلفية. قد تتحكم إعدادات النظام وقنوات الإشعارات بالأصوات الأخرى.';

  @override
  String get settingsChatMessageSoundTitle => 'صوت رسائل المحادثة';

  @override
  String get settingsChatMessageSoundSubtitle =>
      'صوت الرسائل داخل التطبيق ولرسائل البيانات في الخلفية. قد تتحكم إعدادات النظام بأصوات الإشعارات التلقائية.';

  @override
  String get legalTermsCoachTitle => 'الشروط والأحكام';

  @override
  String get legalTermsCoachBody =>
      'اطّلع على الشروط والأحكام عبر الرابط، ثم أشّر على مربع الإقرار للمتابعة. لن تظهر هذه الرسالة مرة أخرى بعد التأكيد.';

  @override
  String get legalTermsCoachOk => 'تم الإطلاع والمتابعة';

  @override
  String get fieldGroupCredentialsTitle => 'بيانات الدخول';

  @override
  String get fieldGroupCredentialsSubtitle => 'رقمك المميز وكلمة المرور';

  @override
  String get fieldGroupOtpTitle => 'رمز التحقق';

  @override
  String get fieldGroupOtpSubtitle => 'أدخل الأرقام المرسلة إليك';

  @override
  String get fieldGroupGateTitle => 'كيف تريد المتابعة؟';

  @override
  String get fieldGroupVerificationFalTitle => 'رخصة الوساطة وبيانات التواصل';

  @override
  String get fieldGroupVerificationFalSubtitle =>
      'التحقق من فال وتفاصيل الوسيط لهذا الطلب.';

  @override
  String get fieldGroupVerificationOrgTitle => 'المنشأة والسجل التجاري';

  @override
  String get fieldGroupVerificationOrgSubtitle =>
      'اسم المكتب والسجل التجاري الموحّد عند الحاجة.';

  @override
  String get fieldGroupVerificationOptionalLicenseTitle => 'مرجع الترخيص';

  @override
  String get fieldGroupVerificationOptionalLicenseSubtitle =>
      'إن وُجد رقم ترخيص أدخله هنا.';

  @override
  String get fieldGroupVerificationMoreTitle => 'الفريق والملاحظات';

  @override
  String get fieldGroupVerificationMoreSubtitle =>
      'رمز انضمام فريق (اختياري) ورسالة للمراجعين.';

  @override
  String get fieldGroupVerificationDocumentsTitle => 'المستندات';

  @override
  String get fieldGroupVerificationDocumentsSubtitle =>
      'ارفع ملفات PDF أو صور للتحقق.';

  @override
  String get fieldGroupFalRenewalTitle => 'تجديد الرخصة';

  @override
  String get fieldGroupFalRenewalSubtitle => 'أدخل رقم فال للتحقق عبر الهيئة.';

  @override
  String get fieldGroupListingRequestTitle => 'طلب تسويق عقار';

  @override
  String get fieldGroupListingRequestSubtitle =>
      'عنوان العقار والمدينة وإحداثيات الخريطة.';

  @override
  String get fieldGroupListingRequestSubmit => 'إرسال الطلب';

  @override
  String get listingRequestFieldTitleLabel => 'عنوان العقار';

  @override
  String get listingRequestFieldCityLabel => 'المدينة';

  @override
  String get listingRequestFieldLatLabel => 'خط العرض';

  @override
  String get listingRequestFieldLngLabel => 'خط الطول';

  @override
  String get mapPickerHuaweiNoGmsBanner =>
      'قد لا تُحمّل خرائط Google على بعض أجهزة هواوي/هونر بدون خدمات Google. استخدم البحث أو اعتماد الإحداثيات يدوياً.';

  @override
  String get mapPickerMapLoadStalledBanner =>
      'الخريطة بطيئة أو لم تكتمل. استخدم البحث بالمدينة، أو أدخل خطي الطول/العرض، أو افتح خرائط Google خارج التطبيق.';

  @override
  String get mapPickerOpenExternalMaps => 'فتح في تطبيق الخرائط';

  @override
  String get welcomeDashboardBannerTitle => 'مرحباً بك في موثوق لاين العقارية';

  @override
  String get welcomeDashboardBannerBody =>
      'تصفّح العقارات من الرئيسية، وإعلاناتك من «صفحتي»، والإعدادات من الأعلى. يمكنك إيقاف صوت التنبيهات من الإعدادات.';

  @override
  String get welcomeDashboardBannerButton => 'حسناً';

  @override
  String get usernameHint10Digits => 'الرقم المميز (10 أرقام)';

  @override
  String get loginUsernameFieldHelper => 'أدخل رقم الهوية / الإقامة 10 أرقام';

  @override
  String get loginIdentifierFieldLabel => 'اسم المستخدم';

  @override
  String get loginPasswordFieldLabel => 'أدخل كلمة المرور';

  @override
  String get loginPasswordFieldShortLabel => 'كلمة المرور';

  @override
  String get passwordHint => 'كلمة المرور';

  @override
  String get passwordArabicKeyboardHint =>
      'يُفضّل إدخال كلمة المرور بالإنجليزية أو الأرقام. غيّر لغة لوحة المفاتيح إن لزم.';

  @override
  String get rightPanelTitle => 'بوابتك للعقار الموثّق';

  @override
  String get rightPanelSubtitle =>
      'تحقّق من الرخص، تواصل بأمان، وتابع العروض في تجربة واحدة متماسكة مع هوية موثوق.';

  @override
  String get noEnabledAds => 'لا توجد إعلانات مفعلة حالياً';

  @override
  String get accountLockedTitle => 'تم قفل الحساب';

  @override
  String get accountLockedBody =>
      'تم قفل الحساب بسبب محاولات دخول متعددة. استخدم الاستعادة.';

  @override
  String get recover => 'استعادة';

  @override
  String get verifyTitle => 'التحقق';

  @override
  String get otpTitle => 'التحقق';

  @override
  String get verifySubtitle => 'أدخل رمز التحقق';

  @override
  String get confirm => 'تأكيد';

  @override
  String get clear => 'مسح';

  @override
  String get securityAlert => 'تنبيه أمني';

  @override
  String get verifyTimeout => 'انتهت مدة التحقق';

  @override
  String get invalidCode => 'رمز التحقق غير صحيح';

  @override
  String get accountLocked => 'تم قفل الحساب';

  @override
  String get notificationDefaultTitle => 'إشعار';

  @override
  String get listingStagesTitle => 'مراحل الإعلان';

  @override
  String get marketingStagesTitle => 'مراحل التسويق';

  @override
  String get marketingStepInvite => 'دعوة';

  @override
  String get marketingStepOffer => 'عرض';

  @override
  String get marketingStepContract => 'عقد';

  @override
  String get marketingStepPermit => 'تصريح';

  @override
  String get marketingStepPublish => 'نشر';

  @override
  String ownerOfferRejectionReason(Object reason) {
    return 'سبب إعادة/رفض العرض: $reason';
  }

  @override
  String get notificationsTitle => 'الإشعارات';

  @override
  String get noNewNotifications => 'لا توجد إشعارات جديدة';

  @override
  String get closeLabel => 'إغلاق';

  @override
  String get retryLabel => 'إعادة المحاولة';

  @override
  String get offlineNoInternetTitle => 'لا يوجد اتصال بالإنترنت';

  @override
  String get offlineNoInternetBody =>
      'لن يبدأ التطبيق بدون إنترنت. فعّل الإنترنت ثم أعد المحاولة.';

  @override
  String get loginRequiredDialogTitle => 'تسجيل الدخول';

  @override
  String get loginRequiredDialogMessage =>
      'يجب تسجيل الدخول للوصول إلى هذه الميزة. هل تريد تسجيل الدخول الآن؟';

  @override
  String get laterLabel => 'لاحقاً';

  @override
  String get loginToManageListingsBody => 'سجّل الدخول لإدارة إعلاناتك';

  @override
  String get preparingMarketingTabsTitle => 'جارٍ تجهيز تبويبات التسويق';

  @override
  String get preparingListingsTabsTitle => 'جارٍ تجهيز تبويبات الإعلانات';

  @override
  String get ifContinuesTapRetry => 'إذا استمر ذلك، اضغط إعادة المحاولة.';

  @override
  String get myAdsOwnerTabWaitingMediator => '🤝 بانتظار المسوّقين';

  @override
  String get myAdsOwnerTabAwaitContract => '✅ الموافقة والتصريح';

  @override
  String get myAdsOwnerTabPublishedHome => '🏡 منشور في الرئيسية';

  @override
  String get myAdsEmptyWaitingMediator => 'لا توجد إعلانات بانتظار مسوّقين';

  @override
  String get myAdsEmptyAwaitContract =>
      'لا توجد طلبات في مرحلة الموافقة والتصريح';

  @override
  String get myAdsEmptyPublishedHome => 'لا توجد إعلانات منشورة';

  @override
  String get marketerTabInvites => '🏢 السوق العقاري';

  @override
  String get marketerTabAwaitingOwner => '✅ إصدار التصريح';

  @override
  String get marketerTabMyOffers => '💼 عروضي';

  @override
  String get marketerTabContracts => '📄 العقود';

  @override
  String get marketerTabPermits => '✅ التصاريح';

  @override
  String get marketerTabPublished => '🚀 المنشور';

  @override
  String get marketerEmptyInvites => 'لا طلبات تسويق ظاهرة في السوق حالياً';

  @override
  String get marketerBtnPropertyListingDetails => 'تفاصيل الإعلان العقاري';

  @override
  String get ownerBtnRealEstateOffers => 'عروض المسوقين';

  @override
  String get ownerHubTabWaitingMarketers => 'بانتظار المسوقين';

  @override
  String get ownerHubTabAwaitingApproval => 'بانتظار موافقة المالك';

  @override
  String get ownerBtnApprove => 'موافق';

  @override
  String get ownerBtnReject => 'غير موافق';

  @override
  String get ownerDeclineReasonLabel => 'سبب الرفض';

  @override
  String get ownerDeclineReasonHint => 'يظهر هذا السبب للمسوّق بعد الرفض.';

  @override
  String get ownerDeclineReasonRequired => 'أدخل سبب الرفض ليظهر للمسوّق.';

  @override
  String get ownerOfferDetailsTitle => 'تفاصيل عرض المسوّق';

  @override
  String get ownerOfferNoExtraDetails =>
      'لم يُضف المسوّق تفاصيل إضافية في العرض.';

  @override
  String get marketerBtnSendOffer => 'إرسال عرض';

  @override
  String get marketerBtnSubmitOffer => 'تقديم عرض';

  @override
  String get marketerBtnTrack => 'تتبع';

  @override
  String get marketerBtnIssuePermit => 'إصدار تصريح';

  @override
  String get marketerEmptyOffers => 'لا توجد عروض';

  @override
  String get marketerEmptyContracts =>
      'لا توجد طلبات في مرحلة الموافقة والتصريح';

  @override
  String get marketerEmptyPermits => 'لا توجد تصاريح';

  @override
  String get marketerEmptyPublished => 'لا توجد إعلانات منشورة';

  @override
  String get listingsControlHubTitle => 'لوحة إدارة الإعلانات';

  @override
  String get marketerFullScenarioGuideTooltip =>
      'المسار الكامل: دعوة → قرار المالك → عقد → تصريح REGA → نشر — والإشعارات';

  @override
  String get marketerFullScenarioSheetTitle => 'مسار التسويق الاحترافي';

  @override
  String get marketerFullScenarioOpenInbox => 'فتح صندوق الإشعارات';

  @override
  String get marketerFullScenarioUnderstood => 'حسناً';

  @override
  String get ownerFullScenarioGuideTooltip =>
      'مسار المعلن: العروض → العقد → تصريح REGA → نشر — والإشعارات';

  @override
  String get ownerFullScenarioSheetTitle => 'مسار إعلانك في التسويق';

  @override
  String get scenarioOpenRequestStatusButton => 'فتح حالة الطلب';

  @override
  String get workflowGuideDialogButton => 'شرح المسار الكامل';

  @override
  String get workflowGuideSheetIntro =>
      'اتبع الخطوات المرقّمة. الإشعارات تربطك بكل مرحلة حتى لا يفوتك شيء.';

  @override
  String get listingRequestStatusWorkflowTooltip =>
      'فتح دليل المسار خطوة بخطوة لهذا الطلب';

  @override
  String get workflowGuideHubSubtitle =>
      'تلميح: اضغط أيقونة المسار بجانب العنوان لعرض الخطوات كاملة واختصارات الإشعارات.';

  @override
  String get navHome => 'الرئيسية';

  @override
  String get navMyAds => 'صفحتي';

  @override
  String get navFavorites => 'المفضلة';

  @override
  String get navAdd => 'إضافة إعلان';

  @override
  String get navMyDesk => 'إدارتي';

  @override
  String get navMyDeskPipelineBadgeTooltip =>
      'إدارتي: لوحة الإحصاءات والفريق وإدارة العمل حسب نوع الحساب.';

  @override
  String get navCart => 'صفقاتي';

  @override
  String get navReservations => 'العقارات المحجوزة';

  @override
  String get navChat => 'الدردشة';

  @override
  String get navMySubmissions => 'طلباتي/إعلاناتي';

  @override
  String get navSupport => 'الدعم الفني';

  @override
  String get communicationHubTitle => 'الإشعارات والمحادثات';

  @override
  String get communicationHubNotificationsTab => 'الإشعارات';

  @override
  String get communicationHubChatsTab => 'المحادثات';

  @override
  String get communicationHubCampaignsTab => 'إعلانات وإشعارات';

  @override
  String get openChatInboxButton => 'فتح صندوق المحادثات';

  @override
  String get communicationHubChatsHint =>
      'جميع أنواع المحادثة (عقار، حجز، طلب سوق، دعم…) تُدار من صندوق المحادثات.';

  @override
  String get supportHubTechnicalTab => 'الدعم الفني';

  @override
  String get supportHubAdminTab => 'شكوى داخل التطبيق';

  @override
  String get supportHubTicketsTab => 'التذاكر';

  @override
  String get supportHubComplaintTab => 'تذكرة جديدة';

  @override
  String get supportHubNeedLogin => 'سجّل الدخول لعرض الدعم الفني';

  @override
  String get settingsSupportMovedHint =>
      'الدعم الفني من الشريط السفلي أو من هنا. زر X يعيدك إلى الشاشة التي جئت منها دون الخروج من حسابك.';

  @override
  String get supportCenterTitle => 'مركز الدعم الفني';

  @override
  String get supportCenterIntro =>
      'فريق الدعم يساعدك في استخدام التطبيق، الحساب، الإعلانات، الطلبات، المدفوعات، والاشتراكات. صفّ ما حدث بوضوح، وأرفق لقطة شاشة إن وُجدت حتى نصل إلى الحل أسرع.';

  @override
  String get supportEmailLabel => 'البريد الإلكتروني';

  @override
  String get supportPhoneLabel => 'الهاتف';

  @override
  String get supportCopyTooltip => 'نسخ';

  @override
  String get supportWhatsAppTooltip => 'مراسلة واتساب';

  @override
  String get supportEmailCopied =>
      'نُسخ البريد — يمكنك لصقه في تطبيق البريد إن لم يُفتح تلقائياً.';

  @override
  String get supportPhoneCopied => 'نُسخ رقم الدعم.';

  @override
  String get supportHoursLabel => 'ساعات الاستجابة';

  @override
  String get supportHoursValue => 'أيام العمل — 9 ص إلى 5 م (توقيت السعودية)';

  @override
  String get supportComplaintFormTitle => 'تقديم شكوى / اقتراح';

  @override
  String get supportComplaintFormHint =>
      'اختر النوع، اكتب الموضوع والتفاصيل، وأرفق صورة أو ملفاً إن لزم. لن تُغلق هذه الشاشة عند اختيار النوع.';

  @override
  String get supportAttachmentsLabel => 'المرفقات';

  @override
  String get supportAttachmentsHint =>
      'اختياري. من الجهاز أو المعرض أو الكاميرا حسب جهازك.';

  @override
  String get supportAttachFile => 'من الملفات';

  @override
  String get supportAttachGallery => 'من المعرض';

  @override
  String get supportAttachCamera => 'الكاميرا';

  @override
  String get supportAttachRemove => 'إزالة';

  @override
  String get supportAttachFailed => 'تعذّر إرفاق الملف.';

  @override
  String get supportSubmitterNameLabel => 'الاسم';

  @override
  String get supportSubmitterPhoneLabel => 'الجوال';

  @override
  String get supportTicketRefLabel => 'مرجع التذكرة';

  @override
  String get supportTicketConversationSection => 'المحادثة';

  @override
  String get supportTicketWelcomeRow => 'ترحيب الدعم';

  @override
  String get supportTicketMessageAt => 'الوقت';

  @override
  String get supportTicketMessageFrom => 'من';

  @override
  String get supportTicketMessageBody => 'النص';

  @override
  String get supportTicketReplyBy => 'من ردّ';

  @override
  String get supportTicketReplyAt => 'وقت الرد';

  @override
  String get supportTicketReceivedBy => 'استلمها';

  @override
  String get supportTicketReceivedAt => 'وقت الاستلام';

  @override
  String get supportTicketEscalateRemaining => 'يتاح التصعيد بعد';

  @override
  String get supportTicketEscalateAvailableAt => 'يتاح التصعيد في';

  @override
  String get supportTicketCopySnapshot => 'نسخ ملخص التذكرة';

  @override
  String get supportTicketCopied => 'نُسخ ملخص التذكرة.';

  @override
  String get supportTicketOpenAttachment => 'فتح المرفق';

  @override
  String get supportTicketDownloadAttachment => 'تنزيل';

  @override
  String get supportTicketNoConversation => 'لا توجد رسائل بعد.';

  @override
  String get supportTicketInternalHidden =>
      'مسودة داخلية للدعم — لا تظهر للمستخدم.';

  @override
  String supportSlaCountdownHours(int hours, int minutes) {
    return '$hours س و $minutes د';
  }

  @override
  String get supportComplaintKindLabel => 'النوع';

  @override
  String get supportComplaintKindComplaint => 'شكوى';

  @override
  String get supportComplaintKindSuggestion => 'اقتراح';

  @override
  String get supportComplaintSubjectLabel => 'الموضوع';

  @override
  String get supportComplaintDetailsLabel => 'التفاصيل';

  @override
  String get supportComplaintSubjectHint => 'موضوع واضح في سطر أو أكثر';

  @override
  String get supportComplaintDetailsHint => 'اشرح المشكلة أو الاقتراح بالتفصيل';

  @override
  String get supportComplaintChannelLabel => 'طريقة التواصل';

  @override
  String get supportComplaintChannelWhatsApp => 'واتساب';

  @override
  String get supportComplaintChannelInApp => 'داخل التطبيق';

  @override
  String get supportComplaintWhatsAppHint =>
      'يُحفظ الطلب في النظام ويُفتح واتساب مع أرقام الدعم — اضغط «إرسال» في كل محادثة.';

  @override
  String get supportComplaintSendWhatsApp => 'إرسال عبر واتساب';

  @override
  String get supportComplaintSendInApp => 'إرسال داخل التطبيق';

  @override
  String get supportComplaintSubmitFailed => 'تعذّر إرسال الطلب — حاول لاحقاً.';

  @override
  String get supportComplaintSubmitOk =>
      'تم إرسال طلبك — تابعه من تبويب التذاكر.';

  @override
  String get supportTicketSubmittedAt => 'رُفع في';

  @override
  String get supportTicketStatusLabel => 'الحالة';

  @override
  String get supportTicketStatusOpen => 'مفتوح';

  @override
  String get supportTicketStatusOpenUnresolved => 'مفتوح — لم يُحل';

  @override
  String get supportTicketStatusResolved => 'تم الحل';

  @override
  String get supportTicketStatusEscalated => 'مُصعَّد';

  @override
  String get supportTicketEmpty =>
      'لا توجد تذاكر بعد. قدّم شكوى أو اقتراحاً من تبويب شكوى داخل التطبيق.';

  @override
  String get supportTicketReceiptSection => 'التذكرة المرفوعة';

  @override
  String get supportTicketReplySection => 'رد الدعم';

  @override
  String get supportTicketReplyEmpty =>
      'لم يرد الدعم بعد. تأكيد الاستلام ليس رداً من الإدارة.';

  @override
  String get supportTicketAckSection => 'تأكيد الاستلام';

  @override
  String get supportTicketEscalationSection => 'التصعيد';

  @override
  String get supportTicketEscalateCta => 'تصعيد';

  @override
  String get supportTicketResolvedCta => 'تم الحل';

  @override
  String get supportTicketUnresolvedCta => 'الحل لم يتم';

  @override
  String get supportTicketEscalateHint =>
      'يظهر التصعيد بعد 72 ساعة إذا لم تستلم الإدارة التذكرة.';

  @override
  String get supportTicketEscalateReady =>
      'مرّت 72 ساعة ولم تُستلم التذكرة. يمكنك تصعيدها للإدارة.';

  @override
  String get supportTicketUnresolvedLocked =>
      '«الحل لم يتم» يظهر بعد رد الإدارة أو إغلاق التذكرة، ثم يختفي 72 ساعة بعد كل إرسال.';

  @override
  String get supportTicketUnresolvedOk => 'أُعيد فتح التذكرة للإدارة.';

  @override
  String get supportTicketSlaHours =>
      'مهلة التصعيد: 72 ساعة من وقت الرفع إذا لم تُستلم.';

  @override
  String get supportTicketRateTitle => 'تقييم الحل';

  @override
  String get supportTicketRateSkip => 'تخطّي';

  @override
  String get supportTicketRateSend => 'إرسال التقييم';

  @override
  String get supportTicketRateNotes => 'ملاحظات (اختياري)';

  @override
  String supportTicketResolvedBy(String name) {
    return 'من قام بالحل: $name';
  }

  @override
  String get supportTicketFollowWhatsApp => 'متابعة عبر واتساب';

  @override
  String get supportTicketThreadTitle => 'المحادثة';

  @override
  String get supportTicketYou => 'أنت';

  @override
  String get supportTicketStaff => 'الدعم';

  @override
  String get opsDeskTicketSubmittedAt => 'وقت الرفع';

  @override
  String get opsDeskTicketReplySection => 'الرد';

  @override
  String get opsDeskTicketEscalationSection => 'التصعيد';

  @override
  String get opsDeskSlaOverdue =>
      'تجاوزت مهلة 72 ساعة — بانتظار الاستلام أو التصعيد';

  @override
  String get opsDeskSlaWaiting => 'ضمن مهلة 72 ساعة';

  @override
  String get opsDeskTicketNoStaffReply => 'لا يوجد رد إدارة بعد';

  @override
  String get mySubmissionsSectionListings => 'إعلاناتي';

  @override
  String get mySubmissionsSectionRequests => 'طلبات عقارية';

  @override
  String get mySubmissionsEmpty =>
      'لا توجد إعلانات أو طلبات سوق منشورة منك بعد.';

  @override
  String get cartMarketOffersSectionTitle => 'طلبات عقارية';

  @override
  String get cartMarketOffersEmptyHint =>
      'عروض الآخرين على إعلانك أو طلبك تظهر في «إعلاناتي وطلباتي».';

  @override
  String get cartTabIncoming => 'إعلاناتي وطلباتي';

  @override
  String get cartIncomingEmpty => 'لا توجد عروض على إعلاناتك أو طلباتك بعد.';

  @override
  String get cartPaneMineHint =>
      'اضغط العرض ثم أتمّ الصفقة. المالك يرى الصفقة بعد سماحه أو سماح المسوّق.';

  @override
  String get cartPaneOffersHint =>
      'سحب العرض يعيده للرئيسية فوراً. بعد الموافقة السحب من الإدارة فقط.';

  @override
  String get cartWatchOnlyMarketer =>
      'متابعة فقط حتى الإتمام. الأزرار عند المسوّق الناشر.';

  @override
  String get ownerRequestDealView => 'طلب الاطلاع على صفقات هذا الإعلان';

  @override
  String get cartWithdrawBlockedAfterAccept =>
      'بعد موافقة المالك لا يُسحب العرض إلا من الإدارة.';

  @override
  String get cartPreviouslyOffered => 'سبق أن قدّمت عرضاً';

  @override
  String get cartMyListingOffersSection => 'إعلانات عقارية';

  @override
  String get cartIncomingSectionRequests => 'على طلباتي';

  @override
  String get cartIncomingSectionListings => 'على إعلاناتي';

  @override
  String get dealFactsRequestedAt => 'تاريخ ووقت الطلب';

  @override
  String dealFactsRemainingMinutes(int minutes) {
    return 'متبقٍ $minutes دقيقة لإتمام الصفقة';
  }

  @override
  String dealFactsMinutesLeftShort(int minutes) {
    return '$minutes د';
  }

  @override
  String get dealFactsAddress => 'العنوان';

  @override
  String get dealFactsApplicantNote => 'تفاصيل نافذة التقديم';

  @override
  String get dealFactsOwnerApprovedAt => 'تاريخ ووقت موافقة المالك';

  @override
  String get dealFactsOwnerParty => 'المالك المعلن';

  @override
  String get dealFactsApplicantParty => 'المتقدم لإتمام الصفقة';

  @override
  String get dealFactsCopySummary => 'نسخ ملخص الشفافية';

  @override
  String get dealFactsSummaryCopied => 'تم نسخ ملخص الشفافية';

  @override
  String dealFactsQueueRank(int index, int max) {
    return 'السرّي: $index من $max';
  }

  @override
  String get dealFactsSecretUntil72 =>
      'بيانات المتقدمين ظاهرة لك فقط. بعد 72 ساعة دون إتمام تُفعَّل البطاقات للباقين في الانتظار وتظهر في الرئيسية.';

  @override
  String get dealIncomingSortOldest => 'الأقدم';

  @override
  String get dealIncomingSortNewest => 'الأحدث';

  @override
  String get dealIncomingFilterAll => 'الكل';

  @override
  String get dealIncomingFilterWaiting => 'بانتظار قبولك';

  @override
  String get dealIncomingFilterAccepted => 'وافقت عليهم';

  @override
  String get cartOutgoingEmptyHint =>
      'عندما تطلب إتمام صفقة من الرئيسية يظهر عرضك هنا. سحبه يعيد الطلب أو الإعلان للرئيسية فوراً.';

  @override
  String cartApplicantCount(int used, int max) {
    return '$used من $max';
  }

  @override
  String get dealWaitingOwnerAccept =>
      'بانتظار موافقة المالك على إتمام الصفقة. المراسلة تظهر بعد الموافقة.';

  @override
  String get dealOwnerAcceptPartner => 'قبول لإتمام الصفقة';

  @override
  String get dealOwnerAcceptedPartner => 'تم اختيار هذا الشريك لإتمام الصفقة.';

  @override
  String get dealStayPendingUntilCancel =>
      'تم اختيار شريك آخر. تبقى هذه الصفقة معلّقة حتى تلغيها، أو حتى يتم إتمام البيع فتختفي من صفقاتك.';

  @override
  String get dealCompleteWithPartner => 'إتمام الصفقة';

  @override
  String get dealEnterPromptTitle => 'هل اكتمل إتمام الصفقة؟';

  @override
  String dealEnterPromptBody(String title) {
    return 'الصفقة «$title» مقبولة من المالك. الإتمام يتم خارج التطبيق. أكّد إن انتهت، أو أبقها مفتوحة.';
  }

  @override
  String get dealEnterYesDone => 'نعم، اكتملت';

  @override
  String get dealEnterStillOpen => 'ما زالت جارية';

  @override
  String get dealCompleteNoteTitle => 'تفاصيل الإتمام';

  @override
  String get dealCompleteNoteHint =>
      'اكتب باختصار كيف أُتمّت الصفقة خارج التطبيق (لقاء، دفع، تسليم).';

  @override
  String get dealCompleteNoteFieldHint => 'تفاصيل موجزة…';

  @override
  String get dealCompleteNoteRequired => 'أضف ملاحظة قصيرة قبل الإرسال.';

  @override
  String get dealCompleteSend => 'إرسال';

  @override
  String get dealCompleteCancel => 'إلغاء';

  @override
  String get dealSlotCapTitle => 'صفقاتي ممتلئة';

  @override
  String dealSlotCapBody(int used, int max) {
    return 'لديك $used من $max بطاقات صفقات جارية. أتمّ أو ألغِ أو احذف صفقة قبل إضافة أخرى.';
  }

  @override
  String get dealSlotCapOk => 'حسناً';

  @override
  String get inventorySlotCapTitle => 'طلباتي/إعلاناتي ممتلئة';

  @override
  String inventorySlotCapBody(int used, int max) {
    return 'لديك $used من $max بطاقات إعلانات وطلبات جارية. أتمّ أو ألغِ أو احذف بعضها قبل إضافة المزيد.';
  }

  @override
  String get cartTabActive => 'عروضي';

  @override
  String get cartTabOnMyRequests => 'طلباتي';

  @override
  String get cartTabOnMyListings => 'إعلاناتي';

  @override
  String get cartTabMyOffers => 'عروضي';

  @override
  String get cartTabMyRequestOffers => 'عروضي على الطلبات';

  @override
  String get cartTabMyListingOffers => 'عروضي على الإعلانات';

  @override
  String get cartLaneOnMyRequestsHint =>
      'طلباتك كما في الرئيسية. زر العروض المقدّمة يفتح قوائم المتقدمين، والنقر يعرض بياناتهم وأزرار القبول والرفض والاستبعاد.';

  @override
  String get cartLaneOnMyListingsHint =>
      'إعلاناتك كما في الرئيسية. زر العروض المقدّمة يفتح قوائم المتقدمين، والنقر يعرض بياناتهم وأزرار القبول والرفض والاستبعاد.';

  @override
  String get cartLaneMyOffersHint =>
      'عروضك على طلبات وإعلانات الآخرين. قبل الموافقة: إلغاء عرضي. بعد موافقة المالك: تمّم، ثم التعهد والإرسال.';

  @override
  String get cartLaneMyRequestOffersHint =>
      'عروضك على طلبات الآخرين. البطاقة تعرض صاحب الطلب، لا بياناتك.';

  @override
  String get cartLaneMyListingOffersHint =>
      'عروضك على إعلانات الآخرين. البطاقة تعرض المالك أو المعلن، لا بياناتك.';

  @override
  String get cartLaneMyOffersEmpty =>
      'لم تقدّم عرض إتمام صفقة على طلب أو إعلان لغيرك بعد.';

  @override
  String get cartOffersReceived => 'العروض المقدّمة';

  @override
  String get cartDealAccept => 'قبول';

  @override
  String get cartDealReject => 'رفض';

  @override
  String get cartMyOfferCancel => 'إلغاء عرضي';

  @override
  String get cartMyOfferComplete => 'تمّم';

  @override
  String get dealPledgeTitle => 'إخلاء وتعهد';

  @override
  String get dealPledgeBody =>
      'أقر بأن إتمام هذه الصفقة يتم بيني وبين الطرف الآخر خارج المنصة، وأنني اطلعت على بيانات الطرف المقابل والحالة والمبلغ. أتعهد بصحة ما أرسله، وبعدم مطالبة المنصة أو مالكها أو من في حكمهم بأي حق أو تعويض ينشأ عن هذا الإتمام أو عن اختلاف الثمن أو التسليم أو التراخيص. إرسال التعهد ينقل الصفقة إلى الصفقات الناجحة ولا يُلغي حقوق الطرف الآخر المسجّلة قبل الإرسال.';

  @override
  String get dealPledgeAgree => 'أقر وأتعهد بالنص أعلاه';

  @override
  String get cartTabCompleted => 'ناجحة';

  @override
  String get cartLaneOnMyRequestsEmpty => 'لا يوجد متقدمون على طلباتك الآن.';

  @override
  String get cartLaneOnMyListingsEmpty => 'لا يوجد متقدمون على إعلاناتك الآن.';

  @override
  String get cartLaneMyRequestOffersEmpty =>
      'لم تقدّم عرضاً على طلب عقاري بعد.';

  @override
  String get cartLaneMyListingOffersEmpty =>
      'لم تقدّم عرضاً على إعلان عقاري بعد.';

  @override
  String get cartTabExcluded => 'مستبعدة';

  @override
  String get cartTabRequests => 'طلباتي';

  @override
  String get cartTabListings => 'إعلاناتي';

  @override
  String get cartTabDone => 'تمت';

  @override
  String get cartSideMine => 'أملاكي';

  @override
  String get cartSideSubmitted => 'عامة';

  @override
  String get cartLeafListing => 'إعلان عقاري';

  @override
  String get cartLeafRequest => 'طلب عقاري';

  @override
  String get cartCrossListingLeaf =>
      'بطاقات الإعلان العقاري في تبويب إعلاناتي، ضمن الجهة نفسها.';

  @override
  String get cartCrossRequestLeaf =>
      'بطاقات الطلب العقاري في تبويب طلباتي، ضمن الجهة نفسها.';

  @override
  String get cartLaneDoneMineHint =>
      'ما اكتمل على ملكك. طلباتي للإعلان المطلوب، وإعلاناتي للإعلان المنشور. الأرشفة تخفي البطاقة، والحذف يحتاج تعهداً.';

  @override
  String get cartLaneDoneSubmittedHint =>
      'ما أتممته في العامة. طلباتي لعروض الطلبات، وإعلاناتي لعروض الإعلانات. الأرشفة تخفي البطاقة، والحذف يحتاج تعهداً.';

  @override
  String get cartLaneExcludedMineHint =>
      'من استبعدتهم من أملاكك. طلباتي للطلبات، وإعلاناتي للإعلانات.';

  @override
  String get cartLaneExcludedSubmittedHint =>
      'عروضك المستبعدة في العامة. طلباتي للطلبات، وإعلاناتي للإعلانات.';

  @override
  String get cartArchive => 'أرشفة';

  @override
  String get cartDeleteCompleted => 'حذف';

  @override
  String get cartDeletePledgeTitle => 'تعهد الحذف';

  @override
  String get cartDeletePledgeBody =>
      'أقر أن حذف هذه الصفقة المكتملة يخفيها من تبويب تمت على هذا الجهاز، وأنني لن أطالب المنصة بإبقائها ظاهرة هنا. يمكن ربط المؤرشف لاحقاً بمساحة مدفوعة. الحذف لا يلغي سجل الصفقة عند الطرف الآخر.';

  @override
  String get cartDeletePledgeAgree => 'أقر وأتعهد، ثم احذف';

  @override
  String get cartArchivedNotice =>
      'أُرشفت البطاقة. لن تظهر في تمت، ويمكن ربطها لاحقاً بمساحة.';

  @override
  String get cartFilterNewest => 'الأحدث';

  @override
  String get cartFilterOldest => 'الأقدم';

  @override
  String get cartFilterAll => 'الكل';

  @override
  String get cartFilterListings => 'إعلانات';

  @override
  String get cartFilterRequests => 'طلبات';

  @override
  String cartIncomingTapHint(int count) {
    return '$count عرض — اضغط لاختياره وإتمام الصفقة';
  }

  @override
  String get cartDealActionsFrozen =>
      'تم اختيار عرض آخر. الأزرار متوقفة حتى إتمام الصفقة أو إلغائها.';

  @override
  String get cartDealSelectToComplete => 'اختيار لإتمام الصفقة';

  @override
  String get cartDealComplete => 'إتمام الصفقة';

  @override
  String get cartDealExclude => 'استبعاد';

  @override
  String get cartDealApplicant => 'مقدّم العرض';

  @override
  String get cartDealStatus => 'الحالة';

  @override
  String get cartDealOfferAmount => 'قيمة العرض';

  @override
  String get cartDealMessage => 'الرسالة';

  @override
  String get cartPartnersYouSelected => 'من اخترته لإتمام الصفقة';

  @override
  String get cartAcceptedListingBuyers => 'مشترو الإعلانات المقبولون';

  @override
  String get cartCompletedEmpty => 'لا توجد صفقات منتهية بعد';

  @override
  String get cartExcludedEmpty => 'لا توجد استبعادات حالياً';

  @override
  String get cartCompletedMyRequests => 'طلباتي المنتهية';

  @override
  String get cartCompletedMarketOffers => 'عروض سوق منتهية';

  @override
  String get cartCompletedDeals => 'صفقات منتهية';

  @override
  String cartActiveCount(int used, int max) {
    return '$used/$max';
  }

  @override
  String get shortsCommentsTitle => 'التعليقات';

  @override
  String get shortsCommentHint => 'اكتب تعليقاً';

  @override
  String get shortsCommentEmpty => 'لا تعليقات بعد';

  @override
  String get shortsCommenterFallback => 'شريك مهتم';

  @override
  String get shortsCommenterMyDeal => 'صفقتي';

  @override
  String get marketPropertySubmitSuccessTitle => 'تم إرسال الطلب إلى الرئيسية';

  @override
  String get marketPropertySubmitSuccessBody =>
      'طلبك ظاهر للمهتمين في السوق العقاري وفق السياسات المعتمدة. الرئيسية تُحدَّث فوراً وتفتح على طلبك. يمكنك متابعته أيضاً من تبويب «طلباتي/إعلاناتي».';

  @override
  String get marketPropertySubmitGoHome => 'الرئيسية';

  @override
  String get marketPropertySubmitAnother => 'طلب عقاري آخر';

  @override
  String get listingPublishLiveSuccessTitle => 'تم إرسال الطلب إلى الرئيسية';

  @override
  String get listingPublishLiveSuccessBody =>
      'إعلانك منشور ومعتمد ومرتبط بالبيانات الحكومية. يظهر رقم الإعلان على البطاقة، والرئيسية تُحدَّث فوراً وتفتح عليه في الأعلى.';

  @override
  String get listingPublishLiveStatusChip => 'منشور في الرئيسية';

  @override
  String get listingPublishMarketingSuccessTitle => 'تم إرسال طلب التسويق';

  @override
  String get listingPublishMarketingSuccessBody =>
      'سيُراجع الطلب ويُعيَّن له مسوّق معتمد. لا يظهر في الرئيسية حتى يُعتمد ويُربط بالتصريح الحكومي. تابع الحالة من «متابعة الطلب».';

  @override
  String get listingPublishMarketingStatusChip => 'بانتظار مسوّق معتمد';

  @override
  String get listingPublishNewListingAction => 'إعلان جديد';

  @override
  String get listingPublishDuplicateBlocked =>
      'هذا الإعلان مرفوع سابقاً بنفس البيانات. راجع صفحتك أو أضف إعلاناً جديداً ببيانات مختلفة.';

  @override
  String get supportLabel => 'الدعم الفني';

  @override
  String get logoutLabel => 'تسجيل خروج';

  @override
  String get settingsLabel => 'الإعدادات';

  @override
  String get loginNowLabel => 'تسجيل الدخول الآن';

  @override
  String get noInternetConnectionTitle => 'لا يوجد اتصال بالإنترنت';

  @override
  String get ensureInternetThenRetry =>
      'تأكد من اتصال الإنترنت ثم أعد المحاولة.';

  @override
  String get offlineGlobalOverlayHint =>
      'جلسة تسجيل الدخول تبقى على هذا الجهاز. عند عودة الاتصال يكتشف التطبيق ذلك تلقائياً — أو اضغط إعادة المحاولة. لن يُعاد توجيهك لتسجيل الدخول ما لم تخرج بنفسك.';

  @override
  String get refreshLabel => 'تحديث';

  @override
  String get failedToLoadAds => 'تعذر تحميل الإعلانات';

  @override
  String get failedToLoadCart => 'تعذر تحميل صفقاتك';

  @override
  String get failedToLoadReservations => 'تعذر تحميل الحجوزات';

  @override
  String get changePasswordTitle => 'تغيير كلمة المرور';

  @override
  String get currentPasswordLabel => 'كلمة المرور الحالية';

  @override
  String get newPasswordLabel => 'كلمة المرور الجديدة';

  @override
  String get confirmNewPasswordLabel => 'تأكيد كلمة المرور الجديدة';

  @override
  String get savePassword => 'تحديث كلمة المرور';

  @override
  String get passwordChangedSuccess => 'تم تحديث كلمة المرور بنجاح';

  @override
  String get changePasswordFailed => 'تعذر تغيير كلمة المرور';

  @override
  String get wrongCurrentPassword => 'كلمة المرور الحالية غير صحيحة';

  @override
  String get profileChangePhoto => 'تغيير الصورة الشخصية';

  @override
  String get profilePhotoUploading => 'جاري الرفع…';

  @override
  String get profilePhotoUpdated => 'تم تحديث الصورة';

  @override
  String get profilePhotoFailed => 'تعذر تحديث الصورة';

  @override
  String get fullNameLabel => 'الاسم الكامل';

  @override
  String get accountCategoryLabel => 'نوع الحساب';

  @override
  String get permissionRoleLabel => 'الصلاحية / الدور';

  @override
  String get changeQuickPin => 'تغيير رمز الدخول السريع';

  @override
  String get newPinLabel => 'رمز جديد (6 أرقام)';

  @override
  String get confirmPinLabel => 'تأكيد الرمز';

  @override
  String get pinUpdated => 'تم تحديث الرمز';

  @override
  String get pinMismatch => 'الرمزان غير متطابقين';

  @override
  String get biometricNotAvailable => 'البصمة غير متاحة على هذا الجهاز';

  @override
  String get fastLoginAfterLoginHint =>
      'بعد تسجيل الدخول يمكنك تفعيل الدخول السريع من الإعدادات (للجوال فقط).';

  @override
  String get fastLoginOfferTitle => 'تسجيل دخول أسرع لاحقاً؟';

  @override
  String get fastLoginOfferBody =>
      'يمكنك تفعيل رمز PIN سريع أو البصمة/الوجه إن وفره جهازك. يمكنك تغيير ذلك لاحقاً من الإعدادات.';

  @override
  String get fastLoginOfferOpenSettings => 'فتح الإعدادات';

  @override
  String get fastLoginOfferBiometric => 'تفعيل البصمة أو الوجه';

  @override
  String get fastLoginOfferNotNow => 'لا، شكراً';

  @override
  String get fastLoginOfferRemindLater => 'ذكرني لاحقاً';

  @override
  String get legalTermsTitle => 'الشروط والأحكام';

  @override
  String get legalAccept => 'أوافق';

  @override
  String get legalDecline => 'أرفض';

  @override
  String get legalDeclineTitle => 'لا يمكن المتابعة';

  @override
  String get legalDeclineBody => 'يجب الموافقة على الشروط لاستخدام التطبيق.';

  @override
  String get legalTermsFallbackBody =>
      'تعذر تحميل نص الشروط والخصوصية من الخادم. بمتابعتك فإنك توافق على استخدام «مؤسسة موثوق لاين العقارية» وفق الأنظمة المعمول بها في المملكة العربية السعودية بما في ذلك قواعد حماية البيانات الشخصية حيث تنطبق، وتقديم معلومات صحيحة، واستخدام الإعلانات والمراسلة بمسؤولية. للاطلاع على النص الكامل تواصل مع الدعم أو أعد المحاولة لاحقاً.';

  @override
  String get permissionsGateTitle => 'قبل أن نبدأ';

  @override
  String get permissionsGateSubtitle =>
      'نطلب الآن الإشعارات والموقع فقط. الصور والكاميرا تُطلبان لاحقاً عند إرفاق صورة أو التقاطها، ويمكنك التخطي والتفعيل من الإعدادات.';

  @override
  String get permissionsGateWebSubtitle =>
      'على الويب يطلب المتصفح إذن الإشعارات والموقع عند الحاجة. السماح بالموقع يفعّل دقة الخريطة والأقرب لك، والمعرض والكاميرا تتم عبر المتصفح أو اختيار ملفات.';

  @override
  String get permissionsGateContinueAllow => 'متابعة والسماح';

  @override
  String get permissionsGateNotNow => 'ليس الآن';

  @override
  String get permissionsGateOpenSettings => 'فتح الإعدادات';

  @override
  String get permissionsGateNotificationsTitle => 'الإشعارات';

  @override
  String get permissionsGateNotificationsDesc =>
      'تنبيهات الدردشة والحجوزات ونشاط الإعلانات.';

  @override
  String get permissionsGateLocationTitle => 'الموقع';

  @override
  String get permissionsGateLocationDesc =>
      'تحديد مواقع العقارات على الخريطة وتحسين الدقة القريبة.';

  @override
  String get permissionsGatePhotosTitle => 'الصور / المعرض';

  @override
  String get permissionsGatePhotosDesc =>
      'لا يُطلب الآن. يظهر عند إرفاق صورة لإعلان أو محادثة.';

  @override
  String get permissionsGateCameraTitle => 'الكاميرا';

  @override
  String get permissionsGateCameraDesc =>
      'لا تُطلب الآن. تظهر عند التقاط صورة للإعلان.';

  @override
  String get permissionsGateDesktopNote =>
      'على الكمبيوتر غالباً تُختار الصور من الملفات؛ قد لا تظهر أذونات معرض كالجوال.';

  @override
  String get permissionRationalePhotosTitle => 'يلزم إذن الصور';

  @override
  String get permissionRationalePhotosBody =>
      'الوصول للصور معطّل. افتح إعدادات النظام واسمح بالمعرض ثم أعد المحاولة.';

  @override
  String get permissionRationaleCameraTitle => 'يلزم إذن الكاميرا';

  @override
  String get permissionRationaleCameraBody =>
      'الكاميرا معطّلة. افتح إعدادات النظام واسمح بالكاميرا ثم أعد المحاولة.';

  @override
  String get permissionRationaleNotificationsTitle => 'الإشعارات متوقفة';

  @override
  String get permissionRationaleNotificationsBody =>
      'الإشعارات غير مفعّلة لهذا التطبيق. فعّلها من إعدادات النظام لتصلك التنبيهات.';

  @override
  String get permissionRationaleLocationTitle => 'يلزم إذن الموقع';

  @override
  String get permissionRationaleLocationBody =>
      'الموقع معطّل أو مرفوض. افتح إعدادات النظام واسمح بالموقع ثم أعد استخدام «موقعي».';

  @override
  String get deviceLimitTitle => 'حد الأجهزة';

  @override
  String get deviceLimitBody =>
      'هذا الحساب لديه جهازان مسجّلان بالفعل. احذف أحد الجهازين من الإعدادات (أو اطلب من مدير المؤسسة) قبل الدخول من هنا.';

  @override
  String get orgMandatoryPasswordHint =>
      'لأسباب أمنية يجب تعيين كلمة مرور جديدة قبل المتابعة (استخدم كلمة المرور المؤقتة المعطاة لك ككلمة المرور الحالية).';

  @override
  String get orgTeamManagement => 'إدارة الفريق';

  @override
  String get orgMonitoring => 'إدارتي — مراقبة الفريق';

  @override
  String get orgInviteMember => 'دعوة عضو فريق';

  @override
  String get orgNationalIdHint => 'الرقم المميز للمنشأة (700…) — انقر للنسخ';

  @override
  String get orgTempPasswordHint => 'كلمة مرور مؤقتة (8 أحرف على الأقل)';

  @override
  String get orgPermissionsJsonHint => 'صلاحيات (كائن JSON، اختياري)';

  @override
  String orgSeatUsage(int used, int limit) {
    return 'المقاعد: $used / $limit';
  }

  @override
  String get orgInviteSend => 'إنشاء العضو';

  @override
  String get orgInviteSuccess => 'تم إنشاء أو ربط العضو بنجاح';

  @override
  String get orgInviteFailed => 'تعذر دعوة العضو';

  @override
  String get orgMembersTitle => 'الأعضاء';

  @override
  String get orgActivityTitle => 'آخر النشاطات';

  @override
  String get orgDevicesTitle => 'الأجهزة الموثوقة';

  @override
  String get orgNoOrg => 'لا يوجد سجل مؤسسة';

  @override
  String get orgOwnerOnly => 'فقط صاحب المؤسسة يمكنه فتح هذه الشاشة';

  @override
  String get orgRemoveDevice => 'إلغاء الجهاز';

  @override
  String get orgDeviceRevoked => 'تم إلغاء الجهاز';

  @override
  String get orgStatsLogins => 'تسجيلات الدخول (عينة)';

  @override
  String get orgStatsListings => 'إجراءات الإعلانات (عينة)';

  @override
  String get orgMonitorRoleOwner =>
      'تعرض لك سجل نشاط الفريق كاملاً (مالك المؤسسة).';

  @override
  String get orgMonitorRoleMember => 'تعرض لك فقط الإجراءات التي تمت بحسابك.';

  @override
  String get orgMonitorChartDaily => 'الأحداث يومياً (آخر 14 يوماً)';

  @override
  String get orgMonitorChartActions => 'أكثر الإجراءات تكراراً';

  @override
  String get orgMonitorChartMembers => 'الأحداث حسب عضو الفريق';

  @override
  String get orgMonitorEngagementNote =>
      'مؤشرات النشاط مبنية على الأحداث المسجّلة في التطبيق (وليست تقييمات خارجية).';

  @override
  String get orgMonitorEmptyCharts => 'لا يوجد نشاط كافٍ بعد لعرض الرسوم.';

  @override
  String get orgMonitorTotalEvents => 'إجمالي الأحداث';

  @override
  String get orgMonitorEngagementScore => 'النشاط (تقديري)';

  @override
  String get postAuthChecking => 'جاري التحقق من الحساب…';

  @override
  String get loginIdentifierFieldHint => 'ادخل رقم الهوية / الاقامة (10) أرقام';

  @override
  String get loginEnterIdentifierFirst =>
      'أدخل 10 أرقام: هوية/إقامة أو رقم رخصة فال.';

  @override
  String get loginNoAccountLinkedIdentifier => 'لا يوجد حساب مرتبط بهذا الرقم.';

  @override
  String get loginIdentifierMustBe10 => 'يجب إدخال 10 أرقام بالضبط.';

  @override
  String get verScreenTitleMarketer => 'طلب توثيق مسوّق عقاري';

  @override
  String get verScreenTitleOffice => 'طلب توثيق مكتب عقاري';

  @override
  String get verScreenTitleInstitution => 'طلب توثيق مؤسسة عقارية';

  @override
  String get verScreenTitleCompany => 'طلب توثيق شركة عقارية';

  @override
  String get verFalLicenseLabel => 'رقم رخصة فال';

  @override
  String get verFalLicenseHint =>
      'رقم فال الرسمي من منصة الهيئة العامة للعقار (10 أرقام).';

  @override
  String get verFalLookupButton => 'استعلام عن الرخصة (REGA)';

  @override
  String get verFalLookupBusy => 'جاري الاستعلام…';

  @override
  String get verBrokerEmailLabel => 'البريد الإلكتروني';

  @override
  String get verBrokerEmailHint => 'بريد التواصل معك (يُستخدم في التوثيق).';

  @override
  String get verBrokerNameLabel => 'اسم الوسيط';

  @override
  String get verBrokerNameHint => 'كما في الرخصة (عربي فقط في هذا الحقل).';

  @override
  String get verBrokerPhoneHint => 'جوال التواصل (أرقام إنجليزية).';

  @override
  String get verPhoneLabel => 'رقم الجوال';

  @override
  String get verCityLabel => 'المدينة';

  @override
  String get verCityHint => 'عربي فقط.';

  @override
  String get verDistrictLabel => 'الحي';

  @override
  String get verDistrictHint => 'عربي فقط.';

  @override
  String get verRegionLabel => 'المنطقة';

  @override
  String get verRegionHint => 'عربي فقط.';

  @override
  String get verLicenseTypeLabel => 'نوع الرخصة';

  @override
  String get verLicenseStatusLabel => 'حالة الرخصة';

  @override
  String get verOfficeNameLabel => 'اسم المنشأة';

  @override
  String get verOfficeNameHint => 'الاسم الرسمي كما في السجل أو الترخيص.';

  @override
  String get verCrLabel => 'السجل التجاري';

  @override
  String get verCrHint => 'أرقام السجل الظاهرة في الوثائق.';

  @override
  String get verUnifiedCrLabel => 'السجل التجاري الموحّد (10 أرقام)';

  @override
  String get verUnifiedCrHint =>
      'رقم السجل الموحّد من وزارة التجارة (مثال يبدأ بـ 700…).';

  @override
  String get verMcLookupButton => 'استعلام بيانات السجل (وزارة التجارة)';

  @override
  String get verMcRegistryNotActive =>
      'السجل التجاري غير ساري (مثلاً مشطوب) — لا يمكن المتابعة به.';

  @override
  String get verMcLookupSuccess => 'تم جلب بيانات السجل التجاري.';

  @override
  String get verMcPleaseLookup =>
      'أدخل الرقم الموحّد (10 أرقام) واضغط استعلام السجل قبل الإرسال.';

  @override
  String get verFalDataLoadedSnackbar =>
      'تم جلب بيانات الرخصة. راجع الحقول وأكمل المطلوب.';

  @override
  String get verTeamSwitchTitle => 'هل أنت ضمن فريق عمل منشأة عقارية؟';

  @override
  String get verTeamSwitchSubtitle =>
      'إن نعم، أدخل الرمز السري المكوّن من 10 أرقام الذي يعطيك إياه مدير المنشأة.';

  @override
  String get verTeamCodeHint => 'رمز انضمام فريق العمل (10 أرقام).';

  @override
  String get verTeamPendingNote =>
      'بعد الإرسال يصل طلبك للمدير للموافقة ومنح الصلاحيات.';

  @override
  String get verNoteHint => 'أي ملاحظات إضافية للمراجعة (اختياري).';

  @override
  String get badgeVerifiedShort => 'موثق';

  @override
  String get latinCharsNotAllowedSnackbar =>
      'هذا الحقل لا يقبل أحرفاً إنجليزية.';

  @override
  String get falRenewalTitle => 'تجديد رخصة فال';

  @override
  String get falRenewalBody =>
      'انتهت صلاحية رخصة فال أو يجب تحديثها. أدخل رقم الرخصة الجديد واضغط «تحقق وتحديث» لجلب البيانات من REGA.';

  @override
  String get falRenewalSubmit => 'تحقق وتحديث';

  @override
  String get falRenewalExpired => 'هذه الرخصة منتهية.';

  @override
  String get falRenewalInvalid => 'تعذر التحقق من الرخصة.';

  @override
  String get falExpiryBannerWeek =>
      'تنبيه: رخصة فال تنتهي خلال أسبوع أو أقل — جدّدها لتفادي إيقاف الحساب.';

  @override
  String get profileSignatureTitle => 'إكمال التوقيع';

  @override
  String get profileSignatureBody =>
      'يرجى رفع صورة توقيعك (PNG أو JPG) بخط واضح وخلفية فاتحة.';

  @override
  String get profileSignaturePick => 'اختيار صورة التوقيع';

  @override
  String get profileSignatureNoBytes => 'تعذر قراءة الملف.';

  @override
  String get profileSignatureTabDraw => 'رسم التوقيع';

  @override
  String get profileSignatureTabUpload => 'رفع صورة';

  @override
  String get profileSignatureDrawHint =>
      'وقع داخل المربع بإصبعك أو القلم. يُحفظ كصورة للاستخدام في العقود.';

  @override
  String get profileSignatureClear => 'مسح';

  @override
  String get profileSignatureSaveDraw => 'حفظ التوقيع';

  @override
  String get profileSignatureEmpty => 'ارسم توقيعك داخل المربع أولاً.';

  @override
  String get profileRevisionGateTitle => 'مراجعة بيانات مطلوبة';

  @override
  String get profileRevisionGateBody =>
      'يتطلب إصدار التطبيق الحالي تأكيدك لمراجعة بيانات ملفك. اضغط «متابعة» بعد المراجعة.';

  @override
  String get profileRevisionGateConfirm => 'راجعت بياناتي — متابعة';

  @override
  String get settingsPublicMemberIdSubtitle =>
      'رقم رخصة فال — للمكاتب والمنشآت العقارية';

  @override
  String get onboardingWelcomeTitleApp => 'تطبيق موثوق لاين العقاري';

  @override
  String get onboardingWelcomeTitleWeb => 'مؤسسة موثوق لاين العقارية';

  @override
  String get onboardingWelcomeBodyApp =>
      'من هنا تبدأ رحلتك العقارية. سنريك أهم الأدوات خطوة بخطوة، ويمكنك الرجوع للجولة من الإعدادات متى احتجت.';

  @override
  String get onboardingWelcomeBodyWeb =>
      'من هنا تدير رحلتك العقارية على منصة موثوق لاين. سنريك أهم الأدوات خطوة بخطوة، ويمكنك الرجوع للجولة من الإعدادات متى احتجت.';

  @override
  String get onboardingHomeTitle => 'الرئيسية';

  @override
  String get onboardingHomeBody =>
      'هنا تظهر الإعلانات والطلبات العقارية. افتح أي بطاقة لتشاهد التفاصيل وتتعرّف على خيارات التواصل المتاحة.';

  @override
  String get onboardingFiltersTitle => 'ابحث بالطريقة التي تناسبك';

  @override
  String get onboardingFiltersBody =>
      'اكتب كلمة للبحث، أو افتح «متقدم» لتحديد المدينة ونوع العقار والغرض؛ تتحدّث النتائج وفق اختياراتك.';

  @override
  String get onboardingMyAdsTitle => 'صفحتي';

  @override
  String get onboardingMyAdsBodyMarketing =>
      'إعلاناتك وطلبات التسويق والعروض والعقود—منظّمة هنا وفق دورك كمسوّق أو منشأة.';

  @override
  String get onboardingMyAdsBodyMarketer =>
      'هذه صفحتك كمسوّق: السوق والعروض والتصريح والنشر. سنمر على تبويباتها قبل أن ننتقل.';

  @override
  String get onboardingMyAdsBodyOffice =>
      'هذه صفحة المكتب أو المؤسسة أو الشركة: السوق والعروض والتصريح والنشر حسب دور المنشأة.';

  @override
  String get onboardingMyAdsBodyOwner =>
      'هذه صفحتك كمالك: طلبات التسويق والعروض والتصريح وإعلاناتك. سنمر على تبويباتها قبل أن ننتقل.';

  @override
  String get onboardingOwnerTabWaitingTitle => 'بانتظار عروض المسوقين';

  @override
  String get onboardingOwnerTabWaitingBody =>
      'طلباتك التي تنتظر عرض مسوّق تظهر هنا حتى يصل أول عرض.';

  @override
  String get onboardingOwnerTabOffersTitle => 'العروض المقدمة';

  @override
  String get onboardingOwnerTabOffersBody =>
      'هنا العروض التي وصلت. افتح الطلب لتراجعها وتختار المسوّق.';

  @override
  String get onboardingOwnerTabPermitTitle => 'بانتظار التصريح';

  @override
  String get onboardingOwnerTabPermitBody =>
      'بعد اختيار المسوّق تبقى المعاملة هنا حتى يصدر التصريح.';

  @override
  String get onboardingOwnerTabInactiveTitle => 'لم يتخذ إجراء 72 ساعة';

  @override
  String get onboardingOwnerTabInactiveBody =>
      'ما توقف دون إجراء خلال 72 ساعة يظهر هنا لتراجعه.';

  @override
  String get onboardingOwnerTabCancelledTitle => 'مفسوخ / ملغى';

  @override
  String get onboardingOwnerTabCancelledBody =>
      'الطلبات والإعلانات المفسوخة أو الملغاة تبقى هنا للمراجعة.';

  @override
  String get onboardingOwnerTabReservedTitle => 'العقارات المحجوزة';

  @override
  String get onboardingOwnerTabReservedBody =>
      'إعلاناتك المحجوزة ضمن صفقة تظهر في هذا التبويب.';

  @override
  String get onboardingOwnerTabCompletedTitle => 'صفقات مكتملة';

  @override
  String get onboardingOwnerTabCompletedBody =>
      'الصفقات التي اكتملت من إعلاناتك أو طلباتك تُحفظ هنا.';

  @override
  String get onboardingOwnerTabListingsTitle => 'إعلاناتي';

  @override
  String get onboardingOwnerTabListingsBody =>
      'إعلاناتك المنشورة كمالك تجدها هنا وتفتح البطاقة للتفاصيل.';

  @override
  String get onboardingMarketerTabMarketTitle => 'السوق العقاري';

  @override
  String get onboardingMarketerTabMarketBody =>
      'طلبات الملاك المتاحة لك كمسوّق أو منشأة. افتح الطلب لتقديم عرض.';

  @override
  String get onboardingMarketerTabOffersTitle => 'عروضي';

  @override
  String get onboardingMarketerTabOffersBody =>
      'العروض التي قدّمتها من صفحتي تبقى هنا حتى يرد المالك.';

  @override
  String get onboardingMarketerTabPermitTitle => 'إصدار التصريح';

  @override
  String get onboardingMarketerTabPermitBody =>
      'بعد موافقة المالك تنتقل المعاملة إلى إصدار التصريح.';

  @override
  String get onboardingMarketerTabPermit72Title => 'التصريح 72 ساعة';

  @override
  String get onboardingMarketerTabPermit72Body =>
      'بعد موافقة المالك يظهر الطلب هنا فوراً. من البطاقة: تتبع، إصدار إعلان عقاري، ونشر الإعلان العقاري خلال 72 ساعة.';

  @override
  String get onboardingMarketerTabInactiveTitle => 'بدون إجراء 72';

  @override
  String get onboardingMarketerTabInactiveBody =>
      'إذا مضت 72 ساعة دون نشر ينتقل الطلب إلى هنا. من البطاقة يمكن إتاحة فرصة جديدة.';

  @override
  String get onboardingMarketerTabPublishedTitle => 'منشور / محجوز';

  @override
  String get onboardingMarketerTabPublishedBody =>
      'الإعلانات التي نشرتها أو حُجزت ضمن صفقة تظهر هنا.';

  @override
  String get onboardingMarketerTabTerminatedTitle => 'مفسوخ / ملغى';

  @override
  String get onboardingMarketerTabTerminatedBody =>
      'المعاملات المفسوخة أو الملغاة تبقى هنا للرجوع إليها.';

  @override
  String get onboardingSavedSearchTitle => 'البحث المحفوظ';

  @override
  String get onboardingSavedSearchBody =>
      'من هذه الأيقونة تكتب ما تبحث عنه وتثبّته. عند ظهور إعلان أو طلب مطابق يصلك تنبيه وصوت، والرقم على الرمز يختفي عند فتح النافذة.';

  @override
  String get onboardingFavoritesTitle => 'المفضلة';

  @override
  String get onboardingFavoritesBody =>
      'احفظ الإعلانات التي تهمّك وارجع إليها متى شئت من هذا القسم.';

  @override
  String get onboardingMySubmissionsTitle => 'طلباتي/إعلاناتي';

  @override
  String get onboardingMySubmissionsBody =>
      'إعلاناتك العقارية وطلبات السوق التي قدّمتها تظهر كبطاقات مثل الرئيسية — افتحها من تبويب «طلباتي/إعلاناتي».';

  @override
  String get onboardingQuickBrowseTitle => 'التصفح السريع';

  @override
  String get onboardingQuickBrowseBody =>
      'يفتح مقاطع الشورت للتصفح السريع. مرّر بين المقاطع، واضغط ما يلفت انتباهك لفتح البطاقة.';

  @override
  String get onboardingCartTitle => 'صفقاتي';

  @override
  String get onboardingCartBody =>
      'في «عروضي» عروضك التي قدّمتها من الرئيسية. في «إعلاناتي وطلباتي» العروض التي وصلت على إعلانك أو طلبك. اختر العرض ثم أتمم الصفقة.';

  @override
  String get onboardingChatTitle => 'الدردشة';

  @override
  String get onboardingChatBody =>
      'تواصل مع الأطراف المرتبطة بصفقاتك من صندوق محادثاتك.';

  @override
  String get onboardingSupportTitle => 'الدعم الفني';

  @override
  String get onboardingSupportBody =>
      'للوصول إلى المساعدة أو إرسال شكوى ومتابعة تذاكرك مع الإدارة. تُفتح هذه الصفحة فوق التبويب الحالي؛ أغلقها للعودة.';

  @override
  String get onboardingMyDeskTitle => 'إدارتي';

  @override
  String get onboardingMyDeskBodyMarketing =>
      'لوحة منشأتك أو فريق التسويق—المتابعة والموافقات من أيقونة «إدارتي» أعلى الشاشة.';

  @override
  String get onboardingMyDeskBodyOwnerIndividual =>
      'مساحة عملك كمالك فردي—إدارة إعلاناتك ومهامك من أيقونة «إدارتي» أعلى الشاشة.';

  @override
  String get onboardingMyDeskBodyOrgMember =>
      'لوحة منشأتك أو فريقك—متابعة المهام حسب صلاحياتك من أيقونة «إدارتي» أعلى الشاشة.';

  @override
  String get onboardingMapTitle => 'الخريطة العقارية';

  @override
  String get onboardingMapBody =>
      'اعرض مواقع الإعلانات والطلبات على الخريطة، واستكشف العقارات بحسب موقعها الجغرافي.';

  @override
  String get onboardingAudienceTitle => 'الحضور المباشر';

  @override
  String get onboardingAudienceBody =>
      'يعرض تقديراً للمستخدمين المتصلين الآن والضيوف؛ اضغطه للاطلاع على إحصاءات الحضور.';

  @override
  String get onboardingCommunicationsTitle => 'التنبيهات والمحادثات';

  @override
  String get onboardingCommunicationsBody =>
      'هنا تصل تنبيهاتك ورسائلك غير المقروءة. افتح المركز لمراجعتها والانتقال إلى المحادثة المرتبطة.';

  @override
  String get onboardingOptionsTitle => 'خيارات حسابك';

  @override
  String get onboardingOptionsBody =>
      'من القائمة تصل إلى تحليل السوق والمفضلة والإعدادات والاشتراكات؛ وتظهر التقارير وفق صلاحيات حسابك.';

  @override
  String onboardingStepCounter(int current, int total) {
    return 'الخطوة $current من $total';
  }

  @override
  String get onboardingNext => 'التالي';

  @override
  String get onboardingPrevious => 'السابق';

  @override
  String get onboardingSkip => 'تخطي';

  @override
  String get onboardingClose => 'إغلاق';

  @override
  String get onboardingFinish => 'حسناً';

  @override
  String get settingsAccentTitle => 'لون التمييز';

  @override
  String get settingsAccentSubtitle =>
      'الأزرار الرئيسية، شريط التنقل، إطارات البطاقات والحوارات والحقول. الخلفيات والنصوص تبقى حسب النهاري/الليلي. اللون لهذا الحساب فقط.';

  @override
  String get accentColorDialogTitle => 'اختر لون التمييز';

  @override
  String get accentColorDialogBody =>
      'اختر لوناً يناسبك. اللغة والمظهر الداكن ولون التمييز في مكان واحد: الإعدادات ← المظهر واللغة.';

  @override
  String get accentColorLater => 'ليس الآن';

  @override
  String get accentColorSkipKeepsDefault =>
      'إذا تخطّيتَ أو أغلقتَ الحوار دون اختيار، يبقى لون التمييز كما هو دون تغيير.';

  @override
  String get marketInsightsTitle => 'تحليل السوق';

  @override
  String get settingsMarketInsightsCardSubtitle =>
      'لوحة المتقدّمين وإحصاءات الإعلانات والنشاط—نفس أيقونة الرسم في الشريط السفلي أو أعلى الشاشة. تحديث تلقائي في الخلفية حوالي كل ساعتين.';

  @override
  String get onboardingMarketInsightsBody =>
      'اضغط أيقونة التحليل أعلى الشاشة لعرض إحصاءات السوق، ترتيب الأفراد والمسوّقين والمؤسسات، وأعلى المنشآت. تُحدَّث الأرقام حوالي كل ساعتين—اسحب للأسفل داخل الشاشة لتحديث فوري.';

  @override
  String get marketInsightsRefreshHint =>
      'تُحدَّث الأرقام في الخلفية حوالي كل ساعتين؛ اسحب لأسفل في أي تبويب لتحديث فوري.';

  @override
  String get marketInsightsPublishedTotal => 'الإعلانات المعروضة';

  @override
  String get marketInsightsKpiTotal => 'الإجمالي';

  @override
  String get marketInsightsNew7d => 'جديد خلال 7 أيام';

  @override
  String get marketInsightsNew30d => 'جديد خلال 30 يوماً';

  @override
  String get marketInsightsFeatured => 'مميز';

  @override
  String get marketInsightsByAccountType => 'حسب نوع الحساب';

  @override
  String get marketInsightsByPropertyType => 'حسب نوع العقار';

  @override
  String get marketInsightsListingRequests => 'طلبات التسويق';

  @override
  String get marketInsightsOrgsRegistered => 'مكاتب / مؤسسات / شركات مسجّلة';

  @override
  String get marketInsightsTopOrgs => 'أعلى مؤسسات بإعلانات';

  @override
  String get marketInsightsLeaderboard => 'لوحة المتقدّمين';

  @override
  String get marketInsightsLeaderboardIndividuals => 'الأفراد';

  @override
  String get marketInsightsLeaderboardMarketers => 'المسوّقون والمؤسسات';

  @override
  String get marketInsightsFilterAll => 'الكل';

  @override
  String get marketInsightsRank => 'الترتيب';

  @override
  String get marketInsightsListingsShort => 'إعلانات';

  @override
  String get marketInsightsYourSnapshot => 'موقعك';

  @override
  String get marketInsightsCompetitiveHint =>
      'انشر إعلانات جيدة وتقدّم في الترتيب—تنافس بنّاء يخدم الجميع.';

  @override
  String get marketInsightsLoadError =>
      'تعذّر تحميل تحليل السوق. تحقق من الاتصال أو أن ترحيل الخادم مُنفَّذ.';

  @override
  String get marketInsightsRetry => 'إعادة المحاولة';

  @override
  String marketInsightsLastUpdated(String time) {
    return 'آخر تحديث: $time';
  }

  @override
  String marketInsightsYourRankGlobal(String rank) {
    return 'ترتيبك العام: $rank';
  }

  @override
  String marketInsightsYourListings(int count) {
    return 'إعلاناتك المنشورة: $count';
  }

  @override
  String get marketInsightsEmpty => 'لا توجد بيانات بعد.';

  @override
  String get marketInsightsTabOverview => 'نظرة عامة';

  @override
  String get marketInsightsTabAnalytics => 'التفصيل';

  @override
  String get marketInsightsTabCommunity => 'الترتيب';

  @override
  String get marketInsightsShareSummary => 'مشاركة الملخص';

  @override
  String get marketInsightsCopySummary => 'نسخ الملخص';

  @override
  String get marketInsightsCopied => 'تم نسخ الملخص';

  @override
  String get marketInsightsGuestHint =>
      'سجّل الدخول لعرض ترتيبك وعدد إعلاناتك بجانب بقية المستخدمين.';

  @override
  String get marketInsightsSignInToSeeRank => 'تسجيل الدخول';

  @override
  String get securityInactivityTitle => 'تم اكتشاف عدم نشاط';

  @override
  String securityInactivityTime(String time) {
    return 'الوقت: $time';
  }

  @override
  String securityInactivityBodyLock(int seconds) {
    return 'هل تريد الاستمرار؟ إن لم تختر خلال $seconds ثانية سيُطلب منك فتح قفل التطبيق (رمز PIN أو البصمة على الجهاز إن وُجدت).';
  }

  @override
  String securityInactivityBodySignOut(int seconds) {
    return 'هل تريد الاستمرار؟ إن لم تختر خلال $seconds ثانية سيتم تسجيل خروجك.';
  }

  @override
  String get securityContinue => 'استمرار';

  @override
  String get securitySignOutFromPrompt => 'تسجيل الخروج';

  @override
  String get securitySessionSupersededTitle => 'تنبيه جلسة';

  @override
  String get securitySessionSupersededBody =>
      'تم تسجيل الدخول إلى حسابك من متصفح أو جهاز آخر؛ تُغلق هذه الجلسة لأمانك.';

  @override
  String securitySessionSupersededBodyDetail(String city, String device) {
    return 'تم الدخول من جهاز آخر (الموقع: $city، الجهاز: $device). تم تسجيل خروجك للأمان.';
  }

  @override
  String get securitySessionContinueHere => 'الاستمرار على هذا الجهاز';

  @override
  String get securitySessionSignOutThisDevice => 'تسجيل الخروج من هنا';

  @override
  String get securitySessionSupersededChooseHint =>
      '• الاستمرار على هذا الجهاز: تبقى على هذا الجهاز/المتصفح وتُسجَّل الأجهزة الأخرى خروجاً.\n• تسجيل الخروج من هنا: يُغلق الحساب على هذا الجهاز فقط وتبقى الجلسة الأخرى.';

  @override
  String get securitySessionFieldKind => 'نوع الدخول';

  @override
  String get securitySessionFieldMethod => 'ماهية الدخول';

  @override
  String get securitySessionFieldWhen => 'الوقت والتاريخ';

  @override
  String get securitySessionFieldWhere => 'المكان';

  @override
  String get securitySessionFieldDevice => 'الجهاز';

  @override
  String get securitySessionKindWebWindows => 'ويب — متصفح ويندوز';

  @override
  String get securitySessionKindWebMobile => 'ويب — متصفح جوال';

  @override
  String get securitySessionKindWebDesktop => 'ويب — متصفح سطح المكتب';

  @override
  String get securitySessionKindApp => 'تطبيق الجهاز';

  @override
  String get securitySessionMethodPassword => 'كلمة المرور';

  @override
  String get securitySessionMethodPin => 'رمز PIN';

  @override
  String get securitySessionMethodBiometric => 'بصمة / وجه';

  @override
  String get securitySessionMethodOtp => 'رمز تحقق';

  @override
  String get securitySessionMethodOther => 'دخول مسجّل';

  @override
  String get trackingOfferSentAt => 'تاريخ إرسال العرض';

  @override
  String get trackingOfferSender => 'مرسل العرض';

  @override
  String get trackingOfferSenderRole => 'صفة المرسل';

  @override
  String get trackingOfferRoleOfficial => 'الاسم الرباعي المعتمد';

  @override
  String get trackingOfferRoleDisplay => 'الاسم المستعار للتسويق';

  @override
  String get trackingOfferDetails => 'تفاصيل العرض';

  @override
  String get listingCreatedBy => 'أُنشئ الإعلان بوٍاسطة:';

  @override
  String get listingCreatedByOffice => 'أُنشئ الإعلان بواسطة المكتب العقاري';

  @override
  String get listingCreatedByCompany => 'أُنشئ الإعلان بواسطة الشركة العقارية';

  @override
  String get listingCreatedByInstitution =>
      'أُنشئ الإعلان بواسطة المؤسسة العقارية';

  @override
  String get listingCreatedByMarketer => 'أُنشئ الإعلان بواسطة المسوق';

  @override
  String get listingCreatedByAdvertiser => 'أُنشئ الإعلان بواسطة المعلن';

  @override
  String get securityDeviceLimitMessage =>
      'عذراً، لا يمكن تسجيل الدخول. لقد وصلت للحد الأقصى من الأجهزة (2). يرجى إدارة أجهزتك للمتابعة.';

  @override
  String get securityInactivityLockMessage =>
      'تم قفل الجلسة لعدم النشاط. يرجى إعادة المصادقة.';

  @override
  String get securityDeviceManagementTitle => 'إدارة الأجهزة';

  @override
  String get securityDeviceOtpHint =>
      'أدخل رمز التحقق المكوّن من 6 أرقام. في التطوير يصل داخل التطبيق (الشريط العلوي) وليس برسالة نصية.';

  @override
  String get securityDeviceRemoveConfirm => 'إزالة الجهاز';

  @override
  String get securityClearOtherDevices => 'مسح الأجهزة الأخرى';

  @override
  String get securityDeviceColBrowser => 'المتصفح / الجهاز';

  @override
  String get securityDeviceColPlatform => 'المنصة';

  @override
  String get securityDeviceColLocation => 'الموقع';

  @override
  String get securityDeviceColLastSignIn => 'آخر دخول';

  @override
  String get securityDeviceColRegistered => 'تاريخ التسجيل';

  @override
  String get securityDeviceColStatus => 'الحالة';

  @override
  String get securityDeviceStatusCurrent => 'هذا الجهاز';

  @override
  String get securityDeviceStatusRecentlyActive => 'نشط مؤخرًا';

  @override
  String get securityDeviceStatusInactive => 'غير نشط';

  @override
  String get securityDeviceStatusUnknown => 'غير معروف';

  @override
  String get securityDeviceUnknownBrowser => 'جهاز غير معروف';

  @override
  String get securityDeviceRemoveAction => 'حذف';

  @override
  String get securityDeviceOtpSent => 'تم إرسال رمز التحقق';

  @override
  String get securityDeviceOtpResendWait =>
      'انتظر انتهاء العداد قبل إعادة الإرسال';

  @override
  String otpAttemptsRemaining(int count) {
    return 'المحاولات المتبقية: $count';
  }

  @override
  String get otpAttemptsThirdNotifyTitle => 'تنبيه محاولات رمز التحقق';

  @override
  String get otpAttemptsThirdNotifyBody =>
      'أدخلت الرمز ثلاث مرات. راجع المحاولات المتبقية أو أعد إرسال رمز جديد.';

  @override
  String get otpAttemptsLocked =>
      'تم استخدام المحاولات الثلاث. أعد إرسال الرمز.';

  @override
  String get securityRetryContinue => 'متابعة بعد التحديث';

  @override
  String get securityOk => 'حسناً';

  @override
  String get settingsSectionRegisteredDevices => 'الأجهزة المسجّلة';

  @override
  String get settingsSectionSessionHistory => 'سجل تسجيل الدخول';

  @override
  String get settingsSectionAccountHub => 'الحساب والجولة التعريفية';

  @override
  String get settingsReplayDashboardTourTitle =>
      'إعادة جولة التبويبات التعريفية';

  @override
  String get settingsReplayDashboardTourSubtitle =>
      'تمرّ على الرئيسية و«صفحتي» وغيرها خطوة بخطوة. تبدأ عند العودة للوحة التحكم.';

  @override
  String get settingsReplayDashboardTourSnackbar =>
      'ستبدأ الجولة عند الرجوع للوحة التحكم.';

  @override
  String get settingsOpenSwitchAccountTitle => 'تبديل الحساب';

  @override
  String get settingsOpenSwitchAccountSubtitle =>
      'اختر ملفاً آخر سبق استخدامه على هذا الجهاز.';

  @override
  String get settingsOpenSessionHistoryTitle => 'سجل الجلسات التفصيلي';

  @override
  String get settingsOpenSessionHistorySubtitle =>
      'فتح شاشة سجل تسجيل الدخول الكامل.';

  @override
  String get settingsDevicesFooterHint =>
      'يظهر تطبيق الويب والجوال والعملاء الآخرون عندما يسجّل الخادم الجلسات في المشروع.';

  @override
  String get settingsSessionKindWeb => 'ويب';

  @override
  String get settingsSessionKindApp => 'تطبيق جوّال';

  @override
  String get settingsSessionKindUnknown => 'عميل غير معروف';

  @override
  String get marketInsightsDistinctPublishers => 'ناشرون مختلفون (إعلانات)';

  @override
  String get marketInsightsRegisteredProfiles => 'ملفات مستخدمين مسجّلة';

  @override
  String get settingsTextScaleTitle => 'حجم الخط';

  @override
  String get settingsTextScaleSubtitle =>
      'يضبط حجم النص في التطبيق. يُدمَج مع حجم إمكانية الوصول في النظام ثم يُقيَّد ضمن حدود آمنة لتقليل كسر التخطيط.';

  @override
  String get settingsTextScaleReset => 'الافتراضي';

  @override
  String settingsTextScalePercent(int percent) {
    return '$percent٪';
  }

  @override
  String get orgJoinPendingTitle => 'طلب الانضمام قيد المراجعة';

  @override
  String orgJoinPendingBody(String orgLabel) {
    return 'لم تُوافَق بعد على طلب انضمامك إلى $orgLabel. سيتخذ مدير المكتب أو المؤسسة أو الشركة العقارية القرار، وستصلك إشعار عند الموافقة أو الرفض. بعد الموافقة اضغط «تحديث الحالة» للمتابعة.';
  }

  @override
  String get orgJoinPendingRecheck => 'تحديث الحالة';

  @override
  String get orgKindOffice => 'مكتب عقاري';

  @override
  String get orgKindInstitution => 'مؤسسة';

  @override
  String get orgKindCompany => 'شركة عقارية';

  @override
  String get orgKindGeneric => 'المؤسسة';

  @override
  String get deskTabMonitoring => 'المراقبة';

  @override
  String get deskTabTeamChat => 'دردشة الفريق';

  @override
  String get deskTabTeam => 'الفريق';

  @override
  String get deskTabJoinRequests => 'طلبات الانضمام';

  @override
  String get deskTabInsights => 'إحصائيات';

  @override
  String get settingsDistinguishedNumberSubtitle =>
      'الرقم الوطني الموحّد (10 أرقام، يبدأ بـ 700) — للمكاتب والمؤسسات والشركات العقارية';

  @override
  String get settingsRevealDistinguishedNumber => 'إظهار';

  @override
  String get settingsHideDistinguishedNumber => 'إخفاء';

  @override
  String get settingsCopyDistinguishedNumber => 'نسخ';

  @override
  String get settingsEditDistinguishedNumber => 'تحديث الرقم';

  @override
  String get settingsLastSeenPrivacyTitle => 'إخفاء آخر ظهور في الدردشة';

  @override
  String get settingsLastSeenPrivacySubtitle =>
      'لن يرى الآخرون وقت آخر نشاط لك في الدردشة (قد يظهر أنك متصل أثناء استخدام التطبيق).';

  @override
  String get sensitiveActionConfirm => 'تأكيد';

  @override
  String get sensitiveActionCancel => 'تراجع';

  @override
  String get chatKindDirect => 'رسالة فريق';

  @override
  String get chatListKindDirect => 'فريق';

  @override
  String get globalPresenceOnlineTooltip => 'تظهر متصلاً أثناء فتح التطبيق';

  @override
  String get orgJoinApprove => 'موافقة';

  @override
  String get orgJoinReject => 'رفض';

  @override
  String get orgJoinApprovedToast => 'تمت الموافقة على العضو';

  @override
  String get orgJoinRejectedToast => 'تم رفض الطلب';

  @override
  String get orgJoinActionFailed => 'تعذر تنفيذ الطلب';

  @override
  String get orgJoinNoPending => 'لا توجد طلبات انضمام معلّقة';

  @override
  String get listingPublicActionsTooltip => 'خيارات';

  @override
  String get listingPublicShareLink => 'مشاركة الرابط';

  @override
  String get listingPublicCopyLink => 'نسخ الرابط';

  @override
  String get listingPublicToggleBest => 'الأفضل';

  @override
  String get listingPublicShowOnHome => 'إظهار في الرئيسية';

  @override
  String get listingPublicWithdrawPendingReport => 'سحب البلاغ المعلّق';

  @override
  String get listingPublicHideFromHome => 'إخفاء من الرئيسية';

  @override
  String get listingPublicReport => 'إبلاغ';

  @override
  String get listingReportGateHourlyBlock =>
      'تجاوزت الحدّ المسموح للبلاغات خلال ساعة. البلاغات تؤثر على حقوق المعلنين والمسوّقين — يرجى الانتظار قبل إرسال بلاغ جديد.';

  @override
  String get listingReportGateDailyBlock =>
      'تجاوزت الحدّ اليومي للبلاغات. إن كان لديك أسباب استثنائية تواصل مع الدعم.';

  @override
  String get listingReportGateSternWarning =>
      'تنبيه: الإبلاغ المتكرر دون مسوّغ قد يعرّض حسابك للمراجعة. الإعلانات مرتبطة بحقوق أشخاص حقيقيين — استخدم البلاغ بحكمة وأمانة.';

  @override
  String get listingReportCannotSubmitGeneric => 'لا يمكن إرسال بلاغ الآن.';

  @override
  String get listingReportImportantNoticeTitle => 'تنبيه مهم';

  @override
  String get listingReportContinueToReport => 'متابعة البلاغ';

  @override
  String get listingReportDialogCancel => 'إلغاء';

  @override
  String get listingReportPropertySheetTitle => 'إبلاغ عن الإعلان';

  @override
  String get listingReportPropertySheetSubtitle =>
      'يُخفى الإعلان من رئيسيتك ويُرسل تنبيه للمسوّق المسؤول حتى تتابع الإدارة.';

  @override
  String get listingReportRequestSheetTitle => 'إبلاغ عن الطلب';

  @override
  String get listingReportRequestSheetSubtitle =>
      'يُخفى الطلب من رئيسيتك. يمكن للإدارة مراجعة البلاغ لاحقاً.';

  @override
  String get listingReportPickAtLeastOneReason => 'اختر سبباً واحداً على الأقل';

  @override
  String get listingReportOtherDetailsRequired => 'اكتب تفاصيل «سبب آخر»';

  @override
  String get listingReportSubmit => 'إرسال البلاغ';

  @override
  String get listingReportDetailsLabel => 'التفاصيل';

  @override
  String get listingReportDuplicateOpen =>
      'لديك بلاغ مفتوح على هذا الإعلان. اسحب البلاغ السابق أو انتظر مراجعته قبل إرسال بلاغ جديد.';

  @override
  String get listingReportReasonMisleading =>
      'معلومات مضللة أو غير دقيقة عن العقار';

  @override
  String get listingReportReasonDuplicateSpam =>
      'إعلان مكرر / محتوى مزعج أو احتيالي';

  @override
  String get listingReportReasonWrongPrice => 'السعر أو الشروط لا تطابق الواقع';

  @override
  String get listingReportReasonImpersonation =>
      'انتحال صفة أو جهة تسويق غير مخولة';

  @override
  String get listingReportReasonLicenseMismatch =>
      'عدم مطابقة رخصة الإعلان (هيئة العقار)';

  @override
  String get listingReportReasonHarassment => 'سلوك غير لائق بعد التواصل';

  @override
  String get listingReportReasonFraudFinancial =>
      'احتيال أو ابتزاز أو مطالبة غير قانونية بالدفع';

  @override
  String get listingReportReasonIllegalContent =>
      'محتوى غير قانوني أو نشاط إجرامي خطير';

  @override
  String get listingReportReasonPrivacyViolation =>
      'خرق خصوصية أو إساءة استخدام بيانات شخصية';

  @override
  String get listingReportReasonOther => 'سبب آخر (اكتب تفاصيلك)';

  @override
  String get listingReportLegalDetailsLabel =>
      'شرح قانوني/واقعي (مطلوب لهذا الاختيار)';

  @override
  String get listingReportLegalDetailsRequired =>
      'أضف شرحاً واضحاً (30 حرفاً على الأقل) للسبب المحدد.';

  @override
  String get inAppNotifListingReportTitle => 'بلاغ على إعلانك';

  @override
  String get inAppNotifListingReportBody =>
      'قام مستخدم بتقديم بلاغ. الإعلان يبقى ظاهراً للجمهور حتى تُكمل الإدارة المراجعة.';

  @override
  String get inAppNotifListingReportEscalatedTitle =>
      'عاجل: بلاغات متعددة على إعلانك';

  @override
  String get inAppNotifListingReportEscalatedBody =>
      'بلاغات من عدة مستخدمين مختلفين. وُقف ظهور الإعلان في الرئيسية مؤقتاً ريثما تراجع الإدارة.';

  @override
  String get inAppNotifListingReportOwnerEscalatedTitle =>
      'تنبيه: تصعيد بلاغات على إعلانك';

  @override
  String get inAppNotifListingReportOwnerEscalatedBody =>
      'وُقف ظهور الإعلان في الرئيسية مؤقتاً بسبب بلاغات متعددة من مستخدمين مختلفين. الإدارة تراجع القضية.';

  @override
  String get dashboardToastListingHiddenFromHome =>
      'أُخفيت من الرئيسية — تفعيل «المخفية» لعرضها.';

  @override
  String get dashboardToastListingShownOnHomeAgain =>
      'عاد الإعلان إلى الرئيسية.';

  @override
  String get dashboardToastListingReportWithdrawn => 'سُحب البلاغ المعلّق.';

  @override
  String get dashboardToastMarketRequestHiddenFromHome =>
      'أُخفِي الطلب من الرئيسية.';

  @override
  String get dashboardToastMarketRequestShownOnHomeAgain =>
      'عاد الطلب إلى الرئيسية.';

  @override
  String get propertyDetailsReportWithdrawnSnack => 'سُحب البلاغ المعلّق.';

  @override
  String get propertyDetailsHiddenFromYourHomeSnack => 'أُخفِي من رئيسيتك.';

  @override
  String get propertyDetailsShownOnHomeAgainSnack => 'أُعيد للرئيسية.';

  @override
  String get settingsReportsActivityTitle => 'نشاط البلاغات (على الجهاز)';

  @override
  String settingsReportsActivitySubtitle(
      int listingCount, int requestCount, int events30) {
    return 'إجمالي بلاغات إعلانات: $listingCount · طلبات: $requestCount · أحداث آخر ٣٠ يومًا: $events30';
  }

  @override
  String get marketRequestUrgencyTitle => 'درجة الإلحاح';

  @override
  String get marketRequestUrgencyHint =>
      'مدى استعجال الطلب؟ الدرجة الأعلى تظهر أوّلاً في خليط الرئيسية.';

  @override
  String get marketRequestPriorityFlexible => 'مرن';

  @override
  String get marketRequestPriorityStandard => 'عادي';

  @override
  String get marketRequestPriorityPriority => 'ذو أولوية';

  @override
  String get marketRequestPriorityUrgent => 'مستعجل';

  @override
  String get marketRequestPriorityImmediate => 'طلب فوري';

  @override
  String get inboxSearchHint => 'بحث في الإشعارات…';

  @override
  String get registerTitle => 'إنشاء حساب';

  @override
  String get registerSubtitle => 'اختر نوع الحساب ثم أكمل التسجيل.';

  @override
  String get registerAccountTypeHeading => 'نوع الحساب';

  @override
  String get accountKindIndividual => 'مستخدم عادي (تصفح)';

  @override
  String get accountKindOffice => 'مكتب عقاري (حتى 3 أعضاء)';

  @override
  String get accountKindInstitution => 'مؤسسة عقارية (حتى 6 أعضاء)';

  @override
  String get accountKindCompany => 'شركة عقارية (حتى 12 عضوًا)';

  @override
  String get registerContinue => 'المتابعة للتسجيل';

  @override
  String get accountKindIndependentAdvertiser => 'مستقل (فرد / معلن)';

  @override
  String get accountKindMarketer => 'مسوق عقاري';

  @override
  String get registerOrgModeSectionTitle => 'إعداد المنشأة';

  @override
  String get registerOrgModeCreate => 'إنشاء منشأة جديدة (أنت المالك والمدير)';

  @override
  String get registerOrgModeJoin => 'الانضمام إلى منشأة موجودة';

  @override
  String get registerInviteCodeLabel => 'رقم المنشأة أو رمز الدعوة (فال)';

  @override
  String get registerInviteCodeHint => 'أدخل الرمز الذي أعطاك إيّاه المدير';

  @override
  String get registerLookupOrg => 'عرض بيانات المنشأة';

  @override
  String get registerOrgPreviewTitle => 'تأكيد المنشأة';

  @override
  String registerOrgPreviewFal(String code) {
    return 'رمز العرض: $code';
  }

  @override
  String get registerInviteInvalid =>
      'لم يُعثر على الرمز. تأكد مع المدير وحاول مرة أخرى.';

  @override
  String get registerInviteContinueRequiresPreview =>
      'يُرجى عرض بيانات المنشأة قبل المتابعة.';

  @override
  String get registerSignupJoinPendingSnackbar =>
      'تم إنشاء الحساب. بعد تسجيل الدخول يُرسَل طلب الانضمام للمدير للموافقة عليه.';

  @override
  String get registerPendingJoinIntro => 'طلب انضمام عبر التسجيل.';

  @override
  String get registerJoinFlowHint =>
      'بعد إتمام التسجيل وتسجيل الدخول يُرسَل طلب الانضمام إلى مدير المنشأة للموافقة.';

  @override
  String get orgBrowseTitle => 'المنشآت';

  @override
  String get orgBrowseEmpty => 'لا توجد منشآت بعد.';

  @override
  String get orgJoinSubmit => 'طلب الانضمام';

  @override
  String get orgJoinMessageHint => 'رسالة اختيارية';

  @override
  String get orgProfileTitle => 'المنشأة';

  @override
  String orgMembersCount(int count) {
    return '$count أعضاء';
  }

  @override
  String orgFalBadge(String code) {
    return 'فال $code';
  }

  @override
  String get orgSetupTitle => 'تم إنشاء المنشأة';

  @override
  String orgSetupFalLine(String code) {
    return 'رخصة العرض: $code';
  }

  @override
  String get orgSettingsTitle => 'إعدادات المنشأة';

  @override
  String get orgRenewFal => 'تجديد رخصة فال المعروضة';

  @override
  String get orgBuySeats => 'شراء مقاعد إضافية';

  @override
  String get orgAssignPermissionsTitle => 'صلاحيات العضو';

  @override
  String get permManageTeam => 'إدارة الفريق';

  @override
  String get permAddProperties => 'إضافة عقارات';

  @override
  String get permAddAds => 'إضافة إعلانات';

  @override
  String get permViewMarket => 'السوق';

  @override
  String get permViewProfile => 'صفحتي';

  @override
  String get permAccessChat => 'الدردشات';

  @override
  String get permEditOrgSettings => 'إعدادات المنشأة';

  @override
  String get permViewAnalytics => 'الإحصائيات';

  @override
  String get orgListingOrgTap => 'المنشأة';

  @override
  String get manageMembersTitle => 'إدارة الأعضاء';

  @override
  String get tabActiveMembers => 'نشطون';

  @override
  String get tabBanned => 'محظورون';

  @override
  String get tabAlumni => 'مغادرون';

  @override
  String get tabLeaveRequests => 'طلبات الخروج';

  @override
  String get orgRejectReasonHint => 'سبب اختياري (يظهر لمقدم الطلب)';

  @override
  String get deskTabTeamDashboard => 'لوحة الفريق';

  @override
  String get deskTabTeamInventory => 'إعلانات وطلبات الفريق';

  @override
  String get deskTabTeamInventoryListings => 'الإعلانات';

  @override
  String get deskTabTeamInventoryMarketingRequests => 'طلبات التسويق';

  @override
  String get deskTabTeamInventoryMarketRequests => 'طلبات السوق';

  @override
  String get deskTabTeamInventoryEmpty =>
      'لا توجد إعلانات أو طلبات لهذا الفريق بعد.';

  @override
  String get deskTabTeamInventoryLoadError =>
      'تعذر تحميل عناصر الفريق. اسحب للتحديث.';

  @override
  String get deskTabTeamInventoryUntitled => 'بدون عنوان';

  @override
  String get ownerDeskManageListingsInMyPage =>
      'إدارة إعلاناتك وطلبات التسويق من تبويب «صفحتي» في الشريط السفلي.';

  @override
  String get deskTabRolesPermissions => 'الصلاحيات';

  @override
  String get deskTabTeamAnalytics => 'إحصائيات';

  @override
  String get deskTabReportsDesk => 'تقارير وتصدير';

  @override
  String get deskTabAnalyticsReports => 'التقارير';

  @override
  String get appBarOrgJoinRequestsTooltip => 'طلبات انضمام معلّقة';

  @override
  String get orgTeamDeskTitle => 'إدارتي — المنشأة';

  @override
  String get orgStatActiveMembers => 'أعضاء نشطون';

  @override
  String get orgStatPendingJoin => 'طلبات معلّقة';

  @override
  String get orgStatOrgListings => 'عقارات الفريق';

  @override
  String get orgStatOrgAds => 'إعلانات الفريق';

  @override
  String get orgLeaderboardTitle => 'ترتيب الأعضاء';

  @override
  String get orgLeaderboardProps => 'عقارات';

  @override
  String get orgLeaderboardAds => 'إعلانات';

  @override
  String get orgLeaderboardRank => 'الترتيب';

  @override
  String get orgRolesPickMember => 'اختر زميلاً';

  @override
  String get orgRolesEditPermissions => 'تعديل الصلاحيات';

  @override
  String get orgExportReport => 'تصدير التقرير';

  @override
  String get orgExportCsv => 'مشاركة ملخص CSV';

  @override
  String get orgAnalyticsEmpty => 'لا بيانات إحصائية بعد.';

  @override
  String get organalyticsSoldRented => 'مباع / مؤجر (تقديري)';

  @override
  String get organalyticsScore => 'الدرجة';

  @override
  String get permManageTeamHelp =>
      'قبول أو رفض طلبات الانضمام، تعديل الصلاحيات، الحظر أو الإزالة.';

  @override
  String get permAddPropertiesHelp => 'إنشاء ونشر عقارات جديدة باسم المنشأة.';

  @override
  String get permAddAdsHelp =>
      'إنشاء إعلانات جانبية أو ترويجية حيث تسمح صلاحيتك.';

  @override
  String get permViewMarketHelp => 'فتح تبويب السوق العقاري العام.';

  @override
  String get permViewProfileHelp => 'الوصول إلى صفحتك الشخصية داخل التطبيق.';

  @override
  String get permAccessChatHelp =>
      'استخدام دردشة الفريق والرسائل المباشرة بين الأعضاء.';

  @override
  String get permEditOrgSettingsHelp =>
      'تعديل بيانات المنشأة والهوية وإعدادات لوحة الإدارة.';

  @override
  String get permViewAnalyticsHelp =>
      'عرض لوحات الفريق والرسوم البيانية والتقارير.';

  @override
  String get permAddListingRequests => 'طلبات عقارية';

  @override
  String get permAddListingRequestsHelp =>
      'إضافة طلبات شراء أو إيجار تظهر في خليط الرئيسية.';

  @override
  String get permEditProperties => 'تعديل العقارات';

  @override
  String get permEditPropertiesHelp => 'تعديل أو حذف أي عقار تابع للمنشأة.';

  @override
  String get permManageSubscription => 'إدارة الاشتراك';

  @override
  String get permManageSubscriptionHelp =>
      'شراء مقاعد إضافية، تجديد رمز العرض، وإدارة الباقة.';

  @override
  String get permExportData => 'تصدير البيانات';

  @override
  String get permExportDataHelp =>
      'تصدير ملخصات الفريق إلى CSV أو مشاركة تقارير من التحليلات.';

  @override
  String get permInviteMembers => 'دعوة أعضاء';

  @override
  String get permInviteMembersHelp =>
      'عرض رمز الدعوة/فال وتجديده ليتمكن الزملاء من الانضمام.';

  @override
  String get permManageChatRooms => 'إدارة الدردشات';

  @override
  String get permManageChatRoomsHelp => 'إنشاء غرف دردشة للفريق وتعيين مشرفين.';

  @override
  String get permViewMemberActivity => 'نشاط الأعضاء';

  @override
  String get permViewMemberActivityHelp =>
      'عرض سجل النشاط وآخر أفعال زملاء الفريق.';

  @override
  String get deskTabMemberActivity => 'سجل النشاط';

  @override
  String get orgMemberActivityEmpty => 'لا سجلات نشاط لهذه المنشأة بعد.';

  @override
  String get orgMemberActivityUnknownAction => 'نشاط';

  @override
  String get orgMemberLastActivity => 'آخر نشاط';

  @override
  String get inviteMembersTitle => 'دعوة أعضاء';

  @override
  String get inviteMembersBody =>
      'شارك هذا الرمز مع من ينضم من شاشة التسجيل. وهو نفس رمز فال/الدعوة العام للمنشأة.';

  @override
  String get inviteMembersShare => 'مشاركة الرمز';

  @override
  String get inviteMembersRenew => 'إنشاء رمز دعوة جديد';

  @override
  String get inviteMembersRenewHint =>
      'إنشاء رمز جديد يلغي سريان الرمز السابق لمسار الانضمام بالرمز.';

  @override
  String get inviteMembersQrCaption => 'امسح للنقل السريع إلى جهاز آخر.';

  @override
  String get inviteMembersShareHint =>
      'أدخل هذا الرمز عند اختيار «الانضمام إلى منشأة موجودة» في التسجيل.';

  @override
  String get reportsDeskServerSyncHint =>
      'أرقام الفريق والفوترة في القوالب تُحدّث تلقائياً عند ربط استعلامات الخادم. التصدير والطباعة والمشاركة تعمل الآن؛ إدارة المنصّة الشاملة تُفعّل لاحقاً مع سياسات المشروع.';

  @override
  String get subscriptionsMenuHub => 'الاشتراكات والمدفوعات';

  @override
  String get subscriptionsMenuCards => 'بطاقاتي المحفوظة';

  @override
  String get subscriptionsMenuHistory => 'سجل المدفوعات';

  @override
  String get subscriptionsMenuPlans => 'باقات الاشتراك';

  @override
  String get subscriptionsTitle => 'الاشتراكات والمدفوعات';

  @override
  String get subscriptionsTabPlans => 'باقات الاشتراك';

  @override
  String get subscriptionsTabPaymentMethods => 'بطاقات الدفع';

  @override
  String get subscriptionsTabHistory => 'سجل المدفوعات';

  @override
  String get subscriptionsTabTeam => 'مقاعد الفريق';

  @override
  String get subscriptionsTabUsage => 'استهلاك الباقة';

  @override
  String get subscriptionsTabUpgrade => 'ترقية الباقة';

  @override
  String get subscriptionsTabRenewFal => 'تجديد رخصة فال';

  @override
  String get subscriptionsOrgManageTab => 'إدارة الاشتراك';

  @override
  String get subscriptionsBadgeExpired => 'الاشتراك منتهٍ أو يقترب من الانتهاء';

  @override
  String get subscriptionsSar => '﷼';

  @override
  String get subscriptionsMonthly => 'شهرياً';

  @override
  String get subscriptionsYearly => 'سنوياً (خصم ٢٠٪)';

  @override
  String get subscriptionsSubscribeNow => 'اشترك الآن';

  @override
  String get subscriptionsCurrentPlan => 'الباقة الحالية';

  @override
  String subscriptionsRenewsOn(String date) {
    return 'يتجدد في $date';
  }

  @override
  String subscriptionsExpiredOn(String date) {
    return 'انتهى في $date';
  }

  @override
  String get subscriptionsRenew => 'جدّد الاشتراك';

  @override
  String get subscriptionsCancel => 'إلغاء الاشتراك';

  @override
  String get subscriptionsUnlimited => 'غير محدود';

  @override
  String get subscriptionsMembers => 'عدد الأعضاء';

  @override
  String get subscriptionsProperties => 'عدد العقارات';

  @override
  String get subscriptionsAdsPerMonth => 'إعلانات / شهر';

  @override
  String get subscriptionsListingRequests => 'طلبات إدراج';

  @override
  String get subscriptionsFalIncluded => 'رخصة فال متضمنة';

  @override
  String get subscriptionsSupport => 'الدعم الفني';

  @override
  String get subscriptionsAddCard => 'إضافة بطاقة دفع';

  @override
  String get subscriptionsCardSaved => 'تم حفظ البطاقة';

  @override
  String get subscriptionsCardDeleted => 'تم حذف البطاقة';

  @override
  String get subscriptionsDefaultCard => 'افتراضي';

  @override
  String get subscriptionsSetDefault => 'تعيين افتراضي';

  @override
  String get subscriptionsDelete => 'حذف';

  @override
  String get subscriptionsAddCardTitle => 'إضافة بطاقة دفع';

  @override
  String get subscriptionsCardNumber => 'رقم البطاقة';

  @override
  String get subscriptionsCardHolder => 'اسم حامل البطاقة';

  @override
  String get subscriptionsExpiry => 'تاريخ الانتهاء (شهر/سنة)';

  @override
  String get subscriptionsCapsLockOn =>
      'مفتاح الأحرف الكبيرة (Caps Lock) مفعّل — حقول البطاقة تتوقع غالباً أحرفاً لاتينية.';

  @override
  String get subscriptionsCardHolderLatinTitle => 'أحرف لاتينية فقط';

  @override
  String get subscriptionsCardHolderLatinBody =>
      'اكتب اسم حامل البطاقة بالإنجليزية كما على البطاقة. لا يُقبل العربي أو الفارسي في هذا الحقل.';

  @override
  String get subscriptionsCardHolderLatinOk => 'حسناً';

  @override
  String get subscriptionsMoyasarCardFieldHint =>
      'أدخل اسم حامل البطاقة بأحرف لاتينية كبيرة وأرقاماً إنجليزية (0–9) كما هي مطبوعة على البطاقة.';

  @override
  String get subscriptionsCvv => 'رمز الحماية CVV';

  @override
  String get subscriptionsCardLabel => 'تسمية البطاقة (اختياري)';

  @override
  String get subscriptionsSaveCard => 'حفظ البطاقة';

  @override
  String get subscriptionsFieldRequired => 'مطلوب';

  @override
  String get subscriptionsCheckoutTitle => 'ملخص الخدمة';

  @override
  String get subscriptionsLegalNote =>
      'تفعيل هذا الاشتراك يمنحك وصولاً كاملاً وبلا حدود لكافة ميزات الباقة المتقدمة داخل المنصة طوال فترة صلاحية الاشتراك.';

  @override
  String get subscriptionsCreditMadaTitle => 'بطاقة ائتمان / مدى';

  @override
  String get paymentGatewayUnavailable =>
      'تعذّر تفعيل الدفع حالياً. حاول مرة أخرى لاحقاً أو تواصل مع الدعم.';

  @override
  String get subscriptionsPay => 'إتمام الدفع';

  @override
  String get subscriptionsPlanLine => 'الباقة';

  @override
  String get subscriptionsPeriodLine => 'المدة';

  @override
  String get subscriptionsOriginalLine => 'السعر الأصلي';

  @override
  String get subscriptionsDiscountLine => 'الخصم';

  @override
  String get subscriptionsTotalLine => 'الإجمالي';

  @override
  String get subscriptionsPaymentMethod => 'طريقة الدفع';

  @override
  String get subscriptionsPaySavedCard => 'بطاقة محفوظة';

  @override
  String get subscriptionsPayNewCard => 'بطاقة ائتمان / مدى';

  @override
  String get subscriptionsApplePay => 'Apple Pay';

  @override
  String get subscriptionsMadaPay => 'Mada Pay';

  @override
  String get subscriptionsPaymentSuccess => 'تم الدفع بنجاح';

  @override
  String get subscriptionsPaymentFailed => 'فشل الدفع';

  @override
  String get subscriptionsDownloadInvoice => 'تنزيل الفاتورة';

  @override
  String get subscriptionsInvoiceSaved => 'تم حفظ الفاتورة';

  @override
  String get subscriptionsFilterAll => 'الكل';

  @override
  String get subscriptionsFilterSuccess => 'ناجحة';

  @override
  String get subscriptionsFilterPending => 'معلقة';

  @override
  String get subscriptionsFilterFailed => 'فاشلة';

  @override
  String get subscriptionsSearch => 'بحث';

  @override
  String get subscriptionsTxnRef => 'رقم العملية';

  @override
  String get subscriptionsStatus => 'الحالة';

  @override
  String get subscriptionsTeamTitle => 'إدارة أعضاء الفريق';

  @override
  String get subscriptionsSeatsUsed => 'المقاعد المستخدمة';

  @override
  String get subscriptionsAddMember => 'إضافة عضو جديد';

  @override
  String get subscriptionsUpgradeHint =>
      'وصلت للحد الأقصى للمقاعد — رقِّ الباقة.';

  @override
  String get subscriptionsUpgradeCta => 'ترقية الباقة';

  @override
  String get subscriptionsUsageTitle => 'استهلاك الباقة';

  @override
  String get subscriptionsRenewFalBody =>
      'تجديد عرض رخصة فال مرتبط باشتراك نشط. افتح إعدادات المنشأة لتجديد الرمز العام.';

  @override
  String get subscriptionsOpenOrgSettings => 'فتح إعدادات المنشأة';

  @override
  String get subscriptionsDetailsTitle => 'تفاصيل الاشتراك الحالي';

  @override
  String get subscriptionsNoSubscription => 'لا يوجد اشتراك نشط';

  @override
  String get subscriptionsOrgSubscriptionExpired =>
      'اشتراك المنشأة غير نشط. جدّد للحفاظ على تجديد فال وميزات لوحة الإدارة.';

  @override
  String get subscriptionsAuthenticateToPay => 'تأكيد بالبصمة';

  @override
  String get subscriptionsBiometricFailed => 'فشل التحقق بالبصمة أو تم الإلغاء';

  @override
  String get subscriptionsYearlyDiscountNote =>
      'الفوترة السنوية تشمل خصم ٢٠٪ مقارنة بالشهري.';

  @override
  String get subscriptionsExtraSeats => 'شراء مقاعد إضافية';

  @override
  String get subscriptionsSharePaymentLink => 'مشاركة ملخص الدفع';

  @override
  String get subscriptionsSharePaymentSubject => 'دفع اشتراك';

  @override
  String get subscriptionsCheckoutRefundPolicy =>
      'بإتمام الدفع فإنك تؤكد أن الاشتراك يصبح ساري المفعول للباقة والمدة المختارة. لا يُسترد مبلغ الاشتراك بعد إتمام الدفع وفق سياسة الخدمة.';

  @override
  String get subscriptionsMarketingPaywallTitle => 'يلزم اشتراك';

  @override
  String get subscriptionsMarketingPaywallBody =>
      'إجراءات التسويق المرتبطة بالعقود أو التراخيص أو النشر أو إنشاء الإعلانات تتطلب اشتراكاً فعّالاً. اختر باقة وأكمل الدفع، ثم يمكنك المتابعة فوراً.';

  @override
  String get subscriptionsPaywallExpiredTitle => 'الاشتراك غير فعّال';

  @override
  String get subscriptionsPaywallNoAutoRenewBody =>
      'انتهت فترة الاشتراك المدفوعة (بالتاريخ والوقت). لا يُسمح بهذا الإجراء حتى تجدّد الاشتراك. تبقى بياناتك كما هي ويمكنك المتابعة ضمن حدود الباقة المجانية بعد الإغلاق.';

  @override
  String get subscriptionsPaywallAutoRenewFailBody =>
      'تعذّر خصم رسوم التجديد التلقائي (رفض البنك أو عدم كفاية الرصيد). لا يُسمّح بهذا الإجراء حتى ينجح الدفع أو تُجدّد يدوياً. حدّث البطاقة أو افتح الباقات للدفع.';

  @override
  String get subscriptionsPaywallCloseLabel => 'إغلاق';

  @override
  String get subscriptionsPaywallGoPlans => 'الباقات والدفع';

  @override
  String get subscriptionsCancelEndTitle => 'إلغاء الاشتراك';

  @override
  String subscriptionsCancelEndBody(String date) {
    return 'عند الإلغاء يتوقف التجديد التلقائي، وتبقى مزايا باقتك سارية حتى نهاية الفترة المدفوعة ($date).';
  }

  @override
  String get subscriptionsContinue => 'متابعة';

  @override
  String get subscriptionsGoBack => 'رجوع';

  @override
  String get subscriptionsRetentionTitle => 'عرض ولاء لمرة واحدة';

  @override
  String get subscriptionsRetentionBody =>
      'ابقَ معنا: خصم ٢٠٪ على تجديدك القادم إذا أبقيت اشتراكك الآن. يُعرض هذا التنبيه مرة واحدة فقط.';

  @override
  String get subscriptionsRetentionStay => 'الإبقاء على الاشتراك';

  @override
  String get subscriptionsRetentionDecline => 'متابعة الإلغاء';

  @override
  String get subscriptionsChurnTitle => 'ساعدنا على التحسين';

  @override
  String get subscriptionsChurnBody =>
      'ما السبب الرئيسي لإلغاء الاشتراك؟ (اختياري)';

  @override
  String get subscriptionsChurnSkip => 'تخطّي';

  @override
  String get subscriptionsChurnSubmit => 'إرسال وإلغاء الاشتراك';

  @override
  String get subscriptionsChurnReasonPrice => 'السعر';

  @override
  String get subscriptionsChurnReasonFeatures => 'المزايا أو الحدود';

  @override
  String get subscriptionsChurnReasonSupport => 'الدعم';

  @override
  String get subscriptionsChurnReasonOther => 'أخرى';

  @override
  String get subscriptionsChurnDetailHint => 'تفاصيل إضافية (اختياري)';

  @override
  String get opsDeskDeniedTitle => 'دخول غير مصرّح';

  @override
  String get opsDeskDeniedBody => 'هذا التطبيق مخصص لفريق إدارة المنصة فقط';

  @override
  String get opsDeskExit => 'إغلاق التطبيق';

  @override
  String get opsDeskTitle => 'لوحة تشغيل المنصة';

  @override
  String get opsTabTickets => 'التذاكر';

  @override
  String get opsDeskTabReports => 'البلاغات';

  @override
  String get opsDeskTabUsers => 'المستخدمون';

  @override
  String get opsDeskTabTeam => 'فريق التشغيل';

  @override
  String get opsDeskTabLoginAds => 'إعلانات الدخول';

  @override
  String get opsDeskTabBilling => 'الفوترة';

  @override
  String get opsDeskTabNotices => 'الإشعارات';

  @override
  String get opsDeskRoleAll => 'كل صلاحياتي';

  @override
  String get opsDeskRoleSupport => 'الدعم';

  @override
  String get opsDeskRoleCompliance => 'الامتثال';

  @override
  String get opsDeskRoleFinance => 'الفوترة';

  @override
  String get opsDeskGrantTooltip => 'منح صلاحية تشغيل';

  @override
  String get opsDeskRevoke => 'سحب الصلاحية';

  @override
  String get opsDeskSearchHint =>
      'بحث بالاسم أو رقم الهوية / الإقامة أو الجوال';

  @override
  String get opsDeskAiDraft => 'مسودة الذكاء الاصطناعي';

  @override
  String get opsDeskSendReply => 'إرسال الرد';

  @override
  String get opsDeskReplyHint => 'نص الرد (لا ينفّذ دفعاً أو حظراً)';

  @override
  String get opsDeskNoTickets => 'لا تذاكر';

  @override
  String get opsDeskNoReports => 'لا بلاغات مفتوحة';

  @override
  String get opsDeskNoUsers => 'لا نتائج';

  @override
  String get opsDeskSaved => 'تم الحفظ';

  @override
  String get opsDeskForbidden => 'غير مسموح';

  @override
  String get opsDeskOptions => 'الخيارات';

  @override
  String get opsDeskAccept => 'قبول';

  @override
  String get opsDeskDismiss => 'رفض';

  @override
  String get opsDeskFeeSave => 'حفظ السعر';

  @override
  String get opsDeskAdTitleAr => 'عنوان الإعلان (عربي)';

  @override
  String get opsDeskAdTitleEn => 'عنوان الإعلان (إنجليزي)';

  @override
  String get opsDeskAdSubAr => 'وصف الإعلان (عربي)';

  @override
  String get opsDeskAdSubEn => 'وصف الإعلان (إنجليزي)';

  @override
  String get opsDeskAdImage => 'رابط الصورة';

  @override
  String get opsDeskAdLink => 'رابط الوجهة';

  @override
  String get opsDeskAdPublish => 'نشر الإعلان';

  @override
  String get opsDeskAdNew => 'إضافة إعلان جديد';

  @override
  String get opsDeskNoticeUserId => 'المستلم';

  @override
  String get opsDeskNoticeTitleAr => 'عنوان الإشعار (عربي)';

  @override
  String get opsDeskNoticeTitleEn => 'عنوان الإشعار (إنجليزي)';

  @override
  String get opsDeskNoticeBodyAr => 'نص الإشعار (عربي)';

  @override
  String get opsDeskNoticeBodyEn => 'نص الإشعار (إنجليزي)';

  @override
  String get opsDeskNoticeSend => 'إرسال الإشعار';

  @override
  String opsDeskDeniedHello(String name) {
    return 'مرحباً $name';
  }

  @override
  String get opsDeskDeniedHelloGuest => 'مرحباً بك';

  @override
  String get opsDeskDeniedPolite =>
      'يسعدنا وجودك. تطبيق سطح المكتب على ويندوز مخصّص لفريق تشغيل المنصة فقط، وليست لديك صلاحية دخوله. يمكنك متابعة عملك من الويب أو من تطبيق الجوال حسب صلاحياتك في السوق.';

  @override
  String get opsDeskOpenWeb => 'فتح المنصة على الويب';

  @override
  String get opsDeskOpenMobile => 'فتح المنصة للجوال';

  @override
  String get opsDeskModeOps => 'إدارة المنصة';

  @override
  String get opsDeskModeMarket => 'مستخدم السوق';

  @override
  String get opsDeskLoginHint =>
      'دخول فريق تشغيل المنصة فقط. السوق على الويب وتطبيق الجوال.';

  @override
  String get opsDeskUsersHint =>
      'نوع حساب السوق (مسوّق / مكتب / مؤسسة) ليس عضوية فريق التشغيل. أضِف لفريق التشغيل فقط من أيقونة الدرع بعد اختيار الصلاحيات.';

  @override
  String get opsDeskPreviewBeforePublish => 'معاينة قبل الاعتماد';

  @override
  String get opsDeskPreviewWhere => 'موضع الظهور';

  @override
  String get opsDeskDraftLive =>
      'يظهر التعديل هنا كما سيراه المستخدم. راجع الموضع ثم اعتمد.';

  @override
  String get opsDeskApprovePublish => 'اعتماد ونشر';

  @override
  String get opsDeskNoticePreview => 'معاينة الإشعار';

  @override
  String get opsDeskColName => 'الاسم';

  @override
  String get opsDeskColType => 'نوع السوق';

  @override
  String get opsDeskColOps => 'فريق التشغيل';

  @override
  String get opsTitleOwnerIndividual => 'مالك فرد';

  @override
  String get opsTitleMarketer => 'مسوّق عقاري';

  @override
  String get opsTitleOffice => 'مكتب عقاري';

  @override
  String get opsTitleCompany => 'شركة عقارية';

  @override
  String get opsTitleInstitution => 'مؤسسة عقارية';

  @override
  String get opsTitleAgency => 'وكالة عقارية';

  @override
  String get opsTitleUser => 'مستخدم';

  @override
  String get opsDeskTabAudit => 'سجل التدقيق';

  @override
  String get opsDeskResolve => 'إنهاء التذكرة';

  @override
  String get opsDeskPrint => 'طباعة';

  @override
  String get opsDeskNoAudit => 'لا سجلات بعد';

  @override
  String get opsDeskPrintTickets => 'طباعة التذاكر';

  @override
  String get opsDeskPrintAudit => 'طباعة السجل';

  @override
  String get opsDeskRoleDeputy => 'مساعد مدير النظام';

  @override
  String get opsDeskRoleAds => 'الإعلانات';

  @override
  String get opsDeskRolePromo => 'العروض والخصم';

  @override
  String get opsDeskRoleBan => 'الحظر';

  @override
  String get opsDeskRoleTeam => 'إعلانات الفريق';

  @override
  String get opsDeskTabPromos => 'العروض';

  @override
  String get opsDeskTabOpsSettings => 'إعدادات التشغيل';

  @override
  String get opsDeskAdPlacement => 'موضع الإعلان';

  @override
  String get opsDeskAdPlaceLogin => 'شاشات الدخول الكبيرة';

  @override
  String get opsDeskAdPlaceInApp => 'داخل التطبيق للمستخدمين';

  @override
  String get opsDeskAdPlaceTeam => 'لفريق التشغيل';

  @override
  String get opsDeskAdPlaceSupport => 'بطاقات الدعم';

  @override
  String get opsDeskPromoCode => 'رمز الخصم';

  @override
  String get opsDeskPromoValue => 'النسبة أو القيمة';

  @override
  String get opsDeskPromoSave => 'حفظ العرض';

  @override
  String get opsDeskBan => 'حظر';

  @override
  String get opsDeskLiftBan => 'فك الحظر';

  @override
  String get opsDeskBanReason => 'سبب الحظر';

  @override
  String get opsDeskBroadcastTeam => 'إرسال للفريق كله';

  @override
  String get opsDeskSettingsHint =>
      'لغة ومظهر لوحة التشغيل — مستقل عن إعدادات السوق على الويب والجوال.';

  @override
  String get opsDeskFilterAll => 'الكل';

  @override
  String get opsDeskFilterActive => 'نشط (7 أيام)';

  @override
  String get opsDeskFilterInactive => 'غير نشط';

  @override
  String get opsDeskFilterIdle => 'خامل (30 يوماً)';

  @override
  String get opsDeskFilterBanned => 'محظور';

  @override
  String get opsDeskFilterLocked => 'مقفل عن التطبيق';

  @override
  String get opsDeskFilterPending => 'بانتظار التفعيل';

  @override
  String get opsDeskFilterStaff => 'فريق التشغيل';

  @override
  String get opsDeskFilterOffice => 'مكتب عقاري';

  @override
  String get opsDeskFilterCompany => 'شركة عقارية';

  @override
  String get opsDeskFilterInstitution => 'مؤسسة عقارية';

  @override
  String get opsDeskFilterMarketer => 'مسوّق';

  @override
  String get opsDeskFilterOwner => 'مالك فرد';

  @override
  String get opsDeskAddToTeam => 'إضافة لفريق التشغيل';

  @override
  String get opsDeskOnTeam => 'ضمن الفريق';

  @override
  String get opsDeskTerminateSessions => 'إنهاء جلسات الدخول';

  @override
  String get opsDeskSendNoticeTo =>
      'إرسال إشعار لهذا المستخدم — افتح تبويب الإشعارات';

  @override
  String get opsDeskCopyId => 'نسخ رقم الهوية / الإقامة';

  @override
  String get opsDeskTabIntel => 'النشاط والمبيعات';

  @override
  String get opsDeskTabCampaigns => 'حملات الدفع والإشعارات';

  @override
  String get opsDeskMostLogins => 'الأكثر دخولاً';

  @override
  String get opsDeskMostSales => 'الأكثر مبيعاً';

  @override
  String get opsDeskPrintUsers => 'طباعة المستخدمين';

  @override
  String get opsDeskPrintIntel => 'طباعة النشاط';

  @override
  String get opsDeskPrintCampaigns => 'طباعة الحملات';

  @override
  String get opsDeskCampaignMedia => 'رابط صورة أو فيديو بجانب الإشعار';

  @override
  String get opsDeskCampaignDeep => 'الوجهة عند الضغط';

  @override
  String get opsDeskCampaignAudience => 'صفة المستلم';

  @override
  String get opsDeskCampaignAllTypes => 'كل أنواع الحسابات';

  @override
  String get opsDeskCampaignSave => 'جدولة الحملة';

  @override
  String get opsDeskCampaignSendNow => 'إرسال الآن';

  @override
  String get opsDeskCampaignStarts => 'بداية الإرسال';

  @override
  String get opsDeskCampaignEnds => 'نهاية الحملة (تُحذف بعدها)';

  @override
  String get opsDeskCampaignTarget => 'اسم أو رقم هوية (اختياري)';

  @override
  String get opsDeskTeamActive => 'نشط في الفريق';

  @override
  String get opsDeskTeamInactive => 'موقوف في الفريق';

  @override
  String get opsDeskLogins => 'دخول';

  @override
  String get opsDeskLogouts => 'خروج';

  @override
  String get opsDeskSales => 'مبيعات ناجحة';

  @override
  String get opsDeskLastLogin => 'آخر دخول';

  @override
  String get opsDeskLastLogout => 'آخر خروج';

  @override
  String get opsDeskVerification => 'التحقق';

  @override
  String get opsDeskCampaignSent => 'أُرسل';

  @override
  String get opsDeskNoCampaigns => 'لا حملات بعد';

  @override
  String get opsDeskNoIntel => 'لا بيانات كافية بعد';

  @override
  String get opsDeskFilterOnline => 'متصل الآن';

  @override
  String get opsDeskFilterOffline => 'غير متصل';

  @override
  String get opsDeskHoursToday => 'ساعات اليوم';

  @override
  String get opsDeskHours7d => 'ساعات 7 أيام';

  @override
  String opsDeskOnlineNow(int count) {
    return 'متصل الآن: $count';
  }

  @override
  String opsDeskStaffOnline(int count) {
    return 'فريق متصل: $count';
  }

  @override
  String get opsDeskSubsActive => 'اشتراكات نشطة';

  @override
  String get opsDeskSubsPending => 'اشتراكات معلّقة';

  @override
  String get opsDeskDupGateway => 'تكرار معرّف بوابة';

  @override
  String get opsDeskPayStuck => 'مدفوعات معلّقة أكثر من ساعة';

  @override
  String get opsDeskCampaignSendAll =>
      'إرسال للكل (دفعات حتى الاكتمال، بدون سقف 400)';

  @override
  String get opsDeskCampaignIdleNudge =>
      'تذكير الخاملين فقط (أكثر من 30 يوماً) — يستثني النشطين';

  @override
  String get opsDeskCampaignReceipts => 'تقرير الاستلام';

  @override
  String get opsDeskReceiptDelivered => 'وُصل';

  @override
  String get opsDeskReceiptRead => 'قُرئ';

  @override
  String get opsDeskPurged => 'حُذف من صناديق الإشعارات';

  @override
  String get opsDeskIdleHint =>
      'البث العادي لا يشمل من لم ينشط خلال 90 يوماً. استخدم تذكير الخاملين للتواصل معهم بالاسم أو الصفة.';

  @override
  String get opsDeskWatchHint =>
      'مراقبة الاشتراكات والمدفوعات المشبوهة — تصدير وطباعة حسب صلاحية الفوترة.';

  @override
  String get opsDeskTeamTimeHint =>
      'حضور الفريق من جلسات الدخول والخروج. مهلة الخمول على ويندوز 3 دقائق ثم دقيقة للعدّ ثم تسجيل خروج، وتُحتسب مدة الجلسة.';

  @override
  String get opsDeskWorkHours => 'عمل';

  @override
  String get opsDeskPromoHint =>
      'الكود قد يكون عربياً أو إنجليزياً أو أرقاماً أو رموزاً أو اسماً شائعاً. كل مستخدم مسجّل يستخدم الكود مرة واحدة. الخصم يُحسب في الخادم على الاشتراكات والفواتير والمدفوعات لمرة واحدة.';

  @override
  String get opsDeskPromoKind => 'نوع الخصم';

  @override
  String get opsDeskPromoKindPercent => 'نسبة مئوية';

  @override
  String get opsDeskPromoKindFixed => 'مبلغ ثابت (﷼)';

  @override
  String get opsDeskPromoKindTrial => 'أيام تجربة (لا يغيّر السعر)';

  @override
  String get opsDeskPromoKindBonus => 'مكافأة أول دفعة (خصم ﷼)';

  @override
  String get opsDeskPromoShare => 'مشاركة الكود';

  @override
  String get opsDeskPromoCopied => 'تم نسخ الكود';

  @override
  String get opsDeskPromoUsed => 'مستخدم';

  @override
  String get opsDeskPromoRedemptions => 'من استفاد من الكود';

  @override
  String get opsDeskPromoExport => 'تصدير المستفيدين';

  @override
  String get opsDeskPromoActive => 'مفعّل';

  @override
  String get opsDeskPromoInactive => 'متوقف';

  @override
  String get opsDeskPromoMax => 'حد الاستخدام الكلي (اختياري)';

  @override
  String get opsDeskPromoFilterHint => 'الاسم أو رقم الهوية أو نوع الحساب';

  @override
  String get opsDeskGrantPlan => 'منح باقة';

  @override
  String get opsDeskGrantPlanHint =>
      'اختر الباقة المناسبة لنوع هذا الحساب ثم المدة. المالك الفردي يبقى على الطبقة المجانية ويدفع رسوم الكتالوج. أعضاء الفريق بلا اشتراك يمكنهم استخدام كود خصم أو الدفع من وضع السوق.';

  @override
  String get opsDeskGrantMonths => 'مدة المنح';

  @override
  String get opsDeskGrantMonth1 => 'شهر واحد';

  @override
  String get opsDeskGrantMonth3 => '3 أشهر';

  @override
  String get opsDeskGrantMonth6 => '6 أشهر';

  @override
  String get opsDeskGrantMonth12 => '12 شهراً';

  @override
  String get opsDeskGrantFreeTier =>
      'هذا النوع من الحسابات بلا باقة مدفوعة — السوق مجاني مع رسوم الكتالوج لمرة واحدة.';

  @override
  String get opsDeskGrantConfirm => 'تفعيل الباقة';

  @override
  String get opsDeskGrantOk => 'تم تفعيل الباقة حتى نهاية مدة المنح.';

  @override
  String get checkoutPromoCode => 'كود الخصم';

  @override
  String get checkoutPromoApply => 'تطبيق';

  @override
  String get checkoutPromoApplied => 'تم تطبيق الخصم';

  @override
  String get checkoutPromoRemove => 'إزالة الكود';

  @override
  String get checkoutPromoZero =>
      'هذا الكود يجعل المبلغ صفراً. اطلب من المالية منح الباقة بدل الدفع.';

  @override
  String get promoErrInvalid => 'كود الخصم غير صالح.';

  @override
  String get promoErrUsed => 'سبق أن استخدمت هذا الكود.';

  @override
  String get promoErrExpired => 'انتهت صلاحية كود الخصم.';

  @override
  String get promoErrSoldOut => 'وصل كود الخصم إلى حد الاستخدام.';

  @override
  String get promoErrAudience => 'هذا الكود ليس لنوع حسابك.';

  @override
  String get promoErrNotStarted => 'كود الخصم لم يبدأ بعد.';

  @override
  String get promoErrActiveSub =>
      'لديك اشتراك فعّال — يُستخدم الكود عند التجديد بعد انتهائه.';

  @override
  String get promoErrOtherCampaign =>
      'سبق أن استخدمت كود حملة لا تزال سارية. انتظر حتى تنتهي تلك الحملة.';

  @override
  String get promoErrWrongPlan => 'كود الخصم غير صالح لهذه الباقة.';

  @override
  String get promoErrWrongPeriod => 'كود الخصم غير صالح لهذه الفترة.';

  @override
  String get promoErrBelowMin => 'المبلغ أقل من الحد الأدنى لهذا الكود.';

  @override
  String get checkoutPromoBrowse => 'التحقق من الأكواد المتاحة';

  @override
  String get checkoutPromoChange => 'تغيير';

  @override
  String get checkoutPromoEdit => 'تعديل';

  @override
  String get checkoutPromoUse => 'استعمال';

  @override
  String get checkoutPromoNone => 'لا توجد أكواد خصم متاحة لهذه العملية.';

  @override
  String get checkoutPromoPercentCol => 'النسبة';

  @override
  String get checkoutPromoValidCol => 'الصلاحية';

  @override
  String get checkoutPromoActionCol => 'الإجراء';

  @override
  String get checkoutPromoAvailable => 'متاح';

  @override
  String get checkoutPromoSortHighest => 'الأعلى خصماً';

  @override
  String get checkoutPromoSortExpiring => 'الأقرب انتهاءً';

  @override
  String get checkoutAutoRenew => 'التجديد التلقائي';

  @override
  String checkoutAutoRenewHint(String percent) {
    return 'خصم $percent% يُحسب فوراً عند التفعيل، ويُلغى عند الإيقاف.';
  }

  @override
  String get checkoutBetterPromoNote => 'يوجد كود خصم بنسبة أعلى';

  @override
  String get checkoutWantPromoLink => 'هل تريد استخدام كود خصم؟';

  @override
  String get checkoutPromoCancelIntent => 'إلغاء';

  @override
  String get checkoutPayLockedUntilPromo =>
      'أدخل كوداً صالحاً وأفضل ثم اضغط تطبيق، أو ألغِ استخدام الكود للمتابعة بالدفع.';

  @override
  String get autoRenewFailedTitle => 'تعذّر التجديد التلقائي';

  @override
  String autoRenewFailedBody(String planName) {
    return 'عزيزنا العميل، تعذر تجديد اشتراكك التلقائي لباقة $planName نظراً لعدم توفر رصيد كافٍ في بطاقتك. يرجى تحديث بيانات الدفع لتجنب انقطاع الخدمة.';
  }

  @override
  String get checkoutAutoPayBetter =>
      'خصم الدفع التلقائي أفضل. أوقف التجديد التلقائي لاستخدام هذا الكود، أو أبقِ التجديد التلقائي.';

  @override
  String checkoutAutoPayDiscountLine(String percent) {
    return 'خصم الدفع التلقائي ($percent%)';
  }

  @override
  String checkoutPromoDiscountLine(String code) {
    return 'خصم كود: $code';
  }

  @override
  String get checkoutAutoRenewDiscountPlain => 'خصم تفعيل التجديد التلقائي';

  @override
  String get checkoutPromoCodeDiscountPlain => 'خصم كود الخصم';

  @override
  String get trialLearnMore => 'للمزيد اضغط هنا';

  @override
  String get trialDetailsTitle => 'تفاصيل الفترة التجريبية';

  @override
  String get trialStatusActive => 'مفعّلة الآن';

  @override
  String get trialLimitListing => 'الإعلانات العقارية';

  @override
  String get trialLimitTeam => 'أعضاء الفريق';

  @override
  String get trialLimitRequests => 'طلبات السوق';

  @override
  String get trialLimitListingValue => '1';

  @override
  String get trialLimitTeamValue => 'غير مشمول';

  @override
  String get trialLimitRequestsValue => 'غير محدود';

  @override
  String get opsDeskPromoCampaign => 'اسم الحملة';

  @override
  String get opsDeskPromoCampaignHint =>
      'الأكواد ضمن نفس الحملة تشترك في النافذة. من استخدم كود حملة سارية لا يستخدم حملة أخرى حتى تنتهي.';

  @override
  String get opsDeskPromoCodeHint =>
      'اكتب الكود كما سيدخله المستخدم: عربي أو إنجليزي أو أرقام أو رموز. لا نحوّله لأحرف إنجليزية كبيرة لأن ذلك يفسد الحروف العربية.';

  @override
  String get opsDeskPromoValueHint =>
      'نسبة 1–100 أو مبلغ برمز ﷼ للخصم الثابت. القيمة تُحفظ وتُنسَّق كمال — لا تُثبَّت في النص.';

  @override
  String get opsDeskPromoWindowHint =>
      'تبدأ وتنتهي في التاريخ والوقت المحددين. بعد النهاية يتوقف الكود فوراً.';

  @override
  String get opsDeskPromoStarts => 'يسري من';

  @override
  String get opsDeskPromoEnds => 'ينتهي في';

  @override
  String get opsDeskExportExcel => 'إكسل';

  @override
  String get opsDeskTicketRequester => 'طالب الدعم';

  @override
  String get opsDeskTicketAssignee => 'المختص';

  @override
  String get opsDeskGrantIndividualWhy =>
      'المالك الفردي والمستخدم العادي لا يُباعان باقة شهرية/سنوية. السوق مجاني ويدفعون رسوم الكتالوج عند النشر. منح باقة مسوّق/مكتب يعطيهم منتجاً لا يناسب صفتهم.';

  @override
  String get opsDeskTicketWelcome => 'فتح وترحيب';

  @override
  String get opsDeskNationalId => 'رقم الهوية / الإقامة';

  @override
  String get opsDeskPhone => 'الجوال';

  @override
  String get opsDeskLicense => 'رقم الرخصة';

  @override
  String get opsDeskNoticePickHint =>
      'اختر المستلم من تبويب المستخدمين — لا يُعرض رمز النظام';

  @override
  String get opsDeskCopiedNationalId => 'تم نسخ رقم الهوية / الإقامة';

  @override
  String get opsDeskRoleOwner => 'مدير المنصة';

  @override
  String get opsDeskVerifyPending => 'بانتظار التحقق';

  @override
  String get opsDeskVerifyNone => 'غير موثّق';

  @override
  String get opsDeskVerifyRejected => 'مرفوض';

  @override
  String get opsDeskTicketKindComplaint => 'شكوى';

  @override
  String get opsDeskTicketKindSuggestion => 'اقتراح';

  @override
  String get opsDeskTicketStatusOpen => 'مفتوحة';

  @override
  String get opsDeskTicketStatusResolved => 'مغلقة';

  @override
  String get opsDeskTicketStatusEscalated => 'مُصعَّدة';

  @override
  String get opsDeskPulseTotal => 'كل المستخدمين';

  @override
  String get opsDeskPulseOnline => 'متصل الآن';

  @override
  String get opsDeskPulseIdle => 'خامل 30 يوماً';

  @override
  String get opsDeskPulseIncomplete => 'بيانات ناقصة';

  @override
  String get opsDeskPulseFalExpired => 'رخصة منتهية';

  @override
  String get opsDeskPulseFalExpiring => 'رخصة خلال 7 أيام';

  @override
  String get opsDeskPulseSubExpired => 'اشتراك منتهٍ';

  @override
  String get opsDeskPulseSubExpiring => 'اشتراك ينتهي خلال 7 أيام';

  @override
  String get opsDeskPulseGuests => 'ضيوف 7 أيام';

  @override
  String get opsDeskWatchList => 'قائمة المراقبة';

  @override
  String get opsDeskWatchNotify => 'إشعار لهذه القائمة';

  @override
  String get opsDeskPatchProfile => 'استكمال / تصحيح البيانات';

  @override
  String get opsDeskPatchSaved => 'حفظ البيانات';

  @override
  String get photographerJoinTitle => 'انضم كمصور عقاري';

  @override
  String get photographerJoinIntro =>
      'التسجيل طبقة فوق حسابك الحالي (مالك أو مسوّق). لا يُستبدل دورك ولا تُخلط تبويبات صفحتي. المراجعة خلال 24 ساعة.';

  @override
  String get photographerDisplayName => 'الاسم الظاهر';

  @override
  String get photographerNationalId => 'رقم الهوية / الإقامة';

  @override
  String get photographerCommercialRegister => 'السجل التجاري (اختياري)';

  @override
  String get photographerCity => 'المدينة';

  @override
  String get photographerBio => 'نبذة وأعمال سابقة (مستحسن)';

  @override
  String get photographerPhotoRate => 'سعر جلسة الصور';

  @override
  String get photographerVideoRate => 'سعر الفيديو';

  @override
  String get photographerTourRate => 'سعر الجولة ثلاثية الأبعاد';

  @override
  String get photographerUploadPortfolio => 'رفع شهادات أو أعمال سابقة';

  @override
  String get photographerAcceptPolicy => 'أوافق على سياسة الخدمة والأسعار';

  @override
  String get photographerPolicyRequired => 'الموافقة على سياسة الخدمة مطلوبة.';

  @override
  String get photographerSubmitJoin => 'إرسال طلب التسجيل';

  @override
  String get photographerJoinSubmitted =>
      'وُجد طلبك. يُراجع يدوياً خلال 24 ساعة.';

  @override
  String get photographerStatusPending => 'بانتظار المراجعة';

  @override
  String get photographerStatusVerified => 'مصور موثّق';

  @override
  String get photographerStatusRejected => 'لم يُقبل الطلب';

  @override
  String get photographerReviewSla =>
      'المراجعة اليدوية خلال 24 ساعة. بعد القبول تظهر في قائمة المصورين المتاحين.';

  @override
  String get photographerHubTitle => 'صفحتي كمصور';

  @override
  String get photographerTabIncoming => 'طلبات واردة';

  @override
  String get photographerTabActive => 'طلبات جارية';

  @override
  String get photographerTabDone => 'جلسات مكتملة';

  @override
  String get photographerTabPortfolio => 'أعمالي السابقة';

  @override
  String get photographerTabCalendar => 'التقويم';

  @override
  String get photographerBookFlowHint =>
      'اختر الخدمات والسعر يظهر من تعريفة المصور. بعد الإرسال ينتقل الطلب إلى تبويب واردة المصور. القبول خلال 24 ساعة يعني الاتفاق على السعر، ثم يرفع الوسائط ضمن الحد المتفق عليه.';

  @override
  String get photographerIncomingHint =>
      'القبول خلال 24 ساعة = اتفاق على السعر المعروض. بعدها يظهر الطلب في الجارية لرفع الصور/الفيديو/الجولة حسب ما طُلب فقط.';

  @override
  String get photographerQuoteTitle => 'تأكيد طلب التصوير والسعر';

  @override
  String photographerQuoteBody(String name, String amount) {
    return 'الطلب إلى $name. السعر المعروض $amount. القبول من المصور يُعدّ اتفاقًا. يظهر الطلب في وارداته.';
  }

  @override
  String get photographerQuoteAgreed => 'السعر المتفق عليه';

  @override
  String photographerDistanceKm(String km) {
    return '$km كم';
  }

  @override
  String photographerPhotoLimit(int count) {
    return 'الحد الأقصى للصور في هذا الطلب $count.';
  }

  @override
  String photographerDeliverCaps(int photos, int videos) {
    return 'الحد: $photos صور، $videos فيديو';
  }

  @override
  String get photographerCalendarEmpty => 'لا جلسات في هذا اليوم.';

  @override
  String photographerCalendarCapRemaining(int left, int cap) {
    return 'قبول اليوم: المتبقي $left من $cap';
  }

  @override
  String photographerAcceptWindow(String left) {
    return 'متبقي للرد: $left';
  }

  @override
  String get photographerAcceptWindowExpired =>
      'انتهت مهلة 24 ساعة وأُلغي الطلب.';

  @override
  String get photographerPickPhotos => 'اختيار الصور';

  @override
  String get photographerPickVideo => 'رفع فيديو';

  @override
  String get photographerVideoPicked => 'تم اختيار فيديو';

  @override
  String get photographerTourReady => 'الجولة جاهزة';

  @override
  String get photographerDeliverNeedPhotos => 'أضف صوراً قبل التسليم.';

  @override
  String get photographerDeliverNeedVideo =>
      'ارفع فيديو لأن الطلب يشمل تصوير فيديو.';

  @override
  String get photographerDeliverNeedTour =>
      'ابنِ الجولة الداخلية لأن الطلب يشمل جولة 3D.';

  @override
  String get inAppTourEngineHint =>
      'جولة تفاعلية داخل التطبيق (صور متصلة بنقاط انتقال). رابط Matterport الخارجي يبقى خياراً إضافياً وليس محركاً سحابياً مدمجاً.';

  @override
  String get inAppTourPanHint => 'حرّك بإصبعين للتكبير والتنقّل داخل المشهد';

  @override
  String get photographerSlaOverdue => 'تجاوز 24 ساعة — راجع يدوياً';

  @override
  String photographerSessionsOnDay(int count) {
    return '$count جلسة في هذا اليوم';
  }

  @override
  String get photographerEmptyTab => 'لا توجد عناصر هنا بعد';

  @override
  String get photographerEmptyPortfolio =>
      'سيظهر معرض أعمالك بعد تسليم أول جلسة.';

  @override
  String get photographerAccept => 'قبول';

  @override
  String get photographerDecline => 'رفض';

  @override
  String get photographerDeclineTitle => 'رفض الطلب';

  @override
  String get photographerDeclineReason => 'سبب الرفض';

  @override
  String get photographerDeclineConfirm => 'تأكيد الرفض';

  @override
  String get photographerUploadMedia => 'رفع الوسائط المطلوبة';

  @override
  String get photographerDeliverTitle => 'تسليم العمل';

  @override
  String get photographerDeliverConfirm => 'تسليم العمل';

  @override
  String get photographerTechnicalNotes => 'وصف فني (اختياري)';

  @override
  String get photographerNeedListing =>
      'اربط الطلب بإعلان محفوظ قبل رفع الوسائط.';

  @override
  String get photographerDailyCapTitle => 'حد القبول اليومي';

  @override
  String get photographerShootFallback => 'طلب تصوير';

  @override
  String get photographerBookTitle => 'طلب تصوير احترافي';

  @override
  String get photographerKindPhotos => 'صور';

  @override
  String get photographerKindVideo => 'فيديو';

  @override
  String get photographerKindTour => 'جولة 3D';

  @override
  String get photographerPickSlot => 'اختيار التاريخ والوقت';

  @override
  String get photographerDirectoryEmpty =>
      'لا يوجد مصورون موثّقون حالياً. يمكنك الانضمام من إدارتي.';

  @override
  String get photographerSendRequest => 'إرسال الطلب';

  @override
  String get photographerRequestSent =>
      'أُرسل الطلب إلى واردة المصور. أمامه 24 ساعة للقبول أو الرفض. القبول يعني الاتفاق على السعر ثم رفع الوسائط ضمن الحد المتفق عليه.';

  @override
  String get photographerQueuedUntilPublish =>
      'حُفظ اختيار المصور محلياً ويُرسل بعد حفظ الإعلان.';

  @override
  String get photographerCertifiedTooltip => 'مصور معتمد';

  @override
  String get photographerOpenWorkspace => 'فتح صفحتي كمصور';

  @override
  String get photographerJoinCta => 'مصور عقاري';

  @override
  String get photographerRequestFromMedia => 'طلب تصوير احترافي';

  @override
  String get inAppTourBuild => 'بناء جولة داخلية';

  @override
  String get inAppTourBadge => 'جولة افتراضية';

  @override
  String get inAppTourOpen => 'عرض الجولة الافتراضية';

  @override
  String get developerComingSoonTitle => 'المطور العقاري';

  @override
  String get developerComingSoonBody =>
      'خدمة المطور العقاري قيد التطوير وستتوفر قريباً. يمكنك تسجيل اهتمامك وسنوافيك عند الإطلاق.';

  @override
  String get developerInterestName => 'الاسم';

  @override
  String get developerInterestEmail => 'البريد الإلكتروني';

  @override
  String get developerInterestType => 'نوع التطوير المطلوب';

  @override
  String get developerInterestSubmit => 'تسجيل الاهتمام';

  @override
  String get developerInterestSkip => 'لاحقاً';

  @override
  String get developerInterestSaved => 'سجّلنا اهتمامك وسنوافيك عند الإطلاق.';

  @override
  String listingInventoryCapHint(int used, int max) {
    return 'الإعلانات والطلبات: $used من $max';
  }

  @override
  String get completedDealsFilter30d => 'آخر 30 يوماً';

  @override
  String get completedDealsFilterYear => 'آخر سنة';

  @override
  String get completedDealsFilterAll => 'الكل';

  @override
  String get regaManualEntry => 'إدخال يدوي كامل';

  @override
  String get regaManualLicenseNo => 'رقم الرخصة';

  @override
  String get regaManualDeedNo => 'رقم الصك';

  @override
  String get regaManualPrice => 'السعر';

  @override
  String get regaManualCity => 'المدينة';

  @override
  String get regaManualExpiry => 'تاريخ الانتهاء';

  @override
  String get regaManualImage => 'صورة الرخصة (دليل)';

  @override
  String get regaManualSave => 'اعتماد الإدخال اليدوي';

  @override
  String get photographerDialogCancel => 'إلغاء';

  @override
  String get photographerDialogSave => 'حفظ';

  @override
  String photographerFilesCount(int count) {
    return '$count ملف';
  }

  @override
  String photographerRatingLine(String avg, int count) {
    return '$avg ($count)';
  }

  @override
  String get opsDeskTabPhotographers => 'مصورون';

  @override
  String plusInventoryTooltip(int remaining, int max) {
    return 'المتبقي $remaining من $max';
  }

  @override
  String get listingOfficialRegaBenchTitle => 'مرجع الهيئة العامة للعقار';

  @override
  String listingOfficialRegaBenchSale(
      String city, String type, String amount, int deals, String period) {
    return 'متوسط سعر المتر في $city لنوع $type: $amount — من $deals صفقة ($period). مرجع سوقي وليس إلزاماً لتسعيرتك.';
  }

  @override
  String listingOfficialRegaBenchRent(
      String city, String type, String amount, int deals, String period) {
    return 'متوسط الإيجار في $city لنوع $type: $amount — من $deals عقد ($period). مرجع سوقي وليس إلزاماً لتسعيرتك.';
  }

  @override
  String get marketInsightsOfficialRegaTitle => 'مؤشرات الهيئة (بيع)';

  @override
  String get marketInsightsOfficialRegaHint =>
      'متوسط سعر المتر حسب أحدث نشرة مفتوحة للهيئة العامة للعقار. لا يُستبدل ببيانات منصتك.';

  @override
  String get formExitKeepEditing => 'تحرير';

  @override
  String get formExitSaveDraft => 'حفظ';

  @override
  String get formExitLeave => 'خروج';

  @override
  String get formExitBody =>
      'لم يُنشر بعد. تابع التحرير من موضعك الحالي، أو احفظ المسودة على هذا الجهاز لهذه الجلسة فقط، أو اخرج وامسح الحقول.';

  @override
  String get formExitDraftSaved =>
      'حُفظت البيانات التي أدخلتها كمسودة على هذا الجهاز. يمكنك العودة لآخر حقل وصلت إليه وإكمال الإدخال. المسودة لا تُرسل إلى قاعدة البيانات، وتُحذف تلقائياً عند تسجيل الخروج. اختيار «خروج» لاحقاً يمسح الحقول كلها.';

  @override
  String get formExitLeaveTitle => 'الخروج ومسح الحقول؟';

  @override
  String get formExitLeaveBody =>
      'سيُمسح كل ما أدخلته في الحقول. لن تُحفظ كمسودة على هذا الجهاز. أكّد للخروج، أو ألغِ للبقاء في موضعك الحالي.';

  @override
  String get formExitConfirm => 'تأكيد';

  @override
  String get formExitCancel => 'إلغاء';

  @override
  String get formExitCleared =>
      'مُسحت كل البيانات التي أدخلتها في الحقول. لم تُحفظ كمسودة.';

  @override
  String get deedDuplicateActive =>
      'رقم الصك هذا مستخدم في إعلان بيع أو مزاد أو استثمار ما زال قائماً ولم تُنهَ صفقته. لا يُسمح بإعلان ثانٍ بنفس الصك حتى إغلاق الصفقة السابقة.';

  @override
  String get deedNumberGovHint =>
      'يُفحص الرقم الآن داخل التطبيق. لاحقاً سيُربط بالتحقق الحكومي من بيانات الصك، ويُبلَّغ مكتب إدارة المشروع عند التعارض.';

  @override
  String get capsLockOn => 'Caps Lock مفعّل';

  @override
  String get paymentSubscriptionActivated => 'تم الدفع وتفعيل الاشتراك.';

  @override
  String get paymentConfirming => 'تم استلام الدفع وجارٍ تأكيد العملية.';

  @override
  String get paymentNotActivated => 'تعذر إكمال الدفع، ولم يتم تفعيل الاشتراك.';

  @override
  String get planNotForAccount => 'هذه الباقة غير متاحة لنوع حسابك.';

  @override
  String get paymentAmountMismatchReview =>
      'المبلغ غير متطابق، تم إيقاف العملية للمراجعة.';

  @override
  String get paymentTrustNoCardStore =>
      'لا نخزّن رقم البطاقة ولا رمز CVV. الاشتراك يُفعَّل بعد تأكيد بوابة الدفع، وليس بمجرد الضغط على الدفع.';

  @override
  String get invoiceVatInclusiveNote =>
      'المبلغ المعروض هو الإجمالي النهائي. الأسعار في النظام شاملة أي ضريبة مطبّقة، ولا تُضاف ضريبة إضافية تلقائياً.';

  @override
  String get invoiceBreakdownSubtotal => 'قبل الخصم';

  @override
  String get invoiceBreakdownDiscount => 'الخصم';

  @override
  String get invoiceOfficialNo => 'رقم الفاتورة';

  @override
  String get invoiceHideFromLedger => 'إخفاء من السجل';

  @override
  String get invoiceHideConfirmTitle => 'إخفاء الفاتورة من السجل؟';

  @override
  String get invoiceHideConfirmBody =>
      'لن تُحذف العملية مالياً. تبقى في قاعدة البيانات للمراجعة، وتُخفى من عرضك فقط.';

  @override
  String get invoiceHiddenOk => 'أُخفيت من السجل';

  @override
  String get invoicePaymentReference => 'مرجع الدفع';

  @override
  String get invoiceTechnicalSection => 'تفاصيل تقنية';

  @override
  String get invoiceUnavailable => 'غير متوفر';

  @override
  String get invoiceFeesLine => 'الرسوم';

  @override
  String get invoiceVatLine => 'الضريبة';

  @override
  String get invoicePeriodStart => 'بداية الاشتراك';

  @override
  String get invoiceSubscriptionEnd => 'نهاية الاشتراك';

  @override
  String get invoiceCurrency => 'العملة';

  @override
  String get invoiceQrHint => 'امسح الرمز للتحقق من رقم الفاتورة الرسمي.';

  @override
  String get invoiceViewDetails => 'عرض الفاتورة';

  @override
  String get invoiceStatusPaid => 'مدفوعة';

  @override
  String get offerSheetPhotographerApprovalTitle => 'اعتماد المصوّر مطلوب';

  @override
  String get offerSheetPhotographerApprovalBody =>
      'هذا العرض يشمل التصوير. يجب اعتماد حسابك كمصوّر عقاري قبل تقديمه.';

  @override
  String get offerSheetLater => 'لاحقًا';

  @override
  String get offerSheetRegisterPhotographer => 'التسجيل كمصوّر';

  @override
  String get offerSheetPhotographerPlanTitle => 'اشتراك المصوّر مطلوب';

  @override
  String get offerSheetPhotographerPlanBody =>
      'طلب المالك يشترط مصوّرًا عقاريًا. اشترك في باقة المصوّر للعودة إلى هذا العرض وإرساله.';

  @override
  String get offerSheetCancel => 'إلغاء';

  @override
  String get offerSheetPhotographerPlans => 'اشتراك المصوّر';

  @override
  String get offerSheetOwnerChoseOther =>
      'تعذّر الإشعار: المالك اختار مسوّقاً آخر.';

  @override
  String get offerSheetReminderWait =>
      'لا يمكن إرسال تنبيه آخر قبل مرور 24 ساعة.';

  @override
  String get offerSheetOfferInactive => 'هذا العرض لم يَعد نشطاً.';

  @override
  String get offerSheetReminderFailed => 'تعذّر إرسال إشعار آخر الآن.';

  @override
  String get offerSheetReminderSent => 'تم إرسال تنبيه آخر للمالك.';

  @override
  String get offerSheetReminderSendFailed =>
      'تعذّر إرسال الإشعار. حاول لاحقاً.';

  @override
  String offerSheetMinutesOnly(int count) {
    return '$count دقيقة';
  }

  @override
  String offerSheetHoursOnly(int count) {
    return '$count ساعة';
  }

  @override
  String offerSheetHoursMinutes(int hours, int minutes) {
    return '$hoursس $minutesد';
  }

  @override
  String get offerSheetMarketerFallback => 'المسوق';

  @override
  String get offerSheetAdvertiserFallback => 'المعلن صاحب هذا الطلب';

  @override
  String offerSheetPledge(String marketer, String owner) {
    return 'نعم أنا $marketer. أقر وأتعهد بعدم مطالبة مالك المنصة أو من في حكمه بأي حق إذا لم يقبل عرضي المعلن $owner. وأخلي مسؤولية المنصة عن عدم اختياري بين المسوقين، ويُحفظ هذا الإقرار لدى الإدارة.';
  }

  @override
  String get offerSheetShareLocation =>
      'أسمح بحفظ موقعي الحالي مع هذا العرض أثناء استخدام التطبيق فقط، ليظهر قرب العرض. بدون التأشير لا يُحفظ الموقع ولا يُتتبَّع في الخلفية.';

  @override
  String get offerSheetPropertyValue => 'قيمة العقار';

  @override
  String get offerSheetVatOnValue => 'ضريبة القيمة المضافة 5٪ على قيمة العقار';

  @override
  String get offerSheetSubtotalVat => 'المجموع شامل ضريبة القيمة المضافة 5٪';

  @override
  String offerSheetMarketingRate(String rate) {
    return 'نسبة التسويق $rate من المجموع الإجمالي المستحق';
  }

  @override
  String get offerSheetTotalDue => 'الإجمالي المستحق';

  @override
  String get offerSheetPhotoAmountRequired =>
      'أدخل مبلغ التصوير وتفاصيله قبل إرسال العرض.';

  @override
  String get offerSheetCommissionRequired =>
      'سجّل العمولة التي تريدها قبل الإرسال.';

  @override
  String get offerSheetOtherMarketerChosen =>
      'تم اختيار مسوّق آخر لهذا الطلب. لا تظهر هنا أي أزرار أو حقول حتى يُعيد المالك الطلب للسوق ويمنحك فرصة جديدة بعد 72 ساعة.';

  @override
  String get offerSheetOfficial => 'المعتمد';

  @override
  String get offerSheetAlias => 'المستعار';

  @override
  String offerSheetShowsName(String name) {
    return 'سيظهر: $name';
  }

  @override
  String get offerSheetCommissionLabel => 'عمولتك لهذا الإعلان';

  @override
  String get offerSheetCommissionHelp =>
      'تظهر ضمن تفصيل السعر بعد اختيارك، وفي الفاتورة حتى النشر.';

  @override
  String get offerSheetPhotoRequiredNote =>
      'هذا الطلب يتضمن التصوير. أدخل أتعاب التصوير وتفاصيل تنفيذه بشكل منفصل عن عرض التسويق.';

  @override
  String get offerSheetPhotoFee => 'أتعاب التصوير';

  @override
  String get offerSheetPhotoDetails =>
      'تفاصيل الصور والفيديو والجولة وموعد التسليم';

  @override
  String get offerSheetSignIn => 'سجّل الدخول لإتمام الصفقة.';

  @override
  String get offerSheetCompleteProfileTitle => 'اكتمال الملف';

  @override
  String get offerSheetCompleteProfileBody =>
      'يلزم إدخال الرقم الوطني الموحّد (700…) والتوقيع الرسمي قبل إتمام الصفقة. اختر أيهما تريد إكماله أولاً.';

  @override
  String get offerSheetUnifiedNumber => 'الرقم الموحّد';

  @override
  String get offerSheetSignature => 'التوقيع';

  @override
  String get payHistTabPaid => 'مكتملة';

  @override
  String get payHistTabOneTime => 'مرة واحدة';

  @override
  String get payHistTabRefunded => 'مسترجعة';

  @override
  String get payHistTabPending => 'معلقة';

  @override
  String get payHistTabFailed => 'فاشلة';

  @override
  String get payHistEmptyPaid => 'فواتير مكتملة';

  @override
  String get payHistEmptyOneTime => 'عمليات لمرة واحدة';

  @override
  String get payHistEmptyRefunded => 'عمليات مستردة';

  @override
  String get payHistEmptyPending => 'عمليات معلقة';

  @override
  String get payHistEmptyFailed => 'عمليات فاشلة';

  @override
  String get payHistNoExport => 'لا توجد بيانات للتصدير';

  @override
  String get payHistExcelExported => 'تم تصدير Excel';

  @override
  String get payHistCsvExported => 'تم تصدير CSV';

  @override
  String get payHistArchiveTitle => 'أرشفة العمليات';

  @override
  String get payHistRemoveTitle => 'حذف من السجل';

  @override
  String get payHistHideBody =>
      'سيتم إخفاء العمليات المحددة من السجل فقط. لن تتأثر الفواتير أو عمليات الدفع.';

  @override
  String get payHistCancel => 'إلغاء';

  @override
  String get payHistArchive => 'أرشفة';

  @override
  String get payHistRemove => 'حذف';

  @override
  String get payHistArchived => 'تمت الأرشفة.';

  @override
  String get payHistRemoved => 'تم حذفها من السجل.';

  @override
  String payHistActionFailed(String detail) {
    return 'تعذر تنفيذ العملية: $detail';
  }

  @override
  String get payHistNoInvoices => 'لا توجد فواتير';

  @override
  String get payHistSearchHint => 'بحث عن فاتورة...';

  @override
  String get payHistAllTime => 'كل الفترات';

  @override
  String get payHistToday => 'اليوم';

  @override
  String get payHistThisWeek => 'هذا الأسبوع';

  @override
  String get payHistThisMonth => 'هذا الشهر';

  @override
  String get payHistExportPrint => 'تصدير وطباعة';

  @override
  String get payHistPrintTab => 'طباعة التبويب';

  @override
  String get payHistExportPdf => 'تصدير PDF';

  @override
  String get notifUnread => 'غير مقروء';

  @override
  String get notifRead => 'مقروء';

  @override
  String get notifArchive => 'أرشفة';

  @override
  String get notifDelete => 'حذف';

  @override
  String get notifAll => 'الكل';

  @override
  String get notifListings => 'الإعلان العقاري';

  @override
  String get notifRequests => 'الطلبات';

  @override
  String get notifCloseSearch => 'إغلاق البحث';

  @override
  String get notifSearch => 'بحث';

  @override
  String get notifMore => 'المزيد';

  @override
  String get notifMarkAllRead => 'قراءة الكل';

  @override
  String get notifDoneSelecting => 'إنهاء التحديد';

  @override
  String get notifSelect => 'تحديد';

  @override
  String get notifNewestFirst => 'الأحدث أولاً';

  @override
  String get notifUnreadFirst => 'غير المقروء أولاً';

  @override
  String get notifRefresh => 'تحديث';

  @override
  String notifShowAll(int count) {
    return 'عرض الكل ($count)';
  }

  @override
  String get notifFilterEmpty =>
      'لا توجد إشعارات في هذا التصفية — جرّب «الكل» أو «الأرشيف».';

  @override
  String get notifLoadFailed =>
      'تعذر تحميل الإشعارات. تحقق من الاتصال ثم أعد المحاولة.';

  @override
  String get settingsAlertsMasterTitle => 'التنبيهات';

  @override
  String get settingsAlertsMasterSubtitle =>
      'تشغيل الشريط وصوت التنبيه أو إيقافهما. عدّاد الجرس يبقى ظاهراً.';

  @override
  String get settingsQuietModeTitle => 'وضع الهدوء';

  @override
  String get settingsQuietModeSubtitle =>
      'إخفاء التنبيهات داخل التطبيق ورسائل البيانات في الخلفية. إشعارات FCM التلقائية تخضع لإعدادات النظام.';

  @override
  String get settingsChatAlertsTitle => 'تنبيهات الدردشة';

  @override
  String get settingsChatAlertsSubtitle =>
      'عند الإيقاف تُكتم شرائط الدردشة وصوت الرسائل. عدّاد غير المقروء يبقى ظاهراً.';

  @override
  String get settingsBrowserAlertsTitle => 'إشعارات المتصفح';

  @override
  String get settingsBrowserAlertsSubtitle =>
      'أثناء فتح لوحة التحكم قد يظهر تنبيه بلا نص الرسالة عند انتقال التبويب للخلفية، حسب إذن المتصفح. لا يشمل الإشعارات بعد إغلاق الموقع.';

  @override
  String alertGroupedSummary(int count) {
    return '$count تنبيهات في هذا الخيط';
  }

  @override
  String get alertDismiss => 'إغلاق';

  @override
  String get chatArrivalHint => 'رسالة جديدة في هذه المحادثة';

  @override
  String get settingsDeviceLayerTitle => 'إعدادات هذا الجهاز';

  @override
  String get settingsDeviceLayerSubtitle =>
      'تجمع تفضيلاتك مع أذونات النظام وقدرات المنصة. أي تغيير في الصوت أو التنبيه أو الدردشة أو لوحة المفاتيح يظهر هنا فوراً.';

  @override
  String get settingsDeviceSurfaceWeb => 'متصفح ويب';

  @override
  String get settingsDeviceSurfaceAndroid => 'أندرويد';

  @override
  String get settingsDeviceSurfaceIos => 'آيفون';

  @override
  String get settingsDeviceSurfaceDesktop => 'سطح مكتب';

  @override
  String get settingsDeviceMobileWeb => 'لوحة مفاتيح لمسية في المتصفح';

  @override
  String get settingsDevicePermissionGranted => 'إذن الإشعارات: مسموح';

  @override
  String get settingsDevicePermissionDenied => 'إذن الإشعارات: غير مسموح';

  @override
  String get settingsDevicePermissionUnknown => 'إذن الإشعارات: غير معروف';

  @override
  String get settingsDevicePermissionUnsupported =>
      'إشعارات النظام غير متاحة على هذه المنصة';

  @override
  String get settingsStateOn => 'تشغيل';

  @override
  String get settingsStateOff => 'إيقاف';

  @override
  String get settingsKeyboardDismissTitle => 'إغلاق لوحة المفاتيح عند السحب';

  @override
  String get settingsKeyboardDismissSubtitle =>
      'السحب في النماذج والدردشة يغلق اللوحة. النقر خارج الحقل يغلقها دائماً. نافذة أندرويد تبقى adjustNothing.';
}
