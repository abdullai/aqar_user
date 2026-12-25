-- Draft for an isolated non-production database with a seeded owner.
-- Run as database administrator only after verifying the target and backup.
BEGIN;

DO $$
DECLARE
  actor uuid;
  prior bigint;
  response jsonb;
BEGIN
  SELECT user_id INTO STRICT actor FROM public.platform_staff
    WHERE is_owner AND is_active ORDER BY user_id LIMIT 1;
  IF has_table_privilege('authenticated', 'public.development_payment_settings', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.auth_runtime_config', 'SELECT')
     OR has_function_privilege('anon', 'public.get_development_payment_settings()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.set_development_payment_settings(boolean,boolean,bigint)', 'EXECUTE') THEN
    RAISE EXCEPTION 'unexpected grants';
  END IF;

  DELETE FROM public.auth_runtime_config WHERE key = 'development_payments_allowed';
  PERFORM set_config('request.jwt.claim.sub', actor::text, true);
  SELECT revision INTO STRICT prior FROM public.development_payment_settings;
  response := public.set_development_payment_settings(true, true, prior);
  IF response->>'error' IS DISTINCT FROM 'development_only' THEN
    RAISE EXCEPTION 'missing server opt-in was not enforced';
  END IF;

  INSERT INTO public.auth_runtime_config(key, value)
    VALUES ('development_payments_allowed', 'true');
  SELECT revision INTO STRICT prior FROM public.development_payment_settings;
  PERFORM set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
  SET LOCAL ROLE authenticated;
  response := public.set_development_payment_settings(true, true, prior);
  IF response->>'error' IS DISTINCT FROM 'forbidden' THEN
    RAISE EXCEPTION 'non-owner write was not rejected';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', actor::text, true);
  response := public.set_development_payment_settings(false, true, prior);
  IF response->>'error' IS DISTINCT FROM 'invalid_settings' THEN
    RAISE EXCEPTION 'cards enabled while payments disabled';
  END IF;
  response := public.set_development_payment_settings(true, true, prior);
  IF response IS DISTINCT FROM jsonb_build_object('ok', true, 'enabled', true,
        'cards_visible', true, 'revision', prior + 1)
     OR public.get_development_payment_settings() IS DISTINCT FROM (response - 'ok') THEN
    RAISE EXCEPTION 'owner update and read disagreed';
  END IF;
  response := public.set_development_payment_settings(false, false, prior);
  IF response->>'error' IS DISTINCT FROM 'revision_conflict' THEN
    RAISE EXCEPTION 'stale revision accepted';
  END IF;
  RESET ROLE;

  IF NOT EXISTS (SELECT 1 FROM public.platform_staff_audit_log
     WHERE staff_id = actor AND action = 'change_development_payment_settings'
       AND payload #>> '{after,revision}' = (prior + 1)::text) THEN
    RAISE EXCEPTION 'audit entry missing';
  END IF;
  DELETE FROM public.auth_runtime_config WHERE key = 'development_payments_allowed';
  IF public.get_development_payment_settings() IS DISTINCT FROM
      jsonb_build_object('enabled', false, 'cards_visible', false, 'revision', prior + 2) THEN
    RAISE EXCEPTION 'server opt-in revocation did not reset both flags';
  END IF;
END;
$$;

ROLLBACK;
