-- عقد إدارة الجلسات: القراءة وقطع الجلسة للمشرف فقط.
-- التنفيذ بصلاحية الدالة على الخادم. التطبيق لا يحمل مفتاح الخدمة.
-- المستخدم العادي يبقى على سياساته: يقرأ سجله ويقطع جلسته عبر الدالة الخاصة به.

CREATE OR REPLACE FUNCTION public.admin_list_login_audit(
  p_user_id uuid,
  p_limit integer DEFAULT 40
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_limit integer;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_platform_staff(auth.uid()) THEN
    RAISE EXCEPTION 'staff_only' USING ERRCODE = '42501';
  END IF;
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'user_required' USING ERRCODE = '22023';
  END IF;

  v_limit := least(greatest(coalesce(p_limit, 40), 1), 100);

  RETURN coalesce(
    (
      SELECT jsonb_agg(to_jsonb(s) ORDER BY s.created_at DESC)
      FROM (
        SELECT
          id,
          user_id,
          event,
          platform,
          device_model,
          app_version,
          created_at
        FROM public.user_login_audit
        WHERE user_id = p_user_id
        ORDER BY created_at DESC
        LIMIT v_limit
      ) s
    ),
    '[]'::jsonb
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_force_logout_user(p_user_id uuid)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_epoch bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_platform_staff(auth.uid()) THEN
    RAISE EXCEPTION 'staff_only' USING ERRCODE = '42501';
  END IF;
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'user_required' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.user_session_state (user_id, session_epoch)
  VALUES (p_user_id, 1)
  ON CONFLICT (user_id) DO UPDATE
  SET session_epoch = public.user_session_state.session_epoch + 1,
      updated_at = timezone('utc', now())
  RETURNING session_epoch INTO v_epoch;

  INSERT INTO public.user_login_audit (user_id, event, platform)
  VALUES (p_user_id, 'admin_force_logout', 'staff');

  RETURN v_epoch;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_login_audit(uuid, integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_force_logout_user(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_list_login_audit(uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_force_logout_user(uuid) TO authenticated;
