# تقرير تسليم تقني: الاشتراكات والمدفوعات

تاريخ الفحص: 2026-12-25. هذا تقرير لمتابعة العمل وليس إثباتاً لسلامة
الإنتاج. لا يتضمن بيانات اعتماد أو بطاقات أو مستخدمين. فُحصت ملفات محددة
محلياً فقط؛ لم يُفحص مخطط قاعدة البيانات الفعلي في هذه المرحلة.

## تحديث لاحق: إعدادات الموارد والضرائب

- عُدّل `.vscode/settings.json` لاستبعاد المجلدات المولدة من مراقبة
  الملفات، مع استبعاد Gradle والتغطية من البحث. نجح فحص JSON خفيف؛ لم
  يُقَس أثره على الذاكرة ولم يُشغّل بناء. لا تستبعد الإعدادات المضافة
  مسارات المصدر أو الترحيلات أو الاختبارات.
- البحث الموجه وجد مواضع قائمة تصف نسبة 5% باسم ضريبة القيمة المضافة،
  منها `lib/l10n/app_localizations_ar.dart` و`lib/screens/add_property_page.dart`
  و`lib/core/contracts/marketing_contract_template.dart`. لم يتغير أي حساب
  أو نص منها امتثالاً لطلب إبقاء النظام الحالي؛ لا يثبت الاسم الحالي
  المعالجة الضريبية الصحيحة.
- لم يُنشأ تبويب إعدادات VAT أو مسار فوترة ضريبية جديد. تعذر الوصول إلى
  موقع الجهة الضريبية للتحقق، ولم يُتحقق من قاعدة التطوير أو الامتثال
  للمرحلة ذات الصلة. لا يُدّعى اكتمال QR أو الربط أو إصدار فواتير ضريبية.
- لم تتغير معالجة بطاقة الاختبار أو ميسر، ولم تُنفذ دفعات أو ترحيلات أو
  نشر. كانت الذاكرة المتاحة نحو 233 MB بعد الفحص الخفيف.

## 1. البيئة والبنية

- Flutter **3.44.8** وفق ملف نسخة SDK المحلي، وDart **3.12.2** وفق
  `dart --version`. Node.js **26.13.0**. لم يكن Deno أو PostgreSQL CLI أو
  Docker متاحاً في PATH عند الفحص؛ Supabase CLI متاح.
- التطبيق Flutter/Dart في `lib/`، والاختبارات في `test/`، وخدمات Supabase
  في `supabase/functions/`، والترحيلات في `supabase/migrations/`.
- إدارة الحالة الموجودة تشمل `StatefulWidget` و`setState` و`Provider`؛
  لم يُجرَ حصر لجميع أنماط إدارة الحالة.
- لوحة المنصة الحالية: `lib/screens/platform_staff_desk_screen.dart`،
  وتستدعي `lib/services/account_management_service.dart`. تقارير الاشتراكات:
  `lib/widgets/subscription_staff_reports_panel.dart` و
  `lib/services/subscription_admin_report_service.dart`.
- `lib/services/subscription_service.dart`: الاشتراكات وعروض الأسعار وأكواد
  الخصم والـRPC. `lib/services/subscription_lifecycle_service.dart`: دورة
  الاشتراك والدفع التلقائي. `lib/services/payment_service.dart` و
  `lib/services/invoice_service.dart`: الدفع والفواتير.
- `lib/screens/subscriptions/subscription_plans_screen.dart`: الباقات؛
  `payment_checkout_screen.dart`: الدفع والخصم؛
  `subscription_details_screen.dart`: إدارة الاشتراك؛ و
  `invoice_detail_screen.dart` و`payment_receipt_screen.dart`: الفواتير.
- يستخدم Flutter عميل Supabase؛ تستخدم Edge Functions عميلاً خادمياً
  وRPC. لم تُعرض إعدادات الاتصال أو قيمها.

## 2. مخطط SQL المحلي: أدلة لا تعني حالة الإنتاج

مصدر الجدول التالي هو الترحيل المحلي
`supabase/migrations/20260503120000_subscriptions_payments_billing.sql`،
مع إضافات من `20260911230000_subscription_fulfillment_and_rls.sql`.
الترحيلات اللاحقة قد تغير التعريفات؛ لا يُعد هذا تفريغاً كاملاً للمخطط
الفعلي أو ضماناً بأن أي ترحيل قد طُبق.

