import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:aqar_user/widgets/aqar_text_field.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/date_helper.dart';
import '../main.dart' show langNotifier;
import '../services/session_tracking_service.dart';
import '../widgets/session_tile.dart';
import 'package:aqar_user/widgets/app_notice.dart';

class SessionHistoryScreen extends StatefulWidget {
  const SessionHistoryScreen({super.key});

  @override
  State<SessionHistoryScreen> createState() => _SessionHistoryScreenState();
}

class _SessionHistoryScreenState extends State<SessionHistoryScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  final _deviceCtrl = TextEditingController();
  String _deviceFilter = '';
  DateTime? _from;
  DateTime? _to;
  String? _currentTrackedId;

  bool get _isAr => langNotifier.value != 'en';

  @override
  void dispose() {
    _deviceCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final sid = await SessionTrackingService.currentTrackedSessionId();
    if (mounted) setState(() => _currentTrackedId = sid);
    await _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // تنظيف تلقائي للجلسات الأقدم من 90 يوماً لتخفيف الحمل.
      try {
        await Supabase.instance.client.rpc(
          'purge_my_old_user_sessions',
          params: {'p_days': 90},
        );
      } catch (_) {}

      dynamic raw =
          await Supabase.instance.client.rpc('list_my_user_sessions');
      if (raw is String) {
        try {
          raw = jsonDecode(raw);
        } catch (_) {}
      }
      List<Map<String, dynamic>> list = [];
      if (raw is List) {
        list = raw
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } else if (raw is Map && raw['ok'] == false) {
        list = [];
      }
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Iterable<Map<String, dynamic>> get _filtered sync* {
    for (final e in _items) {
      final q = _deviceFilter.trim().toLowerCase();
      if (q.isNotEmpty) {
        final blob =
            '${e['device_info']} ${e['browser_info']} ${e['os_info']}'
                .toLowerCase();
        if (!blob.contains(q)) continue;
      }
      if (_from != null) {
        final t = DateTime.tryParse('${e['login_at']}');
        if (t == null || t.isBefore(_from!)) continue;
      }
      if (_to != null) {
        final t = DateTime.tryParse('${e['login_at']}');
        if (t == null || t.isAfter(_to!.add(const Duration(days: 1)))) {
          continue;
        }
      }
      yield e;
    }
  }

  void _clearFilters() {
    _deviceCtrl.clear();
    setState(() {
      _from = null;
      _to = null;
      _deviceFilter = '';
    });
  }

  Future<void> _pickDate({required bool from}) async {
    final now = DateTime.now();
    final initial = (from ? _from : _to) ?? now;
    final picked = await showDatePicker(
      context: context,
      locale: Locale(_isAr ? 'ar' : 'en'),
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      helpText: from
          ? (_isAr ? 'من تاريخ' : 'From date')
          : (_isAr ? 'إلى تاريخ' : 'To date'),
      cancelText: _isAr ? 'إلغاء' : 'Cancel',
      confirmText: _isAr ? 'تم' : 'OK',
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = picked;
        if (_to != null && _to!.isBefore(picked)) _to = picked;
      } else {
        _to = picked;
        if (_from != null && _from!.isAfter(picked)) _from = picked;
      }
    });
  }

  Widget _dateField({required bool from}) {
    final value = from ? _from : _to;
    final label = from
        ? (_isAr ? 'من تاريخ' : 'From date')
        : (_isAr ? 'إلى تاريخ' : 'To date');
    final text = value == null
        ? (_isAr ? 'اختر التاريخ' : 'Choose a date')
        : DateHelper.fmtCivilDate(value, isAr: _isAr);
    return InkWell(
      onTap: () => _pickDate(from: from),
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Future<void> _revokeOthers() async {
    final res = await SessionTrackingService.revokeOtherSessions(
      Supabase.instance.client,
      keepSessionId: _currentTrackedId,
    );
    if (!mounted) return;
    AppNotice.offer(context, 
      SnackBar(content: Text('${res['closed'] ?? res}')),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered.toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_isAr ? 'سجل الجلسات' : 'Session history'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: _dateField(from: true)),
                    const SizedBox(width: 8),
                    Expanded(child: _dateField(from: false)),
                  ],
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: (_from == null &&
                            _to == null &&
                            _deviceFilter.isEmpty)
                        ? null
                        : _clearFilters,
                    child: Text(_isAr ? 'مسح' : 'Clear'),
                  ),
                ),
                AqarTextField(
                  controller: _deviceCtrl,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: _isAr ? 'بحث عن جهاز' : 'Search a device',
                    hintText: _isAr
                        ? 'اسم الجهاز أو المتصفح، مثل Chrome'
                        : 'Device or browser, such as Chrome',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _deviceFilter = v),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.tonalIcon(
                    onPressed: _revokeOthers,
                    icon: const Icon(Icons.phonelink_erase_outlined),
                    label: Text(
                      _isAr ? 'إنهاء الجلسات الأخرى' : 'End other sessions',
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _isAr
                    ? 'النتائج: ${rows.length}'
                    : 'Results: ${rows.length}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : rows.isEmpty
                    ? Center(
                        child: Text(
                          _isAr
                              ? 'لا توجد جلسات ضمن هذه التصفية.'
                              : 'No sessions match this filter.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: rows.length,
                        itemBuilder: (_, i) {
                          final s = rows[i];
                          final id = '${s['id'] ?? ''}';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: SessionTile(
                              isArabic: _isAr,
                              session: s,
                              isCurrent:
                                  id.isNotEmpty && id == _currentTrackedId,
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

}
