-- إتاحة فرصة حصرية للمسوّق المختار بعد مهلة 72 ساعة.
-- تُعاد الجولة له وحده: عروض ودعوات بقية المسوّقين تُسحب قبل أن يراها السوق،
-- ويُحفظ معرّفه في payload_json.exclusive_reopen_marketer_id ليُخفيه التطبيق عن الآخرين.

BEGIN;

CREATE OR REPLACE FUNCTION public.owner_grant_exclusive_chance(
  p_request_id uuid,
  p_legal_acknowledged boolean DEFAULT false
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
SET row_security = off
AS $$
DECLARE
  uid uuid := auth.uid();
  req public.listing_requests%ROWTYPE;
  result jsonb;
  v_mid uuid;
  v_round int;
  v_has_pending boolean := false;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  IF p_legal_acknowledged IS NOT TRUE THEN
    RAISE EXCEPTION 'owner_legal_ack_required';
  END IF;

  SELECT * INTO req FROM public.listing_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'request_not_found'; END IF;
  IF req.owner_id IS DISTINCT FROM uid THEN RAISE EXCEPTION 'not_request_owner'; END IF;

  v_mid := coalesce(req.selected_marketer_id, req.prev_selected_marketer_id);
  IF v_mid IS NULL THEN
    RAISE EXCEPTION 'exclusive_marketer_required';
  END IF;

  -- allow_same يبقى true حتى لا يُستبعد المسوّق المختار داخل إعادة السوق.
  -- الاستثناء عن الباقين يُكتب في نفس المعاملة بعد معرفة رقم الجولة الجديدة.
  result := public.owner_return_request_to_market_with_ack(
    p_request_id, true, true
  );

  SELECT marketing_round INTO v_round
  FROM public.listing_requests WHERE id = p_request_id;

  IF v_round IS NULL THEN
    RAISE EXCEPTION 'exclusive_round_missing';
  END IF;

  INSERT INTO public.listing_request_marketer_exclusions (
    listing_request_id, marketer_id, round_no, reason, can_retry
  )
  SELECT DISTINCT p_request_id, src.marketer_id, v_round, 'exclusive_reopen_other', false
  FROM (
    SELECT o.marketer_id
    FROM public.listing_offers o
    WHERE o.request_id = p_request_id
      AND o.marketer_id IS NOT NULL
      AND o.marketer_id IS DISTINCT FROM v_mid
    UNION
    SELECT inv.marketer_id
    FROM public.listing_request_invites inv
    WHERE inv.request_id = p_request_id
      AND inv.marketer_id IS NOT NULL
      AND inv.marketer_id IS DISTINCT FROM v_mid
  ) src
  ON CONFLICT (listing_request_id, marketer_id, round_no) DO NOTHING;

  UPDATE public.listing_offers o
     SET status = 'withdrawn',
         lost_at = coalesce(o.lost_at, now()),
         lost_reason = 'exclusive_reopen_other',
         updated_at = now()
   WHERE o.request_id = p_request_id
     AND o.marketer_id IS DISTINCT FROM v_mid
     AND o.round_no = v_round
     AND lower(o.status::text) IN ('submitted', 'pending', 'expired', 'withdrawn');

  -- دعوات بقية المسوّقين تبقى في الجدول، ويخفيها التطبيق عبر
  -- payload_json.exclusive_reopen_marketer_id لأن enum الدعوة لا يضمن withdrawn.

  SELECT EXISTS (
    SELECT 1
    FROM public.listing_offers lo
    WHERE lo.request_id = p_request_id
      AND lo.marketer_id = v_mid
      AND lo.round_no = v_round
      AND lower(lo.status::text) IN ('submitted', 'pending')
  ) INTO v_has_pending;

  UPDATE public.listing_requests
  SET status = CASE
        WHEN v_has_pending THEN 'offers_received'
        ELSE 'waiting_marketers'
      END,
      allow_previous_marketers_retry = true,
      payload_json = coalesce(payload_json, '{}'::jsonb)
        || jsonb_build_object(
          'exclusive_reopen_marketer_id', v_mid,
          'returned_exclusive', true
        ),
      updated_at = now()
  WHERE id = p_request_id;

  RETURN coalesce(result, jsonb_build_object('ok', true))
    || jsonb_build_object(
      'ok', true,
      'exclusive_marketer_id', v_mid,
      'round_no', v_round,
      'has_pending_offers', v_has_pending
    );
END;
$$;

REVOKE ALL ON FUNCTION public.owner_grant_exclusive_chance(uuid, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.owner_grant_exclusive_chance(uuid, boolean) TO authenticated;

COMMIT;
