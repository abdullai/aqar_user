-- Read-only metadata audit for the 16 migrations pending on 2026-12-25.
-- Run in the Supabase SQL editor for the intended project. It does not apply
-- migrations, change history, invoke application functions, or read user rows.
-- Function, trigger and policy definitions are represented only by hashes.
-- Existence or a matching name does NOT prove that a migration was applied
-- completely or that its behavior matches the local file. Compare definitions
-- with a verified test database and run behavioral tests before any repair.

WITH expected_migrations(version, name) AS (
  VALUES
    ('20261219034000', 'hide_listing_after_deal_accept'),
    ('20261219061500', 'permit_lapse_then_forfeit'),
    ('20261219070000', 'admin_staff_session_contract'),
    ('20261219073000', 'admin_staff_rpc_revoke_anon'),
    ('20261219080000', 'revoke_anon_from_staff_admin_rpcs'),
    ('20261223010000', 'ads_login_realtime'),
    ('20261223020000', 'platform_ad_media'),
    ('20261223030000', 'platform_ad_review'),
    ('20261223040000', 'platform_login_ad_owner'),
    ('20261223050000', 'platform_notification_proposals'),
    ('20261225050000', 'vat_foundation_and_renewal_claim'),
    ('20261225060000', 'real_estate_tax_platform_settings'),
    ('20261225070000', 'development_payment_settings'),
    ('20261225080000', 'owner_staff_permissions'),
    ('20261225090000', 'staff_subscription_review'),
    ('20261225100000', 'deal_home_visibility')
),
expected_relations(schema_name, relation_name) AS (
  VALUES
    ('public', 'ads'),
    ('public', 'platform_ad_media'),
    ('public', 'platform_ad_publications'),
    ('public', 'platform_ad_reviews'),
    ('public', 'platform_notification_proposals'),
    ('public', 'platform_staff'),
    ('public', 'platform_staff_audit_log'),
    ('public', 'vat_settings'),
    ('public', 'vat_service_classifications'),
    ('public', 'real_estate_tax_settings'),
    ('public', 'subscription_period_claims'),
    ('public', 'user_subscriptions'),
    ('public', 'billing_transactions'),
    ('public', 'development_payment_settings'),
    ('public', 'auth_runtime_config'),
    ('public', 'staff_subscription_reviews'),
    ('public', 'deal_home_choices'),
    ('public', 'properties'),
    ('public', 'listing_requests'),
    ('public', 'reservations'),
    ('public', 'market_property_requests'),
    ('public', 'market_request_offers'),
    ('public', 'market_request_offer_user_withdrawals'),
    ('storage', 'objects')
),
expected_functions(function_name) AS (
  VALUES
    ('sync_listing_stage_after_deal_accept'),
    ('cron_expire_permit_pending_72h'),
    ('admin_list_login_audit'),
    ('admin_force_logout_user'),
    ('staff_review_photographer'),
    ('admin_delete_org_channel_post'),
    ('admin_suspend_org_chat_member'),
    ('admin_unsuspend_org_chat_member'),
    ('can_manage_platform_ads'),
    ('platform_staff_upsert_login_ad'),
    ('platform_staff_save_ad_media'),
    ('platform_ad_media_in_use'),
    ('platform_ad_media_is_valid'),
    ('platform_staff_review_ad'),
    ('platform_notification_can_propose'),
    ('platform_notification_capabilities'),
    ('platform_notification_submit'),
    ('platform_notification_list'),
    ('platform_notification_review'),
    ('_vat_staff_can_manage'),
    ('get_vat_settings'),
    ('get_vat_service_classifications'),
    ('upsert_vat_settings'),
    ('upsert_vat_service_classification'),
    ('calculate_vat_charge'),
    ('get_public_vat_snapshot'),
    ('validate_payment_intent'),
    ('quote_checkout_offer_with_vat'),
    ('claim_subscription_renewal_period'),
    ('_snapshot_billing_vat'),
    ('_real_estate_tax_staff_can_manage'),
    ('_apply_current_real_estate_tax_to_listing'),
    ('get_public_real_estate_tax_snapshot'),
    ('get_real_estate_tax_settings'),
    ('upsert_real_estate_tax_settings'),
    ('calculate_real_estate_tax'),
    ('auth_cfg_bool'),
    ('auth_cfg_int'),
    ('_reset_development_payments'),
    ('get_development_payment_settings'),
    ('set_development_payment_settings'),
    ('_staff_audit'),
    ('_guard_last_active_owner'),
    ('platform_staff_grant_ops'),
    ('platform_staff_revoke_ops'),
    ('_staff_subscription_state'),
    ('platform_staff_set_subscription_status'),
    ('platform_staff_review_subscription'),
    ('platform_staff_subscription_desk'),
    ('_sync_deal_home_choice'),
    ('set_my_deal_reappearance'),
    ('_selected_request_bidder'),
    ('market_property_request_for_participant'),
    ('get_my_deal_visibility')
),
relations AS (
  SELECT e.schema_name, e.relation_name, c.oid, c.relkind,
         c.relrowsecurity, c.relforcerowsecurity
  FROM expected_relations e
  LEFT JOIN pg_catalog.pg_namespace n ON n.nspname = e.schema_name
  LEFT JOIN pg_catalog.pg_class c
    ON c.relnamespace = n.oid
   AND c.relname = e.relation_name
   AND c.relkind IN ('r', 'p', 'v', 'm', 'f')
),
audit AS (
  SELECT 'migration'::text AS section, e.version AS object_name,
         jsonb_build_object(
           'local_name', e.name,
           'recorded_remotely', m.version IS NOT NULL
         ) AS details
  FROM expected_migrations e
  LEFT JOIN supabase_migrations.schema_migrations m ON m.version = e.version

  UNION ALL

  SELECT 'relation', r.schema_name || '.' || r.relation_name,
         jsonb_build_object(
           'exists', r.oid IS NOT NULL,
           'kind', r.relkind,
           'rls_enabled', r.relrowsecurity,
           'rls_forced', r.relforcerowsecurity,
           'anon_select', CASE WHEN r.oid IS NOT NULL
             THEN has_table_privilege('anon', r.oid, 'SELECT') END,
           'anon_insert', CASE WHEN r.oid IS NOT NULL
             THEN has_table_privilege('anon', r.oid, 'INSERT') END,
           'anon_update', CASE WHEN r.oid IS NOT NULL
             THEN has_table_privilege('anon', r.oid, 'UPDATE') END,
           'anon_delete', CASE WHEN r.oid IS NOT NULL
             THEN has_table_privilege('anon', r.oid, 'DELETE') END,
           'authenticated_select', CASE WHEN r.oid IS NOT NULL
             THEN has_table_privilege('authenticated', r.oid, 'SELECT') END,
           'authenticated_insert', CASE WHEN r.oid IS NOT NULL
             THEN has_table_privilege('authenticated', r.oid, 'INSERT') END,
           'authenticated_update', CASE WHEN r.oid IS NOT NULL
             THEN has_table_privilege('authenticated', r.oid, 'UPDATE') END,
           'authenticated_delete', CASE WHEN r.oid IS NOT NULL
             THEN has_table_privilege('authenticated', r.oid, 'DELETE') END,
           'columns', COALESCE((
             SELECT jsonb_agg(jsonb_build_object(
               'name', a.attname,
               'type', pg_catalog.format_type(a.atttypid, a.atttypmod),
               'not_null', a.attnotnull
             ) ORDER BY a.attnum)
             FROM pg_catalog.pg_attribute a
             WHERE a.attrelid = r.oid AND a.attnum > 0 AND NOT a.attisdropped
           ), '[]'::jsonb),
           'constraints', COALESCE((
             SELECT jsonb_agg(jsonb_build_object(
               'name', con.conname,
               'type', con.contype,
               'definition_hash', md5(pg_catalog.pg_get_constraintdef(con.oid))
             ) ORDER BY con.conname)
             FROM pg_catalog.pg_constraint con
             WHERE con.conrelid = r.oid
           ), '[]'::jsonb),
           'policies', COALESCE((
             SELECT jsonb_agg(jsonb_build_object(
               'name', pol.policyname,
               'command', pol.cmd,
               'permissive', pol.permissive,
               'roles', pol.roles,
               'definition_hash', md5(COALESCE(pol.qual, '') || '|' ||
                                      COALESCE(pol.with_check, ''))
             ) ORDER BY pol.policyname)
             FROM pg_catalog.pg_policies pol
             WHERE pol.schemaname = r.schema_name
               AND pol.tablename = r.relation_name
           ), '[]'::jsonb),
           'triggers', COALESCE((
             SELECT jsonb_agg(jsonb_build_object(
               'name', t.tgname,
               'enabled', t.tgenabled,
               'definition_hash', md5(pg_catalog.pg_get_triggerdef(t.oid))
             ) ORDER BY t.tgname)
             FROM pg_catalog.pg_trigger t
             WHERE t.tgrelid = r.oid AND NOT t.tgisinternal
           ), '[]'::jsonb)
         )
  FROM relations r

  UNION ALL

  SELECT 'function', 'public.' || e.function_name,
         jsonb_build_object(
           'overloads', COALESCE((
             SELECT jsonb_agg(jsonb_build_object(
               'signature', p.oid::regprocedure::text,
               'security_definer', p.prosecdef,
               'configuration_hash', md5(COALESCE(
                 array_to_string(p.proconfig, E'\n'), '')),
               'anon_execute', has_function_privilege('anon', p.oid, 'EXECUTE'),
               'authenticated_execute',
                 has_function_privilege('authenticated', p.oid, 'EXECUTE'),
               'definition_hash', md5(pg_catalog.pg_get_functiondef(p.oid))
             ) ORDER BY p.oid::regprocedure::text)
             FROM pg_catalog.pg_proc p
             JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
             WHERE n.nspname = 'public'
               AND p.proname = e.function_name
               AND p.prokind = 'f'
           ), '[]'::jsonb)
         )
  FROM expected_functions e

  UNION ALL

  SELECT 'storage_bucket', 'platform-ads',
         COALESCE((
           SELECT jsonb_build_object(
             'exists', true,
             'public', b.public,
             'file_size_limit', b.file_size_limit,
             'allowed_mime_types', b.allowed_mime_types
           )
           FROM storage.buckets b
           WHERE b.id = 'platform-ads'
         ), jsonb_build_object('exists', false))

  UNION ALL

  SELECT 'realtime', 'public.ads',
         jsonb_build_object(
           'publication_exists', EXISTS (
             SELECT 1 FROM pg_catalog.pg_publication
             WHERE pubname = 'supabase_realtime'
           ),
           'published', EXISTS (
             SELECT 1 FROM pg_catalog.pg_publication_tables
             WHERE pubname = 'supabase_realtime'
               AND schemaname = 'public' AND tablename = 'ads'
           )
         )
)
SELECT section, object_name, details
FROM audit
ORDER BY section, object_name;
