import 'package:supabase_flutter/supabase_flutter.dart';

/// عضوية الشريك العقاري. المستوى والنقاط تُحسب في الخادم فقط.
class PartnerMembership {
  const PartnerMembership(this.data);

  final Map<String, dynamic> data;

  static const List<int> thresholds = [0, 250, 600, 1000];

  int _int(dynamic v) => (v as num?)?.toInt() ?? 0;

  String get memberNo => (data['member_no'] ?? '').toString();
  int get tier => _int(data['tier']).clamp(1, 4);
  int get points => _int(data['points']);
  int get completedDeals => _int(data['completed_deals']);
  int get listings => _int(data['listings']);
  int get ratingCount => _int(data['rating_count']);
  double get ratingAvg => (data['rating_avg'] as num?)?.toDouble() ?? 0;
  bool get verified => data['verified'] == true;
  String get accountType => (data['account_type'] ?? '').toString();
  String get avatarUrl => (data['avatar_url'] ?? '').toString().trim();
  DateTime? get validUntil =>
      DateTime.tryParse((data['valid_until'] ?? '').toString())?.toLocal();
  DateTime? get memberSince =>
      DateTime.tryParse((data['member_since'] ?? '').toString())?.toLocal();

  Map<String, int> get scores => {
        for (final e in ((data['scores'] as Map?) ?? const {}).entries)
          e.key.toString(): _int(e.value),
      };

  /// نقاط الحد التالي، أو null عند بلوغ أعلى مستوى.
  int? get nextThreshold => tier >= 4 ? null : thresholds[tier];
}

class PartnerMembershipService {
  PartnerMembershipService._();

  static Future<PartnerMembership?> mine({SupabaseClient? client}) =>
      _call(client, 'get_my_partner_membership');

  static Future<PartnerMembership?> publicCard(
    String userId, {
    SupabaseClient? client,
  }) async {
    if (userId.trim().isEmpty) return null;
    return _call(client, 'get_partner_public_card', {
      'p_user_id': userId.trim(),
    });
  }

  static Future<PartnerMembership?> _call(
    SupabaseClient? client,
    String fn, [
    Map<String, dynamic>? params,
  ]) async {
    try {
      final res = await (client ?? Supabase.instance.client)
          .rpc(fn, params: params);
      if (res is! Map) return null;
      return PartnerMembership(Map<String, dynamic>.from(res));
    } catch (_) {
      return null;
    }
  }
}
