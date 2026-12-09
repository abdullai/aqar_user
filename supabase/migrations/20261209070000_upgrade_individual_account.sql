-- ترقية المالك الفرد من داخل المنصة: نوع الحساب + نقل المدة المتبقية من اشتراكه.
-- التحقق من رخصة فال والسجل يتم في التطبيق بنفس مسار إنشاء الحساب قبل الاستدعاء.

CREATE OR REPLACE FUNCTION public.upgrade_my_account_role(
  p_target text,
  p_fal_license text,
  p_fal_name text DEFAULT NULL,
  p_fal_end date DEFAULT NULL,
  p_unified text DEFAULT NULL,
  p_entity_name text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  v_current text;
  v_target text := lower(trim(coalesce(p_target, '')));
  v_fal text := regexp_replace(coalesce(p_fal_license, ''), '\D', '', 'g');
  v_unified text := regexp_replace(coalesce(p_unified, ''), '\D', '', 'g');
  v_audience text;
  v_sort int;
  v_plan uuid;
  v_sub uuid;
  v_ends timestamptz;
  v_carried boolean := false;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;

  IF v_target NOT IN ('marketer', 'office', 'institution', 'company') THEN
    RAISE EXCEPTION 'invalid_target';
  END IF;
  IF length(v_fal) <> 10 THEN
    RAISE EXCEPTION 'invalid_fal_license';
  END IF;
  IF v_target <> 'marketer' AND length(v_unified) <> 10 THEN
    RAISE EXCEPTION 'invalid_unified_number';
  END IF;

  SELECT lower(trim(coalesce(account_type, '')))
    INTO v_current
  FROM public.users_profiles
  WHERE user_id = uid;

  IF v_current IS NULL THEN
    RAISE EXCEPTION 'profile_missing';
  END IF;
  IF v_current NOT IN (
    '', 'user', 'individual', 'individual_seller', 'owner_individual',
    'owner', 'seller', 'buyer', 'customer', 'public_user', 'publicuser'
  ) THEN
    RAISE EXCEPTION 'upgrade_not_allowed';
  END IF;

  UPDATE public.users_profiles
  SET
    account_type = v_target,
    license_no = v_fal,
    fal_license_expires_at = p_fal_end,
    office_name = nullif(trim(coalesce(
      CASE WHEN v_target = 'marketer' THEN p_fal_name ELSE p_entity_name END,
      ''
    )), ''),
    unified_commercial_reg_no = CASE
      WHEN v_target = 'marketer' THEN unified_commercial_reg_no
      ELSE v_unified
    END
  WHERE user_id = uid;

  v_audience := public.subscription_map_account_audience(v_target);
  v_sort := CASE v_audience
    WHEN 'marketer' THEN 1
    WHEN 'office' THEN 2
    WHEN 'institution' THEN 2
    WHEN 'company' THEN 3
    ELSE NULL
  END;

  IF v_sort IS NOT NULL THEN
    SELECT sp.id
      INTO v_plan
    FROM public.subscription_plans sp
    WHERE lower(trim(coalesce(sp.user_type, ''))) = v_audience
      AND sp.sort_order = v_sort
    LIMIT 1;

    SELECT us.id, us.ends_at
      INTO v_sub, v_ends
    FROM public.user_subscriptions us
    WHERE us.user_id = uid
      AND us.organization_id IS NULL
      AND lower(trim(coalesce(us.status, ''))) IN ('active', 'cancelled')
      AND (us.ends_at IS NULL OR us.ends_at > now())
    ORDER BY us.ends_at DESC NULLS FIRST
    LIMIT 1;

    IF v_sub IS NOT NULL AND v_plan IS NOT NULL THEN
      UPDATE public.user_subscriptions
      SET plan_id = v_plan
      WHERE id = v_sub
        AND plan_id IS DISTINCT FROM v_plan;
      v_carried := true;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'account_type', v_target,
    'subscription_carried', v_carried,
    'ends_at', v_ends
  );
END;
$$;

REVOKE ALL ON FUNCTION public.upgrade_my_account_role(text, text, text, date, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upgrade_my_account_role(text, text, text, date, text, text) TO authenticated;
