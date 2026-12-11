-- تنبيه العرض: أول ظهور بعد 24 ساعة أو بعد انقضاء المهلة، وتنبيه المالك للمسوق.

CREATE OR REPLACE FUNCTION public.marketer_can_send_last_call(
  p_offer_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_offer record;
  v_req record;
  v_next_at timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'allow', false, 'reason', 'auth_required');
  END IF;

  SELECT * INTO v_offer FROM public.listing_offers WHERE id = p_offer_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'allow', false, 'reason', 'offer_not_found');
  END IF;

  IF v_offer.marketer_id IS DISTINCT FROM v_uid THEN
    RETURN jsonb_build_object('ok', false, 'allow', false, 'reason', 'not_owner');
  END IF;

  IF lower(coalesce(v_offer.status,'')) NOT IN ('submitted','pending') THEN
    RETURN jsonb_build_object('ok', false, 'allow', false, 'reason', 'offer_not_active');
  END IF;

  SELECT * INTO v_req FROM public.listing_requests WHERE id = v_offer.request_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'allow', false, 'reason', 'request_not_found');
  END IF;

  IF v_req.selected_marketer_id IS NOT NULL
     AND v_req.selected_marketer_id IS DISTINCT FROM v_uid THEN
    RETURN jsonb_build_object('ok', true, 'allow', false, 'reason', 'owner_selected_other');
  END IF;

  IF v_offer.expires_at IS NOT NULL AND now() >= v_offer.expires_at THEN
    RETURN jsonb_build_object(
      'ok', true,
      'allow', true,
      'last_call_count', coalesce(v_offer.last_call_count, 0)
    );
  END IF;

  v_next_at := coalesce(v_offer.last_call_at, v_offer.created_at) + interval '24 hours';

  IF now() < v_next_at THEN
    RETURN jsonb_build_object(
      'ok', true,
      'allow', false,
      'reason', 'before_first_window',
      'next_at', v_next_at,
      'last_call_count', coalesce(v_offer.last_call_count, 0)
    );
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'allow', true,
    'last_call_count', coalesce(v_offer.last_call_count, 0)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.marketer_send_offer_last_call(
  p_offer_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_offer record;
  v_req record;
  v_min_gap interval := interval '24 hours';
  v_window_open boolean := false;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'auth_required';
  END IF;

  SELECT * INTO v_offer
  FROM public.listing_offers
  WHERE id = p_offer_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'offer_not_found';
  END IF;

  IF v_offer.marketer_id IS DISTINCT FROM v_uid THEN
    RAISE EXCEPTION 'not_offer_owner';
  END IF;

  IF lower(coalesce(v_offer.status,'')) NOT IN ('submitted','pending') THEN
    RAISE EXCEPTION 'offer_not_active';
  END IF;

  SELECT * INTO v_req
  FROM public.listing_requests
  WHERE id = v_offer.request_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'request_not_found';
  END IF;

  IF v_req.selected_marketer_id IS NOT NULL
     AND v_req.selected_marketer_id IS DISTINCT FROM v_uid THEN
    RAISE EXCEPTION 'owner_selected_other_marketer';
  END IF;

  v_window_open := v_offer.expires_at IS NOT NULL AND now() >= v_offer.expires_at;

  IF NOT v_window_open
     AND v_offer.last_call_at IS NOT NULL
     AND (now() - v_offer.last_call_at) < v_min_gap THEN
    RAISE EXCEPTION 'last_call_cooldown';
  END IF;

  IF NOT v_window_open
     AND v_offer.last_call_at IS NULL
     AND now() < (v_offer.created_at + v_min_gap) THEN
    RAISE EXCEPTION 'before_first_window';
  END IF;

  UPDATE public.listing_offers
     SET expires_at = now() + interval '24 hours',
         last_call_count = coalesce(last_call_count, 0) + 1,
         last_call_at = now(),
         updated_at = now()
   WHERE id = p_offer_id;

  PERFORM public.workflow_create_notification(
    v_req.owner_id,
    'marketing.offer.last_call',
    'تنبيه آخر بعرض بانتظارك',
    'لديك عرض من مسوّق ما زال بانتظار ردك.',
    'listing_request',
    v_req.id,
    jsonb_build_object(
      'offer_id', p_offer_id,
      'marketer_id', v_uid,
      'sound', 'last_call',
      'priority', 'high'
    )
  );

  RETURN jsonb_build_object(
    'ok', true,
    'offer_id', p_offer_id,
    'expires_at', now() + interval '24 hours',
    'last_call_count', coalesce(v_offer.last_call_count, 0) + 1
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.owner_nudge_offer_marketer(
  p_offer_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_offer record;
  v_req record;
  v_due boolean := false;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'auth_required';
  END IF;

  SELECT * INTO v_offer FROM public.listing_offers WHERE id = p_offer_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'offer_not_found';
  END IF;

  IF lower(coalesce(v_offer.status, '')) NOT IN ('submitted', 'pending') THEN
    RAISE EXCEPTION 'offer_not_active';
  END IF;

  SELECT * INTO v_req FROM public.listing_requests WHERE id = v_offer.request_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'request_not_found';
  END IF;

  IF v_req.owner_id IS DISTINCT FROM v_uid THEN
    RAISE EXCEPTION 'not_request_owner';
  END IF;

  v_due := now() >= (v_offer.created_at + interval '24 hours')
    OR (v_offer.expires_at IS NOT NULL AND now() >= v_offer.expires_at)
    OR (v_req.permit_deadline_at IS NOT NULL AND now() >= v_req.permit_deadline_at);

  IF NOT v_due THEN
    RAISE EXCEPTION 'nudge_too_early';
  END IF;

  PERFORM public.workflow_create_notification(
    v_offer.marketer_id,
    'marketing.offer.owner_nudge',
    'تنبيه من المالك',
    'المالك يذكرك بأن عرضك ما زال قيد المراجعة.',
    'listing_request',
    v_req.id,
    jsonb_build_object(
      'offer_id', p_offer_id,
      'owner_id', v_uid,
      'sound', 'last_call'
    )
  );

  RETURN jsonb_build_object('ok', true, 'offer_id', p_offer_id);
END;
$$;

REVOKE ALL ON FUNCTION public.owner_nudge_offer_marketer(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.owner_nudge_offer_marketer(uuid)
  TO authenticated, service_role;
