import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/payment/invoice_copy.dart';
import '../core/utils/app_money.dart';
import '../core/utils/date_helper.dart';
import '../services/report_service.dart';
import '../services/subscription_admin_report_service.dart';
import 'app_logo_loading.dart';
import 'pdf_print_preview_overlay.dart';

/// تقارير اشتراكات/مدفوعات لموظفي المنصة — تبويب «إدارتي» / التقارير.
class SubscriptionStaffReportsPanel extends StatefulWidget {
  const SubscriptionStaffReportsPanel({super.key, required this.isAr});

  final bool isAr;

  @override
  State<SubscriptionStaffReportsPanel> createState() =>
      _SubscriptionStaffReportsPanelState();
}

class _SubscriptionStaffReportsPanelState
    extends State<SubscriptionStaffReportsPanel> {
  final _svc = SubscriptionAdminReportService(Supabase.instance.client);
  bool _loading = true;
  bool _staff = false;
  List<Map<String, dynamic>> _billing = [];
  List<Map<String, dynamic>> _lifecycle = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final staff = await _svc.isPlatformStaff();
    if (!staff) {
      if (mounted) {
        setState(() {
          _staff = false;
          _loading = false;
        });
      }
      return;
    }
    final b = await _svc.fetchBilling();
    final l = await _svc.fetchLifecycleEvents();
    if (!mounted) return;
    setState(() {
      _staff = true;
      _billing = b;
      _lifecycle = l;
      _loading = false;
    });
  }

  double _amt(Map<String, dynamic> r) {
    final raw = r['amount'];
    if (raw is num) return raw.toDouble();
    return double.tryParse('${raw ?? ''}') ?? 0.0;
  }

  String _amountLabel(Map<String, dynamic> r) =>
      AppMoney.formatForExport(_amt(r),
          isAr: widget.isAr, maxFractionDigits: 2);

  Future<void> _printBillingPdf() async {
    final isAr = widget.isAr;
    final cfg = ReportConfig(
      id: 'staff_billing',
      title: isAr ? 'مدفوعات المنصة' : 'Platform billing',
      columns: isAr
          ? const [
              'المبلغ',
              'الطريقة',
              'الحالة',
              'الغرض',
              'تاريخ العملية',
            ]
          : const [
              'Amount',
              'Method',
              'Status',
              'Purpose',
              'Transaction date',
            ],
      rows: _billing
          .take(80)
          .map(
            (r) => [
              _amountLabel(r),
              InvoiceCopy.methodLabel(
                '${r['payment_method'] ?? ''}',
                isAr: isAr,
              ),
              SubscriptionAdminReportService.billingStatusLabel(
                r,
                isAr: isAr,
              ),
              InvoiceCopy.purposeLabel(
                InvoiceCopy.purposeFromRow(r),
                isAr: isAr,
              ),
              DateHelper.fmtCivilDateTimeRaw(
                r['completed_at'] ?? r['created_at'],
                isAr: isAr,
              ),
            ],
          )
          .toList(),
      filtersDescription: isAr
          ? 'يشمل المكتمل والمسترد والمعلّق'
          : 'Includes success, refunded, and pending',
    );
    final bytes = await ReportService(Supabase.instance.client)
        .exportToPdf(cfg, isAr: isAr);
    await PdfPrintPreviewOverlay.show(
      context,
      title: isAr ? 'معاينة مدفوعات المنصة' : 'Platform billing preview',
      fileName: 'staff_billing.pdf',
      onLayout: (_) async => bytes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: AppLogoLoading()),
      );
    }
    if (!_staff) {
      return const SizedBox.shrink();
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.payments_outlined, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.isAr
                        ? 'اشتراكات ومدفوعات (موظفو المنصة)'
                        : 'Subscriptions & payments (platform staff)',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: widget.isAr ? 'تحديث' : 'Refresh',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _compactAction(
                    tooltip: widget.isAr
                        ? 'تصدير مدفوعات Excel'
                        : 'Export payments Excel',
                    label: widget.isAr ? 'مدفوعات' : 'Payments',
                    onPressed: _billing.isEmpty
                        ? null
                        : () => _svc.exportBillingSuccessExcel(
                              rows: _billing,
                              isAr: widget.isAr,
                            ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _compactAction(
                    tooltip: widget.isAr
                        ? 'تصدير أحداث Excel'
                        : 'Export events Excel',
                    label: widget.isAr ? 'أحداث' : 'Events',
                    onPressed: _lifecycle.isEmpty
                        ? null
                        : () => _svc.exportLifecycleExcel(
                              rows: _lifecycle,
                              isAr: widget.isAr,
                            ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _compactAction(
                    tooltip: widget.isAr ? 'طباعة ملخص' : 'Print summary',
                    label: widget.isAr ? 'طباعة' : 'Print',
                    outlined: true,
                    onPressed: _billing.isEmpty ? null : _printBillingPdf,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              widget.isAr
                  ? 'آخر العمليات (كل الحالات)'
                  : 'Latest billing (all statuses)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
            ),
            const SizedBox(height: 6),
            _wideTable(
              DataTable(
                columns: [
                  DataColumn(
                    label: Text(widget.isAr ? 'المبلغ' : 'Amount'),
                  ),
                  DataColumn(
                    label: Text(widget.isAr ? 'الطريقة' : 'Method'),
                  ),
                  DataColumn(
                    label: Text(widget.isAr ? 'الحالة' : 'Status'),
                  ),
                  DataColumn(
                    label: Text(
                      widget.isAr ? 'تاريخ العملية' : 'Transaction date',
                    ),
                  ),
                ],
                rows: _billing.take(40).map((r) {
                  return DataRow(
                    cells: [
                      DataCell(
                        AppMoneyInline(
                          amountText: AppMoney.formatNumber(
                            _amt(r),
                            isAr: widget.isAr,
                            maxFractionDigits: 2,
                          ),
                          isAr: widget.isAr,
                        ),
                      ),
                      DataCell(
                        Text(
                          InvoiceCopy.methodLabel(
                            '${r['payment_method'] ?? ''}',
                            isAr: widget.isAr,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          SubscriptionAdminReportService.billingStatusLabel(
                            r,
                            isAr: widget.isAr,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          DateHelper.fmtCivilDateTimeRaw(
                            r['completed_at'] ?? r['created_at'],
                            isAr: widget.isAr,
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.isAr ? 'أحداث دورة الاشتراك' : 'Subscription lifecycle',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
            ),
            const SizedBox(height: 6),
            _wideTable(
              DataTable(
                columns: [
                  DataColumn(
                    label: Text(widget.isAr ? 'الحدث' : 'Event'),
                  ),
                  DataColumn(
                    label: Text(widget.isAr ? 'الوقت' : 'Time'),
                  ),
                ],
                rows: _lifecycle.take(25).map((r) {
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          SubscriptionAdminReportService.lifecycleEventLabel(
                            '${r['event_type'] ?? ''}',
                            isAr: widget.isAr,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          DateHelper.fmtCivilDateTimeRaw(
                            r['created_at'],
                            isAr: widget.isAr,
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _compactAction({
    required String label,
    required String tooltip,
    required VoidCallback? onPressed,
    bool outlined = false,
  }) {
    final child = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
    );
    final button = outlined
        ? OutlinedButton(onPressed: onPressed, child: child)
        : FilledButton.tonal(onPressed: onPressed, child: child);
    return Tooltip(message: tooltip, child: button);
  }

  Widget _wideTable(DataTable table) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: table,
    );
  }
}
