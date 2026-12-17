import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../marketing/marketer_owner_chat_intro_ar.dart';
import '../notifications/in_app_notification_catalog.dart';
import '../notifications/in_app_notification_writer.dart';
import '../notifications/workflow_toast_sound.dart';
import '../utils/date_helper.dart';
import '../utils/owner_display_lookup.dart';
import '../gestures/app_keyboard_popups.dart';
import '../../navigation/chat_navigation.dart';
import '../../services/marketing_workflow_automation_service.dart';
import '../../services/reservations_service.dart';
import '../../widgets/app_confirm_dialog.dart';
import 'package:aqar_user/widgets/app_notice.dart';

/// مراسلة وإمهال وإلغاء المسوق أثناء انتظار التصريح.
class PermitOwnerWindow {
  PermitOwnerWindow._();

  static String listingCode(Map<String, dynamic> row) {
    final code = MarketerOwnerChatIntroAr.tenDigitListingCodeFromRow(row);
    if (code.isNotEmpty) return code;
    return (row['listing_request_public_code'] ?? '').toString().trim();
  }

  static String listingTitle(Map<String, dynamic> row) {
    final t = (row['title'] ?? row['preview_title'] ?? '').toString().trim();
    return t;
  }

  static String messageDraft({
    required bool isAr,
    required String code,
    required String title,
  }) {
    final no = code.isEmpty ? (isAr ? 'قيد التعيين' : 'pending') : code;
    final name = title.isEmpty ? (isAr ? 'إعلانكم' : 'your listing') : title;
    if (isAr) {
      return 'السلام عليكم،\n'
          'بخصوص الإعلان رقم $no «$name».\n'
          'انقضى الوقت المحدد لاستخراج ترخيص الإعلان من الهيئة العامة للعقار ونشره، '
          'وما زال الطلب بانتظاركم.\n'
          'إن لم يُستكمل الترخيص فسأضطر إلى إلغاء التسويق معكم واختيار مسوق آخر.\n'
          'أرجو تأكيد أحد الأمرين الآن: إتمام الترخيص والنشر، أو إيقاف أي تصريح تم استخراجه.';
    }
    return 'Peace be upon you,\n'
        'Regarding listing no. $no “$name”.\n'
        'The time set to obtain the advertising license from the Real Estate General Authority and publish the listing has passed, and the request is still waiting on you.\n'
        'If the license is not completed, I will have to cancel this marketing assignment and choose another marketer.\n'
        'Please confirm one of the two now: finish the license and publish, or stop any permit already issued.';
  }

  static String graceDraft({
    required bool isAr,
    required String code,
    required String title,
    required DateTime until,
  }) {
    final no = code.isEmpty ? (isAr ? 'قيد التعيين' : 'pending') : code;
    final name = title.isEmpty ? (isAr ? 'إعلانكم' : 'your listing') : title;
    final when = DateHelper.fmtDateTime(until.toLocal(), isAr: isAr);
    if (isAr) {
      return 'السلام عليكم،\n'
          'بخصوص الإعلان رقم $no «$name».\n'
          'مُنحتم مهلة إضافية قدرها 24 ساعة، تبدأ الآن وتنتهي في $when، '
          'لاستخراج ترخيص الإعلان المناسب من الهيئة العامة للعقار ونشر الإعلان، '
          'أو لإيقاف أي تصريح سبق استخراجه.\n'
          'إذا انقضت المهلة دون ذلك فسيُختار مسوق آخر لمتابعة التسويق.\n'
          'نأمل إنجاز المطلوب ضمن هذه المهلة.';
    }
    return 'Peace be upon you,\n'
        'Regarding listing no. $no “$name”.\n'
        'You have an extra 24 hours, starting now and ending at $when, '
        'to obtain the proper advertising license from the Real Estate General Authority and publish the listing, '
        'or to stop any permit already issued.\n'
        'If the window ends without that, another marketer will be chosen.\n'
        'Please complete this within the grace period.';
  }

