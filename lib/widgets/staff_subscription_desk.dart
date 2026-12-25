import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/notifications/in_app_notification_sound.dart';
import '../core/payment/payment_account_guard.dart';
import '../core/platform/staff_subscription_actions.dart';
import '../core/utils/date_helper.dart';
import '../l10n/app_localizations.dart';
import 'app_shimmer.dart';
import 'aqar_text_field.dart';
import 'subscription_staff_reports_panel.dart';

class StaffSubscriptionDesk extends StatefulWidget {
  const StaffSubscriptionDesk({super.key, required this.isAr});
  final bool isAr;

  @override
  State<StaffSubscriptionDesk> createState() => _StaffSubscriptionDeskState();
}

class _StaffSubscriptionDeskState extends State<StaffSubscriptionDesk>
    with PaymentAccountGuard<StaffSubscriptionDesk> {
  final _client = Supabase.instance.client;
  final _filter = TextEditingController();
  List<Map<String, dynamic>> _rows = const [];
  Timer? _debounce;
  Timer? _poll;
  int _version = 0;
  bool _loading = true;
  bool _saving = false;
  bool _failed = false;
  bool _fetching = false;
  Set<String>? _seenRequests;
  String? get _actor => _client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_saving && !_fetching && !_loading && paymentAccountActive) {
        unawaited(_load(quiet: true));
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _debounce?.cancel();
    _filter.dispose();
    super.dispose();
  }

  void _search(String value) {
    _version++;
    _seenRequests = null;
    _fetching = false;
    _debounce?.cancel();
    setState(() {
      _rows = const [];
      _failed = false;
      _loading = validStaffUserFilter(value);
    });
    if (_loading) {
      _debounce =
          Timer(const Duration(milliseconds: 350), () => unawaited(_load()));
    }
  }

  Future<void> _load({bool quiet = false}) async {
    if (!paymentAccountActive || !validStaffUserFilter(_filter.text)) return;
    _debounce?.cancel();
    final version = ++_version;
    final id = normalizeStaffUserId(_filter.text);
    _fetching = true;
    if (!quiet) setState(() => _loading = true);
    try {
      final result = await _client.rpc(
        'platform_staff_subscription_desk',
        params: {'p_user_id': id.isEmpty ? null : id},
      ).timeout(const Duration(seconds: 12));
      if (!mounted || !paymentAccountActive || version != _version) return;
      if (result is! Map || result['ok'] != true || result['rows'] is! List) {
        throw const FormatException();
      }
      final rows = (result['rows'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((row) => id.isEmpty || row['user_id'] == id)
          .toList();
      final pending = rows
          .where((row) => row['can_review'] == true)
          .map((row) => row['request_id'])
          .whereType<String>()
          .toSet();
      final previous = _seenRequests;
      if (quiet &&
          previous != null &&
          pending.difference(previous).isNotEmpty &&
          ModalRoute.of(context)?.isCurrent == true) {
        playInAppNotificationChime(kind: 'notice');
      }
      _seenRequests = pending;
      setState(() {
        _rows = rows;
        _failed = false;
      });
    } catch (_) {
      if (!paymentAccountActive || version != _version) return;
      setState(() {
        _failed = true;
        _rows = const [];
      });
    } finally {
      if (paymentAccountActive && version == _version) {
        setState(() {
          _loading = false;
          _fetching = false;
        });
      }
    }
  }

  String _label(AppLocalizations t, StaffSubscriptionAction action) =>
      switch (action) {
        StaffSubscriptionAction.stop => t.opsSubStop,
        StaffSubscriptionAction.restore => t.opsSubRestore,
        StaffSubscriptionAction.approve => t.opsSubApprove,
        StaffSubscriptionAction.reject => t.opsSubReject,
      };

  Future<void> _act(
      Map<String, dynamic> row, StaffSubscriptionAction action) async {
    if (_saving ||
        !paymentAccountActive ||
        !_rows.contains(row) ||
        !staffSubscriptionActions(row, _actor).contains(action)) {
      return;
    }
    _version++;
    _fetching = false;
    setState(() => _saving = true);
    final t = AppLocalizations.of(context)!;
    final review = row['request_id'] != null;
    var reason = '';
    try {
      final confirmation = await showDialog<String>(
        context: context,
        builder: (dialog) => StatefulBuilder(builder: (context, update) {
          return AlertDialog(
            scrollable: true,
            title: Text(_label(t, action)),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_name(row)),
              Text(DateHelper.ltrIsolate(row['user_id'].toString())),
              Text(t.opsSubTerms),
              const SizedBox(height: 12),
              AqarTextField(
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                maxLength: 300,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(labelText: t.opsSubReason),
                onChanged: (text) => update(() => reason = text),
              ),
            ]),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: Text(t.opsSubClose)),
              FilledButton(
                onPressed: validStaffReason(reason) && paymentAccountActive
                    ? () => Navigator.pop(dialog, reason.trim())
                    : null,
                child: Text(t.opsSubConfirm),
              ),
            ],
          );
        }),
      );
      if (confirmation == null || !paymentAccountActive) return;
      final result = await _client.rpc(
        review
            ? 'platform_staff_review_subscription'
            : 'platform_staff_set_subscription_status',
        params: {
          if (review) ...{
            'p_request_id': row['request_id'],
            'p_approve': action == StaffSubscriptionAction.approve,
          } else ...{
            'p_subscription_id': row['id'],
            'p_status':
                action == StaffSubscriptionAction.stop ? 'cancelled' : 'active',
          },
          'p_reason': confirmation,
        },
      ).timeout(const Duration(seconds: 15));
      if (!mounted || !paymentAccountActive) return;
      final ok = result is Map && result['ok'] == true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? (review ? t.opsSubRecorded : t.opsSubSubmitted)
            : t.opsSubFailed),
      ));
      await _load();
    } catch (_) {
      if (!mounted || !paymentAccountActive) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.opsSubFailed)));
      await _load();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _name(Map<String, dynamic> row) =>
      (row[widget.isAr ? 'name_ar' : 'name_en'] ?? '—').toString();

  Widget _card(Map<String, dynamic> row, AppLocalizations t) {
    final pending = row['request_id'] != null;
    final active = row['status'] == 'active';
    final date = DateTime.tryParse(row['end_date'].toString());
    return Card(
        child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_name(row), style: Theme.of(context).textTheme.titleMedium),
        SelectableText(DateHelper.ltrIsolate(row['user_id'].toString())),
        if (date != null)
          Text(
              '${t.opsSubEnd} · ${DateHelper.ltrIsolate(DateHelper.civilDigits(date))}'),
        Text(active ? t.opsDeskPromoActive : t.opsDeskPromoInactive),
        if (pending) ...[
          Text(row['requested_status'] == 'cancelled'
              ? t.opsSubPendingStop
              : t.opsSubPendingRestore),
          Text(row['reason']?.toString() ?? ''),
        ],
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final action in staffSubscriptionActions(row, _actor))
            OutlinedButton(
                onPressed: _saving ? null : () => _act(row, action),
                child: Text(_label(t, action))),
        ]),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (!paymentAccountActive) return const SizedBox.shrink();
    final t = AppLocalizations.of(context)!;
    final pending = _rows.where((r) => r['request_id'] != null).length;
    return ListView(
      padding: const EdgeInsets.all(12),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Text(t.opsSubTerms),
        const SizedBox(height: 12),
        AqarTextField(
          controller: _filter,
          enabled: !_saving,
          onChanged: _search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _load(),
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
              labelText: t.opsSubUser,
              errorText: validStaffUserFilter(_filter.text)
                  ? null
                  : t.opsSubInvalidUser,
              suffixIcon: IconButton(
                  tooltip: t.refreshLabel,
                  onPressed: _saving || _loading ? null : () => _load(),
                  icon: const Icon(Icons.refresh))),
        ),
        if (pending > 0) Text('${t.opsSubPending} · $pending'),
        if (_loading)
          const SizedBox(
              height: 140, child: CartRowSkeletonList(count: 2, topPadding: 8))
        else if (_failed)
          Text(t.opsSubFailed)
        else if (_rows.isEmpty && validStaffUserFilter(_filter.text))
          Text(t.opsSubEmpty)
        else
          for (final row in _rows) _card(row, t),
        const Divider(height: 28),
        SubscriptionStaffReportsPanel(isAr: widget.isAr),
      ],
    );
  }
}
