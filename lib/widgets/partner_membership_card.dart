import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/partner_membership_service.dart';

class PartnerTierStyle {
  const PartnerTierStyle(this.ar, this.en, this.colors, this.ink);

  final String ar;
  final String en;
  final List<Color> colors;
  final Color ink;

  String label(bool isAr) => isAr ? ar : en;

  static PartnerTierStyle of(int tier) => switch (tier) {
        4 => const PartnerTierStyle(
            'مميزة',
            'Distinguished',
            [Color(0xFF3B2A05), Color(0xFFB8860B), Color(0xFFFFE08A)],
            Colors.white,
          ),
        3 => const PartnerTierStyle(
            'بلاتينية',
            'Platinum',
            [Color(0xFF334155), Color(0xFF94A3B8), Color(0xFFE2E8F0)],
            Color(0xFF0F172A),
          ),
        2 => const PartnerTierStyle(
            'فضية',
            'Silver',
            [Color(0xFF6B7280), Color(0xFFB9C0C9), Color(0xFFF3F4F6)],
            Color(0xFF111827),
          ),
        _ => const PartnerTierStyle(
            'برونزية',
            'Bronze',
            [Color(0xFF5A3418), Color(0xFFA8642C), Color(0xFFE0A86B)],
            Colors.white,
          ),
      };
}

IconData partnerAccountIcon(String accountType) =>
    switch (accountType.trim().toLowerCase()) {
      'marketer' => Icons.support_agent_rounded,
      'office' => Icons.storefront_rounded,
      'institution' => Icons.account_balance_rounded,
      'company' => Icons.apartment_rounded,
      _ => Icons.person_rounded,
    };

String partnerAccountLabel(String accountType, bool isAr) =>
    switch (accountType.trim().toLowerCase()) {
      'marketer' => isAr ? 'مسوق عقاري' : 'Real estate marketer',
      'office' => isAr ? 'مكتب عقاري' : 'Real estate office',
      'institution' => isAr ? 'مؤسسة عقارية' : 'Real estate institution',
      'company' => isAr ? 'شركة عقارية' : 'Real estate company',
      _ => isAr ? 'مالك / معلن' : 'Owner / advertiser',
    };

/// صورة المعلن أو شعاره، وإلا رمز يعبّر عن نوع الحساب، بحلقة لون العضوية.
class PartnerAvatar extends StatelessWidget {
  const PartnerAvatar({
    super.key,
    required this.url,
    this.accountType = '',
    this.tier,
    this.radius = 19,
  });

  final String url;
  final String accountType;
  final int? tier;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: const Color(0xFF0F766E),
      child: Icon(
        partnerAccountIcon(accountType),
        color: Colors.white,
        size: radius * 1.15,
      ),
    );
    final ring = tier == null ? null : PartnerTierStyle.of(tier!).colors;
    return Container(
      padding: EdgeInsets.all(ring == null ? 0 : 2),
      decoration: ring == null
          ? null
          : BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(colors: [...ring, ring.first]),
            ),
      child: ClipOval(
        child: SizedBox.square(
          dimension: radius * 2,
          child: url.isEmpty
              ? fallback
              : CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => fallback,
                ),
        ),
      ),
    );
  }
}

class MemberNumberRow extends StatelessWidget {
  const MemberNumberRow({
    super.key,
    required this.memberNo,
    required this.isAr,
    this.color,
  });

  final String memberNo;
  final bool isAr;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (memberNo.isEmpty) return const SizedBox.shrink();
    final ink = color ?? Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          memberNo,
          textDirection: TextDirection.ltr,
          style: TextStyle(
            color: ink,
            fontWeight: FontWeight.w900,
            fontSize: 16,
            letterSpacing: 1.5,
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: isAr ? 'نسخ رقم العضوية' : 'Copy member number',
          icon: Icon(Icons.copy_rounded, size: 18, color: ink),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: memberNo));
            if (!context.mounted) return;
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(
                content: Text(
                  isAr ? 'تم نسخ رقم العضوية' : 'Member number copied',
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// بطاقة العضوية الرقمية. البلاتينية والمميزة بلمعان متحرك.
class PartnerMembershipCard extends StatefulWidget {
  const PartnerMembershipCard({
    super.key,
    required this.membership,
    required this.isAr,
    this.name = '',
  });

  final PartnerMembership membership;
  final bool isAr;
  final String name;

  @override
  State<PartnerMembershipCard> createState() => _PartnerMembershipCardState();
}

class _PartnerMembershipCardState extends State<PartnerMembershipCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = widget.membership.tier >= 3 &&
        !MediaQuery.disableAnimationsOf(context);
    if (animate && !_shine.isAnimating) _shine.repeat();
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.membership;
    final style = PartnerTierStyle.of(m.tier);
    final ink = style.ink;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: AnimatedBuilder(
        animation: _shine,
        builder: (context, child) {
          final x = _shine.value * 4 - 2;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: style.colors,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: _shine.isAnimating
                    ? LinearGradient(
                        begin: Alignment(x - 0.5, -1),
                        end: Alignment(x + 0.5, 1),
                        colors: const [
                          Color(0x00FFFFFF),
                          Color(0x40FFFFFF),
                          Color(0x00FFFFFF),
                        ],
                      )
                    : null,
              ),
              child: child,
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.workspace_premium_rounded, color: ink),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.isAr
                          ? 'عضوية الشريك العقاري'
                          : 'Real estate partner membership',
                      style: TextStyle(color: ink, fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    style.label(widget.isAr),
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              if (widget.name.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  widget.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              MemberNumberRow(
                memberNo: m.memberNo,
                isAr: widget.isAr,
                color: ink,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
