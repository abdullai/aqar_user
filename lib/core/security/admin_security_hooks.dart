import 'package:supabase_flutter/supabase_flutter.dart';

/// عقد جلسات الإدارة.
///
/// التطبيق يستدعي دوال Postgres فقط. الدالة ترفض غير المشرف، ومفتاح الخدمة
/// لا يدخل هذا الملف ولا جلسة المستخدم العادي.
class AdminSecurityHooks {
  const AdminSecurityHooks(this._client);

  final SupabaseClient _client;

  static const listAuditRpc = 'admin_list_login_audit';
  static const forceLogoutRpc = 'admin_force_logout_user';

  /// سجل دخول مستخدم واحد. الخادم يعيد الرفض إن لم يكن المتصل مشرفاً.
  Future<List<Map<String, dynamic>>> listLoginAudit({
    required String userId,
    int limit = 40,
  }) async {
    final raw = await _client.rpc(
      listAuditRpc,
      params: {
        'p_user_id': userId,
        'p_limit': limit.clamp(1, 100),
      },
    );
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// يرفع عدّاد جلسة المستخدم المستهدف فيُخرج أجهزته. المستخدم العادي يُرفض.
  Future<int> forceLogoutUser(String userId) async {
    final raw = await _client.rpc(
      forceLogoutRpc,
      params: {'p_user_id': userId},
    );
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse('$raw') ?? 0;
  }
}
