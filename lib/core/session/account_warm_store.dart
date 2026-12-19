import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/subscription_service.dart';

/// ذاكرة هذا الحساب فقط. جهاز فيه أكثر من مستخدم لا يُظهر بيانات حساب آخر.
abstract final class AccountWarmStore {
  static OrgContextSnapshot? _org;
  static DeskPulseSnapshot? _pulse;

  static String? get _liveUid =>
      Supabase.instance.client.auth.currentUser?.id;

  static bool _isLive(String uid) {
    final live = _liveUid;
    return uid.isNotEmpty && live != null && live == uid;
  }

  /// خروج أو تبديل حساب: امسح الذاكرة وكتالوج باقات الحساب السابق.
  static void clear() {
    _org = null;
    _pulse = null;
    SubscriptionService.planCatalogMemory.clear();
  }

  static void dropIfOtherUser(String? uid) {
    if (uid == null || uid.isEmpty) {
      clear();
      return;
    }
    if (_org != null && _org!.uid != uid) _org = null;
    if (_pulse != null && _pulse!.uid != uid) _pulse = null;
    final prefix = '$uid|';
    SubscriptionService.planCatalogMemory
        .removeWhere((key, _) => !key.startsWith(prefix));
  }

  static Map<String, dynamic>? orgContextFor(String uid) {
    if (!_isLive(uid)) return null;
    final snap = _org;
    if (snap == null || snap.uid != uid) return null;
    return snap.context;
  }

  static void saveOrg(String uid, Map<String, dynamic> context) {
    if (!_isLive(uid)) return;
    _org = OrgContextSnapshot(
      uid: uid,
      context: Map<String, dynamic>.from(context),
      at: DateTime.now(),
    );
  }

  static DeskPulseSnapshot? pulseFor(String uid, String orgId) {
    if (!_isLive(uid) || orgId.isEmpty) return null;
    final snap = _pulse;
    if (snap == null || snap.uid != uid || snap.orgId != orgId) return null;
    return snap;
  }

  static void savePulse(DeskPulseSnapshot snap) {
    if (!_isLive(snap.uid)) return;
    _pulse = snap;
  }
}

class OrgContextSnapshot {
  const OrgContextSnapshot({
    required this.uid,
    required this.context,
    required this.at,
  });

  final String uid;
  final Map<String, dynamic> context;
  final DateTime at;
}

class DeskPulseSnapshot {
  const DeskPulseSnapshot({
    required this.uid,
    required this.orgId,
    required this.members,
    required this.pendingJoin,
    required this.totalProps,
    required this.totalAds,
    required this.memberRows,
    required this.contrib,
    required this.weekBar,
    required this.at,
  });

  final String uid;
  final String orgId;
  final int members;
  final int pendingJoin;
  final int totalProps;
  final int totalAds;
  final List<Map<String, dynamic>> memberRows;
  final Map<String, Map<String, int>> contrib;
  final Map<String, int> weekBar;
  final DateTime at;
}
