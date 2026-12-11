-- إمهال 24 ساعة من وقت الخادم أثناء انتظار التصريح.
-- يعيد المرحلة إلى «بانتظار التصريح» إن كانت قد سقطت في 72 ساعة،
-- ويمدّ permit_deadline_at من now() مباشرة.

BEGIN;

CREATE OR REPLACE FUNCTION public.owner_grant_permit_grace_24h(
  p_request_id uuid
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
SET row_security = off
AS $$
DECLARE
  uid uuid := auth.uid();
  req public.listing_requests%ROWTYPE;
  v_until timestamptz := now() + interval '24 hours';
  v_stage text;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'auth_required';
  END IF;

  SELECT * INTO req
  FROM public.listing_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'request_not_found';
  END IF;
  IF req.owner_id IS DISTINCT FROM uid THEN
    RAISE EXCEPTION 'not_request_owner';
  END IF;
  IF req.selected_marketer_id IS NULL THEN
    RAISE EXCEPTION 'marketer_required';
  END IF;

  v_stage := lower(trim(coalesce(req.workflow_stage, '')));
  IF v_stage IN ('published', 'reserved', 'live', 'archived') THEN
    RAISE EXCEPTION 'already_published';
  END IF;

  UPDATE public.listing_requests
     SET permit_deadline_at = v_until,
         workflow_stage = CASE
           WHEN v_stage IN (
             'inactive_72h', 'inactive72h', 'owner_action_required'
           ) THEN 'permit_pending'
           ELSE workflow_stage
         END,
         status = CASE
           WHEN lower(trim(coalesce(status, ''))) IN (
             'inactive_72h', 'inactive72h', 'owner_action_required'
           ) THEN 'permit_pending'
           ELSE status
         END,
         inactive_72h_at = NULL,
         owner_action_required_at = NULL,
         payload_json = coalesce(payload_json, '{}'::jsonb) || jsonb_build_object(
           'permit_grace_granted_at', now(),
           'permit_grace_until', v_until,
           'permit_grace_hours', 24
         ),
         updated_at = now()
   WHERE id = p_request_id;

  RETURN jsonb_build_object(
    'ok', true,
    'permit_deadline_at', v_until,
    'granted_at', now(),
    'selected_marketer_id', req.selected_marketer_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.owner_grant_permit_grace_24h(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_grant_permit_grace_24h(uuid) TO authenticated;

COMMIT;
