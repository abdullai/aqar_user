-- إتاحة فرصة حصرية للمسوّق المختار بعد مهلة 72 ساعة:
-- يُعاد الطلب للسوق، تُمسح خطوات التتبع، ويُستثنى باقي مقدّمي العروض في الجولة الجديدة.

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
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  IF p_legal_acknowledged IS NOT TRUE THEN
    RAISE EXCEPTION 'owner_legal_ack_required';
  END IF;

  SELECT * INTO req FROM public.listing_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'request_not_found'; END IF;
  IF req.owner_id IS DISTINCT FROM uid THEN RAISE EXCEPTION 'not_request_owner'; END IF;

  v_mid := coalesce(req.selected_marketer_id, req.prev_selected_marketer_id);
  result := public.owner_return_request_to_market_with_ack(
    p_request_id, true, true
  );

  SELECT marketing_round INTO v_round
  FROM public.listing_requests WHERE id = p_request_id;

  IF v_mid IS NOT NULL AND v_round IS NOT NULL THEN
    INSERT INTO public.listing_request_marketer_exclusions (
      listing_request_id, marketer_id, round_no, reason, can_retry
    )
    SELECT p_request_id, o.marketer_id, v_round, 'exclusive_reopen_other', false
    FROM public.listing_offers o
    WHERE o.request_id = p_request_id
      AND o.marketer_id IS DISTINCT FROM v_mid
    ON CONFLICT (listing_request_id, marketer_id, round_no) DO NOTHING;
  END IF;

  UPDATE public.listing_requests
  SET payload_json = coalesce(payload_json, '{}'::jsonb)
    || jsonb_build_object(
      'exclusive_reopen_marketer_id', v_mid,
      'returned_exclusive', true
    )
  WHERE id = p_request_id;

  RETURN coalesce(result, jsonb_build_object('ok', true))
    || jsonb_build_object('exclusive_marketer_id', v_mid);
END;
$$;

REVOKE ALL ON FUNCTION public.owner_grant_exclusive_chance(uuid, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.owner_grant_exclusive_chance(uuid, boolean) TO authenticated;

COMMIT;