| الجدول | أعمدة وأنواع موثقة في الترحيلات المحلية |
|---|---|
| `subscription_plans` | `id uuid` مفتاح أساسي؛ `user_type text`؛ `price_monthly` و`price_yearly numeric(10,2)`؛ حدود عددية؛ `features jsonb`؛ `is_active boolean`؛ `sort_order int`. |
| `user_subscriptions` | `id uuid`؛ `user_id uuid` إلى `auth.users`؛ `organization_id uuid` إلى `org_units`؛ `plan_id uuid` إلى الباقات؛ `status text`؛ `period text`؛ `start_date` و`end_date date`؛ `auto_renew boolean`. أُضيفت `ends_at timestamptz` و`is_lifetime boolean` وأعمدة منح. |
| `saved_cards` | `id uuid`، `user_id uuid`، عمود رمز بوابة، آخر أربعة أرقام، نوع وانتهاء البطاقة، و`is_default boolean`. يوجد قيد فريد محلي على المستخدم والرمز. لا تُدرج أي قيم من هذا الجدول في التقرير. |
| `billing_transactions` | `id uuid`، مستخدم، اشتراك، `amount numeric(10,2)`، عملة، حالة، مرجع بوابة. أضيفت `purpose text`، `billing_period text`، `idempotency_key text`، `invoice_number text`، ومبالغ `subtotal_sar` و`discount_sar` و`vat_sar` و`fees_sar numeric(12,2)`، و`fulfillment_applied_at timestamptz`. |
| `subscription_promotions` | `id uuid`، `code text`، `kind text`، `value numeric(10,2)`، فترة الصلاحية، حدود الاستخدام، الفئات والحالة. أُضيفت حدود أدنى وقوائم باقات وفترات. |
| `subscription_promotion_redemptions` | `id uuid`، `promotion_id uuid`، `user_id uuid`، `billing_transaction_id uuid`، `created_at timestamptz`. |
| `billing_audit_log` | مستخدم، عملية، كيان، `payload jsonb` ووقت؛ الترحيل الأصلي يضيف trigger عند تغير حالة الدفع. |
| حصص واستهلاك | `market_request_offer_quotas` و`market_request_offer_usage_events` و`market_offer_single_use_credit_usage` و`market_request_instant_credits`: أنظمة نطاقية موجودة؛ لم يُثبت وجود سجل FIFO موحد لجميع الأرصدة. |

أمثلة القيود المحلية: `uq_billing_idempotency_user` على
`(user_id, idempotency_key)` للحالات المحددة في الترحيل،
`uq_billing_gateway_transaction_id`، وفهرس رقم الفاتورة الفريد،
و`uq_subscription_promotions_code_lower`. هذه القيود لا تثبت وجود مفتاح
فريد لكل **دورة تجديد**. الترحيل الأول يفعّل RLS ويعرّف سياسات ملكية؛
ترحيلات لاحقة تغير السياسات، ومنها
`20260911000000_billing_idempotency_and_fulfillment.sql` و
`20260911230000_subscription_fulfillment_and_rls.sql`. الحالة النهائية
للصلاحيات والفهارس وtriggers غير معروفة دون استعلام القاعدة.

أدلة إضافية: `20260503150000_billing_audit_promotions_staff_read.sql`،
`20260516140000_user_subscriptions_instants_renewal_fail.sql`،
`20261019040000_role_aware_single_operation_credits.sql`.

## 3. مسارات التنفيذ ومقتطفات من المصدر المحلي

### التجديد المجدول

`supabase/functions/subscription-renew-cron/index.ts`، داخل `serve`:

```ts
await svc.rpc("subscription_expire_due");
const soon = new Date(now.getTime() + 36 * 3600 * 1000).toISOString();
// The query selects active, auto-renew subscriptions with ends_at <= soon.
```

`hasRecentPendingBilling` يبحث عن فاتورة معلقة خلال ساعتين؛ الاستعلام
والإدراج خطوتان منفصلتان. بعد حساب السعر ينشئ صفاً في
`billing_transactions`، ثم يرسل إلى ميسر:

