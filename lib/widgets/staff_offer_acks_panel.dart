import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/notifications/in_app_notification_sound.dart';
import '../core/utils/app_money.dart';
import '../core/utils/date_helper.dart';

/// أرشيف إقرارات عروض المسوقين لسطح مكتب الإدارة.
class StaffOfferAcksPanel extends StatefulWidget {
  const StaffOfferAcksPanel({super.key, required this.isAr});

  final bool isAr;

  @override
  State<StaffOfferAcksPanel> createState() => _StaffOfferAcksPanelState();
}

class _StaffOfferAcksPanelState extends State<StaffOfferAcksPanel> {
  final _q = TextEditingController();
  Timer? _poll;
  bool _loading = true;
  bool _archived = false;
  bool _byUser = false;
  bool _primed = false;
  String? _err;
  List<Map<String, dynamic>> _rows = const [];

  bool get _isAr => widget.isAr;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _poll = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(_load(quiet: true));
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet && mounted) setState(() => _loading = true);
    try {
      final res = await Supabase.instance.client.rpc(
        'staff_list_offer_liability_acks',
        params: {
          'p_query': _q.text.trim(),
          'p_include_archived': _archived,
        },
      );
      final list = <Map<String, dynamic>>[];
      if (res is List) {
        for (final e in res) {
          if (e is Map) list.add(Map<String, dynamic>.from(e));
        }
      }
      final unseen = list.where((r) => (r['seen_at'] ?? '').toString().isEmpty).length;
      if (_primed && unseen > _unseenCount(_rows)) {
        playInAppNotificationChime();
      }
      if (!mounted) return;
      setState(() {
        _rows = list;
        _err = null;
        _loading = false;
        _primed = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = _isAr
            ? 'تعذر تحميل الإقرارات. نفّذ ترحيل الأرشيف أولاً.'
            : 'Could not load acknowledgments. Run the archive migration first.';
        _loading = false;
        _primed = true;
      });
    }
  }

  int _unseenCount(List<Map<String, dynamic>> rows) =>
      rows.where((r) => (r['seen_at'] ?? '').toString().isEmpty).length;

  Future<void> _mark(String id, {bool archive = false}) async {
    try {
      await Supabase.instance.client.rpc(
        'staff_mark_offer_liability_ack',
        params: {
          'p_id': id,
          'p_seen': true,
          'p_archive': archive,
          'p_reason': archive
              ? (_isAr ? 'أرشفة من سطح المكتب' : 'Archived from the desktop desk')
              : '',
        },
      );
      await _load(quiet: true);
    } catch (_) {}
  }

  String _line(Map<String, dynamic> r) {
    final when = DateTime.tryParse('${r['acknowledged_at'] ?? ''}');
    final clock = when == null
        ? ''
        : DateHelper.fmtDateTime(when.toLocal(), isAr: _isAr);
    final amount = (r['offer_amount'] as num?)?.toDouble();
    final money = amount == null
        ? ''
        : AppMoney.formatWithCurrencyCode(amount, isAr: _isAr);
    final code = (r['listing_code'] ?? '').toString();
    return [
      code.isEmpty ? '' : (_isAr ? 'إعلان $code' : 'Listing $code'),
      (r['marketer_legal_name'] ?? '').toString(),
      (r['advertiser_legal_name'] ?? '').toString(),
      money,
      clock,
      (r['seen_at'] ?? '').toString().isEmpty
          ? (_isAr ? 'لم تُشاهد' : 'Unseen')
          : (_isAr ? 'شوهدت' : 'Seen'),
      (r['archived_at'] ?? '').toString().isEmpty
          ? ''
          : (_isAr ? 'مؤرشفة' : 'Archived'),
    ].where((s) => s.trim().isNotEmpty).join(' · ');
  }

  Future<void> _share() async {
    final title = _isAr ? 'إقرارات عروض التسويق' : 'Marketing-offer acknowledgments';
    final body = _rows.map(_line).join('\n');
    await Share.share('$title\n$body');
  }

  Future<void> _print() async {
    pw.Font? font;
    try {
      final data = await rootBundle.load('assets/fonts/arabic_pdf_regular.ttf');
      font = pw.Font.ttf(data);
    } catch (_) {}
    final doc = pw.Document();
    final title = _isAr ? 'إقرارات عروض التسويق' : 'Marketing-offer acknowledgments';
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: font == null ? null : pw.ThemeData.withFont(base: font),
        textDirection: _isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        header: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.Divider(),
          ],
        ),
        build: (ctx) => [
          pw.TableHelper.fromTextArray(
            headers: _isAr
                ? ['الإعلان', 'المسوق', 'المعلن', 'المبلغ', 'التاريخ', 'المشاهدة']
                : ['Listing', 'Marketer', 'Advertiser', 'Amount', 'Date', 'Seen'],
            data: [
              for (final r in _rows)
                [
                  (r['listing_code'] ?? '').toString(),
                  (r['marketer_legal_name'] ?? '').toString(),
                  (r['advertiser_legal_name'] ?? '').toString(),
                  '${r['offer_amount'] ?? ''}',
                  '${r['acknowledged_at'] ?? ''}',
                  (r['seen_at'] ?? '').toString().isEmpty
                      ? (_isAr ? 'لم تُشاهد' : 'Unseen')
                      : (_isAr ? 'شوهدت' : 'Seen'),
                ],
            ],
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (_) async => doc.save());
  }

  @override
  Widget build(BuildContext context) {
    final unseen = _unseenCount(_rows);
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final r in _rows) {
      final key = _byUser
          ? (r['marketer_legal_name'] ?? '').toString()
          : (r['listing_code'] ?? r['request_id'] ?? '').toString();
      groups.putIfAbsent(key.isEmpty ? '—' : key, () => []).add(r);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _isAr
                    ? 'الإقرارات والتعهدات${unseen > 0 ? ' · $unseen لم تُشاهد' : ''}'
                    : 'Acknowledgments${unseen > 0 ? ' · $unseen unseen' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _q,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: _isAr ? 'رقم الإعلان أو الاسم' : 'Listing no. or name',
                  ),
                  onSubmitted: (_) => _load(),
                ),
              ),
              FilledButton.tonal(
                onPressed: _load,
                child: Text(_isAr ? 'بحث' : 'Search'),
              ),
              FilterChip(
                label: Text(_isAr ? 'حسب المسوق' : 'By marketer'),
                selected: _byUser,
                onSelected: (v) => setState(() => _byUser = v),
              ),
              FilterChip(
                label: Text(_isAr ? 'المؤرشف' : 'Archived'),
                selected: _archived,
                onSelected: (v) {
                  setState(() => _archived = v);
                  unawaited(_load());
                },
              ),
              OutlinedButton.icon(
                onPressed: _rows.isEmpty ? null : _share,
                icon: const Icon(Icons.share_outlined),
                label: Text(_isAr ? 'مشاركة' : 'Share'),
              ),
              OutlinedButton.icon(
                onPressed: _rows.isEmpty ? null : _print,
                icon: const Icon(Icons.print_outlined),
                label: Text(_isAr ? 'طباعة' : 'Print'),
              ),
            ],
          ),
        ),
        if (_err != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    for (final entry in groups.entries) ...[
                      Text(
                        entry.key,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 6),
                      for (final r in entry.value)
                        Card(
                          child: ListTile(
                            title: Text(
                              (r['marketer_legal_name'] ?? '').toString(),
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(_line(r)),
                            trailing: Wrap(
                              spacing: 4,
                              children: [
                                if ((r['seen_at'] ?? '').toString().isEmpty)
                                  IconButton(
                                    tooltip: _isAr ? 'تعليم كمشاهَد' : 'Mark seen',
                                    onPressed: () => _mark('${r['id']}'),
                                    icon: const Icon(Icons.mark_email_read_outlined),
                                  ),
                                if ((r['archived_at'] ?? '').toString().isEmpty)
                                  IconButton(
                                    tooltip: _isAr ? 'أرشفة' : 'Archive',
                                    onPressed: () => _mark('${r['id']}', archive: true),
                                    icon: const Icon(Icons.inventory_2_outlined),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
