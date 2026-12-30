-- Repairs live functions reported by `supabase db lint` and the deal-completion gate.
BEGIN;

-- p_pairs: old1, new1, old2, new2 ... applied together; a missing anchor aborts.
CREATE FUNCTION pg_temp.patch(p_fn regprocedure, VARIADIC p_pairs text[])
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_def text := pg_get_functiondef(p_fn);
  i int := 1;
BEGIN
  WHILE i < array_length(p_pairs, 1) LOOP
    IF position(p_pairs[i] IN v_def) = 0 THEN
      RAISE EXCEPTION 'patch anchor not found in %: %', p_fn, p_pairs[i];
    END IF;
    v_def := replace(v_def, p_pairs[i], p_pairs[i + 1]);
    i := i + 2;
  END LOOP;
  EXECUTE v_def;
END;
$$;

-- is_admin() clashed with is_admin(uid DEFAULT auth.uid()). Policies follow the rename by OID.
ALTER FUNCTION public.is_admin() RENAME TO is_platform_manager;

CREATE OR REPLACE FUNCTION public.is_platform_manager()
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1 FROM public.platform_staff s
    WHERE s.user_id = auth.uid()
      AND s.is_active
      AND (s.is_owner OR s.can_grant)
  );
END;
$$;

DO $do$
DECLARE
  f record;
BEGIN
  FOR f IN
    SELECT p.oid
    FROM pg_proc p
    WHERE p.pronamespace = 'public'::regnamespace
      AND p.prosrc ~* '\yis_admin\(\s*\)'
  LOOP
    EXECUTE regexp_replace(
      pg_get_functiondef(f.oid),
      '\y(public\.)?is_admin\(\s*\)', 'public.is_platform_manager()', 'gi'
    );
  END LOOP;
END;
$do$;

-- Unused overloads and legacy functions that reference missing columns,
-- or let a caller write fixed personal data / mark itself verified.
DROP FUNCTION public.upsert_my_profile();
DROP FUNCTION public.upsert_my_profile(text,text,text,text,text,text,text,text,text,text,text,text,text,text);
DROP FUNCTION public.upsert_my_profile(text,text,text,text,text,text,text,text,text,text,text,text,text,text,text,text,text,text,text);
DROP FUNCTION public.owner_edit_property(uuid,text,text,text,text,text,text,text,numeric,numeric,text,boolean,integer,integer,integer,boolean,integer,integer,integer,boolean,numeric,jsonb,double precision,double precision,text,text,text,text);
DROP FUNCTION public.owner_decline_listing_offer(uuid,text);
DROP FUNCTION public.complete_property_sale(uuid);
DROP FUNCTION public.reserve_property(uuid);
DROP FUNCTION public.cancel_reservation(uuid);
DROP FUNCTION public.expire_reservations();
DROP FUNCTION public.create_property(text,text,text,text,numeric,numeric,jsonb);
DROP FUNCTION public.contract_mark_signed(uuid);
DROP FUNCTION public.contract_owner_signed(uuid);
DROP FUNCTION public.login_with_national_id(text,text);
DROP FUNCTION public.check_identifier_lock(text);
DROP FUNCTION public.register_failed_login(text);
DROP FUNCTION public.reset_identifier_attempts(text);
DROP FUNCTION public.reconcile_user_session(text,text,text,text);
DROP FUNCTION public.register_single_user_session(text,text,text,text);
DROP FUNCTION public.update_user_from_nafath_callback(uuid,text,jsonb,text);
DROP FUNCTION public.apply_listing_media_link_round3();
DROP FUNCTION public.apply_listing_media_link_round4();

-- Columns the app and the edit/relist functions write; without them the values were dropped.
ALTER TABLE public.properties ADD COLUMN IF NOT EXISTS extra_details jsonb;
ALTER TABLE public.properties ADD COLUMN IF NOT EXISTS waiting_marketers_since timestamptz;

-- The old default 'none' violates users_profiles_verification_status_chk.
ALTER TABLE public.users_profiles ALTER COLUMN verification_status SET DEFAULT 'unverified';

ALTER TABLE public.reservations ADD COLUMN IF NOT EXISTS updated_at timestamptz;
ALTER TABLE public.reservations ALTER COLUMN updated_at SET DEFAULT now();
ALTER TABLE public.reservations DROP CONSTRAINT reservations_status_check;
ALTER TABLE public.reservations ADD CONSTRAINT reservations_status_check
  CHECK (status IN ('pending','accepted','paid','cancelled','expired','completed','relisted'));

-- Separates an owner's decline from automatic owner_rejected transitions.
ALTER TABLE public.listing_offers ADD COLUMN IF NOT EXISTS owner_declined_at timestamptz;