```ts
const body = {
  given_id: billingId,
  amount: halalasFromSar(amountSar),
  currency: "SAR",
  // Remaining description, metadata and source fields omitted.
};
```

إدراج جديد يولد `billingId` جديداً؛ لم يُثبت تثبيت هوية دورة مستقلة عن
المحاولة. عند استثناء الشبكة يعلّم المسار الصف `failed`، مع أن نتيجة الطلب
الخارجي قد تكون غير معروفة. عند `initiated` يلزم مسار تحقق أو إكمال مناسب.
هذه ملاحظات كود محلي، لا إثبات أن الجدولة مفعلة في الإنتاج.

حماية الفترة المضافة في الالتزام `e5dcbfc`:

```ts
// renewal_period.ts
if (isLifetime === true || typeof period !== "string") return null;
const normalized = period.trim();
return normalized === "monthly" || normalized === "yearly"
  ? normalized
  : null;
```

يستدعيها cron قبل إدراج الفاتورة. لا تحمي وحدها جميع مسارات SQL ولا تمنع
إنشاء فاتورتين لدورة واحدة. لا تدعم إضافة متكررة بتمثيل مختلف دون بحث.

### إنشاء الدفع والبطاقة والتحقق

- `lib/screens/subscriptions/payment_checkout_screen.dart`:
  `_payWithSavedCardMoyasar` و`_payWithMoyasarHostedCheckout` و
  `_finalizeSubscriptionAfterMoyasar`.
- `supabase/functions/moyasar-charge-saved-card/index.ts`: يقرأ معاملة
  المستخدم والبطاقة المحفوظة، ثم يستخدم `given_id: billingId` ومصدر دفع
  من نوع token. لا يُدرج رمز البطاقة هنا.
- `supabase/functions/moyasar-confirm-payment/index.ts`: يستعلم ميسر
  خادمياً، ويطابق معرف الدفع وبيانات المعاملة والمبلغ والعملة والبيئة
  والحالة قبل إرسال التحقق إلى مسار webhook.
- `supabase/functions/moyasar-webhook/index.ts`: `serve` يتحقق من سر
  webhook ويسجل الحدث بواسطة `record_moyasar_webhook_event`؛ ثم يعالج
  الحالة ويستدعي `fulfill_paid_billing`. انظر أيضاً
  `fetchMoyasarPayment` و`upsertSavedCardFromMoyasarPayment`.
- `supabase/functions/moyasar-refund/index.ts`: مسار الاسترداد؛ لم يُختبر
  فعلياً هنا. `supabase/functions/moyasar-payment-health/index.ts`: فحص صحة.

وثائق ميسر الرسمية:
<https://docs.moyasar.com/api/payments/01-create-payment> تذكر أن `given_id`
يدعم idempotency، وأن مبلغ الطلب بالوحدة الصغرى، وأن `initiated` قد يحتاج
إكمال تحدي عبر `source.transaction_url`، وأن tokenization يحتاج تفعيل
الميزة للتاجر. **لم يُتحقق من تفعيل الحساب أو صلاحية الخصم المتكرر بلا
تفاعل**؛ حفظ البطاقة لا يثبت ذلك.

### تفعيل الاشتراك ومنع التكرار

`supabase/migrations/20260911000000_billing_idempotency_and_fulfillment.sql`
يعرّف `fulfill_paid_billing`؛ فرع التجديد يستدعي:

```sql
v_ext := public.subscription_apply_auto_renew_extension(bt.subscription_id, bt.id);
IF coalesce(v_ext->>'ok', '') IS DISTINCT FROM 'true' THEN
  RETURN jsonb_build_object('ok', false, 'error', 'auto_renew_failed', 'detail', v_ext);
END IF;
```

الدالة في `20260516150000_subscription_auto_renew_extension_rpc.sql`
تقفل صف الفاتورة، تشترط `success`، وتتحقق من
`renewal_extension_applied_at` لمنع تطبيق **نفس صف الفاتورة** مرتين.
تعتمد السعر الحالي للباقة وتتعامل مع الفترة غير السنوية كشهرية؛ لا يثبت
ذلك صحة التجديد المخفّض أو منع دفعين منفصلين للدورة نفسها.

