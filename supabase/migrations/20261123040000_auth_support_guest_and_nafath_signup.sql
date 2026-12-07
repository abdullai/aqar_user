BEGIN;

-- Allow unauthenticated support tickets while preserving authenticated tickets.
ALTER TABLE public.regc_user_complaints
  ALTER COLUMN user_id DROP NOT NULL;

CREATE OR REPLACE FUNCTION public.support_submit_guest_ticket_v1(
  p_name text,
  p_phone text,
  p_email text,
  p_subject text,
  p_body text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_name text := left(trim(coalesce(p_name, '')), 120);
  v_phone text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_email text := lower(left(trim(coalesce(p_email, '')), 254));
  v_subject text := left(trim(coalesce(p_subject, '')), 180);
  v_body text := left(trim(coalesce(p_body, '')), 5000);
  v_recent integer;
  v_id uuid;
BEGIN
  IF length(v_name) < 2
    OR length(v_phone) < 9
    OR length(v_phone) > 15
    OR position('@' IN v_email) < 2
    OR length(v_subject) < 3
    OR length(v_body) < 10 THEN
    RAISE EXCEPTION 'invalid_support_ticket';
  END IF;

  SELECT count(*)::integer
  INTO v_recent
  FROM public.regc_user_complaints
  WHERE created_at >= now() - interval '30 minutes'
    AND (
      details->>'guest_email' = v_email
      OR details->>'guest_phone' = v_phone
    );

  IF v_recent >= 3 THEN
    RAISE EXCEPTION 'support_ticket_rate_limit';
  END IF;

  INSERT INTO public.regc_user_complaints (
    user_id,
    kind,
    subject,
    body,
    status,
    contact_channel,
    details
  )
  VALUES (
    NULL,
    'technical',
    v_subject,
    v_body,
    'open',
    'guest_ticket',
    jsonb_build_object(
      'source', 'auth_screen',
      'guest_name', v_name,
      'guest_phone', v_phone,
      'guest_email', v_email,
      'user_resolution', 'open',
      'created_without_account', true
    )
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.support_submit_guest_ticket_v1(
  text, text, text, text, text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.support_submit_guest_ticket_v1(
  text, text, text, text, text
) TO anon, authenticated, service_role;

-- Trust only a completed, recent Nafath registration transaction supplied by
-- the sign-up flow. The request is claimed once and can only match the same ID.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  meta jsonb := coalesce(NEW.raw_user_meta_data, '{}'::jsonb);
  un text := nullif(trim(both from coalesce(meta->>'username', '')), '');
  ph text := nullif(trim(both from coalesce(meta->>'phone', '')), '');
  em text := nullif(trim(both from coalesce(NEW.email, '')), '');
  fn text := nullif(trim(both from coalesce(meta->>'full_name', '')), '');
  atype text := coalesce(
    nullif(trim(both from coalesce(meta->>'account_type', '')), ''),
    'individual_seller'
  );
  request_text text := nullif(
    trim(both from coalesce(meta->>'nafath_request_id', '')),
    ''
  );
  request_id uuid;
  nafath_verified boolean := false;
BEGIN
  IF EXISTS (SELECT 1 FROM public.users_profiles WHERE user_id = NEW.id) THEN
    RETURN NEW;
  END IF;

  IF un IS NOT NULL THEN
    un := nullif(regexp_replace(un, '\D', '', 'g'), '');
  END IF;

  IF request_text ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    request_id := request_text::uuid;
    SELECT EXISTS (
      SELECT 1
      FROM public.nafath_logins n
      WHERE n.id = request_id
        AND n.status = 'COMPLETED'
        AND n.flow = 'register'
        AND n.national_id = un
        AND n.auth_user_id IS NULL
        AND n.completed_at >= now() - interval '15 minutes'
    )
    INTO nafath_verified;
  END IF;

  BEGIN
    INSERT INTO public.users_profiles (
      user_id,
      username,
      phone,
      email,
      account_type,
      verification_status,
      full_name,
      national_id,
      nafath_verified_at,
      auth_method
    )
    VALUES (
      NEW.id,
      un,
      ph,
      nullif(em, ''),
      atype,
      CASE WHEN nafath_verified THEN 'verified' ELSE 'none' END,
      fn,
      un,
      CASE WHEN nafath_verified THEN now() ELSE NULL END,
      CASE WHEN nafath_verified THEN 'nafath' ELSE 'traditional' END
    );
  EXCEPTION
    WHEN unique_violation THEN
      NULL;
  END;

  IF nafath_verified THEN
    UPDATE public.nafath_logins
    SET auth_user_id = NEW.id,
        updated_at = now()
    WHERE id = request_id
      AND status = 'COMPLETED'
      AND flow = 'register'
      AND national_id = un
      AND auth_user_id IS NULL;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.handle_new_user()
  TO supabase_auth_admin, service_role;

COMMIT;
