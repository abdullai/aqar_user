import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/branding/app_branding.dart';
import '../../core/branding/branding_pdf.dart';
import '../../core/gestures/app_keyboard_popups.dart';
import '../../core/support/support_whatsapp_launcher.dart';
import '../../core/utils/date_helper.dart';
import '../../services/support_ticket_service.dart';
import '../pdf_print_preview_overlay.dart';
import 'package:aqar_user/widgets/app_notice.dart';

/// نسخة واحدة للتذكرة: طباعة، رمز استجابة، واتساب الدعم، ومشاركة.
class SupportTicketSlip {
  const SupportTicketSlip({
    required this.publicRef,
    required this.subject,
    required this.body,
    required this.statusLabel,
    required this.isAr,
    this.openedAt,
    this.followNote = '',
  });

  final String publicRef;
  final String subject;
  final String body;
  final String statusLabel;
  final bool isAr;
  final DateTime? openedAt;
  final String followNote;

  String get qrData => 'AQAR-TICKET:$publicRef';

  String get openedLabel {
    final at = openedAt;
    if (at == null) return '';
    return DateHelper.fmtCivilDateTime(at.toLocal(), isAr: isAr);
  }

  String get shareText {
    final lines = <String>[
      isAr ? 'تذكرة الدعم الفني — موثوق لاين' : 'Support ticket — Mawthuq Line',
      '${isAr ? 'الرقم' : 'Number'}: $publicRef',
      if (subject.trim().isNotEmpty) '${isAr ? 'الموضوع' : 'Subject'}: $subject',
      if (statusLabel.trim().isNotEmpty)
        '${isAr ? 'الحالة' : 'Status'}: $statusLabel',
      if (openedLabel.isNotEmpty) '${isAr ? 'التاريخ' : 'Opened'}: $openedLabel',
      if (body.trim().isNotEmpty) body.trim(),
      if (followNote.trim().isNotEmpty) followNote.trim(),
    ];
    return lines.join('\n');
  }

  Future<({pw.Font base, pw.Font bold, List<pw.Font> fallback})> _fonts() async {
    pw.Font? regular;
    pw.Font? bold;
    try {
      regular = pw.Font.ttf(await rootBundle.load('fonts/Cairo-Regular.ttf'));
    } catch (_) {}
    try {
      bold = pw.Font.ttf(await rootBundle.load('fonts/Cairo-Bold.ttf'));
    } catch (_) {}
    final base = regular ?? pw.Font.helvetica();
    return (
      base: base,
      bold: bold ?? regular ?? pw.Font.helveticaBold(),
      fallback: [
        if (regular != null) regular,
        if (bold != null) bold,
        pw.Font.helvetica(),
        pw.Font.helveticaBold(),
      ],
    );
  }