`20260915000000_billing_intent_expiry_and_webhook_events.sql` يعرّف
`subscription_expire_due`: عند انتهاء الاشتراك يغيّر الحالة و
`auto_renew = false`. `20260916000000_subscription_expire_pg_cron.sql`
يحاول جدولة الانتهاء كل ساعة. لا يُعلم هل المهمة مفعلة فعلياً. مجرد
تغيير cron للدفع بعد الانتهاء قد يفوت الاشتراكات التي أنهتها هذه الدالة.

### الترقية والحصص

`lib/services/subscription_service.dart`: `upgradePlan`؛ والدالة المحلية
`subscription_compute_upgrade_charge` في
`20260912000000_validate_payment_intent_account_type.sql` تحسب:

```sql
v_total_days := greatest(1, (coalesce(v_cur.end_date, current_date) - v_cur.start_date));
v_used_days := greatest(0, (current_date - v_cur.start_date));
v_remaining_days := greatest(0, v_total_days - v_used_days);
v_credit := round((v_full_old * v_remaining_days::numeric) / v_total_days::numeric, 2);
v_due := greatest(0, round(v_full_new - v_credit, 2));
```

تقرأ `v_full_old` من سعر الباقة الحالي، لا يثبت هذا المقتطف اعتماد المبلغ
المدفوع فعلياً بعد الخصومات. لم يُثبت ترحيل موحد للحصص أو انتهاء كل رصيد.
الدالة `consume_single_market_offer_credit` في
`20261019040000_role_aware_single_operation_credits.sql` تستخدم
`pg_advisory_xact_lock` وترتيب `s.created_at` وقفل الصف في **حالة رصيد
صفقة واحدة محددة**؛ لا يثبت ذلك FIFO عاماً لجميع الأنواع.

### الخصومات والإدارة

`SubscriptionService.quoteCheckoutOffer` يستدعي `quote_checkout_offer`،
و`listEligiblePromoCodes` و`quotePromoCode` و`redeemPromoCode` تستدعي RPCs.
الدالة المحلية `quote_checkout_offer` في
`20260918000000_checkout_offer_discount_policy.sql` تختار أفضل خصم بين
الدفع التلقائي والكود بدلاً من جمعهما، وترفض `promo_zeros_invoice`.
`20260919000000_promo_redeem_success_only.sql` يشترط نجاح الفاتورة قبل
استدعاء `_promo_finalize_on_paid_billing`. يجب اختبار التزامن وشروط
التجديد والاحتفاظ بشروط العرض قبل الادعاء بالاكتمال.

`AccountManagementService` يستدعي `platform_staff_upsert_promo`،
`platform_staff_list_promos` و`platform_staff_grant_plan`.
`_promoTab` و`_grantPlan` في لوحة المنصة موجودتان. الصلاحيات والتدقيق
والعمليات الإدارية الكاملة المطلوبة لم يُتحقق منها.

### الفاتورة والواجهة

`InvoiceService.documentFor` و`buildPdf` و`printInvoice` موجودة في
`lib/services/invoice_service.dart`. `InvoiceDocument` في
`lib/core/payment/invoice_document.dart`:

```dart
bool get showVat => vat > 0.009;
```

`qrPayload` الحالي موصوف في المصدر بأنه QR تحقق تجاري يحتوي معلومات
الفاتورة؛ لم يُثبت امتثاله لمتطلبات الفاتورة الإلكترونية. لم يُتحقق من
إعداد التسجيل الضريبي أو حفظ شروطه التاريخية. لا يُفترض أن نسبة 5% تطبق
على كل تسويق عقاري؛ يلزم تحقق نظامي لكل نوع معاملة.

`_purchaseStateReady` في `subscription_plans_screen.dart` يستدعي
`SubscriptionUiHelpers.canShowPurchaseActions` بناءً على هوية المستخدم
المتحقق منها ونتيجة تحميل الاشتراك وسياق الفوترة. توجد إعادة تحميل عند
استئناف التطبيق. لم تُختبر جميع حالات السرعة والانتهاء وتبديل الحسابات.

## 4. المشكلات والخطوة المقترحة

