import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql =
      File('supabase/migrations/20261223040000_platform_login_ad_owner.sql')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');

  test('schedule columns are nullable instants with ordered bounds', () {
    expect(sql, contains('ADD COLUMN platform_starts_at timestamptz'));
    expect(sql, contains('ADD COLUMN platform_ends_at timestamptz'));
    expect(sql, contains('platform_starts_at < platform_ends_at'));
    expect(sql, isNot(contains('cron.schedule')));
  });

  test('snapshot helper is not exposed to client roles', () {
    expect(sql, contains('RENAME TO _platform_staff_submit_ad_media'));
    expect(
      sql,
      contains(
        'REVOKE ALL ON FUNCTION public._platform_staff_submit_ad_media'
        '(text,text,text,text,text,text,uuid,text,text,text,text,text,text)\n'
        '  FROM PUBLIC, anon, authenticated;',
      ),
    );
    expect(sql, contains('TO authenticated;'));
  });

  test('only active owners immediately approve login submissions', () {
    expect(sql, contains('public.can_manage_platform_ads()'));
    expect(sql, contains('coalesce(is_active, true)'));
    expect(sql, contains('coalesce(is_owner, false)'));
    expect(
        sql, contains("NOT v_owner OR p_placement IS DISTINCT FROM 'login'"));
    expect(sql, contains("v_submission->>'id')::uuid, true"));
    expect(sql, contains("'owner_immediate_change'"));
    expect(sql, contains("'status', 'approved'"));
  });

  test('superseding and approval failures roll back the owner transaction', () {
    expect(
        sql, contains("WHERE ad_id = p_id AND status = 'pending' FOR UPDATE"));
    expect(sql, contains('public.platform_staff_review_ad(v_previous, false)'));
    expect(
        sql, contains("RAISE EXCEPTION 'could not supersede pending review"));
    expect(sql, contains("RAISE EXCEPTION 'ad submission failed"));
    expect(sql, contains("RAISE EXCEPTION 'ad approval failed"));
    expect(sql, contains("'supersede_ad_review'"));
  });
}
