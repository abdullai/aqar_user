-- تغيير نوع الحساب في الاتجاهين: ترقية أو تنزيل أو تحويل بين منشآت.
-- يسجّل العملية لصاحب الحساب ولموظفي المنصة، وينقل المدة المتبقية من الاشتراك.

CREATE TABLE IF NOT EXISTS public.account_role_changes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  username text,
  display_name text,
  from_type text NOT NULL,
  to_type text NOT NULL,
  direction text NOT NULL,
  fal_license text,
  unified_number text,
  listing_count integer NOT NULL DEFAULT 0,
  subscription_carried boolean NOT NULL DEFAULT false,
  subscription_ends_at timestamptz,
  credit_halala bigint NOT NULL DEFAULT 0,
  difference_halala bigint NOT NULL DEFAULT 0,
  outcome_accepted boolean NOT NULL DEFAULT false,
  waiver_accepted boolean NOT NULL DEFAULT false,
  terms_accepted boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.account_role_changes
  ADD COLUMN IF NOT EXISTS credit_halala bigint NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS difference_halala bigint NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS outcome_accepted boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS waiver_accepted boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS terms_accepted boolean NOT NULL DEFAULT false;

ALTER TABLE public.account_role_changes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS account_role_changes_select_own ON public.account_role_changes;
CREATE POLICY account_role_changes_select_own
  ON public.account_role_changes
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS account_role_changes_select_staff ON public.account_role_changes;
CREATE POLICY account_role_changes_select_staff
  ON public.account_role_changes
  FOR SELECT
  TO authenticated
  USING (public.is_platform_staff(auth.uid()));

DROP FUNCTION IF EXISTS public.upgrade_my_account_role(text, text, text, date, text, text);