| المشكلة والأدلة | المقترح ولماذا لم ينفذ |
|---|---|
| خصم قبل الموعد: cron يختار حتى 36 ساعة مقدماً؛ دالة الانتهاء قد توقف التجديد عند الموعد. | تصميم دورة تجديد مستحقة متوافقة مع الانتهاء، مع اختبارات ساعة الخادم؛ لا يكفي تعديل شرط التاريخ وحده. |
| السباق والتكرار: `hasRecentPendingBilling` ثم `insert`، ومفتاح البوابة هو معرف الفاتورة الجديدة. | هوية دورة مستقرة وقيد ذري ومطالبة بالمعاملة، مع ربط محاولة مستقرة بهوية طلب ميسر؛ فحص مخطط التطوير والبوابة قبل الترحيل. |
| انقطاع الشبكة بعد إرسال الدفع: الكود يضع `failed` رغم احتمال نجاح خارجي. | حفظ نتيجة غير محسومة واستعلام ميسر بالمُعرّف المستقر قبل محاولة جديدة. يلزم اختبار سيناريو الاستجابة المفقودة. |
| SQL التمديد يمنع تكرار الصف نفسه لا صفين لدورة؛ ويستخدم السعر الحالي. | اختبار وإصلاح التسوية على سعر وشروط ملزمة محفوظة، والتحقق من جميع مسارات الاستدعاء. |
| الترقية المحلية تستخدم سعر الباقة الحالي وتقريب أيام؛ FIFO الموجود نطاقي. | تحديد مستند الدفع وشروط الحصص وإضافة اختبارات ذرية قبل أي تعديل مالي. لا تُخترع سياسة تقييم غير محددة. |
| ضريبة وفاتورة إلكترونية: `showVat` يعتمد مبلغاً، وQR تجاري. | التحقق من إعداد المنشأة ومرجع الهيئة والمتطلبات المنطبقة، وتثبيت بيانات الفاتورة التاريخية قبل التنفيذ. لم يتوفر تحقق رسمي كافٍ. |

لا يمكن اختبار هذه التغييرات بأمان دون قاعدة تطوير متحققة وموارد كافية؛
لم تُنفذ عمليات مالية أو ترحيلات أو نشر.

## 5. حالة Git والاختبارات

- الالتزام المحلي `e5dcbfc`: تسعة ملفات، وليس خمسة. الخمسة هي وثائق
  `AGENTS.md` و`DATABASE_STATUS.md` و`HANDOVER.md` و
  `SUBSCRIPTION_RULES.md` و`WORK_PROGRESS.md`؛ كما شمل ملف شاشة المنصة،
  `subscription-renew-cron/index.ts`، وملفي `renewal_period.ts` واختباره.
- ثلاثة اختبارات Node نجحت سابقاً: قبول شهري/سنوي؛ رفض مرة واحدة/مدى
  الحياة؛ رفض فترة مفقودة/مجهولة. تختبر الدالة المساعدة فقط، لا تكامل
  قاعدة البيانات أو البوابة.
- عند بدء التقرير كانت شجرة العمل نظيفة والفرع المحلي متقدماً بثلاثة
  التزامات على `origin/main`. لم تُنشر التعديلات.
- لم يُشغّل Deno test أو اختبار تزامن PostgreSQL أو ميسر الاختباري أو
  تحليل Flutter شامل أو build نهائي في هذه المرحلة.

## 6. الترحيلات والاتصال

هناك 252 ملف SQL محلياً وأداة الإدارة Supabase CLI. في فحص سابق أظهر
`db push --dry-run` عشرة ملفات غير مسجلة، لكن وُجدت مؤشرات إلى وجود آثار
بعضها مسبقاً، وذكر المستخدم سابقاً تطبيق ملف وسائط يدوياً؛ هذا لا يثبت
حالة السجل الحالية. فشل اتصال PostgreSQL سابقاً في مصادقة مستخدم CLI،
ولم يتوفر Docker للتفريغ. لم يُختبر الاتصال من جديد في هذه المرحلة،
ولم تُحدد قاعدة تطوير منفصلة؛ السبب الحالي الدقيق غير محسوم.

