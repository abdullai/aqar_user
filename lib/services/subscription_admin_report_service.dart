import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_saver/file_saver.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/branding/branding_pdf.dart';
import '../core/utils/date_helper.dart';
import '../core/payment/invoice_copy.dart';
import '../core/utils/app_money.dart';
import 'account_management_service.dart';
import 'billing_transaction_repository.dart';

/// تقارير اشتراكات ومدفوعات لموظفي المنصة (RLS: `*_staff_read`).
class SubscriptionAdminReportService {
  SubscriptionAdminReportService(this._sb);

  final SupabaseClient _sb;

  static String lifecycleEventLabel(String raw, {required bool isAr}) {
    final key = raw.trim().toLowerCase().replaceAll(' ', '_');
    const ar = <String, String>{
      'created': 'إنشاء الاشتراك',
      'renewed': 'تجديد',
      'renewal': 'تجديد',
      'auto_renew': 'تجديد تلقائي',
      'auto_renewed': 'تجديد تلقائي',
      'canceled': 'إلغاء',
      'cancelled': 'إلغاء',
      'expired': 'انتهى',
      'payment_failed': 'فشل الدفع',
      'past_due': 'متأخر السداد',
      'trial_started': 'بدء التجربة',
      'upgraded': 'ترقية',
      'downgraded': 'تخفيض',
      'paused': 'إيقاف مؤقت',
      'resumed': 'استئناف',
      'subscription_started': 'بدء الاشتراك',
      'subscription_renewed': 'تجديد الاشتراك',
      'subscription_upgraded': 'ترقية الاشتراك',
      'subscription_cancel_requested': 'طلب إلغاء الاشتراك',
      'subscription_cancel_finalized': 'اكتمل إلغاء الاشتراك',
      'subscription_expired': 'انتهى الاشتراك',
      'subscription_activated': 'تفعيل الاشتراك',
      'retention_offer_shown': 'عُرض الاحتفاظ بالاشتراك',
      'retention_offer_accepted': 'قُبل عرض الاحتفاظ',
      'retention_offer_declined': 'رُفض عرض الاحتفاظ',
      'churn_feedback': 'ملاحظة إلغاء الاشتراك',
      'topup_applied': 'إضافة رصيد',
      'period_switched': 'تغيير مدة الاشتراك',
      'admin_grant': 'منح من الإدارة',
      'admin_cancel': 'إلغاء من الإدارة',
    };
    const en = <String, String>{
      'created': 'Subscription created',
      'renewed': 'Renewed',
      'renewal': 'Renewal',
      'auto_renew': 'Auto-renew',
      'auto_renewed': 'Auto-renewed',
      'canceled': 'Canceled',
      'cancelled': 'Canceled',
      'expired': 'Expired',
      'payment_failed': 'Payment failed',
      'past_due': 'Past due',
      'trial_started': 'Trial started',
      'upgraded': 'Upgraded',
      'downgraded': 'Downgraded',
      'paused': 'Paused',
      'resumed': 'Resumed',
      'subscription_started': 'Subscription started',
      'subscription_renewed': 'Subscription renewed',
      'subscription_upgraded': 'Subscription upgraded',
      'subscription_cancel_requested': 'Cancellation requested',
      'subscription_cancel_finalized': 'Cancellation completed',
      'subscription_expired': 'Subscription expired',
      'subscription_activated': 'Subscription activated',
      'retention_offer_shown': 'Retention offer shown',
      'retention_offer_accepted': 'Retention offer accepted',
      'retention_offer_declined': 'Retention offer declined',
      'churn_feedback': 'Cancellation note',
      'topup_applied': 'Top-up applied',
      'period_switched': 'Billing period changed',
      'admin_grant': 'Granted by admin',
      'admin_cancel': 'Canceled by admin',
    };
    if (key.isEmpty) return isAr ? 'حدث' : 'Event';
    if (isAr) return ar[key] ?? 'حدث اشتراك';
    return en[key] ?? key.replaceAll('_', ' ');
  }

