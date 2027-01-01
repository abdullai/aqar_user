BEGIN;

ALTER TABLE public.market_request_offer_usage_events
  ADD COLUMN IF NOT EXISTS billing_user_id uuid
  REFERENCES auth.users (id) ON DELETE SET NULL;

UPDATE public.market_request_offer_usage_events e
SET billing_user_id = s.user_id
FROM public.user_subscriptions s
WHERE s.id = e.subscription_id
  AND e.billing_user_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_mroue_billing_user_subscription_period
  ON public.market_request_offer_usage_events
    ((coalesce(billing_user_id, user_id)), subscription_id, period_start);

CREATE OR REPLACE FUNCTION public._count_offer_usage_for_user(
  p_uid uuid,
  p_subscription_id uuid,
  p_period_start date,
  p_lifetime boolean
)
RETURNS int
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE WHEN p_lifetime AND EXISTS (
    SELECT 1
    FROM public.user_subscriptions s
    JOIN public.subscription_plans p ON p.id = s.plan_id
    WHERE s.id = p_subscription_id
      AND p.sort_order = 16
      AND coalesce(p.max_market_offers, 0) = 1
  ) THEN (
    SELECT count(*)::int
    FROM public.market_offer_single_use_credit_usage u
    WHERE u.subscription_id = p_subscription_id
  ) ELSE (
    SELECT count(*)::int
    FROM public.market_request_offer_usage_events e
    WHERE coalesce(e.billing_user_id, e.user_id) = p_uid
      AND (p_lifetime OR (e.subscription_id = p_subscription_id
                          AND e.period_start = p_period_start))
  ) END;
$$;