  static Future<String> marketerLegalName(
    SupabaseClient sb, {
    required String marketerId,
    required bool isAr,
  }) async {
    final id = marketerId.trim();
    if (id.isEmpty) return isAr ? 'المسوق المختار' : 'the selected marketer';
    try {
      final up = await sb
          .from('users_profiles')
          .select(
            'full_name_ar, full_name_en, full_name, account_type, '
            'entity_name_ar, commercial_name_ar',
          )
          .eq('user_id', id)
          .maybeSingle();
      if (up != null) {
        final at = (up['account_type'] ?? '').toString().trim().toLowerCase();
        final org = const {
          'office',
          'company',
          'establishment',
          'org',
          'organization',
        }.contains(at);
        if (org) {
          final entity = (up['entity_name_ar'] ?? up['commercial_name_ar'] ?? '')
              .toString()
              .trim();
          if (entity.isNotEmpty) return entity;
        }
        final named = isAr
            ? (up['full_name_ar'] ?? up['full_name'] ?? '').toString().trim()
            : (up['full_name_en'] ?? up['full_name'] ?? '').toString().trim();
        if (named.isNotEmpty) return named;
      }
    } catch (_) {}
    final fallback = await fetchOwnerDisplayName(
      sb,
      ownerUserId: id,
      isAr: isAr,
    );
    if (fallback.trim().isNotEmpty) return fallback.trim();
    return isAr ? 'المسوق المختار' : 'the selected marketer';
  }

  static Future<void> openEditableChat(
    BuildContext context, {
    required bool isAr,
    required String propertyId,
    required String title,
    required String draft,
  }) async {
    final pid = propertyId.trim();
    if (pid.isEmpty) {
      _snack(
        context,
        isAr
            ? 'لا يوجد إعلان مرتبط لفتح المحادثة بعد.'
            : 'No linked listing is available for chat yet.',
      );
      return;
    }
    final cid = await ReservationsService.getOrCreatePropertyConversation(
      propertyId: pid,
      title: title,
    );
    if (!context.mounted) return;
    await ChatNavigation.push(
      context,
      isAr: isAr,
      conversationId: cid,
      propertyId: pid,
      title: title,
      initialDraftMessage: draft,
      seedComposerOnly: true,
    );
  }

  static Future<bool> sendIntoExistingChat(
    SupabaseClient sb, {
    required bool isAr,
    required String propertyId,
    required String marketerId,
    required String title,
    required String body,
    required String requestId,
    required String notifType,
    required String notifTitleAr,
    required String notifTitleEn,
    required String notifBodyAr,
    required String notifBodyEn,
  }) async {
    final pid = propertyId.trim();
    final mid = marketerId.trim();
    final text = body.trim();
    if (pid.isEmpty || mid.isEmpty || text.isEmpty) return false;
    final cid = await ReservationsService.getOrCreatePropertyConversation(
      propertyId: pid,
      title: title,
    );
    final uid = sb.auth.currentUser?.id ?? '';
    if (uid.isEmpty || cid.isEmpty) return false;
    await sb.from('messages').insert({
      'sender_id': uid,
      'receiver_id': mid,
      'conversation_id': cid,
      'content': text,
    });
    await InAppNotificationWriter.insert(
      sb,
      userId: mid,
      type: notifType,
      titleFallbackAr: notifTitleAr,
      titleFallbackEn: notifTitleEn,
      bodyFallbackAr: notifBodyAr,
      bodyFallbackEn: notifBodyEn,
      data: {
        'role': 'marketer',
        'title_ar': notifTitleAr,
        'title_en': notifTitleEn,
        'body_ar': notifBodyAr,
        'body_en': notifBodyEn,
        'request_id': requestId,
        'property_id': pid,
        'conversation_id': cid,
        'deep_route': InAppDeepRoutes.chat,
        'unread': true,
      },
      entityType: 'conversation',
      entityId: cid,
    );
    playWorkflowToastSound(notifType);
    return true;
  }

