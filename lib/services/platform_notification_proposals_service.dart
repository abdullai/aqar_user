import 'package:supabase_flutter/supabase_flutter.dart';

bool canAccessPlatformNotificationProposals(Map<String, bool> capabilities) =>
    capabilities['can_submit'] == true || capabilities['can_review'] == true;

abstract class PlatformNotificationProposalsApi {
  Future<List<Map<String, dynamic>>> list();
  Future<void> submit(Map<String, dynamic> proposal);
  Future<void> review(String id, bool approve);
}

class PlatformNotificationProposalsService
    implements PlatformNotificationProposalsApi {
  PlatformNotificationProposalsService(this.client);
  final SupabaseClient client;

  Future<Map<String, bool>> capabilities() async {
    final result = Map<String, dynamic>.from(
        await client.rpc('platform_notification_capabilities') as Map);
    return {
      'can_submit': result['can_submit'] == true,
      'can_review': result['can_review'] == true,
    };
  }

  Map<String, dynamic> _checked(dynamic value) {
    final result = Map<String, dynamic>.from(value as Map);
    if (result['ok'] != true) {
      throw StateError((result['error'] ?? 'unknown_error').toString());
    }
    return result;
  }

  @override
  Future<List<Map<String, dynamic>>> list() async {
    final result = _checked(await client.rpc('platform_notification_list'));
    return (result['rows'] as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  @override
  Future<void> submit(Map<String, dynamic> proposal) async {
    _checked(
        await client.rpc('platform_notification_submit', params: proposal));
  }

  @override
  Future<void> review(String id, bool approve) async {
    _checked(await client.rpc('platform_notification_review',
        params: {'p_id': id, 'p_approve': approve}));
  }
}