  Future<bool> canReadFinancialReports() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return false;
    final profile = await AccountManagementService(_sb).myStaffProfile();
    return _sb.auth.currentUser?.id == uid &&
        profile['ok'] == true &&
        profile['is_staff'] == true &&
        profile['is_active'] != false &&
        (profile['is_owner'] == true || profile['can_finance'] == true);
  }

  Future<List<Map<String, dynamic>>> fetchBillingSuccess({
    int limit = 500,
  }) =>
      fetchBilling(limit: limit);

  Future<List<Map<String, dynamic>>> fetchBilling({
    int limit = 500,
  }) async {
    try {
      final rows = await _sb
          .from('billing_transactions')
          .select()
          .order('created_at', ascending: false)
          .limit(limit);
      return (rows as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchLifecycleEvents({
    int limit = 500,
  }) async {
    try {
      final rows = await _sb
          .from('subscription_lifecycle_events')
          .select('id,user_id,subscription_id,event_type,created_at')
          .order('created_at', ascending: false)
          .limit(limit);
      return (rows as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  String _fmt(dynamic v, {required bool isAr}) {
    if (v == null) return '';
    final s = v.toString();
    final d = DateTime.tryParse(s);
    if (d != null) {
      return DateHelper.fmtCivilDateTime(d.toLocal(), isAr: isAr);
    }
    return s;
  }

  static String billingStatusLabel(
    Map<String, dynamic> row, {
    required bool isAr,
  }) =>
      BillingTransactionRepository.localizedStatusLabel(row, isAr: isAr);

  double _amount(Map<String, dynamic> r) {
    final raw = r['amount'];
    if (raw is num) return raw.toDouble();
    return double.tryParse('${raw ?? ''}') ?? 0.0;
  }

  Future<void> exportBillingSuccessExcel({
    required List<Map<String, dynamic>> rows,
    required bool isAr,
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel['billing'];
    for (final line in excelLetterheadLines(
      isAr: isAr,
      title: isAr ? 'مدفوعات المنصة' : 'Platform billing',
    )) {
      sheet.appendRow([TextCellValue(line)]);
    }
    final headers = isAr
        ? [
            'المعرف',
            'المستخدم',
            'المبلغ',
            'العملة',
            'طريقة الدفع',
            'الحالة',
            'الغرض',
            'معرف البوابة',
            'اشتراك',
            'تاريخ العملية',
          ]
        : [
            'ID',
            'User',
            'Amount',
            'Currency',
            'Payment method',
            'Status',
            'Purpose',
            'Gateway reference',
            'Subscription',
            'Transaction date',
          ];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    for (final r in rows) {
      sheet.appendRow([
        TextCellValue('${r['id'] ?? ''}'),
        TextCellValue('${r['user_id'] ?? ''}'),
        TextCellValue(
          AppMoney.formatNumber(_amount(r), isAr: isAr, maxFractionDigits: 2),
        ),
        TextCellValue(
          (r['currency'] ?? 'SAR').toString().trim().toUpperCase() == 'SAR'
              ? (isAr ? AppMoney.saudiRiyalSignUnicode : 'SAR')
              : '${r['currency'] ?? 'SAR'}'.trim().toUpperCase(),
        ),
        TextCellValue(
          InvoiceCopy.methodLabel('${r['payment_method'] ?? ''}', isAr: isAr),
        ),
        TextCellValue(billingStatusLabel(r, isAr: isAr)),
        TextCellValue(
          InvoiceCopy.purposeLabel(
            InvoiceCopy.purposeFromRow(r),
            isAr: isAr,
          ),
        ),
        TextCellValue('${r['gateway_transaction_id'] ?? ''}'),
        TextCellValue('${r['subscription_id'] ?? ''}'),
        TextCellValue(
          _fmt(r['completed_at'] ?? r['created_at'], isAr: isAr),
        ),
      ]);
    }
    final bytes = Uint8List.fromList(excel.encode()!);
    await FileSaver.instance.saveFile(
      name: 'billing_${DateTime.now().millisecondsSinceEpoch}',
      bytes: bytes,
      fileExtension: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
  }

  Future<void> exportLifecycleExcel({
    required List<Map<String, dynamic>> rows,
    required bool isAr,
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel['lifecycle'];
    for (final line in excelLetterheadLines(
      isAr: isAr,
      title: isAr ? 'أحداث دورة الاشتراك' : 'Subscription lifecycle',
    )) {
      sheet.appendRow([TextCellValue(line)]);
    }
    final headers = isAr
        ? ['المعرف', 'المستخدم', 'الاشتراك', 'الحدث', 'الوقت']
        : [
            'ID',
            'User',
            'Subscription',
            'Event',
            'Time',
          ];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    for (final r in rows) {
      sheet.appendRow([
        TextCellValue('${r['id'] ?? ''}'),
        TextCellValue('${r['user_id'] ?? ''}'),
        TextCellValue('${r['subscription_id'] ?? ''}'),
        TextCellValue(
          SubscriptionAdminReportService.lifecycleEventLabel(
            '${r['event_type'] ?? ''}',
            isAr: isAr,
          ),
        ),
        TextCellValue(_fmt(r['created_at'], isAr: isAr)),
      ]);
    }
    final bytes = Uint8List.fromList(excel.encode()!);
    await FileSaver.instance.saveFile(
      name: 'subscription_lifecycle_${DateTime.now().millisecondsSinceEpoch}',
      bytes: bytes,
      fileExtension: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
  }
}
