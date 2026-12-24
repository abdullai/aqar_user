import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261223030000_platform_ad_review.sql')
      .readAsStringSync();
  final mediaSql =
      File('supabase/migrations/20261223020000_platform_ad_media.sql')
          .readAsStringSync();

  test('submission queues a snapshot without publishing it', () {
    final submission = sql
        .split('CREATE OR REPLACE FUNCTION public.platform_staff_save_ad_media')
        .last
        .split('CREATE FUNCTION public.platform_staff_review_ad')
        .first;
    expect(submission, contains('public.can_manage_platform_ads()'));
    expect(submission, contains('INSERT INTO public.platform_ad_reviews'));
    expect(submission, isNot(contains('platform_staff_upsert_login_ad(')));
    expect(submission,
        isNot(contains('INSERT INTO public.platform_ad_publications')));
    expect(
        sql,
        contains(
            'REVOKE ALL ON FUNCTION public.platform_staff_upsert_login_ad'));
  });

  test('approval requires an administrator and publishes transactionally', () {
    final approval =
        sql.split('CREATE FUNCTION public.platform_staff_review_ad').last;
    expect(approval, contains('public.can_manage_platform_ads()'));
    expect(approval, contains('public._staff_can_grant(auth.uid())'));
    expect(approval, contains('FOR UPDATE'));
    expect(approval, contains("draft.status <> 'pending'"));
    expect(approval, contains('public.platform_staff_upsert_login_ad('));
    expect(approval, contains('INSERT INTO public.platform_ad_publications'));
  });

  test('storage and published ads have restrictive write guards', () {
    expect(sql, contains('platform_ads_anon_no_insert'));
    expect(sql, contains("WITH CHECK (bucket_id <> 'platform-ads')"));
    expect(
        sql,
        contains(
            'platform_ads_guard_insert ON storage.objects AS RESTRICTIVE'));
    expect(sql,
        contains('platform_ads_no_direct_update ON public.ads AS RESTRICTIVE'));
    expect(sql,
        contains('public.platform_ad_media_is_valid(p_kind, p_object_path)'));
  });

  test('unapproved media is private and only published media can be signed',
      () {
    expect(mediaSql, contains("'platform-ads', 'platform-ads', false"));
    expect(mediaSql, contains('platform_ads_staff_read'));
    expect(mediaSql, contains('platform_ads_published_read'));
    expect(mediaSql, isNot(contains('CREATE POLICY platform_ads_public_read')));
    expect(
        mediaSql,
        contains(
            'GRANT EXECUTE ON FUNCTION public.can_manage_platform_ads() TO anon, authenticated'));
    expect(
        sql,
        contains(
            'platform_ads_guard_select ON storage.objects AS RESTRICTIVE'));
    expect(sql, contains('JOIN public.platform_ad_publications p'));
  });
}