CREATE OR REPLACE FUNCTION public.upgrade_my_account_role(
  p_target text,
  p_fal_license text,
  p_fal_name text DEFAULT NULL,
  p_fal_end date DEFAULT NULL,
  p_unified text DEFAULT NULL,
  p_entity_name text DEFAULT NULL,
  p_accept_outcome boolean DEFAULT false,
  p_accept_waiver boolean DEFAULT false,
  p_accept_terms boolean DEFAULT false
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
  v_from_rank int;
  v_to_rank int;
  v_direction text;
  v_audience text;
  v_sort int;
  v_plan uuid;
  v_sub uuid;
  v_ends timestamptz;
  v_carried boolean := false;
  v_listings integer := 0;
  v_name text;
  v_username text;
  v_staff uuid;
  v_row jsonb;
  v_sub_row jsonb;
  v_old_plan jsonb;
  v_new_plan jsonb;
  v_credit_halala bigint := 0;
  v_diff_halala bigint := 0;
  v_new_ends timestamptz;
  v_period text;
  v_old_price numeric;
  v_new_price numeric;
  v_total numeric;
  v_remain numeric;
  v_period_seconds numeric;
  v_start timestamptz;
  v_self_title text;
  v_self_body text;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;
  IF p_accept_outcome IS NOT TRUE
     OR p_accept_waiver IS NOT TRUE
     OR p_accept_terms IS NOT TRUE THEN
    RAISE EXCEPTION 'consent_required';
  END IF;

  IF v_target = 'individual' THEN
    v_target := 'individual_seller';
  END IF;
  IF v_target NOT IN (
    'individual_seller', 'marketer', 'office', 'institution', 'company'
  ) THEN
    RAISE EXCEPTION 'invalid_target';
  END IF;

  SELECT lower(trim(coalesce(up.account_type, ''))), to_jsonb(up)
    INTO v_current, v_row
  FROM public.users_profiles up
  WHERE up.user_id = uid;
  v_name := coalesce(
    nullif(trim(v_row->>'full_name_ar'), ''),
    nullif(trim(v_row->>'full_name'), ''),
    nullif(trim(v_row->>'office_name'), '')
  );
  v_username := nullif(trim(v_row->>'username'), '');

  IF v_current IS NULL THEN
    RAISE EXCEPTION 'profile_missing';
  END IF;
  IF v_current IN ('agency') THEN
    v_current := 'office';
  END IF;
  IF v_current NOT IN (
    '', 'user', 'individual', 'individual_seller', 'owner_individual',
    'owner', 'seller', 'buyer', 'customer', 'public_user', 'publicuser',
    'marketer', 'office', 'institution', 'company', 'photographer'
  ) THEN
    RAISE EXCEPTION 'change_not_allowed';
  END IF;

  v_from_rank := CASE
    WHEN v_current IN ('marketer') THEN 1
    WHEN v_current IN ('office', 'institution') THEN 2
    WHEN v_current = 'company' THEN 3
    ELSE 0
  END;
  v_to_rank := CASE v_target
    WHEN 'marketer' THEN 1
    WHEN 'office' THEN 2
    WHEN 'institution' THEN 2
    WHEN 'company' THEN 3
    ELSE 0
  END;
  v_direction := CASE
    WHEN v_to_rank > v_from_rank THEN 'upgrade'
    WHEN v_to_rank < v_from_rank THEN 'downgrade'
    ELSE 'lateral'
  END;

  IF v_current IN (
    '', 'user', 'individual', 'individual_seller', 'owner_individual',
    'owner', 'seller', 'buyer', 'customer', 'public_user', 'publicuser', 'photographer'
  ) AND v_target = 'individual_seller' THEN
    RAISE EXCEPTION 'same_role';
  END IF;
  IF v_current = v_target THEN
    RAISE EXCEPTION 'same_role';
  END IF;

  IF v_target IN ('marketer', 'office', 'institution', 'company')
     AND length(v_fal) <> 10 THEN
    RAISE EXCEPTION 'invalid_fal_license';
  END IF;
  IF v_target IN ('office', 'institution', 'company')
     AND length(v_unified) <> 10 THEN
    RAISE EXCEPTION 'invalid_unified_number';
  END IF;

  UPDATE public.users_profiles
  SET
    account_type = v_target,
    license_no = CASE
      WHEN v_target = 'individual_seller' THEN license_no
      ELSE v_fal
    END,
    fal_license_expires_at = CASE
      WHEN v_target = 'individual_seller' THEN fal_license_expires_at
      ELSE coalesce(p_fal_end, fal_license_expires_at)
    END,
    office_name = CASE
      WHEN v_target IN ('office', 'institution', 'company') THEN
        nullif(trim(coalesce(p_entity_name, '')), '')
      WHEN v_target = 'marketer' THEN
        nullif(trim(coalesce(p_fal_name, '')), '')
      ELSE office_name
    END,
    unified_commercial_reg_no = CASE
      WHEN v_target IN ('office', 'institution', 'company') THEN v_unified
      ELSE NULL
    END
  WHERE user_id = uid;

  BEGIN
    UPDATE public.account_profiles
    SET account_type = v_target
    WHERE user_id = uid;
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  v_audience := public.subscription_map_account_audience(v_target);
  v_sort := CASE v_audience
    WHEN 'individual' THEN 1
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

    SELECT to_jsonb(us), us.id, us.ends_at
      INTO v_sub_row, v_sub, v_ends
    FROM public.user_subscriptions us
    WHERE us.user_id = uid
      AND us.organization_id IS NULL
      AND lower(trim(coalesce(us.status, ''))) IN ('active', 'cancelled')
      AND (us.ends_at IS NULL OR us.ends_at > now())
    ORDER BY us.ends_at DESC NULLS FIRST
    LIMIT 1;

    IF v_plan IS NOT NULL THEN
      SELECT to_jsonb(sp) INTO v_new_plan
      FROM public.subscription_plans sp
      WHERE sp.id = v_plan;
    END IF;

    IF v_sub_row IS NOT NULL AND nullif(v_sub_row->>'plan_id', '') IS NOT NULL THEN
      BEGIN
        SELECT to_jsonb(sp) INTO v_old_plan
        FROM public.subscription_plans sp
        WHERE sp.id = (v_sub_row->>'plan_id')::uuid;
      EXCEPTION WHEN OTHERS THEN
        v_old_plan := NULL;
      END;
    END IF;

    v_new_ends := v_ends;
    IF v_sub IS NOT NULL
       AND v_ends IS NOT NULL
       AND v_ends > now()
       AND v_old_plan IS NOT NULL
       AND v_new_plan IS NOT NULL THEN
      BEGIN
        v_period := lower(coalesce(v_sub_row->>'period', 'monthly'));
        IF v_period = 'yearly' THEN
          v_old_price := nullif(v_old_plan->>'price_yearly', '')::numeric;
          v_new_price := nullif(v_new_plan->>'price_yearly', '')::numeric;
          v_period_seconds := 365 * 86400;
        ELSE
          v_old_price := nullif(v_old_plan->>'price_monthly', '')::numeric;
          v_new_price := nullif(v_new_plan->>'price_monthly', '')::numeric;
          v_period_seconds := 30 * 86400;
        END IF;
        v_start := coalesce(
          nullif(v_sub_row->>'starts_at', '')::timestamptz,
          nullif(v_sub_row->>'start_date', '')::timestamptz,
          nullif(v_sub_row->>'created_at', '')::timestamptz,
          v_ends - make_interval(secs => v_period_seconds::double precision)
        );
        v_total := extract(epoch FROM (v_ends - v_start));
        IF v_total IS NULL OR v_total < 1 THEN
          v_total := v_period_seconds;
        END IF;
        v_remain := extract(epoch FROM (v_ends - now()));
        IF v_remain < 0 THEN
          v_remain := 0;
        END IF;
        IF v_remain > v_total THEN
          v_remain := v_total;
        END IF;
        IF v_old_price > 0 AND v_new_price > 0 AND v_remain > 0 THEN
          v_credit_halala := round(v_old_price * 100 * v_remain / v_total);
          v_diff_halala := round(v_new_price * 100 * v_remain / v_total) - v_credit_halala;
          v_new_ends := now() + make_interval(
            secs => (
              (v_credit_halala::numeric / (v_new_price * 100)) * v_period_seconds
            )::double precision
          );
          v_ends := v_new_ends;
        END IF;
      EXCEPTION WHEN OTHERS THEN
        v_new_ends := v_ends;
        v_credit_halala := 0;
        v_diff_halala := 0;
      END;
    END IF;

    IF v_sub IS NOT NULL AND v_plan IS NOT NULL THEN
      UPDATE public.user_subscriptions
      SET
        plan_id = v_plan,
        ends_at = coalesce(v_new_ends, ends_at)
      WHERE id = v_sub
        AND (
          plan_id IS DISTINCT FROM v_plan
          OR ends_at IS DISTINCT FROM coalesce(v_new_ends, ends_at)
        );
      v_carried := true;
    ELSIF v_sub IS NOT NULL THEN
      v_carried := true;
    END IF;
  END IF;

  BEGIN
    SELECT count(*)::int
      INTO v_listings
    FROM public.properties p
    WHERE p.owner_id = uid;
  EXCEPTION WHEN OTHERS THEN
    v_listings := 0;
  END;

  INSERT INTO public.account_role_changes (
    user_id, username, display_name, from_type, to_type, direction,
    fal_license, unified_number, listing_count,
    subscription_carried, subscription_ends_at,
    credit_halala, difference_halala,
    outcome_accepted, waiver_accepted, terms_accepted
  ) VALUES (
    uid, v_username, v_name, v_current, v_target, v_direction,
    nullif(v_fal, ''), nullif(v_unified, ''), v_listings,
    v_carried, v_ends,
    v_credit_halala, v_diff_halala,
    true, true, true
  );

  v_self_title := CASE v_direction
    WHEN 'upgrade' THEN 'مبروك الترقية'
    WHEN 'downgrade' THEN 'تم التنزيل كما طلبت'
    ELSE 'تم تحويل نوع الحساب'
  END;
  v_self_body := CASE v_direction
    WHEN 'upgrade' THEN
      'أصبح حسابك ' || v_target || '. ظهرت التبويبات والباقات المناسبة، ونُقلت القيمة المتبقية بالهللة.'
    WHEN 'downgrade' THEN
      'أصبح حسابك ' || v_target || '. أُغلقت التبويبات التي لا تخصه، ونُقلت القيمة المتبقية بالهللة.'
    ELSE
      'أصبح حسابك ' || v_target || '. التبويبات والباقات تتبع النوع الجديد.'
  END;

  BEGIN
    INSERT INTO public.in_app_notifications (
      user_id, username, type, title, body, data, created_at, is_read
    ) VALUES (
      uid,
      v_username,
      'account_role_change',
      v_self_title,
      v_self_body,
      jsonb_build_object(
        'from_type', v_current,
        'to_type', v_target,
        'direction', v_direction,
        'sound', 'success',
        'audience', 'self',
        'credit_halala', v_credit_halala,
        'difference_halala', v_diff_halala,
        'title_en', CASE v_direction
          WHEN 'upgrade' THEN 'Congratulations on your upgrade'
          WHEN 'downgrade' THEN 'Your downgrade is complete'
          ELSE 'Your account type was switched'
        END,
        'body_en', 'Your account is now ' || v_target || '. Tabs and plans follow the new type, and the unused amount was moved to the halala.'
      ),
      now(),
      false
    );
    FOR v_staff IN
      SELECT s.user_id
      FROM public.platform_staff s
      WHERE coalesce(s.can_support, true)
      LIMIT 10
    LOOP
      INSERT INTO public.in_app_notifications (
        user_id, username, type, title, body, data, created_at, is_read
      ) VALUES (
        v_staff,
        v_username,
        'account_role_change',
        'تغيير نوع حساب',
        coalesce(v_name, v_username, 'مستخدم') || ' : ' || v_current || ' → ' || v_target,
        jsonb_build_object(
          'from_type', v_current,
          'to_type', v_target,
          'direction', v_direction,
          'subject_user_id', uid,
          'title_en', 'Account role change',
          'body_en', coalesce(v_name, v_username, 'User') || ': ' || v_current || ' → ' || v_target
        ),
        now(),
        false
      );
    END LOOP;
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN jsonb_build_object(
    'ok', true,
    'account_type', v_target,
    'from_type', v_current,
    'direction', v_direction,
    'listing_count', v_listings,
    'subscription_carried', v_carried,
    'ends_at', v_ends,
    'credit_halala', v_credit_halala,
    'difference_halala', v_diff_halala
  );
END;
$$;

REVOKE ALL ON FUNCTION public.upgrade_my_account_role(text, text, text, date, text, text, boolean, boolean, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upgrade_my_account_role(text, text, text, date, text, text, boolean, boolean, boolean) TO authenticated;
