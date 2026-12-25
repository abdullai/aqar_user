# خريطة الإغلاق في التطبيق

جرد ساكن للاستدعاءات في ملفات Dart داخل lib. قد يتكرر الزر الواحد لكل بطاقة أو لا يظهر حسب الصلاحيات، وقد يختلف المسار السابق بحسب نقطة الدخول. لا يشمل الجرد الأزرار النصية أو عناصر النظام التي ينشئها Flutter تلقائيًا.

يوجد 77 موضعًا للزر الموحد موزعة على 63 ملفًا. منها 32 دون معالج مخصص، و8 تتضمن إغلاق طبقة آمنة، و21 تستعمل الملاح مباشرة، و16 لها منطق خاص يشمل مغادرة التحقق. في الصفحات المتداخلة يعني الرجوع إظهار المسار الموجود تحت المسار الحالي.

| موضع الاستدعاء | السلوك المتوقع من المصدر |
|---|---|
| [add_property_page.dart 6184](../lib/screens/add_property_page.dart#L6184) | يتحقق من النشر والمدخلات غير المحفوظة قبل المغادرة |
| [change_password_screen.dart 302](../lib/screens/change_password_screen.dart#L302) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [chat_page.dart 2190](../lib/screens/chat_page.dart#L2190) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [communication_hub_page.dart 319](../lib/screens/communication_hub_page.dart#L319) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [create_market_property_request_page.dart 3253](../lib/screens/create_market_property_request_page.dart#L3253) | يفتح إجراء مغادرة نموذج الطلب مع حماية النشر |
| [device_management_page.dart 747](../lib/screens/device_management_page.dart#L747) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [device_management_page.dart 1690](../lib/screens/device_management_page.dart#L1690) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [edit_property_page.dart 1425](../lib/screens/edit_property_page.dart#L1425) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [fal_license_web_verify_page.dart 473](../lib/screens/fal_license_web_verify_page.dart#L473) | يعيد نتيجة إلغاء التحقق إلى المستدعي |
| [home_shorts_feed_page.dart 456](../lib/screens/home_shorts_feed_page.dart#L456) | يوقف العرض القصير ثم يعود للشاشة السابقة |
| [home_shorts_feed_page.dart 864](../lib/screens/home_shorts_feed_page.dart#L864) | يوقف العرض القصير ثم يعود للشاشة السابقة |
| [home_shorts_feed_page.dart 1165](../lib/screens/home_shorts_feed_page.dart#L1165) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [in_app_notifications_page.dart 1392](../lib/screens/in_app_notifications_page.dart#L1392) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [listing_contract_chat_page.dart 478](../lib/screens/listing_contract_chat_page.dart#L478) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [listing_request_status_page.dart 352](../lib/screens/listing_request_status_page.dart#L352) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [map_picker_page.dart 622](../lib/screens/map_picker_page.dart#L622) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [marketer_dashboard_page.dart 385](../lib/screens/marketer_dashboard_page.dart#L385) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [marketer_dashboard_page.dart 402](../lib/screens/marketer_dashboard_page.dart#L402) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [marketer_dashboard_page.dart 424](../lib/screens/marketer_dashboard_page.dart#L424) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [marketer_request_details_page.dart 841](../lib/screens/marketer_request_details_page.dart#L841) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [marketer_market_offer_hub_page.dart 155](../lib/screens/marketing/marketer_market_offer_hub_page.dart#L155) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [marketing_listing_entry_page.dart 275](../lib/screens/marketing_listing_entry_page.dart#L275) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [market_insights_page.dart 446](../lib/screens/market_insights_page.dart#L446) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [my_organization_screen.dart 388](../lib/screens/my_organization_screen.dart#L388) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [my_organization_screen.dart 426](../lib/screens/my_organization_screen.dart#L426) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [national_address_picker_screen.dart 449](../lib/screens/national_address_picker_screen.dart#L449) | يستدعي تأكيد الاختيار في منتقي العنوان |
| [organization_settings_screen.dart 189](../lib/screens/organization_settings_screen.dart#L189) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [owner_individual_desk_page.dart 178](../lib/screens/owner_individual_desk_page.dart#L178) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [owner_offers_page.dart 2152](../lib/screens/owner_offers_page.dart#L2152) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [one_time_payment_checkout_screen.dart 793](../lib/screens/payments/one_time_payment_checkout_screen.dart#L793) | يغلق طبقة واحدة بعد انتهاء المعالجة |
| [photographer_deliver_page.dart 261](../lib/screens/photographer_deliver_page.dart#L261) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [photographer_hub_page.dart 1544](../lib/screens/photographer_hub_page.dart#L1544) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [photographer_join_page.dart 312](../lib/screens/photographer_join_page.dart#L312) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [photo_shoot_book_page.dart 355](../lib/screens/photo_shoot_book_page.dart#L355) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [property_details_page.dart 1624](../lib/screens/property_details_page.dart#L1624) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [property_details_page.dart 3950](../lib/screens/property_details_page.dart#L3950) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [property_details_page.dart 5575](../lib/screens/property_details_page.dart#L5575) | يحاول الرجوع إن سمحت الصفحة |
| [property_details_page.dart 6089](../lib/screens/property_details_page.dart#L6089) | ينفذ إغلاق المستدعي وإلا يغلق طبقة واحدة |
| [property_map_discovery_page.dart 883](../lib/screens/property_map_discovery_page.dart#L883) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [property_map_discovery_page.dart 1643](../lib/screens/property_map_discovery_page.dart#L1643) | ينفذ إخفاء العنصر الذي حدده مستدعي الخريطة |
| [rega_ad_license_import_page.dart 560](../lib/screens/rega_ad_license_import_page.dart#L560) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [reports_dashboard_screen.dart 194](../lib/screens/reports_dashboard_screen.dart#L194) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [settings_page.dart 5447](../lib/screens/settings_page.dart#L5447) | يعود لقائمة الإعدادات في العرض المضغوط، وإلا يغلق الإعدادات |
| [submit_permits_page.dart 254](../lib/screens/submit_permits_page.dart#L254) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [add_payment_card_screen.dart 312](../lib/screens/subscriptions/add_payment_card_screen.dart#L312) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [invoice_detail_screen.dart 103](../lib/screens/subscriptions/invoice_detail_screen.dart#L103) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [moyasar_3ds_screen.dart 109](../lib/screens/subscriptions/moyasar_3ds_screen.dart#L109) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [moyasar_subscription_payment_screen.dart 231](../lib/screens/subscriptions/moyasar_subscription_payment_screen.dart#L231) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [payment_checkout_screen.dart 2359](../lib/screens/subscriptions/payment_checkout_screen.dart#L2359) | ينتظر انتهاء عملية الدفع ثم يسمح بإغلاق طبقة واحدة |
| [payment_receipt_screen.dart 162](../lib/screens/subscriptions/payment_receipt_screen.dart#L162) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [plan_details_screen.dart 115](../lib/screens/subscriptions/plan_details_screen.dart#L115) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [subscriptions_root_screen.dart 235](../lib/screens/subscriptions/subscriptions_root_screen.dart#L235) | ينفذ إغلاق المستدعي أو يعود طبقة واحدة |
| [subscriptions_root_screen.dart 249](../lib/screens/subscriptions/subscriptions_root_screen.dart#L249) | ينفذ إغلاق المستدعي أو يعود طبقة واحدة |
| [subscriptions_root_screen.dart 283](../lib/screens/subscriptions/subscriptions_root_screen.dart#L283) | ينفذ إغلاق المستدعي أو يعود طبقة واحدة |
| [support_page.dart 347](../lib/screens/support_page.dart#L347) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [user_dashboard.actions.dart 912](../lib/screens/user_dashboard.actions.dart#L912) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [user_dashboard.my_ads_hub.dart 12221](../lib/screens/user_dashboard.my_ads_hub.dart#L12221) | يمسح حقلي الرخصة والهوية ثم يغلق النموذج |
| [user_dashboard.ui.dart 1716](../lib/screens/user_dashboard.ui.dart#L1716) | يرجع خطوة في ملاح جسم اللوحة |
| [verify_screen.dart 2391](../lib/screens/verify_screen.dart#L2391) | يلغي جلسة التحقق ويرجع لتسجيل الدخول |
| [accent_color_dialog.dart 99](../lib/widgets/accent_color_dialog.dart#L99) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [auth_support_dialog.dart 86](../lib/widgets/auth_support_dialog.dart#L86) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [auth_support_dialog.dart 326](../lib/widgets/auth_support_dialog.dart#L326) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [auth_support_dialog.dart 487](../lib/widgets/auth_support_dialog.dart#L487) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [auth_top_chrome.dart 596](../lib/widgets/auth_top_chrome.dart#L596) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [dashboard_onboarding_overlay.dart 471](../lib/widgets/dashboard_onboarding_overlay.dart#L471) | ينفذ إغلاق طبقة التعريف المحدد من المستدعي |
| [government_in_app_web_page.dart 59](../lib/widgets/government_in_app_web_page.dart#L59) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [inbox_surface_chrome.dart 199](../lib/widgets/inbox_surface_chrome.dart#L199) | ينفذ إغلاق صندوق الوارد المحدد من المستدعي |
| [in_app_tour_viewer.dart 218](../lib/widgets/in_app_tour_viewer.dart#L218) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [legal_terms_ack_dialog.dart 70](../lib/widgets/legal_terms_ack_dialog.dart#L70) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [listing_media_gallery.dart 502](../lib/widgets/listing_media_gallery.dart#L502) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [location_hierarchy_picker.dart 345](../lib/widgets/location_hierarchy_picker.dart#L345) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [marketing_offer_submit_sheet.dart 1785](../lib/widgets/marketing_offer_submit_sheet.dart#L1785) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [pdf_print_preview_overlay.dart 45](../lib/widgets/pdf_print_preview_overlay.dart#L45) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |
| [profile_completion_sheet.dart 374](../lib/widgets/profile_completion_sheet.dart#L374) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [property_comparison_sheet.dart 249](../lib/widgets/property_comparison_sheet.dart#L249) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [property_video_sheet.dart 85](../lib/widgets/property_video_sheet.dart#L85) | يغلق المسار الحالي ويعيد النتيجة للمستدعي |
| [support_hub_tabs.dart 232](../lib/widgets/support_hub_tabs.dart#L232) | يغلق طبقة واحدة إن أمكن دون إسقاط جذر اللوحة |

## أيقونات الإغلاق المباشرة

هذه المواضع الـ25 لا تُجمع حسابيًا مع عدد الأزرار. تشمل تعريف الزر وشكل الرجوع وشعارًا وأوامر أخرى.

| الموضع | الاستخدام |
|---|---|
| [chat_page.dart 3235](../lib/screens/chat_page.dart#L3235) | إنهاء التحديد |
| [chat_page.dart 4307](../lib/screens/chat_page.dart#L4307) | إلغاء قائمة المحادثة |
| [edit_property_page.dart 2751](../lib/screens/edit_property_page.dart#L2751) | إزالة العنصر |
| [in_app_notifications_page.dart 1222](../lib/screens/in_app_notifications_page.dart#L1222) | إنهاء التحديد |
| [login_screen.dart 2504](../lib/screens/login_screen.dart#L2504) | إخفاء التحقق المرئي |
| [owner_offers_page.dart 1751](../lib/screens/owner_offers_page.dart#L1751) | إغلاق العرض |
| [settings_page.dart 5638](../lib/screens/settings_page.dart#L5638) | إخفاء تنبيه الرمز |
| [subscription_plans_screen.dart 794](../lib/screens/subscriptions/subscription_plans_screen.dart#L794) | إخفاء ملاحظة الفريق |
| [subscription_plans_screen.dart 885](../lib/screens/subscriptions/subscription_plans_screen.dart#L885) | إغلاق التنبيه |
| [user_dashboard.my_ads_hub.dart 10439](../lib/screens/user_dashboard.my_ads_hub.dart#L10439) | طلب إلغاء العرض |
| [user_dashboard.ui.dart 3527](../lib/screens/user_dashboard.ui.dart#L3527) | إغلاق النافذة الحالية |
| [user_dashboard.ui.dart 3625](../lib/screens/user_dashboard.ui.dart#L3625) | إزالة مرشح |
| [user_dashboard.ui.dart 8387](../lib/screens/user_dashboard.ui.dart#L8387) | إلغاء الأقرب |
| [user_dashboard.ui.dart 8534](../lib/screens/user_dashboard.ui.dart#L8534) | مسح البحث |
| [user_dashboard.ui.dart 11822](../lib/screens/user_dashboard.ui.dart#L11822) | رفض الصفقة |
| [user_dashboard.ui.dart 13903](../lib/screens/user_dashboard.ui.dart#L13903) | إلغاء عرض |
| [user_dashboard.ui.dart 14418](../lib/screens/user_dashboard.ui.dart#L14418) | إلغاء حجز |
| [user_dashboard.widgets.dart 5138](../lib/screens/user_dashboard.widgets.dart#L5138) | مسح الموقع |
| [theme.dart 255](../lib/theme.dart#L255) | شكل زر الرجوع التلقائي |
| [app_notice.dart 212](../lib/widgets/app_notice.dart#L212) | إخفاء التنبيه |
| [app_page_close_button.dart 93](../lib/widgets/app_page_close_button.dart#L93) | تعريف الزر الموحّد |
| [dashboard_command_palette.dart 143](../lib/widgets/dashboard_command_palette.dart#L143) | إغلاق لوحة الأوامر |
| [entry_store_social_strip.dart 35](../lib/widgets/entry_store_social_strip.dart#L35) | شعار منصة إكس |
| [in_app_notification_toast_overlay.dart 208](../lib/widgets/in_app_notification_toast_overlay.dart#L208) | إخفاء الإشعار |
| [support_attachment_picker.dart 259](../lib/widgets/support/support_attachment_picker.dart#L259) | إزالة المرفق |
