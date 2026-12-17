import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/notifications/in_app_notification_catalog.dart';
import '../services/marketing_flow_service.dart';
import 'package:aqar_user/widgets/app_notice.dart';

/// طلب معاينة العقار: المهتم يقترح وقتاً، والمعلن يؤكد أو يعتذر أو يقترح وقتاً بديلاً.
/// كل خطوة تُسجَّل وتُشعِر الطرف الآخر داخل التطبيق (الخادم هو المرجع في التحقق).
class PropertyViewingPanel extends StatefulWidget {
  const PropertyViewingPanel({
    super.key,
    required this.propertyId,
    required this.ownerId,
    required this.currentUserId,
    required this.isAr,
  });

  final String propertyId;
  final String ownerId;
  final String currentUserId;
  final bool isAr;

  @override
  State<PropertyViewingPanel> createState() => _PropertyViewingPanelState();
}

class _PropertyViewingPanelState extends State<PropertyViewingPanel> {
  List<Map<String, dynamic>> _rows = const [];
  bool _loading = true;
  bool _busy = false;

  SupabaseClient get _sb => Supabase.instance.client;
  bool get _isOwner =>
      widget.currentUserId.trim().isNotEmpty &&
      widget.currentUserId.trim() == widget.ownerId.trim();
  bool get _ar => widget.isAr;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await _sb
          .from('property_viewing_requests')
          .select()
          .eq('property_id', widget.propertyId)
          .order('created_at', ascending: false)
          .limit(30);
      if (!mounted) return;
      setState(() {
        _rows = (data as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  DateTime? _dt(dynamic v) =>
      DateTime.tryParse((v ?? '').toString())?.toLocal();

  String _fmt(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}  ${two(d.hour)}:${two(d.minute)}';
  }

  Future<DateTime?> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 17, minute: 0),
    );
    if (time == null) return null;
    final dt =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (dt.isBefore(now.add(const Duration(hours: 1)))) {
      _toast(_ar
          ? 'اختر موعداً بعد ساعة على الأقل من الآن.'
          : 'Pick a time at least one hour from now.');
      return null;
    }
    return dt;
  }

  void _toast(String m) {
    if (!mounted) return;
    AppNotice.offer(context, SnackBar(content: Text(m)));
  }

  String _err(Object e) {
    final s = e.toString();
    if (s.contains('viewing_already_active')) {
      return _ar
          ? 'لديك طلب معاينة نشط لهذا العقار بالفعل.'
          : 'You already have an active request.';
    }
    if (s.contains('viewing_rate_limited')) {
      return _ar
          ? 'وصلت للحد اليومي لطلبات المعاينة، حاول غداً.'
          : 'Daily request limit reached.';
    }
    if (s.contains('invalid_viewing_time')) {
      return _ar ? 'الموعد غير صالح.' : 'Invalid time.';
    }
    if (s.contains('cannot_request_own_property')) {
      return _ar ? 'لا يمكنك طلب معاينة عقارك.' : 'This is your own listing.';
    }
    if (s.contains('property_not_published')) {
      return _ar
          ? 'طلب المعاينة يظهر بعد نشر الإعلان فقط.'
          : 'A viewing request is available only after the listing is published.';
    }
    return _ar ? 'تعذر تنفيذ العملية الآن.' : 'Could not complete the action.';
  }

  Future<void> _run(Future<void> Function() fn, String okMsg) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await fn();
      _toast(okMsg);
      await _load();
    } catch (e) {
      _toast(_err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _request() async {
    final dt = await _pickDateTime();
    if (dt == null || !mounted) return;
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_ar ? 'تأكيد طلب المعاينة' : 'Confirm viewing request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${_ar ? 'الموعد المقترح' : 'Proposed'}: ${_fmt(dt)}'),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLength: 300,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: _ar ? 'ملاحظة للمعلن (اختياري)' : 'Note (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_ar ? 'إرسال الطلب' : 'Send'),
          ),
        ],
      ),
    );
    final note = noteCtrl.text;
    noteCtrl.dispose();
    if (ok != true) return;
    await _run(
      () => _sb.rpc('request_property_viewing', params: {
        'p_property_id': widget.propertyId,
        'p_proposed_at': dt.toUtc().toIso8601String(),
        'p_note': note,
      }),
      _ar
          ? 'أُرسل طلب المعاينة، وسيصلك إشعار عند رد المعلن.'
          : 'Request sent. You will be notified.',
    );
  }

  Future<void> _owner(String id, String action, {DateTime? counter}) {
    return _run(
      () => _sb.rpc('respond_property_viewing', params: {
        'p_request_id': id,
        'p_action': action,
        'p_counter_at': counter?.toUtc().toIso8601String(),
      }),
      _ar ? 'تم إرسال ردك للمهتم.' : 'Response sent.',
    );
  }

  Future<void> _requester(String id, String action) {
    return _run(
      () => _sb.rpc('requester_respond_property_viewing', params: {
        'p_request_id': id,
        'p_action': action,
      }),
      _ar ? 'تم تحديث الطلب.' : 'Request updated.',
    );
  }

  ({String label, Color color}) _status(String s) {
    switch (s) {
      case 'confirmed':
        return (label: _ar ? 'مؤكد' : 'Confirmed', color: Colors.green);
      case 'counter_proposed':
        return (
          label: _ar ? 'موعد بديل مقترح' : 'Counter proposed',
          color: Colors.orange
        );
      case 'declined':
        return (label: _ar ? 'معتذر عنه' : 'Declined', color: Colors.red);
      case 'cancelled':
        return (label: _ar ? 'ملغى' : 'Cancelled', color: Colors.grey);
      default:
        return (label: _ar ? 'بانتظار الرد' : 'Pending', color: Colors.blue);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SizedBox.shrink();
    final mine = _rows
        .where((r) => r['requester_id']?.toString() == widget.currentUserId)
        .toList();
    final visible = _isOwner ? _rows : mine;
    final active = mine.any((r) {
      final s = r['status']?.toString();
      return s == 'pending' || s == 'counter_proposed' || s == 'confirmed';
    });
    if (_isOwner) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: .6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.event_available_rounded, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isOwner
                        ? (_ar ? 'طلبات المعاينة' : 'Viewing requests')
                        : (_ar ? 'معاينة العقار' : 'Property viewing'),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final r in visible.take(_isOwner ? 10 : 3)) _row(r, cs),
            if (!_isOwner && !active) ...[
              const SizedBox(height: 6),
              FilledButton.icon(
                onPressed: _busy ? null : _request,
                icon: Icon(appGlyph(Icons.calendar_month_rounded)),
                label: Text(_ar ? 'اطلب معاينة' : 'Request a viewing'),
              ),
              const SizedBox(height: 6),
              Text(
                _ar
                    ? 'اقترح وقتاً يناسبك وسيؤكده المعلن أو يقترح بديلاً. التواصل والمعاينة داخل التطبيق دون أي دفع.'
                    : 'Propose a time; the advertiser confirms or suggests another.',
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> r, ColorScheme cs) {
    final id = r['id'].toString();
    final status = r['status']?.toString() ?? 'pending';
    final st = _status(status);
    final proposed = _dt(r['proposed_at']);
    final counter = _dt(r['counter_at']);
    final shown = status == 'confirmed'
        ? (_dt(r['confirmed_at']) ?? proposed)
        : (status == 'counter_proposed' ? counter : proposed);
    final note = (r['requester_note'] ?? '').toString().trim();

    final actions = <Widget>[];
    if (_isOwner && status == 'pending') {
      actions.addAll([
        FilledButton(
          onPressed: _busy ? null : () => _owner(id, 'confirm'),
          child: Text(_ar ? 'تأكيد' : 'Confirm'),
        ),
        OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  final d = await _pickDateTime();
                  if (d != null) await _owner(id, 'counter', counter: d);
                },
          child: Text(_ar ? 'اقتراح وقت آخر' : 'Suggest other time'),
        ),
        TextButton(
          onPressed: _busy ? null : () => _owner(id, 'decline'),
          child: Text(_ar ? 'اعتذار' : 'Decline'),
        ),
      ]);
    } else if (!_isOwner && status == 'counter_proposed') {
      actions.addAll([
        FilledButton(
          onPressed: _busy ? null : () => _requester(id, 'accept'),
          child: Text(_ar ? 'قبول الموعد' : 'Accept'),
        ),
        TextButton(
          onPressed: _busy ? null : () => _requester(id, 'decline'),
          child: Text(_ar ? 'إلغاء الطلب' : 'Cancel request'),
        ),
      ]);
    } else if (!_isOwner && (status == 'pending' || status == 'confirmed')) {
      actions.add(TextButton(
        onPressed: _busy ? null : () => _requester(id, 'cancel'),
        child: Text(_ar ? 'إلغاء الطلب' : 'Cancel request'),
      ));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: st.color.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: st.color.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    st.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: st.color,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (shown != null)
                  Expanded(
                    child: Text(
                      _fmt(shown),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
            if (note.isNotEmpty && _isOwner) ...[
              const SizedBox(height: 4),
              Text(note, style: const TextStyle(fontSize: 12)),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 4, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}

/// فتح طلب المعاينة من الإشعار: موافقة أو رفض أو موعد بديل، ثم أرشفة أو حذف الإشعار.
Future<void> openViewingRequestSheet(
  BuildContext context, {
  required Map<String, dynamic> row,
  required bool isAr,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _ViewingNoticeSheet(row: row, isAr: isAr),
  );
}

class _ViewingNoticeSheet extends StatefulWidget {
  const _ViewingNoticeSheet({required this.row, required this.isAr});

  final Map<String, dynamic> row;
  final bool isAr;

  @override
  State<_ViewingNoticeSheet> createState() => _ViewingNoticeSheetState();
}

class _ViewingNoticeSheetState extends State<_ViewingNoticeSheet> {
  Map<String, dynamic>? _req;
  bool _loading = true;
  bool _busy = false;
  String? _note;

  SupabaseClient get _sb => Supabase.instance.client;
  bool get _ar => widget.isAr;

  String get _requestId {
    final map = InAppNotificationCatalog.parseDataColumn(widget.row);
    return (map['viewing_request_id'] ?? '').toString().trim();
  }

  String get _noticeId => (widget.row['id'] ?? '').toString().trim();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = _requestId;
    if (id.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final row = await _sb
          .from('property_viewing_requests')
          .select()
          .eq('id', id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _req = row == null ? null : Map<String, dynamic>.from(row);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmt(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}  ${two(d.hour)}:${two(d.minute)}';
  }

  DateTime? _dt(dynamic v) => DateTime.tryParse((v ?? '').toString())?.toLocal();

  Future<DateTime?> _pick() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 17, minute: 0),
    );
    if (time == null) return null;
    final dt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (dt.isBefore(now.add(const Duration(hours: 1)))) {
      setState(() {
        _note = _ar
            ? 'اختر موعداً بعد ساعة على الأقل.'
            : 'Pick a time at least one hour from now.';
      });
      return null;
    }
    return dt;
  }

  Future<void> _act(Future<void> Function() fn, String ok) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await fn();
      if (!mounted) return;
      setState(() => _note = ok);
      await _load();
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      setState(() {
        _note = s.contains('request_not_pending') || s.contains('request_closed')
            ? (_ar ? 'هذا الطلب أُغلق ولم يعد يحتاج رداً.' : 'This request is already closed.')
            : (_ar ? 'تعذر تنفيذ الرد الآن.' : 'Could not send the response.');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'confirmed':
        return _ar ? 'موعد مؤكد' : 'Confirmed';
      case 'counter_proposed':
        return _ar ? 'موعد بديل' : 'Another time';
      case 'declined':
        return _ar ? 'مرفوض' : 'Declined';
      case 'cancelled':
        return _ar ? 'ملغى' : 'Cancelled';
      default:
        return _ar ? 'بانتظار الرد' : 'Awaiting a reply';
    }
  }

  Future<void> _archive() async {
    if (_noticeId.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await MarketingFlowService(_sb).archiveInAppNotification(_noticeId);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = _ar ? 'تعذرت الأرشفة الآن.' : 'Could not archive this notice.';
      });
    }
  }

  Future<void> _delete() async {
    if (_noticeId.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await MarketingFlowService(_sb).deleteInAppNotification(_noticeId);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = _ar ? 'تعذر الحذف الآن.' : 'Could not delete this notice.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final uid = _sb.auth.currentUser?.id ?? '';
    final req = _req;
    final status = req?['status']?.toString() ?? '';
    final isOwner = req != null && req['owner_id']?.toString() == uid;
    final isRequester = req != null && req['requester_id']?.toString() == uid;
    final when = req == null
        ? null
        : _dt(status == 'confirmed'
            ? (req['confirmed_at'] ?? req['proposed_at'])
            : (status == 'counter_proposed' ? req['counter_at'] : req['proposed_at']));
    final body = (widget.row['body'] ?? widget.row['message'] ?? '').toString();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _ar ? 'طلب معاينة' : 'Viewing request',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(
            _ar
                ? 'ردّ مباشر بلا مراسلة. بعد الرد يصل الطرف الآخر إشعاراً.'
                : 'A direct reply, without a chat. The other person is notified.',
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.35),
          ),
          if (body.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(body.trim()),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: LinearProgressIndicator(),
            )
          else if (req == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _ar
                    ? 'تعذر فتح تفاصيل الطلب. يمكنك أرشفة الإشعار أو حذفه.'
                    : 'The request details could not be opened. You can archive or delete the notice.',
              ),
            )
          else ...[
            const SizedBox(height: 8),
            Text(
              when == null
                  ? _statusLabel(status)
                  : '${_statusLabel(status)} · ${_fmt(when)}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            if (isOwner && status == 'pending')
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                              () => _sb.rpc('respond_property_viewing', params: {
                                'p_request_id': req['id'],
                                'p_action': 'confirm',
                              }),
                              _ar ? 'تم تأكيد الموعد.' : 'The time is confirmed.',
                            ),
                    child: Text(_ar ? 'موافقة' : 'Approve'),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            final d = await _pick();
                            if (d == null) return;
                            await _act(
                              () => _sb.rpc('respond_property_viewing', params: {
                                'p_request_id': req['id'],
                                'p_action': 'counter',
                                'p_counter_at': d.toUtc().toIso8601String(),
                              }),
                              _ar ? 'أُرسل الموعد البديل.' : 'The other time was sent.',
                            );
                          },
                    child: Text(_ar ? 'موعد آخر' : 'Another time'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                              () => _sb.rpc('respond_property_viewing', params: {
                                'p_request_id': req['id'],
                                'p_action': 'decline',
                              }),
                              _ar ? 'تم الاعتذار عن الطلب.' : 'The request was declined.',
                            ),
                    child: Text(_ar ? 'رفض' : 'Decline'),
                  ),
                ],
              ),
            if (isRequester && status == 'counter_proposed')
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                              () => _sb.rpc(
                                'requester_respond_property_viewing',
                                params: {
                                  'p_request_id': req['id'],
                                  'p_action': 'accept',
                                },
                              ),
                              _ar ? 'قبلت الموعد البديل.' : 'You accepted the other time.',
                            ),
                    child: Text(_ar ? 'قبول الموعد' : 'Accept'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                              () => _sb.rpc(
                                'requester_respond_property_viewing',
                                params: {
                                  'p_request_id': req['id'],
                                  'p_action': 'decline',
                                },
                              ),
                              _ar ? 'أُلغي الطلب ويمكنك طلب موعد لاحق.' : 'Cancelled. You can request again later.',
                            ),
                    child: Text(_ar ? 'رفض' : 'Decline'),
                  ),
                ],
              ),
            if (isRequester && (status == 'pending' || status == 'confirmed'))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => _act(
                            () => _sb.rpc(
                              'requester_respond_property_viewing',
                              params: {
                                'p_request_id': req['id'],
                                'p_action': 'cancel',
                              },
                            ),
                            _ar
                                ? 'أُلغي الطلب. يمكنك طلب معاينة جديدة لهذا العقار.'
                                : 'Cancelled. You can request a new viewing for this listing.',
                          ),
                  child: Text(_ar ? 'إلغاء الطلب' : 'Cancel request'),
                ),
              ),
            if (!isOwner && !isRequester)
              Text(
                _ar
                    ? 'هذا الإشعار لا يخص ردّاً متاحاً لك الآن.'
                    : 'This notice has no reply available for you now.',
              ),
          ],
          if ((_note ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_note!, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _archive,
                icon: const Icon(Icons.archive_outlined, size: 18),
                label: Text(_ar ? 'أرشفة' : 'Archive'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: Text(_ar ? 'حذف' : 'Delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