-- Deal completion: the app calls the two-argument form, which had no subscription check.
SELECT pg_temp.patch(
  'public.complete_property_sale(uuid,text)',
  'p_note text)',
  'p_note text DEFAULT NULL::text)'
);
SELECT pg_temp.patch(
  'public.complete_property_sale(uuid,text)',
  'UPDATE public.properties p',
  $new$IF public.deal_completion_subscription_required()
     AND NOT public.deal_completion_bypass_allowance('reservation', rsrv.id::text, rsrv.user_id)
     AND NOT EXISTS (
       SELECT 1 FROM public.user_subscriptions s
       WHERE s.user_id = rsrv.user_id
         AND lower(trim(coalesce(s.status, ''))) = 'active'
         AND (s.ends_at IS NULL OR s.ends_at >= now())
         AND (s.end_date IS NULL OR s.end_date >= current_date)
     ) THEN
    RAISE EXCEPTION 'deal_subscription_required';
  END IF;

  UPDATE public.properties p$new$
);

-- Consume the atomic authorization so submit-with-quota is not charged twice.
SELECT pg_temp.patch(
  'public.enforce_market_offer_quota_before_submit()',
  'IF NOT public.deal_completion_subscription_required() THEN',
  $new$DELETE FROM public.market_request_offer_atomic_authorizations a
  WHERE a.backend_pid = pg_backend_pid()
    AND a.transaction_id = txid_current()
    AND a.user_id = v_uid
    AND a.market_request_id = NEW.market_request_id
  RETURNING true INTO v_atomic_authorized;

  IF NOT public.deal_completion_subscription_required() THEN$new$
);

-- Only triggers may record a free (bypass) completion.
REVOKE ALL ON FUNCTION public.record_deal_completion_bypass_usage(text,text,uuid)
  FROM PUBLIC, anon, authenticated;

SELECT pg_temp.patch(
  'public.list_development_deal_completion_requests()',
  'is_owner boolean;', 'v_is_owner boolean;',
  'INTO is_owner;', 'INTO v_is_owner;',
  '(is_owner OR', '(v_is_owner OR'
);

-- offer_status is an enum: '' and 'declined' are not valid values.
SELECT pg_temp.patch(
  'public.owner_decline_listing_offer(uuid,text,text)',
  'coalesce(off.status, '''')', 'coalesce(off.status::text, '''')',
  'status = ''declined'',', 'status = ''owner_rejected'', owner_declined_at = now(),',
  'o.status = ''declined''', 'o.owner_declined_at IS NOT NULL'
);
SELECT pg_temp.patch('public.owner_nudge_offer_marketer(uuid)', 'v_offer.status, ''''', 'v_offer.status::text, ''''');
SELECT pg_temp.patch('public.marketer_can_send_last_call(uuid)', 'v_offer.status,''''', 'v_offer.status::text,''''');
SELECT pg_temp.patch('public.marketer_send_offer_last_call(uuid)', 'v_offer.status,''''', 'v_offer.status::text,''''');
SELECT pg_temp.patch('public.cron_expire_permit_pending_72h()', 'o.status, ''''', 'o.status::text, ''''');
SELECT pg_temp.patch(
  'public.owner_select_offer(uuid,uuid)',
  'case when id = p_offer_id then ''selected'' else ''rejected'' end',
  '(case when id = p_offer_id then ''selected'' else ''rejected'' end)::public.offer_status'
);

SELECT pg_temp.patch(
  (SELECT oid::regprocedure FROM pg_proc
    WHERE pronamespace = 'public'::regnamespace AND proname = 'owner_edit_property'),
  'nullif(trim(p_type), '''')', 'nullif(trim(p_type), '''')::public.property_type'
);
SELECT pg_temp.patch(
  'public.submit_listing_offer_with_photography(uuid,numeric,text,numeric,text)',
  'DECLARE', '#variable_conflict use_column
DECLARE'
);
SELECT pg_temp.patch(
  'public.request_property_delete(uuid,text)',
  'SELECT public.owner_delete_property_cascade', 'PERFORM public.owner_delete_property_cascade'
);
SELECT pg_temp.patch(
  (SELECT oid::regprocedure FROM pg_proc
    WHERE pronamespace = 'public'::regnamespace AND proname = 'register_listing_payment_event'),
  'INTO prop', ', selected_marketer_id INTO prop'
);
SELECT pg_temp.patch(
  'public.relist_completed_property_as_new(uuid)',
  'address_line, purpose,', 'address_line,',
  ' v_old.purpose,', ''
);
SELECT pg_temp.patch('public._ops_purge_campaign_inbox(uuid)', 'entity_id = p_id', 'false');

-- market_request_offers has no 'expired' status, and re-writing other offers as
-- 'submitted' trips the quota trigger because cron has no authenticated user.
SELECT pg_temp.patch(
  'public.cron_reactivate_parked_deals_after_72h()',
  '       SET status = ''expired''', '       SET status = ''rejected''',
  'IN (''submitted'', ''pending'', '''');', 'IN (''submitted'', ''pending'', '''') AND false;'
);