من الترحيلات المرتبطة مباشرة: `20260503120000_subscriptions_payments_billing.sql`،
`20260516150000_subscription_auto_renew_extension_rpc.sql`،
`20260602050000_subscription_lifecycle_guards_v5.sql`،
`20260829270000_promo_codes_and_grant_plan.sql`،
`20260911000000_billing_idempotency_and_fulfillment.sql`،
`20260911230000_subscription_fulfillment_and_rls.sql`،
`20260915000000_billing_intent_expiry_and_webhook_events.sql`،
`20260918000000_checkout_offer_discount_policy.sql` و
`20261019040000_role_aware_single_operation_credits.sql`.
القائمة ليست حصراً لكل الترحيلات المرتبطة.

في قاعدة تطوير محددة ومصرح بها، يمكن فحص `information_schema.columns`،
و`pg_indexes` و`pg_policies` و`pg_trigger` و
`supabase_migrations.schema_migrations` للقراءة فقط ومقارنة النتائج
بالملفات، دون كشف بيانات اتصال. لا يُستخدم `db push` أو إصلاح السجل قبل
تسوية الاختلافات ووجود نسخة قابلة للاستعادة.

## 7. جدول الحالة

| النطاق | الحالة المبنية على الأدلة |
|---|---|
| حماية مدد cron | موجودة محلياً ومختبرة بثلاثة اختبارات وحدة؛ غير منشورة. |
| اشتراك شهري/سنوي ومرة واحدة وتجربة | توجد مسارات وحقول محلية؛ التكامل الكامل والأنواع الإضافية غير متحقق منها. |
| التجديد والموافقة والإلغاء وإعادة المحاولة | موجود جزئياً؛ الوقت والتزامن والنتيجة المجهولة وتأكيد الموافقة غير مثبتة. |
| الترقية وترحيل الحصص وFIFO | حساب محلي جزئي واستهلاك نطاقي موجود؛ المحرك الموحد غير مثبت. |
| أزرار الاشتراك والتنبيه | توجد حماية تحميل وتحديث؛ جميع الحالات المطلوبة غير مختبرة. |
| الخصومات والعروض والإدارة | توجد RPCs وواجهة إدارة؛ كل الشروط والتزامن والتجديد والتدقيق غير مكتملة التحقق. |
| الدفع، الفواتير، الضرائب والاسترداد | مسارات محلية موجودة؛ صحة البوابة الحقيقية والامتثال الضريبي والذرية غير مثبتة. |
| الصيانة والكاش والحزم والأمن والأداء | فحص جزئي فقط؛ لم يُنفذ تنظيف شامل أو ترقية أو مراجعة أمنية شاملة. |
| الترحيلات والإنتاج | مخطط فعلي غير متحقق؛ لا ترحيل أو نشر في هذه المرحلة. |

## 8. قرارات ومعلومات لازمة

1. تحديد قاعدة تطوير منفصلة ونسخة استعادة، والتحقق من المخطط والسجل
   دون إرسال أي كلمة مرور أو مفتاح في المحادثة.
2. التأكد من دعم حساب ميسر للرموز والدفع المتكرر و3DS والاختبارات
   الرسمية، وتحديد سياسة التعامل مع الدفع المعلّق وإعادة المحاولة.
3. اعتماد كيفية حساب قيمة الترقية من الدفعات الفعلية، وحقوق الحصص
   القابلة للترحيل، وسياسة تخفيض الباقة والاسترداد.
4. التحقق مع المختص من التسجيل الضريبي ومتطلبات الفاتورة والـQR ونوع
   المعاملات؛ لا يُفترض أن ضريبة التصرفات تعني فرض 5% على التسويق.
5. إتاحة موارد كافية ثم اختبار التزامن، وفقد الاستجابة، وإلغاء التجديد،
   والتوقيت، والكسور، والخصومات، والتفعيل، والترحيل، ثم التحليل والبناء.
   الإنتاج يتطلب تحققاً وموافقة مستقلة.

## تحديث التنفيذ المحلي — 2026-12-25

### الالتزام المحلي

- أُنشئ الالتزام المحلي `23be70a` بعنوان
  `Add VAT foundation and renewal period claims`.
- لم يُنفذ دفع حقيقي أو ترحيل قاعدة بيانات أو نشر.

### الوظائف المنفذة فعلياً

