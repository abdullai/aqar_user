-- Local test draft. Isolated development database only, as test administrator.
-- Requires one active owner and a disposable non-staff user. Never use production.
BEGIN;
DO $$
DECLARE
  actor uuid;
  target uuid;
  response jsonb;
BEGIN
  SELECT user_id INTO STRICT actor FROM public.platform_staff
    WHERE is_active AND is_owner ORDER BY user_id LIMIT 1;
  SELECT u.id INTO STRICT target FROM auth.users u WHERE NOT EXISTS (
    SELECT 1 FROM public.platform_staff s WHERE s.user_id = u.id
  ) ORDER BY u.id LIMIT 1;
  IF has_table_privilege('authenticated','public.platform_staff','UPDATE')
    OR has_table_privilege('authenticated','public.platform_staff','INSERT')
    OR has_table_privilege('authenticated','public.platform_staff','DELETE')
    OR has_function_privilege('anon','public.platform_staff_revoke_ops(uuid)','EXECUTE')
  THEN RAISE EXCEPTION 'unexpected permissions'; END IF;

  PERFORM set_config('request.jwt.claim.sub',actor::text,true);
  SET LOCAL ROLE authenticated;
  response := public.platform_staff_revoke_ops(actor);
  IF response->>'error' IS DISTINCT FROM 'self_change' THEN
    RAISE EXCEPTION 'self revocation accepted';
  END IF;
  response := public.platform_staff_grant_ops(target, false);
  IF response->>'error' IS DISTINCT FROM 'invalid_permissions' THEN
    RAISE EXCEPTION 'empty active assignment accepted';
  END IF;
  response := public.platform_staff_grant_ops(target, p_grant => true, p_ads => true);
  IF response->>'ok' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'grant failed'; END IF;
  PERFORM set_config('request.jwt.claim.sub',target::text,true);
  response := public.platform_staff_grant_ops(target, p_finance => true);
  IF response->>'error' IS DISTINCT FROM 'forbidden' THEN
    RAISE EXCEPTION 'deputy escalation accepted';
  END IF;
  response := public.platform_staff_revoke_ops(actor);
  IF response->>'error' IS DISTINCT FROM 'forbidden' THEN
    RAISE EXCEPTION 'deputy could revoke owner';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',actor::text,true);
  response := public.platform_staff_grant_ops(target, p_active => false, p_ads => true);
  IF response->>'ok' IS DISTINCT FROM 'true' OR public.is_platform_staff(target) THEN
    RAISE EXCEPTION 'deactivation failed';
  END IF;
  response := public.platform_staff_revoke_ops(target);
  IF response->>'ok' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'revoke failed'; END IF;
  RESET ROLE;
  IF NOT EXISTS (SELECT 1 FROM public.platform_staff WHERE user_id = target
    AND NOT (is_active OR can_support OR can_moderate OR can_grant OR can_finance
      OR can_ads OR can_promo OR can_ban OR can_team_comms OR can_refund)
    AND roles = '[]'::jsonb) THEN RAISE EXCEPTION 'residual permissions'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.platform_staff_audit_log
    WHERE staff_id = actor AND action = 'revoke_ops' AND target_id = target::text)
    THEN RAISE EXCEPTION 'missing audit'; END IF;

  IF (SELECT count(*) FROM public.platform_staff WHERE is_owner AND is_active) = 1 THEN
    BEGIN
      DELETE FROM public.platform_staff WHERE user_id = actor;
      RAISE EXCEPTION 'last active owner removed';
    EXCEPTION WHEN check_violation THEN
      IF SQLERRM <> 'last_active_owner' THEN RAISE; END IF;
    END;
  END IF;
END;
$$;
ROLLBACK;