  static Future<DateTime?> grantGrace24h(
    SupabaseClient sb, {
    required String requestId,
  }) async {
    final res = await MarketingWorkflowAutomationService(sb).grantPermitGrace24h(
      requestId: requestId,
    );
    if (res['ok'] != true && res['ok'] != 'true') {
      throw Exception('${res['error'] ?? 'grace_failed'}');
    }
    final raw = res['permit_deadline_at'];
    return DateTime.tryParse('$raw')?.toLocal() ??
        DateTime.now().add(const Duration(hours: 24));
  }

  static Future<void> notifyMarketer(
    SupabaseClient sb, {
    required bool isAr,
    required String propertyId,
    required String marketerId,
    required String title,
    required String body,
    required String requestId,
    required String notifType,
    required String notifTitleAr,
    required String notifTitleEn,
    required String notifBodyAr,
    required String notifBodyEn,
  }) async {
    var sent = false;
    try {
      sent = await sendIntoExistingChat(
        sb,
        isAr: isAr,
        propertyId: propertyId,
        marketerId: marketerId,
        title: title,
        body: body,
        requestId: requestId,
        notifType: notifType,
        notifTitleAr: notifTitleAr,
        notifTitleEn: notifTitleEn,
        notifBodyAr: notifBodyAr,
        notifBodyEn: notifBodyEn,
      );
    } catch (_) {
      sent = false;
    }
    if (sent) return;
    await InAppNotificationWriter.insert(
      sb,
      userId: marketerId,
      type: notifType,
      titleFallbackAr: notifTitleAr,
      titleFallbackEn: notifTitleEn,
      bodyFallbackAr: notifBodyAr,
      bodyFallbackEn: notifBodyEn,
      data: {
        'role': 'marketer',
        'title_ar': notifTitleAr,
        'title_en': notifTitleEn,
        'body_ar': notifBodyAr,
        'body_en': notifBodyEn,
        'request_id': requestId,
        'deep_route': InAppDeepRoutes.listingRequestStatus,
        'unread': true,
      },
      entityType: InAppEntityTypes.listingPermit,
      entityId: requestId,
    );
    playWorkflowToastSound(notifType);
  }

  static void _snack(BuildContext context, String text) {
    AppNotice.offer(context, SnackBar(content: Text(text)));
  }

