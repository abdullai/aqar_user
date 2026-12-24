# موثوق لاين العقارية

منصة عقارية Flutter متعددة المنصات، تعتمد على Supabase للمصادقة والبيانات
والتخزين وRealtime، وعلى Firebase للإشعارات، مع تكامل تجريبي للدفع والتحقق
من تراخيص REGA.

## الحالة الحالية

المشروع في مرحلة التطوير والتجربة. رمز التحقق الداخلي يعمل من خلال إشعار داخل
التطبيق، والدفع الوهمي يعمل في Debug فقط عند عدم ضبط مفتاح Moyasar. لا تعتبر
هذه الإعدادات جاهزة للإنتاج.

## التشغيل المحلي

المتطلبات:

- Flutter/Dart المتوافقان مع القيد الموجود في `pubspec.yaml`.
- Node.js إذا كان مطلوباً تشغيل `fal_backend`.
- Supabase CLI عند تشغيل قاعدة بيانات محلية أو تطبيق migrations.

الأوامر الأساسية:

```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```

للتطوير انسخ `env.sample` إلى `.env`، ثم ضع مفتاح العميل فقط في
`SUPABASE_ANON_KEY`. لا تضع `service_role` أو مفتاحاً سرياً داخل Flutter.

## إعداد الويب

يمكن تمرير الإعدادات أثناء البناء:

```powershell
flutter build web --release --dart-define=SUPABASE_URL=https://example.supabase.co --dart-define=SUPABASE_ANON_KEY=<publishable-key>
```

أو استخدم `web/supabase_config.json` محلياً. هذا الملف مستبعد من Git ويجب ألا
يحتوي المستودع على مفاتيح سرية.

## الدفع التجريبي

- `ALLOW_PAYMENT_MOCK=true` يؤثر في Debug فقط.
- أي بناء Release أو بناء مع `PROD=true` يمنع بوابة المحاكاة.
- استخدم `MOYASAR_PUBLISHABLE_KEY=pk_test_...` و`MOYASAR_CALLBACK_URL` في
  `.env` لتجربة بوابة Moyasar من التطبيق. يجب أن يكون المفتاح من بيئة الاختبار.
- اضبط `MOYASAR_SECRET_KEY=sk_test_...` و`MOYASAR_WEBHOOK_SECRET` كـ Supabase
  Edge Function Secrets، ثم انشر `moyasar-webhook` وسجّل عنوانه في لوحة Moyasar.
  تأكيد الدفع وحفظ البطاقة وتفعيل الشراء يعتمد على وصول الـ Webhook والتحقق منه.
- حفظ بطاقة مستقلة متاح في وضع الاختبار عبر معاملة تحقق تجريبية بقيمة 1 ﷼
  فقط؛ لا تُضاف رسوم تحقق في وضع الإنتاج. في الإنتاج تُحفَظ البطاقة بعد أول دفعة
  ناجحة. لا تضع مفاتيح `sk_...` أو أسرار Webhook داخل Flutter أو `.env` المضمّن.

## التحقق من الترخيص

خدمة `fal_backend` منفصلة وتستخدم Playwright للتحقق من بوابة REGA. شغّلها من
مجلدها عند الحاجة:

```powershell
cd fal_backend
npm install
npm start
```

## وسائط إعلانات المنصة

تتطلب وسائط الإعلانات ترحيلي `20261223020000_platform_ad_media.sql` و
`20261223030000_platform_ad_review.sql` قبل استخدام النموذج أو تحميل إعلانات
الدخول. يرسل موظف الإعلانات الطلب للمراجعة؛ يوافق مالك المنصة أو موظف مخوّل
بالمنح ولديه صلاحية الإعلانات على الطلب قبل نشره. يبقى الإعلان السابق منشوراً
حتى اعتماد التعديل. ملف واحد لكل إعلان: صور JPG/PNG/WebP أو PDF
حتى 10 MiB، وفيديو MP4/WebM حتى 25 MiB. حاوية `platform-ads` خاصة؛ يستطيع
موظفو الإعلانات المخولون مراجعة الوسائط، بينما يحصل مستخدمو شاشة الدخول على
رابط موقّع قصير الصلاحية للوسائط المنشورة فقط. لا تكون ملفات المسودات قابلة
للقراءة العامة قبل الموافقة. الرفع والحذف محصوران بموظفي الإعلانات المخولين
ضمن مسار المستخدم. الفيديو والكتيب يفتحان بطلب المستخدم، والروابط الاجتماعية
لا تُضمّن.
قد يترك فشل الحفظ ملفاً غير مرتبط؛ يلزم فحص الملفات غير المرتبطة قبل حذفها،
لأن الملف قد يكون مرتبطاً بإعلان آخر.
يتطلب تحديث إعلانات الدخول الفوري ترحيل
`20261223010000_ads_login_realtime.sql` أيضاً.

يضيف ترحيل `20261223040000_platform_login_ad_owner.sql` اعتماد المالك الفوري
لإعلانات الدخول؛ يتطلب اختباره في قاعدة بيانات تجريبية قبل تطبيقه. لا ينفذ
الترحيل الاعتماد التلقائي بعد مهلة أو جدولة ظهور الإعلانات. التفاصيل في
`docs/platform_login_ad_lifecycle.md`.

ترحيل `20261223050000_platform_notification_proposals.sql` منفصل لمقترحات
الإشعارات ومراجعتها فقط؛ لا يرسل إشعارات ولا يجدول إرسالها. يلزم اختباره في
قاعدة بيانات تجريبية قبل تطبيقه. التفاصيل في
`docs/platform_notification_proposals.md`.

## قاعدة البيانات

الترحيلات الرسمية موجودة في `supabase/migrations`. توجد ترحيلات موسومة
`dev_test` أو `grant_test` أو `reset` للاختبار المحلي فقط؛ راجع
`supabase/migrations/README.md` قبل تطبيقها على بيئة مشتركة.

## الاختبارات

اختبارات زر الإغلاق الموحد موجودة في
`test/app_page_close_button_test.dart`. زر `X` يستخدم `SafeOverlayPop` ويغلق
الطبقة الحالية أو يرجع إلى الصفحة السابقة دون إسقاط هيكل لوحة المستخدم.

قبل اعتبار النسخة جاهزة، يجب اختبار المسارات الحية يدوياً: التسجيل، رمز
التحقق، إنشاء إعلان، التراخيص، الدفع، الحجز، الإشعارات، والخروج.

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