  Future<Uint8List> buildPdf() async {
    final fonts = await _fonts();
    final logo = await loadBrandingPdfLogo();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 28),
          textDirection: isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          theme: pw.ThemeData.withFont(
            base: fonts.base,
            bold: fonts.bold,
            fontFallback: fonts.fallback,
          ),
        ),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            brandingPdfHeader(
              base: fonts.base,
              bold: fonts.bold,
              logo: logo,
              isAr: isAr,
              docTitle: isAr ? 'تذكرة دعم فني' : 'Support ticket',
              subtitle: publicRef,
              fontFallback: fonts.fallback,
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(
                  width: 92,
                  height: 92,
                  padding: const pw.EdgeInsets.all(4),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: kDocumentBrandPdfColor, width: 0.8),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: qrData,
                    drawText: false,
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        publicRef,
                        style: pw.TextStyle(
                          font: fonts.bold,
                          fontSize: 22,
                          letterSpacing: 1.2,
                          fontFallback: fonts.fallback,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        isAr
                            ? 'رمز الاستجابة يحمل رقم التذكرة فقط. فتحها يحتاج رمز الجوال.'
                            : 'The code carries the ticket number only. Opening it still needs the mobile code.',
                        style: pw.TextStyle(
                          font: fonts.base,
                          fontSize: 9,
                          fontFallback: fonts.fallback,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Divider(color: kDocumentBrandPdfColor),
          ],
        ),
        build: (context) => [
          _line(fonts, isAr ? 'الموضوع' : 'Subject', subject),
          _line(fonts, isAr ? 'الحالة' : 'Status', statusLabel),
          if (openedLabel.isNotEmpty)
            _line(fonts, isAr ? 'تاريخ الفتح' : 'Opened', openedLabel),
          pw.SizedBox(height: 8),
          pw.Text(
            body.trim().isEmpty ? '—' : body.trim(),
            style: pw.TextStyle(
              font: fonts.base,
              fontSize: 11,
              height: 1.4,
              fontFallback: fonts.fallback,
            ),
          ),
          if (followNote.trim().isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Container(
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFF0FDFA),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Text(
                followNote.trim(),
                style: pw.TextStyle(
                  font: fonts.base,
                  fontSize: 10,
                  height: 1.35,
                  fontFallback: fonts.fallback,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  pw.Widget _line(
    ({pw.Font base, pw.Font bold, List<pw.Font> fallback}) fonts,
    String label,
    String value,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.RichText(
        text: pw.TextSpan(
          children: [
            pw.TextSpan(
              text: '$label: ',
              style: pw.TextStyle(
                font: fonts.bold,
                fontSize: 11,
                fontFallback: fonts.fallback,
              ),
            ),
            pw.TextSpan(
              text: value.trim().isEmpty ? '—' : value.trim(),
              style: pw.TextStyle(
                font: fonts.base,
                fontSize: 11,
                fontFallback: fonts.fallback,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> printSlip(BuildContext context) {
    return PdfPrintPreviewOverlay.show(
      context,
      title: isAr ? 'طباعة التذكرة' : 'Print ticket',
      fileName: 'ticket-$publicRef.pdf',
      onLayout: (_) => buildPdf(),
    );
  }

  Future<void> shareSlip() {
    return Share.share(shareText, subject: '${isAr ? 'تذكرة' : 'Ticket'} $publicRef');
  }

  Future<void> sendWhatsapp(BuildContext context) {
    return SupportWhatsappLauncher.openAllSupportLines(
      context: context,
      isAr: isAr,
      message: shareText,
    );
  }
}

class SupportTicketToolRow extends StatelessWidget {
  const SupportTicketToolRow({super.key, required this.slip});

  final SupportTicketSlip slip;

  @override
  Widget build(BuildContext context) {
    final isAr = slip.isAr;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () => slip.printSlip(context),
          icon: const Icon(Icons.print_outlined),
          label: Text(isAr ? 'طباعة' : 'Print'),
        ),
        OutlinedButton.icon(
          onPressed: () => slip.sendWhatsapp(context),
          icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
          label: Text(isAr ? 'واتساب الدعم' : 'Support WhatsApp'),
        ),
        OutlinedButton.icon(
          onPressed: slip.shareSlip,
          icon: const Icon(Icons.share_outlined),
          label: Text(isAr ? 'مشاركة' : 'Share'),
        ),
      ],
    );
  }
}

class SupportTicketQrMark extends StatelessWidget {
  const SupportTicketQrMark({super.key, required this.slip});

  final SupportTicketSlip slip;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFF0F766E)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: QrImageView(
            data: slip.qrData,
            size: 84,
            padding: EdgeInsets.zero,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            slip.isAr
                ? '${AppBranding.shortNameAr}\nرمز الاستجابة يحمل الرقم فقط، والمتابعة تبقى برمز الجوال.'
                : '${AppBranding.shortNameEn}\nThe code carries the number only. Follow-up still needs the mobile code.',
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
          ),
        ),
      ],
    );
  }
}

Future<void> showTicketReceipt(
  BuildContext context, {
  required bool isAr,
  required String publicRef,
  required bool hasAccount,
  required String subject,
  required String body,
  bool filesDropped = false,
}) {
  final note = hasAccount
      ? (isAr
          ? 'سُجّلت التذكرة على حسابك وتظهر في الدعم بعد الدخول. من خارج المنصة: متابعة التذكرة، ثم «نعم»، ثم رقمك ورمز الجوال. لا تُفتح تذكرة لا تخصك.'
          : 'The ticket is saved on your account and appears in Support after sign-in. Outside: Follow ticket, then Yes, then your number and the mobile code. A ticket that is not yours cannot be opened.')
      : (isAr
          ? 'لا يوجد حساب لعرضها داخله. الطريقة الوحيدة للمتابعة هي هذا الرقم، ثم رمز الجوال الذي كتبته. احفظه أو اطبعه. لا يفتح أي تذكرة غيره.'
          : 'There is no account to show it inside. The only way to follow it is this number, then the code sent to the mobile you entered. Save it or print it. No other ticket opens.');
  final slip = SupportTicketSlip(
    publicRef: publicRef,
    subject: subject,
    body: body,
    statusLabel: isAr ? 'مفتوحة' : 'Open',
    openedAt: DateTime.now(),
    isAr: isAr,
    followNote: note,
  );
  return showAppDialog<void>(
    context: context,
    builder: (ctx) => _ReceiptDialog(
      slip: slip,
      filesDropped: filesDropped,
    ),
  );
}

class _ReceiptDialog extends StatefulWidget {
  const _ReceiptDialog({
    required this.slip,
    required this.filesDropped,
  });

  final SupportTicketSlip slip;
  final bool filesDropped;

  @override
  State<_ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<_ReceiptDialog> {
  String _mail = '';

  @override
  void initState() {
    super.initState();
    _sendMail();
  }

  Future<void> _sendMail() async {
    final service = SupportTicketService(Supabase.instance.client);
    final result = await service.sendReceiptEmail(widget.slip.publicRef);
    if (!mounted) return;
    final isAr = widget.slip.isAr;
    final masked = result.masked;
    final where = masked.isEmpty
        ? (isAr ? 'بريدك المسجّل' : 'your registered email')
        : masked;
    setState(() {
      _mail = switch (result.status) {
        'sent' => isAr
            ? 'أُرسل رقم التذكرة إلى $where.'
            : 'The ticket number was sent to $where.',
        'already' => isAr
            ? 'رقم التذكرة محفوظ لـ $where.'
            : 'The ticket number is already saved for $where.',
        _ => isAr
            ? 'حُفظ الرقم لـ $where. الإرسال الآلي ينتظر ربط البريد، فاطبع التذكرة أو انسخ الرقم.'
            : 'The number is saved for $where. Automatic mail waits for the mail connection, so print the ticket or copy the number.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final slip = widget.slip;
    final isAr = slip.isAr;
    return AlertDialog(
      title: Text(isAr ? 'تم فتح التذكرة' : 'Ticket opened'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SupportTicketQrMark(slip: slip),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    slip.publicRef,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: isAr ? 'نسخ' : 'Copy',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: slip.publicRef));
                    if (!context.mounted) return;
                    AppNotice.offer(context, 
                      SnackBar(content: Text(isAr ? 'تم نسخ الرقم.' : 'Number copied.')),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(slip.followNote),
            const SizedBox(height: 8),
            Text(
              _mail.isEmpty
                  ? (isAr ? 'جارٍ تجهيز بريد التذكرة…' : 'Preparing the ticket email…')
                  : _mail,
              style: const TextStyle(fontWeight: FontWeight.w800, height: 1.35),
            ),
            if (widget.filesDropped) ...[
              const SizedBox(height: 8),
              Text(
                isAr
                    ? 'أُرسلت التذكرة. تعذر حفظ أحد المرفقات.'
                    : 'The ticket was sent. One attachment could not be saved.',
              ),
            ],
            const SizedBox(height: 12),
            SupportTicketToolRow(slip: slip),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(isAr ? 'حسناً' : 'OK'),
        ),
      ],
    );
  }
}
