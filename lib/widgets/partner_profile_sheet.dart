import 'package:flutter/material.dart';

import '../core/gestures/app_keyboard_popups.dart';
import '../services/partner_membership_service.dart';
import 'app_page_close_button.dart';
import 'partner_membership_card.dart';

/// الملف العام للمعلن: ما يفيد المتعامل دون جوال أو هوية.
Future<void> showPartnerProfileSheet(
  BuildContext context, {
  required String userId,
  required String name,
  required bool isAr,
  String avatarUrl = '',
  Future<PartnerMembership?>? card,
}) {
  final future = card ?? PartnerMembershipService.publicCard(userId);
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
      ),
      child: FutureBuilder<PartnerMembership?>(
        future: future,
        builder: (ctx, snap) {
          final m = snap.data;
          final cs = Theme.of(ctx).colorScheme;
          final avatar =
              (m?.avatarUrl.isNotEmpty ?? false) ? m!.avatarUrl : avatarUrl;
          final accountType = m?.accountType ?? '';
          final since = m?.memberSince;
          Widget fact(IconData icon, String text) => ListTile(
                dense: true,
                leading: Icon(icon, color: cs.primary),
                title: Text(
                  text,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              );
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: AppPageCloseButton(
                    isArabic: isAr,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
                Center(
                  child: PartnerAvatar(
                    url: avatar,
                    accountType: accountType,
                    tier: m?.tier,
                    radius: 48,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (m != null) ...[
                  Text(
                    partnerAccountLabel(accountType, isAr),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  PartnerMembershipCard(membership: m, isAr: isAr),
                  const SizedBox(height: 8),
                  if (m.verified)
                    fact(
                      Icons.verified_rounded,
                      isAr ? 'هوية موثقة' : 'Verified identity',
                    ),
                  fact(
                    Icons.star_rounded,
                    m.ratingCount == 0
                        ? (isAr ? 'لا تقييمات بعد' : 'No ratings yet')
                        : (isAr
                            ? 'التقييم ${m.ratingAvg.toStringAsFixed(1)} من 5 (${m.ratingCount})'
                            : 'Rated ${m.ratingAvg.toStringAsFixed(1)} of 5 (${m.ratingCount})'),
                  ),
                  fact(
                    Icons.handshake_rounded,
                    isAr
                        ? 'صفقات مكتملة: ${m.completedDeals}'
                        : 'Completed deals: ${m.completedDeals}',
                  ),
                  fact(
                    Icons.home_work_rounded,
                    isAr
                        ? 'إعلانات خلال سنة: ${m.listings}'
                        : 'Listings in the last year: ${m.listings}',
                  ),
                  if (since != null)
                    fact(
                      Icons.event_available_rounded,
                      isAr
                          ? 'شريك منذ ${since.year}-${since.month.toString().padLeft(2, '0')}'
                          : 'Partner since ${since.year}-${since.month.toString().padLeft(2, '0')}',
                    ),
                ] else if (snap.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