- أُضيف محرك Dart مركزي للضريبة في
  `lib/core/tax/vat_engine.dart`:
  حساب بالهللات، الأسعار الشاملة وغير الشاملة، الخصومات، والتحقق الهيكلي للرقم الضريبي
  السعودي بصيغة 15 رقماً تبدأ وتنتهي بـ 3. هذا التحقق الهيكلي لا يثبت تحقق ZATCA الرسمي.
- أُضيف مساعد TLV لـحقول QR الخمسة الأساسية في
  `lib/core/tax/zatca_qr.dart`. لا يتضمن Hash أو التوقيع أو CSID؛ ولا يُدعى أنه QR ZATCA مكتمل.
- أُضيفت صور ضريبة الفاتورة إلى `InvoiceDocument` عندما تكون بيانات المورد والرقم الضريبي
  محفوظة في صف الفاتورة؛ وبقيت مسارات PDF والفواتير الحالية سليمة.
- أُضيف تبويب «ضريبة القيمة المضافة والفوترة الإلكترونية» إلى لوحة موظفي المنصة،
  بصلاحيات المالك أو موظف المالية. يعرض إعدادات التسجيل والعنوان وتصنيف الخدمات
  وحالة الفوترة الإلكترونية، ويحفظها عبر RPC خادمي.
- أُضيفت خدمات الحساب لقراءة وإدارة إعدادات VAT وتصنيفات الخدمات.
- أُنشئ ترحيل محلي جديد
  `supabase/migrations/20261225050000_vat_foundation_and_renewal_claim.sql` يجهز:
  إعدادات VAT الموحّدة، تصنيف الخدمات، حقول لقطات الضريبة في الفواتير،
  حساب ضريبة خادمي، وحماية جدول المطالبة بتكرر دورة التجديد.
- حدّث cron التجديد ليُشغّل عند تاريخ الاستحقاق الفعلي بدل نافذة 36 ساعة،
  ويطالب دورة تجديد واحدة قبل إدراج محاولة Moyasar. عند فقد استجابة الشبكة
  تبقى العملية معلقة للمصالحة ولا تُعامل كفشل نهائي مجهول.
- لا يُفعّل ترحيل VAT ولا تغيير نسبة الاشتراكات من تلقاء نفسه.
- لم يُعدل نظام ضريبة العقار 5% أو حساباته أو سجلاته أو نسبه.

### التغييرات والجداول والـRPC

- جداول محلية جديدة: `vat_settings` و`vat_service_classifications`
  و`subscription_period_claims`.
- أعمدة جديدة محتملة على `billing_transactions` لحقول لقطة الضريبة والـUUID والـHash
  والاسم والرقم الضريبي للمورد.
- RPCs جديدة:
  `get_vat_settings`، `upsert_vat_settings`،
  `get_vat_service_classifications`،
  `upsert_vat_service_classification`،
  `calculate_vat_charge`،
  `claim_subscription_renewal_period`.
- لم تُضف مفاتيح خاصة أو شهادات أو أسرار ZATCA إلى Git أو Flutter.

### نتائج الاختبارات

- نجح `dart analyze` الموجه للملفات المعدلة؛ لا مشاكل تحليل.
- نجح `flutter test test/invoice_document_test.dart`:
  26 اختباراً، تشمل الحسابات المستقلة 100/115/خصم 20، الاحتفاظ بضريبة العقار
  كنظام منفصل، سلامة بيانات الفاتورة، وإغلاق رمز البطاقة عن QR.
- نجحت اختبارات Node الثلاثة القديمة لـ`renewal_period.ts`.
- لم يُشغّل تحليل Flutter شامل ولا بناء حزمة ولا اختبارات تزامن قاعدة بيانات.

### الحالة المتبقية والحجب

- لم تُطبق الترحيلات المحلية ولم تُتحقق قاعدة بيانات التطوير أو مخططها الفعلي.
- لم يُفعّل الربط مع ZATCA؛ لا CSID ولا الشهادات ولا XML/UBL ولا التوقيع ولا Hash قانوني.
- لا يُدّعى اكتمال الامتثال الضريبي أو QR ZATCA أو الفواتير الإلكترونية.
- يحتاج الربط الكامل تسجيلاً رسمياً وشهادات بيئة الاختبار والإنتاج وموافقة صاحب المنشأة
  ومساعدة مختص زكوي ضريبي.