-- Signup: the previous body wrote columns that do not exist, so every call failed.
-- verification_status is accepted for compatibility but never taken from the client.
CREATE OR REPLACE FUNCTION public.upsert_my_profile(
  p_username text DEFAULT NULL, p_email text DEFAULT NULL, p_phone text DEFAULT NULL,
  p_full_name_ar text DEFAULT NULL, p_first_name_ar text DEFAULT NULL,
  p_second_name_ar text DEFAULT NULL, p_third_name_ar text DEFAULT NULL,
  p_fourth_name_ar text DEFAULT NULL, p_full_name_en text DEFAULT NULL,
  p_first_name_en text DEFAULT NULL, p_second_name_en text DEFAULT NULL,
  p_third_name_en text DEFAULT NULL, p_fourth_name_en text DEFAULT NULL,
  p_locale text DEFAULT 'ar', account_type text DEFAULT 'individual_seller',
  verification_status text DEFAULT 'none', fal_license text DEFAULT NULL,
  fal_start_date date DEFAULT NULL, fal_end_date date DEFAULT NULL,
  office_name text DEFAULT NULL
)
RETURNS public.users_profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_row public.users_profiles;
  v_full text := coalesce(nullif(trim(p_full_name_ar), ''), nullif(trim(p_full_name_en), ''));
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Update first: an INSERT .. ON CONFLICT would check NOT NULL full_name before merging.
  UPDATE public.users_profiles u SET
    email = coalesce(nullif(trim(p_email), ''), u.email),
    phone = coalesce(nullif(trim(p_phone), ''), u.phone),
    username = coalesce(nullif(trim(p_username), ''), u.username),
    account_type = CASE
      WHEN u.account_type IN ('user', 'individual_seller')
        THEN coalesce(nullif(trim(upsert_my_profile.account_type), ''), u.account_type)
      ELSE u.account_type
    END,
    full_name = coalesce(v_full, u.full_name),
    locale = coalesce(nullif(trim(p_locale), ''), u.locale),
    first_name_ar = coalesce(nullif(trim(p_first_name_ar), ''), u.first_name_ar),
    second_name_ar = coalesce(nullif(trim(p_second_name_ar), ''), u.second_name_ar),
    third_name_ar = coalesce(nullif(trim(p_third_name_ar), ''), u.third_name_ar),
    fourth_name_ar = coalesce(nullif(trim(p_fourth_name_ar), ''), u.fourth_name_ar),
    full_name_ar = coalesce(nullif(trim(p_full_name_ar), ''), u.full_name_ar),
    first_name_en = coalesce(nullif(trim(p_first_name_en), ''), u.first_name_en),
    second_name_en = coalesce(nullif(trim(p_second_name_en), ''), u.second_name_en),
    third_name_en = coalesce(nullif(trim(p_third_name_en), ''), u.third_name_en),
    fourth_name_en = coalesce(nullif(trim(p_fourth_name_en), ''), u.fourth_name_en),
    full_name_en = coalesce(nullif(trim(p_full_name_en), ''), u.full_name_en),
    license_no = coalesce(nullif(trim(upsert_my_profile.fal_license), ''), u.license_no),
    fal_license_expires_at = coalesce(upsert_my_profile.fal_end_date, u.fal_license_expires_at),
    office_name = coalesce(nullif(trim(upsert_my_profile.office_name), ''), u.office_name),
    updated_at = now()
  WHERE u.user_id = v_uid
  RETURNING u.* INTO v_row;

  IF NOT FOUND THEN
    INSERT INTO public.users_profiles (
      user_id, email, phone, username, account_type, verification_status,
      full_name, locale, first_name_ar, second_name_ar, third_name_ar,
      fourth_name_ar, full_name_ar, first_name_en, second_name_en,
      third_name_en, fourth_name_en, full_name_en, license_no,
      fal_license_expires_at, office_name, updated_at
    )
    VALUES (
      v_uid, nullif(trim(p_email), ''), nullif(trim(p_phone), ''),
      nullif(trim(p_username), ''),
      coalesce(nullif(trim(upsert_my_profile.account_type), ''), 'individual_seller'),
      'unverified',
      coalesce(v_full, nullif(trim(p_username), ''), ''),
      coalesce(nullif(trim(p_locale), ''), 'ar'),
      nullif(trim(p_first_name_ar), ''), nullif(trim(p_second_name_ar), ''),
      nullif(trim(p_third_name_ar), ''), nullif(trim(p_fourth_name_ar), ''),
      nullif(trim(p_full_name_ar), ''), nullif(trim(p_first_name_en), ''),
      nullif(trim(p_second_name_en), ''), nullif(trim(p_third_name_en), ''),
      nullif(trim(p_fourth_name_en), ''), nullif(trim(p_full_name_en), ''),
      nullif(trim(upsert_my_profile.fal_license), ''),
      upsert_my_profile.fal_end_date,
      nullif(trim(upsert_my_profile.office_name), ''),
      now()
    )
    RETURNING * INTO v_row;
  END IF;

  RETURN v_row;
END;
$$;

COMMIT;
