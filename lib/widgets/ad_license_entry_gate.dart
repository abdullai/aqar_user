import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/gestures/app_keyboard_popups.dart';
import '../core/icons/app_glyph.dart';
import '../core/subscription/app_subscription_gate.dart';
import '../core/support/support_whatsapp_config.dart';
import '../core/utils/date_helper.dart';
import '../core/workflow/app_role_helper.dart';
import '../services/profile_compliance_service.dart';
import '../services/subscription_service.dart';
import 'account_upgrade_card.dart';

/// نتيجة فحص المسوّق قبل فتح حقل ترخيص الإعلان.
enum MarketerLicenseGate { proceed, blocked, needsPlan }

class _ExpiryHit {
  const _ExpiryHit({
    required this.titleAr,
    required this.titleEn,
    required this.when,
    required this.link,
  });

  final String titleAr;
  final String titleEn;
  final DateTime when;
  final Uri link;
}

/// مالك فرد يضغط «نعم» على ترخيص الإعلان: الخدمة للمسوّقين فقط.
Future<void> showOwnerFalUpgradeDialog({
  required BuildContext context,
  required bool isAr,
  required String accountType,
  required String fullName,
}) async {
  await showAppDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final size = MediaQuery.sizeOf(ctx);
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: size.height * 0.88,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isAr
                      ? 'عفواً، ليس لديك رخصة تسويق عقاري (فال)'
                      : 'You do not have a FAL marketing license',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Text(
                      isAr
                          ? 'هذه الخدمة خاصة بالمسوقين العقاريين. إذا تريد أن تستفيد منها، رقِّ حسابك من الإعدادات إلى ما يناسبك ثم اشترك بالباقة المناسبة لتتمكن من إضافة إعلانك بعد استخراج تصريح الإعلان من الهيئة العامة للعقار.'
                          : 'This service is for real-estate marketers. Upgrade your account in Settings, then subscribe to the matching plan so you can add a listing after the Real Estate General Authority issues the ad permit.',
                      style: const TextStyle(height: 1.45, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(isAr ? 'إغلاق' : 'Close'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await _showSupportChoices(
                          context: ctx,
                          isAr: isAr,
                          fullName: fullName,
                        );
                      },
                      icon: Icon(appGlyph(Icons.support_agent_outlined)),
                      label: Text(isAr ? 'الدعم والمساعدة' : 'Support'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        await Navigator.of(ctx).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => _UpgradeFocusPage(
                              isAr: isAr,
                              accountType: accountType,
                            ),
                          ),
                        );
                      },
                      child: Text(isAr ? 'ترقية' : 'Upgrade'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// فحص اشتراك المسوّق ووثائقه قبل حقل ترخيص الإعلان.
Future<MarketerLicenseGate> runMarketerAdLicenseGate({
  required BuildContext context,
  required bool isAr,
  required String accountType,
  bool devComplianceCleared = false,
}) async {
  AppSubscriptionGate? gate;
  try {
    gate = context.read<AppSubscriptionGate>();
  } catch (_) {}
  await gate?.refresh(force: true);
  if (!context.mounted) return MarketerLicenseGate.blocked;

  if (gate != null &&
      AppRoleHelper.isMarketingAccountType(accountType) &&
      !gate.canUseMarketingPaidWorkflow) {
    var openPlans = false;
    await showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(isAr ? 'الباقة لا تكفي للنشر' : 'Plan cannot publish'),
        content: Text(
          isAr
              ? 'اشتراكك الحالي لا يملك عدداً يسمح بنشر إعلان الآن. اشترك أو رقِّ الباقة ثم عُد إلى هذه الخطوة.'
              : 'Your current plan has no remaining listing slot. Subscribe or upgrade, then return to this step.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isAr ? 'إغلاق' : 'Close'),
          ),
          FilledButton(
            onPressed: () {
              openPlans = true;
              Navigator.pop(ctx);
            },
            child: Text(isAr ? 'الباقات' : 'Plans'),
          ),
        ],
      ),
    );
    if (!openPlans || !context.mounted) return MarketerLicenseGate.blocked;
    return MarketerLicenseGate.needsPlan;
  }

  if (devComplianceCleared) return MarketerLicenseGate.proceed;

  final row = await ProfileComplianceService.loadProfileRow(
    Supabase.instance.client,
  );
  if (!context.mounted) return MarketerLicenseGate.blocked;
  final hit = _firstExpiry(row, accountType);
  if (hit == null) {
    final quotaOk = await _listingQuotaAllows(
      Supabase.instance.client,
      gate?.subscriptionRow,
    );
    if (!context.mounted) return MarketerLicenseGate.blocked;
    if (!quotaOk) {
      await showAppDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isAr ? 'اكتمل عد الباقة' : 'Plan quota is full'),
          content: Text(
            isAr
                ? 'استهلكت عدد الإعلانات المسموح في باقتك لهذا الشهر. رقِّ الباقة ثم أعد المحاولة.'
                : 'You used this month’s listing allowance. Upgrade the plan and try again.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(isAr ? 'حسناً' : 'OK'),
            ),
          ],
        ),
      );
      return MarketerLicenseGate.needsPlan;
    }
    return MarketerLicenseGate.proceed;
  }

  final refreshed = await showAppDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(isAr ? hit.titleAr : hit.titleEn),
      content: Text(
        isAr
            ? 'انتهت الصلاحية في ${DateHelper.fmtCivilDateTime(hit.when.toLocal(), isAr: true)}. حدّث البيانات قبل إضافة الإعلان. الربط الحي مع نفاذ والسجلات ما زال في التطوير، والتحديث الآن نسخة تطوير.'
            : 'It expired on ${DateHelper.fmtCivilDateTime(hit.when.toLocal(), isAr: false)}. Update the record before adding a listing. Live Nafath sync is still in development; this refresh is a development copy.',
      ),
      actions: [
        TextButton(
          onPressed: () => launchUrl(hit.link, mode: LaunchMode.externalApplication),
          child: Text(isAr ? 'المنصة الوطنية' : 'National portal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(isAr ? 'تحديث' : 'Refresh'),
        ),
      ],
    ),
  );
  if (refreshed == true) return MarketerLicenseGate.proceed;
  return MarketerLicenseGate.blocked;
}

