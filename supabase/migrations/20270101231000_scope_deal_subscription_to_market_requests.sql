BEGIN;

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
  PERFORM pg_advisory_xact_lock(hashtext(v_uid::text));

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

  v_usage := public.record_market_request_offer_usage(p_request_id);
  IF coalesce((v_usage->>'ok')::boolean, false) IS DISTINCT FROM true THEN
    RETURN jsonb_build_object('ok', false,
      'error', coalesce(v_usage->>'error', 'quota_rejected'));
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

  DELETE FROM public.market_request_offer_atomic_authorizations a
  WHERE a.backend_pid = pg_backend_pid()
    AND a.transaction_id = txid_current()
    AND a.user_id = v_uid
    AND a.market_request_id = NEW.market_request_id
  RETURNING true INTO v_atomic_authorized;

  IF coalesce(v_atomic_authorized, false)
     OR (TG_OP = 'UPDATE'
         AND lower(coalesce(OLD.status, '')) IN ('submitted', 'pending')
         AND lower(coalesce(NEW.status, '')) IN ('submitted', 'pending')) THEN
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

  IF EXISTS (
    SELECT 1 FROM public.market_request_offer_usage_events e
    WHERE e.user_id = v_uid AND e.market_request_id = NEW.market_request_id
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

CREATE OR REPLACE FUNCTION public.complete_market_property_request(
  p_request_id uuid,
  p_offer_id uuid,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_offer_id uuid;
  v_offerer uuid;
  v_req public.market_property_requests%ROWTYPE;
  v_note text := nullif(trim(coalesce(p_note, '')), '');
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;

  SELECT * INTO v_req
  FROM public.market_property_requests
  WHERE id = p_request_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'request_not_found_or_not_owner';
  END IF;

  IF p_offer_id IS NOT NULL THEN
    SELECT o.id, o.offerer_id INTO v_offer_id, v_offerer
    FROM public.market_request_offers o
    WHERE o.id = p_offer_id
      AND o.market_request_id = p_request_id
    LIMIT 1;
    IF v_offer_id IS NULL THEN
      RAISE EXCEPTION 'offer_not_found_for_request';
    END IF;
  ELSE
    v_offer_id := v_req.selected_offer_id;
    SELECT o.offerer_id INTO v_offerer
    FROM public.market_request_offers o
    WHERE o.id = v_offer_id
    LIMIT 1;
  END IF;

  IF NOT (
    v_req.requester_id = v_uid
    OR EXISTS (
      SELECT 1
      FROM public.market_request_offers o
      WHERE o.id = v_offer_id
        AND o.offerer_id = v_uid
        AND lower(trim(coalesce(o.status, '')))
          IN ('accepted', 'approved', 'selected')
    )
  ) THEN
    RAISE EXCEPTION 'not_authorized';
  END IF;

  IF v_offer_id IS NOT NULL THEN
    UPDATE public.market_request_offers
    SET status = 'accepted', updated_at = now()
    WHERE id = v_offer_id;

    UPDATE public.market_request_offers
    SET status = 'rejected', updated_at = now()
    WHERE market_request_id = p_request_id
      AND id <> v_offer_id
      AND coalesce(status, '')
        IN ('submitted', 'pending', 'accepted', 'approved', 'selected');
  END IF;

  UPDATE public.market_property_requests
  SET status = 'completed',
      selected_offer_id = coalesce(v_offer_id, selected_offer_id),
      completed_at = now(),
      completed_by = v_uid,
      deal_completion_note = coalesce(v_note, deal_completion_note),
      updated_at = now()
  WHERE id = p_request_id;

  RETURN jsonb_build_object(
    'ok', true, 'status', 'completed', 'selected_offer_id', v_offer_id
  );
END;
$$;

DO $$
DECLARE
  v_function regprocedure := to_regprocedure(
    'public.complete_property_sale(uuid,text)'
  );
  v_definition text;
  v_gate_start integer;
  v_update_offset integer;
BEGIN
  IF v_function IS NULL THEN
    RAISE EXCEPTION 'Missing complete_property_sale(uuid,text)';
  END IF;

  SELECT pg_get_functiondef(v_function)
  INTO v_definition;
  v_gate_start := strpos(
    v_definition,
    'IF public.deal_completion_subscription_required()'
  );
  IF v_gate_start = 0 THEN
    IF strpos(v_definition, 'deal_subscription_required') > 0
       OR strpos(v_definition, 'deal_completion_subscription_required') > 0 THEN
      RAISE EXCEPTION 'Unrecognized listing subscription check';
    END IF;
    RETURN;
  END IF;

  v_update_offset := strpos(
    substr(v_definition, v_gate_start),
    'UPDATE public.properties p'
  );
  IF v_update_offset = 0 THEN
    RAISE EXCEPTION 'Could not remove listing subscription check safely';
  END IF;
  IF strpos(
    substr(v_definition, v_gate_start, v_update_offset),
    'deal_subscription_required'
  ) = 0 THEN
    RAISE EXCEPTION 'Unrecognized listing subscription check';
  END IF;
  v_definition := substr(v_definition, 1, v_gate_start - 1)
    || substr(v_definition, v_gate_start + v_update_offset - 1);
  IF strpos(v_definition, 'deal_subscription_required') > 0
     OR strpos(v_definition, 'deal_completion_subscription_required') > 0 THEN
    RAISE EXCEPTION 'Multiple listing subscription checks found';
  END IF;
  EXECUTE v_definition;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_market_request_offer_with_quota(uuid, text, numeric)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.submit_market_request_offer_with_quota(uuid, text, numeric)
  TO authenticated;
REVOKE ALL ON FUNCTION public.enforce_market_offer_quota_before_submit()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.complete_market_property_request(uuid, uuid, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_market_property_request(uuid, uuid, text)
  TO authenticated;

COMMIT;