- يحتاج التجديد اختبار مصالحة gateway وبيان تطوير متحقق به قيد قاعدة فعلي،
  واختبار إلغاء وتزامن وفشل استجابة وإعادة المحاولة.
- لم يتغير مسار Moyasar الناجح؛ تغيّر cron فقط لحماية الاستحقاق وعدم الفشل الكاذب عند انقطاع الشبكة.

### الخطوة التالية

- تطبيق `20261225050000_vat_foundation_and_renewal_claim.sql` فقط في قاعدة تطوير
  مصرّح بها ومتجهة للاستعادة.
- تشغيل فحص المخطط والـRLS والـRPC بعد الترحيل.
- تصنيف كل خدمة ضريبياً بواسطة المختص، ثم ربط `calculate_vat_charge` بممرات الدفع
  المعتمدة مع إبقاء الإعداد الافتراضي معطلاً حتى اكتمال البيانات.
- تنفيذ مصالحة Moyasar للمدفوعات المعلقة واختبار التحقق المباشر.

## تحديث تكملة الربط المركزي — 2026-12-25

### إكمال لوحة إدارة المنصة

- وسّع تبويب الضريبة ليشمل:
  حالة التسجيل؛ الاسم القانوني العربي والإنجليزي؛ الرقم الضريبي؛ السجل التجاري
  ونوع معرف المنشأة؛ الفرع ومعرفه؛ تواريخ التسجيل والسريان؛ العنوان الوطني
  والدولة والمنطقة والمدينة والحي والشارع والمبنى والرقم الإضافي والرمز البريدي؛
  التواصل والشهادة وحالة انتهائها؛ نسبة الضريبة وتواريخ السريان؛ التقريب
  وطريقة العرض؛ تصنيف كل خدمة؛ مراحل الفوترة والبيئة وحالة الربط.
- الحقول الرقمية تدعم لوحة المفاتيح اللمسية وتحويل الأرقام العربية والفارسية إلى لاتينية
  عند الحفظ. حقول الإدارة تستعرض العربية عند اختيار العربية والإنجليزية عند اختيار الإنجليزية.
- التفعيل البرمجي يحتاج تسجيل ضريبي واسم قانوني عربي ورقم ضريبي هيكلياً صالحاً.
- لا تتعامل الضريبة الجديدة مع ضريبة العقار 5% ولا تعدّل ملفاتها أو نتائجها.

### الربط الخادمي

- أضيفت دالة `get_public_vat_snapshot` لمشاركة إعدادات العرض الآمنة فقط.
- أضيفت دالة `quote_checkout_offer_with_vat` التي تجلب العرض والخصم من الخادم
  وتضيف لقطة VAT المستقلة إلى الرد.
- أضيف مشغل قبل إدراج `billing_transactions` يحفظ لقطة VAT والاسم والرقم الضريبي
  للمورد على المعاملات الجديدة دون تغيير عمود VAT القديم أو ضريبة العقار 5%.
- تعديل الواجهة ليستدعي عرض الضريبة الخادمي وليس حساباً ثابتاً في Flutter.
- يحافظ نمط الخصم على حساب القيمة الخاضعة بعد الخصم ويمنع الضريبة المزدوجة
  في النموذج المركزي.

### الفواتير والـQR

- تعرض الفاتورة التفصيلية اسم المورد والرقم الضريبي في مبنى مستقل،
  وتعرض سطر الضريبة كنص مثل `ضريبة القيمة المضافة (15%)`.
- الفاتورة وPDF تفصل تاريخياً الرقم الضريبي عن النسبة ولا تعيد حساب فاتورة قديمة.
- أضيف دعم حقول TLV الاختيارية للمرحلة الثانية: Hash وتوقيع رقمي ومفتاح عام
  وتوقيع الشهادة، مع استمرار تنفيذ حقول المرحلة الأساسية الخمسة فقط عند توفرها.
- لم تُضف مفاتيح خاصة أو شهادات سرية إلى Git أو Flutter.
- لم يُثبت Hash قانوني حقيقي أو XML أو UBL أو توقيع ZATCA؛ البنية تعمل فقط
  كأصل قابل للربط ولا تثبت الامتثال قبل اجتياز التحقق الرسمي.