CREATE OR REPLACE FUNCTION public.record_market_request_offer_usage_legacy(
  p_request_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_bill_uid uuid;
  v_locked_bill_uid uuid;
  v_selected_bill_uid uuid;
  v_allowance jsonb;
  v_main jsonb;
  v_item jsonb;
  v_selected jsonb;
  v_subscription_id uuid;
  v_period_start date;
  v_period_end date;
  v_plan_program text;
  v_max integer;
  v_used integer;
  v_unlimited boolean := false;
  v_is_single_credit boolean := false;
  v_had_subscription boolean := false;
  v_audience text;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'auth_required');
  END IF;
  IF p_request_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'bad_request');
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM public.market_property_requests r
    WHERE r.id = p_request_id
      AND r.requester_id <> v_uid
      AND lower(coalesce(r.status, '')) IN ('published', 'active', 'open')
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'request_unavailable');
  END IF;
  IF NOT public.deal_completion_subscription_required() THEN
    RETURN jsonb_build_object('ok', true, 'bypass', true);
  END IF;

  v_allowance := public.market_offer_unified_allowance(NULL);
  IF coalesce((v_allowance->>'ok')::boolean, false) IS DISTINCT FROM true THEN
    RETURN v_allowance;
  END IF;
  v_bill_uid := coalesce(
    nullif(v_allowance->>'billing_user_id', '')::uuid, v_uid
  );
  v_locked_bill_uid := v_bill_uid;

  IF v_uid = v_bill_uid THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));
  ELSIF v_uid < v_bill_uid THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));
    PERFORM pg_advisory_xact_lock(hashtextextended(v_bill_uid::text, 0));
  ELSE
    PERFORM pg_advisory_xact_lock(hashtextextended(v_bill_uid::text, 0));
    PERFORM pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));
  END IF;

  PERFORM s.id
  FROM public.user_subscriptions s
  WHERE s.user_id IN (v_uid, v_bill_uid)
  ORDER BY s.id
  FOR UPDATE;

  v_allowance := public.market_offer_unified_allowance(NULL);
  IF coalesce((v_allowance->>'ok')::boolean, false) IS DISTINCT FROM true THEN
    RETURN v_allowance;
  END IF;
  v_bill_uid := coalesce(
    nullif(v_allowance->>'billing_user_id', '')::uuid, v_uid
  );
  IF v_bill_uid IS DISTINCT FROM v_locked_bill_uid THEN
    RETURN jsonb_build_object('ok', false, 'error', 'quota_unavailable');
  END IF;
  v_audience := coalesce(v_allowance->>'audience', 'individual');
  v_had_subscription := coalesce(
    (v_allowance->>'has_subscription')::boolean, false
  );

  v_main := v_allowance->'main';
  IF jsonb_typeof(v_main) = 'object' THEN
    v_subscription_id := nullif(v_main->>'subscription_id', '')::uuid;
    SELECT EXISTS (
      SELECT 1
      FROM public.subscription_plans p
      WHERE p.id = nullif(v_main->>'plan_id', '')::uuid
        AND p.sort_order = 16
        AND p.plan_program = 'lifetime_one_time'
        AND coalesce(p.max_market_offers, 0) = 1
    ) INTO v_is_single_credit;

    IF v_subscription_id IS NOT NULL
       AND NOT v_is_single_credit
       AND (
         coalesce((v_main->>'unlimited')::boolean, false)
         OR coalesce((v_main->>'remaining')::integer, 0) > 0
       ) THEN
      v_selected := v_main;
      v_selected_bill_uid := v_bill_uid;
      v_unlimited := coalesce((v_main->>'unlimited')::boolean, false);
    END IF;
  END IF;

  IF v_selected IS NULL THEN
    FOR v_item IN
      SELECT t.value
      FROM jsonb_array_elements(
        coalesce(v_allowance->'topups', '[]'::jsonb)
      ) AS t(value)
    LOOP
      v_subscription_id := nullif(v_item->>'subscription_id', '')::uuid;
      SELECT EXISTS (
        SELECT 1
        FROM public.subscription_plans p
        WHERE p.id = nullif(v_item->>'plan_id', '')::uuid
          AND p.sort_order = 16
          AND p.plan_program = 'lifetime_one_time'
          AND coalesce(p.max_market_offers, 0) = 1
      ) INTO v_is_single_credit;

      IF v_subscription_id IS NOT NULL
         AND NOT v_is_single_credit
         AND coalesce((v_item->>'remaining')::integer, 0) > 0 THEN
        v_selected := v_item;
        v_selected_bill_uid := v_uid;
        EXIT;
      END IF;
    END LOOP;
  END IF;

  IF v_selected IS NULL THEN
    RETURN jsonb_build_object(
      'ok', false,
      'error', CASE WHEN v_had_subscription
        THEN 'quota_exhausted' ELSE 'no_subscription' END,
      'audience', v_audience
    );
  END IF;

  v_subscription_id := nullif(v_selected->>'subscription_id', '')::uuid;
  v_period_start := nullif(v_selected->>'period_start', '')::date;
  v_period_end := nullif(v_selected->>'period_end', '')::date;
  v_plan_program := coalesce(
    nullif(v_selected->>'plan_program', ''), 'monthly'
  );
  v_unlimited := v_unlimited
    OR coalesce((v_selected->>'unlimited')::boolean, false);
  v_max := CASE WHEN v_unlimited THEN 999999
    ELSE coalesce((v_selected->>'max')::integer, 0) END;
  IF v_period_start IS NULL OR v_period_end IS NULL OR v_max <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'quota_unavailable');
  END IF;

  INSERT INTO public.market_request_offer_usage_events (
    user_id, billing_user_id, market_request_id, subscription_id,
    plan_program, period_start
  ) VALUES (
    v_uid, v_selected_bill_uid, p_request_id, v_subscription_id,
    v_plan_program, v_period_start
  );

  INSERT INTO public.market_request_offer_quotas (
    user_id, subscription_id, plan_program, period_start, period_end,
    used_count, max_count
  ) VALUES (
    v_selected_bill_uid, v_subscription_id, v_plan_program,
    v_period_start, v_period_end, 1, v_max
  ) ON CONFLICT (user_id, subscription_id, period_start)
  DO UPDATE SET used_count = market_request_offer_quotas.used_count + 1,
                updated_at = now();

  v_used := public._count_offer_usage_for_user(
    v_selected_bill_uid, v_subscription_id, v_period_start,
    v_plan_program = 'lifetime_one_time'
  );
  RETURN jsonb_build_object(
    'ok', true, 'used', v_used, 'max', v_max,
    'remaining', greatest(0, v_max - v_used),
    'audience', v_audience,
    'billing_user_id', v_selected_bill_uid
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.consume_single_market_offer_credit(
  p_request_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_bill_uid uuid;
  v_locked_bill_uid uuid;
  v_credit_owner uuid;
  v_allowance jsonb;
  v_main jsonb;
  v_item jsonb;
  v_selected jsonb;
  v_subscription_id uuid;
  v_plan_id uuid;
  v_plan_program text;
  v_period_start date;
  v_period_end date;
  v_starts_at timestamptz;
  v_found boolean := false;
  v_is_single_credit boolean := false;
BEGIN
  IF v_uid IS NULL OR p_request_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'auth_required');
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM public.market_property_requests r
    WHERE r.id = p_request_id
      AND r.requester_id <> v_uid
      AND lower(coalesce(r.status, '')) IN ('published', 'active', 'open')
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'request_unavailable');
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.market_request_offer_usage_events e
    WHERE e.user_id = v_uid
      AND e.market_request_id = p_request_id
      AND e.single_use_credit
  ) THEN
    RETURN jsonb_build_object(
      'ok', false, 'error', 'single_use_credit_already_used'
    );
  END IF;

  v_allowance := public.market_offer_unified_allowance(NULL);
  IF coalesce((v_allowance->>'ok')::boolean, false) IS DISTINCT FROM true THEN
    RETURN v_allowance;
  END IF;
  v_bill_uid := coalesce(
    nullif(v_allowance->>'billing_user_id', '')::uuid, v_uid
  );
  v_locked_bill_uid := v_bill_uid;

  IF v_uid = v_bill_uid THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));
  ELSIF v_uid < v_bill_uid THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));
    PERFORM pg_advisory_xact_lock(hashtextextended(v_bill_uid::text, 0));
  ELSE
    PERFORM pg_advisory_xact_lock(hashtextextended(v_bill_uid::text, 0));
    PERFORM pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));
  END IF;

  PERFORM s.id
  FROM public.user_subscriptions s
  WHERE s.user_id IN (v_uid, v_bill_uid)
  ORDER BY s.id
  FOR UPDATE;

  v_allowance := public.market_offer_unified_allowance(NULL);
  IF coalesce((v_allowance->>'ok')::boolean, false) IS DISTINCT FROM true THEN
    RETURN v_allowance;
  END IF;
  v_bill_uid := coalesce(
    nullif(v_allowance->>'billing_user_id', '')::uuid, v_uid
  );
  IF v_bill_uid IS DISTINCT FROM v_locked_bill_uid THEN
    RETURN jsonb_build_object('ok', false, 'error', 'quota_unavailable');
  END IF;

  v_main := v_allowance->'main';
  IF jsonb_typeof(v_main) = 'object' THEN
    v_subscription_id := nullif(v_main->>'subscription_id', '')::uuid;
    v_plan_id := nullif(v_main->>'plan_id', '')::uuid;
    SELECT EXISTS (
      SELECT 1
      FROM public.subscription_plans p
      WHERE p.id = v_plan_id
        AND p.sort_order = 16
        AND p.plan_program = 'lifetime_one_time'
        AND coalesce(p.max_market_offers, 0) = 1
    ) INTO v_is_single_credit;
    IF v_is_single_credit
       AND coalesce((v_main->>'remaining')::integer, 0) > 0 THEN
      v_selected := v_main;
      v_credit_owner := v_bill_uid;
    END IF;
  END IF;

  IF v_selected IS NULL THEN
    FOR v_item IN
      SELECT t.value
      FROM jsonb_array_elements(
        coalesce(v_allowance->'topups', '[]'::jsonb)
      ) AS t(value)
    LOOP
      v_subscription_id := nullif(v_item->>'subscription_id', '')::uuid;
      v_plan_id := nullif(v_item->>'plan_id', '')::uuid;
      SELECT EXISTS (
        SELECT 1
        FROM public.subscription_plans p
        WHERE p.id = v_plan_id
          AND p.sort_order = 16
          AND p.plan_program = 'lifetime_one_time'
          AND coalesce(p.max_market_offers, 0) = 1
      ) INTO v_is_single_credit;
      IF v_is_single_credit
         AND coalesce((v_item->>'remaining')::integer, 0) > 0 THEN
        v_selected := v_item;
        v_credit_owner := v_uid;
        EXIT;
      END IF;
    END LOOP;
  END IF;

  IF v_selected IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'no_single_use_credit');
  END IF;

  v_subscription_id := nullif(v_selected->>'subscription_id', '')::uuid;
  v_plan_id := nullif(v_selected->>'plan_id', '')::uuid;
  SELECT s.user_id,
         coalesce(s.starts_at, s.start_date::timestamptz),
         coalesce(p.plan_program, 'lifetime_one_time')
    INTO v_credit_owner, v_starts_at, v_plan_program
  FROM public.user_subscriptions s
  JOIN public.subscription_plans p ON p.id = s.plan_id
  WHERE s.id = v_subscription_id
    AND s.user_id = v_credit_owner
    AND s.status IN ('active', 'cancelled')
    AND p.id = v_plan_id
    AND p.sort_order = 16
    AND p.plan_program = 'lifetime_one_time'
    AND coalesce(p.max_market_offers, 0) = 1
    AND (coalesce(s.is_lifetime, false)
      OR p.plan_program = 'lifetime_one_time'
      OR coalesce(s.ends_at, s.end_date::timestamptz) > now())
  FOR UPDATE OF s;
  v_found := FOUND;
  IF NOT v_found THEN
    RETURN jsonb_build_object('ok', false, 'error', 'no_single_use_credit');
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.market_offer_single_use_credit_usage u
    WHERE u.subscription_id = v_subscription_id
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'no_single_use_credit');
  END IF;

  SELECT pb.period_start, pb.period_end
    INTO v_period_start, v_period_end
  FROM public._offer_quota_period_bounds(
    v_starts_at, v_plan_program
  ) pb;

  INSERT INTO public.market_offer_single_use_credit_usage (
    subscription_id, user_id, market_request_id
  ) VALUES (v_subscription_id, v_uid, p_request_id);

  INSERT INTO public.market_request_offer_usage_events (
    user_id, billing_user_id, market_request_id, subscription_id,
    plan_program, period_start, single_use_credit
  ) VALUES (
    v_uid, v_credit_owner, p_request_id, v_subscription_id,
    v_plan_program, v_period_start, true
  );

  INSERT INTO public.market_request_offer_quotas (
    user_id, subscription_id, plan_program, period_start, period_end,
    used_count, max_count
  ) VALUES (
    v_credit_owner, v_subscription_id, v_plan_program,
    v_period_start, v_period_end, 1, 1
  ) ON CONFLICT (user_id, subscription_id, period_start)
  DO UPDATE SET used_count = market_request_offer_quotas.used_count + 1,
                updated_at = now();

  RETURN jsonb_build_object(
    'ok', true, 'subscription_id', v_subscription_id,
    'used', 1, 'max', 1, 'remaining', 0,
    'single_use_credit', true,
    'billing_user_id', v_credit_owner
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.record_market_request_offer_usage(
  p_request_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result jsonb;
  v_credit jsonb;
BEGIN
  IF NOT public.deal_completion_subscription_required() THEN
    RETURN jsonb_build_object('ok', true, 'bypass', true);
  END IF;

  v_result := public.record_market_request_offer_usage_legacy(p_request_id);
  IF coalesce((v_result->>'ok')::boolean, false) THEN
    RETURN v_result;
  END IF;
  IF coalesce(v_result->>'error', '') NOT IN (
    'no_subscription', 'main_subscription_required', 'quota_exhausted'
  ) THEN
    RETURN v_result;
  END IF;

  v_credit := public.consume_single_market_offer_credit(p_request_id);
  IF coalesce((v_credit->>'ok')::boolean, false)
     OR v_credit->>'error' IN (
       'single_use_credit_already_used', 'quota_unavailable'
     ) THEN
    RETURN v_credit;
  END IF;
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.submit_market_request_offer_with_quota(
  p_request_id uuid,
  p_message text DEFAULT NULL,
  p_price_offer numeric DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_requester uuid;
  v_request_status text;
  v_subscription_required boolean;
  v_existing_id uuid;
  v_existing_status text;
  v_usage jsonb;
  v_updated boolean := false;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'auth_required');
  END IF;
  IF p_request_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'bad_request');
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_uid::text, 0));

  SELECT r.requester_id, lower(coalesce(r.status, ''))
    INTO v_requester, v_request_status
  FROM public.market_property_requests r
  WHERE r.id = p_request_id
  FOR SHARE OF r;
  IF NOT FOUND OR v_requester = v_uid
     OR v_request_status NOT IN ('published', 'active', 'open') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'request_unavailable');
  END IF;

  SELECT id, lower(coalesce(status, ''))
    INTO v_existing_id, v_existing_status
  FROM public.market_request_offers
  WHERE market_request_id = p_request_id AND offerer_id = v_uid
  FOR UPDATE;
  IF FOUND THEN
    IF v_existing_status IN ('submitted', 'pending') THEN
      RETURN jsonb_build_object('ok', false, 'error', 'offer_already_active');
    END IF;
    IF v_existing_status NOT IN
      ('withdrawn', 'rejected', 'declined', 'cancelled', 'canceled') THEN
      RETURN jsonb_build_object('ok', false, 'error', 'offer_already_active');
    END IF;
    v_updated := true;
  END IF;

  v_subscription_required :=
    public.deal_completion_subscription_required();
  IF NOT v_subscription_required THEN
    v_usage := jsonb_build_object(
      'ok', true, 'bypass', NOT v_subscription_required
    );
  ELSE
    v_usage := public.record_market_request_offer_usage(p_request_id);
    IF coalesce((v_usage->>'ok')::boolean, false) IS DISTINCT FROM true THEN
      RETURN jsonb_build_object('ok', false,
        'error', coalesce(v_usage->>'error', 'quota_rejected'));
    END IF;
  END IF;

  INSERT INTO public.market_request_offer_atomic_authorizations (
    backend_pid, transaction_id, user_id, market_request_id
  ) VALUES (pg_backend_pid(), txid_current(), v_uid, p_request_id);

  IF v_updated THEN
    UPDATE public.market_request_offers
    SET message = nullif(trim(coalesce(p_message, '')), ''),
        price_offer = p_price_offer,
        status = 'submitted'
    WHERE id = v_existing_id;
  ELSE
    INSERT INTO public.market_request_offers (
      market_request_id, offerer_id, message, price_offer, status
    ) VALUES (
      p_request_id, v_uid, nullif(trim(coalesce(p_message, '')), ''),
      p_price_offer, 'submitted'
    );
  END IF;
  DELETE FROM public.market_request_offer_atomic_authorizations
  WHERE backend_pid = pg_backend_pid()
    AND transaction_id = txid_current()
    AND user_id = v_uid
    AND market_request_id = p_request_id;

  RETURN jsonb_build_object('ok', true, 'updated', v_updated,
    'quota', v_usage);