  static Future<bool> confirmLegalCancel(
    BuildContext context, {
    required bool isAr,
    required String legalName,
  }) async {
    var ack = false;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(isAr ? 'إلغاء وعدم إعطاء فرصة' : 'Cancel without another chance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isAr
                      ? 'سيُلغى التسويق مع:'
                      : 'Marketing will be cancelled with:',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  legalName,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 10),
                Text(
                  isAr
                      ? 'أقر أنا المعلن صاحب هذا الطلب أن التسويق مع الطرف الموضّح اسمه أعلاه قد أُلغي من جهتي، '
                          'وأنني أتحمل التواصل معه ومع الهيئة العامة للعقار لإلغاء ترخيص الإعلان إن كان قد استُخرج، '
                          'لأن التأخر عن الوقت المحدد وإلغاء التكليف داخل المنصة لا يلغيان ترخيصاً صادراً من الجهة المختصة. '
                          'يُحفظ هذا الإقرار والاسم الكامل أو المسمى التجاري لدى إدارة المنصة. '
                          'بعد الإرسال لا يظهر هذا الطلب لذلك الطرف في عروضه ولا في السوق العقاري، ولا يظهر لي ضمن عروض المسوقين أو العروض المقدمة.'
                      : 'I, the advertiser who owns this request, acknowledge that marketing with the party named above is cancelled by me, '
                          'and that I must contact them and the Real Estate General Authority to cancel an advertising license if one was issued. '
                          'Being late and cancelling the assignment inside the platform does not revoke a license issued by the authority. '
                          'This acknowledgment and the full name or trade name are kept for platform administration. '
                          'After sending, this request will not appear for that party in My offers or the market, and it will not appear for me among marketer offers or submitted offers.',
                  style: const TextStyle(height: 1.45, fontWeight: FontWeight.w700),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: ack,
                  onChanged: (v) => setSt(() => ack = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    isAr
                        ? 'أؤشر على الإقرار وأطلب حفظه لدى الإدارة.'
                        : 'I check this acknowledgment and ask that it be kept for administration.',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(isAr ? 'تراجع' : 'Back'),
            ),
            FilledButton(
              onPressed: ack ? () => Navigator.pop(ctx, true) : null,
              child: Text(isAr ? 'إرسال' : 'Send'),
            ),
          ],
        ),
      ),
    );
    return ok == true && ack;
  }

  static Future<String> advertiserLegalName(
    SupabaseClient sb, {
    required String ownerId,
    required bool isAr,
  }) {
    return marketerLegalName(sb, marketerId: ownerId, isAr: isAr);
  }

  /// «إمهال» أو «إلغاء» بعد انقضاء مهلة التسويق.
  static Future<String?> chooseGraceOrCancel(
    BuildContext context, {
    required bool isAr,
  }) {
    return showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isAr ? 'إلغاء التسويق' : 'Cancel marketing'),
        content: Text(
          isAr
              ? 'انقضت المهلة دون نشر. يمكنك إمهال المسوق، أو إلغاء التسويق معه.'
              : 'The window ended without publishing. You can grant more time, or cancel this marketing assignment.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isAr ? 'تراجع' : 'Back'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'grace'),
            child: Text(isAr ? 'إمهال' : 'Grace'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: Text(isAr ? 'إلغاء' : 'Cancel'),
          ),
        ],
      ),
    );
  }

  static Future<int?> pickGraceHours(
    BuildContext context, {
    required bool isAr,
  }) async {
    var hours = 0;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(isAr ? 'مدة الإمهال' : 'Grace length'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final h in const [12, 24, 48, 72])
                RadioListTile<int>(
                  value: h,
                  groupValue: hours == 0 ? null : hours,
                  onChanged: (v) => setSt(() => hours = v ?? 0),
                  title: Text(
                    isAr ? '$h ساعة' : '$h hours',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(isAr ? 'تراجع' : 'Back'),
            ),
            FilledButton(
              onPressed: hours == 0 ? null : () => Navigator.pop(ctx, true),
              child: Text(isAr ? 'إرسال' : 'Send'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || hours == 0) return null;
    return hours;
  }

  static Future<bool> confirmMarketingRelease(
    BuildContext context, {
    required bool isAr,
    required String advertiserName,
    required String marketerName,
  }) async {
    var ack = false;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(isAr ? 'تعهد وإقرار' : 'Pledge and acknowledgment'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isAr ? 'المعلن' : 'Advertiser',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  advertiserName,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text(
                  isAr ? 'المسوق' : 'Marketer',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  marketerName,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 10),
                Text(
                  isAr
                      ? 'أقر أنا المعلن الموضّح اسمي أو اسم مكتبي أو مؤسستي أو شركتي أعلاه أن مهلة التسويق مع المسوق الموضّح اسمه أو اسم منشأته قد انقضت دون نشر الإعلان، '
                          'وأنني أطلب إلغاء هذا التكليف من جهتي. أتحمل التواصل مع المسوق ومع الهيئة العامة للعقار بشأن أي ترخيص إعلان صدر خارج المنصة، '
                          'لأن انتهاء المهلة أو إلغاء التكليف داخل المنصة لا يلغي ترخيصاً صادراً من الجهة المختصة. '
                          'أُبرئ منصة عقار ومالكها من أي التزام أو مطالبة تنشأ عن هذا الإلغاء أو عن تأخر الترخيص أو النشر. '
                          'يُحفظ هذا الإقرار بالاسم الكامل أو الاسم التجاري لدى إدارة المنصة.'
                      : 'I, the advertiser named above in person or by the name of my office, establishment, or company, acknowledge that the marketing window with the marketer named above ended without the listing being published, '
                          'and that I am cancelling this assignment. I will contact the marketer and the Real Estate General Authority about any advertising license issued outside the platform. '
                          'Ending the window or cancelling the assignment inside the platform does not revoke a license issued by the authority. '
                          'I release the Aqar platform and its owner from any obligation or claim arising from this cancellation or from a delay in licensing or publishing. '
                          'This acknowledgment is kept under the full name or trade name for platform administration.',
                  style: const TextStyle(height: 1.45, fontWeight: FontWeight.w700),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: ack,
                  onChanged: (v) => setSt(() => ack = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    isAr
                        ? 'أؤشر على التعهد والإقرار.'
                        : 'I check this pledge and acknowledgment.',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(isAr ? 'تراجع' : 'Back'),
            ),
            FilledButton(
              onPressed: ack ? () => Navigator.pop(ctx, true) : null,
              child: Text(isAr ? 'إرسال' : 'Send'),
            ),
          ],
        ),
      ),
    );
    return ok == true && ack;
  }

  /// بعد التعهد: إعادة نفس المسوق للسوق، أو إخفاؤه عنه فقط، مع ملاحظة.
  static Future<({bool allowSame, String note})?> pickMarketDisposition(
    BuildContext context, {
    required bool isAr,
  }) async {
    var allowSame = true;
    var picked = false;
    final note = TextEditingController();
    final result = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(isAr ? 'بعد الإلغاء' : 'After cancellation'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RadioListTile<bool>(
                  value: true,
                  groupValue: picked ? allowSame : null,
                  onChanged: (v) => setSt(() {
                    picked = true;
                    allowSame = v ?? true;
                  }),
                  title: Text(
                    isAr
                        ? 'يظهر لنفس المسوق في السوق العقاري مع من لم يقدّم عرضاً'
                        : 'Show it to this marketer in the market, and to marketers who have not offered',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                RadioListTile<bool>(
                  value: false,
                  groupValue: picked ? allowSame : null,
                  onChanged: (v) => setSt(() {
                    picked = true;
                    allowSame = false;
                  }),
                  title: Text(
                    isAr
                        ? 'لا يستطيع هذا المسوق تقديم عرض من السوق'
                        : 'This marketer cannot offer from the market',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                if (picked) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: note,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: isAr
                          ? 'رسالتك إلى المسوق'
                          : 'Your note to the marketer',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(isAr ? 'تراجع' : 'Back'),
            ),
            FilledButton(
              onPressed: picked ? () => Navigator.pop(ctx, true) : null,
              child: Text(isAr ? 'إرسال' : 'Send'),
            ),
          ],
        ),
      ),
    );
    final text = note.text.trim();
    note.dispose();
    if (result != true) return null;
    return (allowSame: allowSame, note: text);
  }

  static Future<bool> confirmChance(
    BuildContext context, {
    required bool isAr,
    required bool toMarket,
  }) {
    return showAppConfirmDialog(
      context: context,
      title: isAr ? 'إلغاء وإعطاء فرصة' : 'Cancel and grant a chance',
      message: toMarket
          ? (isAr
              ? 'سيُغلق التتبع السابق وأرقام هذه الجولة. يستطيع تقديم عرض جديد من السوق، وتظهر له إشارة أنه سبق وأرسل عرضاً مع سبب الإعادة.'
              : 'Prior tracking and this round’s numbers will close. They can send a new offer from the market, and the card will show that an offer was sent before, with the reason.')
          : (isAr
              ? 'سيظهر من جديد في عروضه وفي العروض المقدمة كأن الجولة بدأت الآن، وتُغلق الدردشة والأرقام السابقة حتى ينتقل إلى مرحلة لاحقة.'
              : 'It returns to their offers and to submitted offers as a new round. The previous chat and numbers stay closed until a later stage.'),
      confirmLabel: isAr ? 'تأكيد' : 'Confirm',
      cancelLabel: isAr ? 'تراجع' : 'Back',
    );
  }
}
