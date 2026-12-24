import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/platform_notification_proposals_service.dart';

/// Review-only workspace. Opening this screen does not enable delivery.
class PlatformNotificationProposalsScreen extends StatefulWidget {
  const PlatformNotificationProposalsScreen({
    super.key,
    required this.lang,
    this.api,
    this.canSubmit = true,
    this.canReview = true,
    this.embedded = false,
  });

  final String lang;
  final PlatformNotificationProposalsApi? api;
  final bool canSubmit;
  final bool canReview;
  final bool embedded;

  @override
  State<PlatformNotificationProposalsScreen> createState() =>
      _PlatformNotificationProposalsScreenState();
}

class _PlatformNotificationProposalsScreenState
    extends State<PlatformNotificationProposalsScreen> {
  late final PlatformNotificationProposalsApi api = widget.api ??
      PlatformNotificationProposalsService(Supabase.instance.client);
  final form = GlobalKey<FormState>();
  final titleAr = TextEditingController();
  final titleEn = TextEditingController();
  final bodyAr = TextEditingController();
  final bodyEn = TextEditingController();
  String? audience;
  bool bell = false;
  bool push = false;
  DateTime? riyadhTime;
  bool busy = false;
  String? message;
  List<Map<String, dynamic>> rows = [];

  bool get ar => widget.lang.toLowerCase().startsWith('ar');
  String t(String arabic, String english) => ar ? arabic : english;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    titleAr.dispose();
    titleEn.dispose();
    bodyAr.dispose();
    bodyEn.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await api.list();
      if (mounted) setState(() => rows = result);
    } catch (_) {
      if (mounted) {
        setState(() =>
            message = t('تعذر تحميل الطلبات.', 'Could not load proposals.'));
      }
    }
  }

  Future<void> _pickTime() async {
    // Riyadh is UTC+03:00; use UTC fields as civil time, not device timezone.
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    final date = await showDatePicker(
      context: context,
      locale: Locale(ar ? 'ar' : 'en'),
      initialDate: DateTime(now.year, now.month, now.day),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context,
        builder: (context, child) => Localizations.override(
            context: context, locale: Locale(ar ? 'ar' : 'en'), child: child),
        initialTime: TimeOfDay(hour: now.hour, minute: now.minute));
    if (time == null || !mounted) return;
    setState(() => riyadhTime =
        DateTime.utc(date.year, date.month, date.day, time.hour, time.minute));
  }

  String _civil(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')} '
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  Future<void> _submit() async {
    if (!form.currentState!.validate()) return;
    final when = riyadhTime;
    if (audience == null ||
        (!bell && !push) ||
        when == null ||
        !when.isAfter(DateTime.now().toUtc().add(const Duration(hours: 3)))) {
      setState(() => message = t(
          'اختر الجمهور وقناة واحدة على الأقل ووقتاً مستقبلياً بتوقيت الرياض.',
          'Choose an audience, at least one channel, and a future Riyadh time.'));
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await api.submit({
        'p_audience': audience,
        'p_bell': bell,
        'p_device_push': push,
        'p_title_ar': titleAr.text.trim(),
        'p_title_en': titleEn.text.trim(),
        'p_body_ar': bodyAr.text.trim(),
        'p_body_en': bodyEn.text.trim(),
        'p_intended_riyadh': _civil(when),
      });
      if (!mounted) return;
      titleAr.clear();
      titleEn.clear();
      bodyAr.clear();
      bodyEn.clear();
      setState(() {
        audience = null;
        bell = false;
        push = false;
        riyadhTime = null;
        message = t('حُفظ الطلب للمراجعة فقط؛ لم يُرسل شيء.',
            'Proposal submitted for review only; nothing was sent.');
      });
      await _load();
    } catch (_) {
      if (mounted) {
        setState(() => message = t(
            'تعذر تأكيد نتيجة الطلب. حدّث القائمة قبل إعادة المحاولة.',
            'Could not confirm submission. Refresh the list before retrying.'));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _review(String id, bool approve) async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await api.review(id, approve);
      if (mounted) {
        setState(() => message = t('سُجل القرار فقط؛ لن تُرسل إشعارات.',
            'Decision recorded only; no notifications will be sent.'));
      }
      await _load();
    } catch (_) {
      if (mounted) {
        setState(() => message = t(
            'تعذر تأكيد القرار. حدّث القائمة قبل إعادة المحاولة؛ يلزم مراجع مخول آخر وطلب معلق.',
            'Could not confirm decision. Refresh before retrying; a different authorized reviewer and pending proposal are required.'));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(TextEditingController controller, String label, int limit) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        maxLength: limit,
        maxLines: limit > 120 ? 3 : 1,
        validator: (value) => (value ?? '').trim().isEmpty
            ? t('هذا الحقل مطلوب', 'Required')
            : null,
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
            automaticallyImplyLeading: !widget.embedded,
            title: Text(t('طلبات الإشعارات — للمراجعة فقط',
                'Notification proposals — review only'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(t(
              'للمراجعة فقط: لا يوجد إرسال أو جدولة تلقائية للجرس أو للجوال، حتى بعد الموافقة.',
              'Review only: no bell or device push delivery or automatic scheduling, even after approval.')),
          if (message != null)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(message!)),
          if (widget.canSubmit)
            Form(
                key: form,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _field(titleAr, t('العنوان بالعربية', 'Title in Arabic'),
                          120),
                      _field(titleEn,
                          t('العنوان بالإنجليزية', 'Title in English'), 120),
                      _field(
                          bodyAr, t('النص بالعربية', 'Body in Arabic'), 1000),
                      _field(bodyEn, t('النص بالإنجليزية', 'Body in English'),
                          1000),
                      DropdownButtonFormField<String>(
                        value: audience,
                        decoration: InputDecoration(
                            labelText:
                                t('الجمهور المطلوب', 'Intended audience')),
                        items: [
                          DropdownMenuItem(
                              value: 'all_users',
                              child: Text(t('جميع المستخدمين', 'All users'))),
                          DropdownMenuItem(
                              value: 'platform_team',
                              child: Text(t('فريق المنصة', 'Platform team'))),
                        ],
                        onChanged: busy
                            ? null
                            : (value) => setState(() => audience = value),
                      ),
                      CheckboxListTile(
                          value: bell,
                          onChanged: busy
                              ? null
                              : (v) => setState(() => bell = v ?? false),
                          title: Text(t('الجرس داخل التطبيق', 'In-app bell'))),
                      CheckboxListTile(
                          value: push,
                          onChanged: busy
                              ? null
                              : (v) => setState(() => push = v ?? false),
                          title: Text(t('إشعار الجهاز', 'Device push'))),
                      TextButton(
                          onPressed: busy ? null : _pickTime,
                          child: Text(riyadhTime == null
                              ? t('اختر الوقت المقترح — الرياض',
                                  'Choose intended time — Riyadh')
                              : '${_civil(riyadhTime!)} (${t('توقيت الرياض', 'Riyadh time')})')),
                      ElevatedButton(
                          onPressed: busy ? null : _submit,
                          child:
                              Text(t('إرسال للمراجعة', 'Submit for review'))),
                    ])),
          const Divider(),
          Text(t('الطلبات والقرارات', 'Proposals and decisions'),
              style: Theme.of(context).textTheme.titleLarge),
          TextButton(
            onPressed: busy ? null : _load,
            child: Text(t('تحديث القائمة', 'Refresh list')),
          ),
          for (final row in rows)
            Card(
                child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${row[ar ? 'title_ar' : 'title_en']}'),
                    Text('${row[ar ? 'body_ar' : 'body_en']}'),
                    Text(
                        '${t('الجمهور', 'Audience')}: ${row['audience'] == 'all_users' ? t('جميع المستخدمين', 'All users') : t('فريق المنصة', 'Platform team')}'),
                    Text(
                        '${t('القنوات', 'Channels')}: ${row['bell'] == true ? t('الجرس ', 'Bell ') : ''}${row['device_push'] == true ? t('الجهاز', 'Device push') : ''}'),
                    Text(
                        '${t('الوقت المقترح — الرياض', 'Intended time — Riyadh')}: ${_civil(DateTime.parse(row['intended_at'].toString()).toUtc().add(const Duration(hours: 3)))}'),
                    Text(
                        '${t('الحالة', 'Status')}: ${row['status'] == 'pending' ? t('قيد المراجعة', 'Pending') : row['status'] == 'approved' ? t('موافق عليه دون إرسال', 'Approved, not sent') : t('مرفوض', 'Rejected')}'),
                    Text(
                        '${t('المقدم', 'Submitted by')}: ${row['submitted_by']} — ${row['submitted_at']}'),
                    if (row['reviewed_by'] != null)
                      Text(
                          '${t('المراجع', 'Reviewed by')}: ${row['reviewed_by']} — ${row['reviewed_at']}'),
                    if (widget.canReview && row['status'] == 'pending')
                      Wrap(children: [
                        TextButton(
                            onPressed: busy
                                ? null
                                : () => _review(row['id'].toString(), true),
                            child: Text(t('موافقة للمراجعة فقط',
                                'Approve for review only'))),
                        TextButton(
                            onPressed: busy
                                ? null
                                : () => _review(row['id'].toString(), false),
                            child: Text(t('رفض', 'Reject'))),
                      ]),
                  ]),
            )),
        ]),
      ),
    );
  }
}
