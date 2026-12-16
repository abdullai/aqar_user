-- رقم طلب يمكن للمستخدم مشاركته مع إدارة المنشأة.

ALTER TABLE public.account_change_requests
  ADD COLUMN IF NOT EXISTS public_ref text;

CREATE UNIQUE INDEX IF NOT EXISTS account_change_requests_public_ref_uidx
  ON public.account_change_requests (public_ref)
  WHERE public_ref IS NOT NULL;

CREATE OR REPLACE FUNCTION public.submit_account_change_request(
  p_requested_type text,
  p_current_org_unit_id uuid DEFAULT NULL,
  p_requested_organization_code text DEFAULT NULL,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  cur_type text;
  v_id uuid;
  v_ref text;
  v_try integer := 0;
  v_type text := nullif(trim(coalesce(p_requested_type, '')), '');
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authed');
  END IF;
  IF v_type IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'type_required');
  END IF;

  SELECT coalesce(account_type::text, 'user') INTO cur_type
  FROM public.users_profiles WHERE user_id = v_uid LIMIT 1;

  LOOP
    v_try := v_try + 1;
    v_ref := lpad(((floor(random() * 9000000000) + 1000000000)::bigint)::text, 10, '0');
    EXIT WHEN NOT EXISTS (
      SELECT 1 FROM public.account_change_requests WHERE public_ref = v_ref
    );
    IF v_try >= 20 THEN
      RAISE EXCEPTION 'public_ref_exhausted';
    END IF;
  END LOOP;

  INSERT INTO public.account_change_requests (
    user_id, current_type, requested_type, current_org_unit_id,
    requested_organization_code, reason, status, public_ref
  ) VALUES (
    v_uid,
    coalesce(cur_type, 'user'),
    v_type,
    p_current_org_unit_id,
    nullif(trim(coalesce(p_requested_organization_code, '')), ''),
    nullif(trim(coalesce(p_reason, '')), ''),
    'pending',
    v_ref
  )
  RETURNING id INTO v_id;

  RETURN jsonb_build_object('ok', true, 'id', v_id, 'public_ref', v_ref);
END;
$$;