_ExpiryHit? _firstExpiry(Map<String, dynamic>? row, String accountType) {
  if (row == null) return null;
  DateTime? parse(Object? raw) {
    final d = DateTime.tryParse('${raw ?? ''}');
    if (d == null) return null;
    if (d.isAfter(DateTime.now())) return null;
    return d;
  }

  final idHit = parse(row['national_id_expires_at'] ?? row['iqama_expires_at']);
  if (idHit != null) {
    return _ExpiryHit(
      titleAr: 'الهوية أو الإقامة منتهية',
      titleEn: 'ID or residency has expired',
      when: idHit,
      link: Uri.parse('https://www.iam.gov.sa'),
    );
  }

  final org = AppRoleHelper.isOrgEntity(accountType);
  if (org) {
    final cr = parse(
      row['cr_expires_at'] ?? row['commercial_register_expires_at'],
    );
    if (cr != null) {
      return _ExpiryHit(
        titleAr: 'السجل أو الرقم الوطني الموحد منتهٍ',
        titleEn: 'Commercial register has expired',
        when: cr,
        link: Uri.parse('https://mc.gov.sa'),
      );
    }
  } else if (AppRoleHelper.isStandaloneMarketer(accountType)) {
    final fal = parse(row['fal_license_expires_at']);
    if (fal != null || row['fal_compliance_hold'] == true) {
      return _ExpiryHit(
        titleAr: 'رخصة فال منتهية',
        titleEn: 'FAL license has expired',
        when: fal ?? DateTime.now(),
        link: Uri.parse(
          'https://eservicesredp.rega.gov.sa/auth/queries/Brokerage',
        ),
      );
    }
  }
  return null;
}

Future<bool> _listingQuotaAllows(
  SupabaseClient sb,
  Map<String, dynamic>? subscription,
) async {
  final planId = '${subscription?['plan_id'] ?? ''}'.trim();
  if (planId.isEmpty) return true;
  final plan = await SubscriptionService(sb).getPlanById(planId);
  final maxRaw = plan?['max_ads_per_month'];
  final max = maxRaw is num ? maxRaw.toInt() : int.tryParse('$maxRaw');
  if (max == null || max <= 0) return true;
  final uid = sb.auth.currentUser?.id ?? '';
  if (uid.isEmpty) return false;
  final start = DateTime.utc(DateTime.now().year, DateTime.now().month, 1);
  try {
    final rows = await sb
        .from('properties')
        .select('id')
        .eq('published_by_marketer_id', uid)
        .gte('published_at', start.toIso8601String());
    final list = rows as List;
    return list.length < max;
  } catch (_) {
    return true;
  }
}

Future<void> _showSupportChoices({
  required BuildContext context,
  required bool isAr,
  required String fullName,
}) async {
  await showAppDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(isAr ? 'الدعم والمساعدة' : 'Support'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: () async {
              await showAppDialog<void>(
                context: ctx,
                builder: (inner) => AlertDialog(
                  title: Text(isAr ? 'الدعم المباشر' : 'Live support'),
                  content: Text(
                    isAr
                        ? 'قريباً. سيُربط بدردشة مباشرة مع إدارة المنصة.'
                        : 'Coming soon. It will connect to a live chat with the platform team.',
                  ),
                  actions: [
                    FilledButton(
                      onPressed: () => Navigator.pop(inner),
                      child: Text(isAr ? 'حسناً' : 'OK'),
                    ),
                  ],
                ),
              );
            },
            child: Text(isAr ? 'الدعم المباشر' : 'Live support'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await _showWhatsappLines(
                context: ctx,
                isAr: isAr,
                fullName: fullName,
              );
            },
            child: Text(isAr ? 'واتساب' : 'WhatsApp'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(isAr ? 'إغلاق' : 'Close'),
        ),
      ],
    ),
  );
}

Future<void> _showWhatsappLines({
  required BuildContext context,
  required bool isAr,
  required String fullName,
}) async {
  final name = fullName.trim().isEmpty
      ? (isAr ? 'مستخدم المنصة' : 'a platform user')
      : fullName.trim();
  final text = isAr
      ? 'السلام عليكم، أنا $name. أرغب بالدعم لترقية الحساب واستخراج الرخص المطلوبة.'
      : 'Hello, I am $name. I need help upgrading my account and obtaining the required licenses.';
  await showAppDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(isAr ? 'أرقام المنصة' : 'Platform numbers'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in SupportWhatsappConfig.lines)
            ListTile(
              leading: const Icon(Icons.chat_outlined),
              title: Text(line.display),
              onTap: () {
                final uri = Uri.parse(
                  'https://wa.me/${line.e164}?text=${Uri.encodeComponent(text)}',
                );
                launchUrl(uri, mode: LaunchMode.externalApplication);
              },
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(isAr ? 'إغلاق' : 'Close'),
        ),
      ],
    ),
  );
}

class _UpgradeFocusPage extends StatelessWidget {
  const _UpgradeFocusPage({
    required this.isAr,
    required this.accountType,
  });

  final bool isAr;
  final String accountType;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(isAr ? 'ترقية الحساب' : 'Upgrade account'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AccountUpgradeCard(
            isAr: isAr,
            currentAccountType: accountType,
            onUpgraded: () async {
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }
}
