import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/partner_membership_service.dart';
import '../widgets/app_logo_loading.dart';
import '../widgets/app_page_close_button.dart';
import '../widgets/partner_membership_card.dart';

/// مكان واحد للعضوية والنقاط وطريقة الترقية.
class PartnerMembershipScreen extends StatefulWidget {
  const PartnerMembershipScreen({
    super.key,
    required this.isAr,
    this.name = '',
    this.initial,
  });

  final bool isAr;
  final String name;
  final PartnerMembership? initial;

  @override
  State<PartnerMembershipScreen> createState() =>
      _PartnerMembershipScreenState();
}

class _PartnerMembershipScreenState extends State<PartnerMembershipScreen> {
  late PartnerMembership? _m = widget.initial;
  bool _loading = true;

  bool get _isAr => widget.isAr;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await PartnerMembershipService.mine();
    if (!mounted) return;
    setState(() {
      _m = m ?? _m;
      _loading = false;
    });
    if (m != null) await _celebrateUpgrade(m);
  }

  Future<void> _celebrateUpgrade(PartnerMembership m) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'partner_tier_${m.memberNo}';
    final seen = prefs.getInt(key);
    await prefs.setInt(key, m.tier);
    if (seen == null || m.tier <= seen || !mounted) return;
    final style = PartnerTierStyle.of(m.tier);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          _isAr ? '🎉 مبروك الترقية!' : '🎉 You leveled up!',
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.2, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Icon(
                Icons.workspace_premium_rounded,
                size: 96,
                color: style.colors[1],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _isAr
                  ? 'أصبحت عضويتك ${style.ar} 👑 شكراً لأنك شريكنا العقاري.'
                  : 'Your membership is now ${style.en}. Thank you, partner.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(_isAr ? 'رائع' : 'Great'),
          ),
        ],
      ),
    );
  }

  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Widget _scoreRow(IconData icon, String title, String how, int value, int max) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: cs.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(how),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: (value / max).clamp(0.0, 1.0)),
        ],
      ),
      trailing: Text(
        '$value',
        style: const TextStyle(fontWeight: FontWeight.w900),
      ),
    );
  }

  List<Widget> _content(PartnerMembership m) {
    final s = m.scores;
    final next = m.nextThreshold;
    final until = m.validUntil;
    return [
      PartnerMembershipCard(membership: m, isAr: _isAr, name: widget.name),
      const SizedBox(height: 16),
      Text(
        _isAr ? 'نقاطك: ${m.points}' : 'Your points: ${m.points}',
        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20),
      ),
      if (next != null) ...[
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: (m.points / next).clamp(0.0, 1.0),
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 4),
        Text(
          m.points >= next
              ? (_isAr
                  ? 'النقاط مكتملة. يبقى شرط الصفقة المكتملة والتقييم 4 نجوم فأكثر.'
                  : 'Points reached. A completed deal and a 4+ rating are also required.')
              : (_isAr
                  ? 'باقٍ ${next - m.points} نقطة للمستوى ${PartnerTierStyle.of(m.tier + 1).ar}'
                  : '${next - m.points} points to ${PartnerTierStyle.of(m.tier + 1).en}'),
        ),
      ],
      if (until != null) ...[
        const SizedBox(height: 8),
        Text(
          _isAr
              ? 'المستوى محفوظ حتى ${_date(until)}، ثم ينزل درجة إن لم تتحقق شروطه.'
              : 'Tier held until ${_date(until)}, then drops one level if unmet.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
      const Divider(height: 28),
      _scoreRow(
        Icons.verified_user_rounded,
        _isAr ? 'توثيق الملف' : 'Verified profile',
        _isAr ? 'التوثيق 150، الصورة أو الشعار 30' : 'Verified 150, photo 30',
        s['profile'] ?? 0,
        180,
      ),
      _scoreRow(
        Icons.card_membership_rounded,
        _isAr ? 'الاشتراك' : 'Subscription',
        _isAr
            ? 'اشتراك مدفوع 200، السنوي +100، التجريبي 50'
            : 'Paid 200, yearly +100, trial 50',
        s['subscription'] ?? 0,
        300,
      ),
      _scoreRow(
        Icons.home_work_rounded,
        _isAr ? 'الإعلانات' : 'Listings',
        _isAr ? '15 لكل إعلان خلال سنة' : '15 per listing in the last year',
        s['listings'] ?? 0,
        300,
      ),
      _scoreRow(
        Icons.assignment_rounded,
        _isAr ? 'الطلبات' : 'Requests',
        _isAr ? '5 لكل طلب خلال سنة' : '5 per request in the last year',
        s['requests'] ?? 0,
        50,
      ),
      _scoreRow(
        Icons.handshake_rounded,
        _isAr
            ? 'الصفقات المكتملة (${m.completedDeals})'
            : 'Completed deals (${m.completedDeals})',
        _isAr ? '100 لكل صفقة خلال سنة، لك أو عليك' : '100 per deal in the last year',
        s['deals'] ?? 0,
        600,
      ),
      _scoreRow(
        Icons.star_rounded,
        _isAr
            ? 'التقييم ${m.ratingAvg.toStringAsFixed(1)} (${m.ratingCount})'
            : 'Rating ${m.ratingAvg.toStringAsFixed(1)} (${m.ratingCount})',
        _isAr
            ? 'يُحتسب من 3 مقيّمين. أقل من 3 نجوم يخفض المستوى فوراً'
            : 'Counted from 3 raters. Below 3 stars lowers the tier at once',
        s['rating'] ?? 0,
        250,
      ),
      const Divider(height: 28),
      Text(
        _isAr ? 'المستويات' : 'Tiers',
        style: const TextStyle(fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var t = 1; t <= 4; t++)
            Chip(
              avatar: Icon(
                Icons.workspace_premium_rounded,
                color: PartnerTierStyle.of(t).colors[1],
              ),
              label: Text(
                '${PartnerTierStyle.of(t).label(_isAr)} · ${PartnerMembership.thresholds[t - 1]}+',
              ),
              side: t == m.tier
                  ? BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    )
                  : null,
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: AppPageCloseButton(isArabic: _isAr),
        title: Text(_isAr ? 'عضويتي ونقاطي' : 'My membership'),
      ),
      body: m == null
          ? Center(
              child: _loading
                  ? const AppLogoLoading()
                  : Text(
                      _isAr ? 'تعذر تحميل العضوية' : 'Could not load membership',
                    ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: _content(m),
                  ),
                ),
              ),
            ),
    );
  }
}

/// بطاقة العضوية تحت صورة الملف الشخصي في الإعدادات.
class MyMembershipBadge extends StatefulWidget {
  const MyMembershipBadge({super.key, required this.isAr, this.name = ''});

  final bool isAr;
  final String name;

  @override
  State<MyMembershipBadge> createState() => _MyMembershipBadgeState();
}

class _MyMembershipBadgeState extends State<MyMembershipBadge> {
  PartnerMembership? _m;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await PartnerMembershipService.mine();
    if (mounted && m != null) setState(() => _m = m);
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    if (m == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PartnerMembershipScreen(
                    isAr: widget.isAr,
                    name: widget.name,
                    initial: m,
                  ),
                ),
              );
              await _load();
            },
            child: PartnerMembershipCard(membership: m, isAr: widget.isAr),
          ),
          const SizedBox(height: 4),
          Text(
            widget.isAr
                ? '${m.points} نقطة · اضغط للتفاصيل والترقية'
                : '${m.points} points · tap for details',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