END;
$$;

CREATE OR REPLACE FUNCTION public.enforce_market_offer_quota_before_submit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_usage jsonb;
  v_atomic_authorized boolean := false;
BEGIN
  IF lower(coalesce(NEW.status, '')) NOT IN ('submitted', 'pending') THEN
    RETURN NEW;
  END IF;
  IF v_uid IS NULL OR NEW.offerer_id IS DISTINCT FROM v_uid THEN
    RAISE EXCEPTION 'offerer_not_authenticated_user';
  END IF;
  IF TG_OP = 'UPDATE'
     AND lower(coalesce(OLD.status, '')) IN ('submitted', 'pending') THEN
    RETURN NEW;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.market_property_requests r
    WHERE r.id = NEW.market_request_id
      AND r.requester_id <> v_uid
      AND lower(coalesce(r.status, '')) IN ('published', 'active', 'open')
  ) THEN
    RAISE EXCEPTION 'request_unavailable';
  END IF;

  IF NOT public.deal_completion_subscription_required() THEN
    PERFORM public.record_deal_completion_bypass_usage(
      'market_offer', NEW.id::text, NEW.offerer_id
    );
    PERFORM public.record_deal_completion_bypass_usage(
      'market_request', NEW.market_request_id::text, NEW.offerer_id
    );
    RETURN NEW;
  END IF;

  DELETE FROM public.market_request_offer_atomic_authorizations a
  WHERE a.backend_pid = pg_backend_pid()
    AND a.transaction_id = txid_current()
    AND a.user_id = v_uid
    AND a.market_request_id = NEW.market_request_id
  RETURNING true INTO v_atomic_authorized;
  IF coalesce(v_atomic_authorized, false) THEN
    RETURN NEW;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.market_request_offer_usage_events e
    WHERE e.user_id = v_uid
      AND e.market_request_id = NEW.market_request_id
      AND e.single_use_credit
  ) THEN
    RAISE EXCEPTION 'single_use_credit_already_used';
  END IF;

  v_usage := public.record_market_request_offer_usage(NEW.market_request_id);
  IF coalesce((v_usage->>'ok')::boolean, false) IS DISTINCT FROM true THEN
    RAISE EXCEPTION '%', coalesce(v_usage->>'error', 'offer_quota_rejected');
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.record_market_request_offer_usage_legacy(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_market_request_offer_usage_legacy(uuid)
  TO service_role;
REVOKE ALL ON FUNCTION public.consume_single_market_offer_credit(uuid)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_market_request_offer_usage(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_market_request_offer_usage(uuid)
  TO service_role;
REVOKE ALL ON FUNCTION public.submit_market_request_offer_with_quota(uuid, text, numeric)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.submit_market_request_offer_with_quota(uuid, text, numeric)
  TO authenticated;
REVOKE ALL ON FUNCTION public.enforce_market_offer_quota_before_submit()
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
