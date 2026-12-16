-- تذكرة الدخول والتطبيق تُحفظ في نفس جدول الشكاوى، مع النوع وقناة التواصل.
-- التوقيع القديم يُستبدل حتى لا يبقى مساران لنفس الإرسال.

DROP FUNCTION IF EXISTS public.support_submit_intake_v1(
  boolean, text, text, text, text, text, text, text, text, jsonb
);

CREATE OR REPLACE FUNCTION public.support_submit_intake_v1(
  p_has_account boolean,
  p_account_type text,
  p_identifier text,
  p_name text,
  p_phone text,
  p_email text,
  p_subject text,
  p_body text,
  p_topic_key text,
  p_attachments jsonb DEFAULT '[]'::jsonb,
  p_kind text DEFAULT 'complaint',
  p_channel text DEFAULT ''
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_digits text := regexp_replace(coalesce(p_identifier, ''), '\D', '', 'g');
  v_name text := left(trim(coalesce(p_name, '')), 160);
  v_phone text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_email text := lower(left(trim(coalesce(p_email, '')), 254));
  v_subject text := left(trim(coalesce(p_subject, '')), 180);
  v_body text := left(trim(coalesce(p_body, '')), 5000);
  v_topic text := left(trim(coalesce(p_topic_key, 'other')), 40);
  v_type text := left(trim(coalesce(p_account_type, '')), 40);
  v_kind text := lower(trim(coalesce(p_kind, 'complaint')));
  v_channel text := lower(trim(coalesce(p_channel, '')));
  v_profile public.users_profiles%ROWTYPE;
  v_blob jsonb;
  v_uid uuid;
  v_recent integer;
  v_id uuid;
  v_ref text;
BEGIN
  IF v_kind NOT IN ('complaint', 'suggestion', 'technical') THEN
    v_kind := 'complaint';
  END IF;
  IF v_channel NOT IN ('in_app', 'whatsapp', 'account_ticket', 'guest_ticket') THEN
    v_channel := '';
  END IF;
  IF v_channel = '' THEN
    v_channel := CASE
      WHEN coalesce(p_has_account, false) THEN 'account_ticket'
      ELSE 'guest_ticket'
    END;
  END IF;

  IF length(v_subject) < 2 OR length(v_body) < 10 THEN
    RAISE EXCEPTION 'invalid_support_ticket';
  END IF;

  IF coalesce(p_has_account, false) THEN
    IF length(v_digits) < 8 THEN
      RAISE EXCEPTION 'invalid_support_ticket';
    END IF;
    SELECT * INTO v_profile
    FROM public.users_profiles up
    WHERE regexp_replace(coalesce(up.username, ''), '\D', '', 'g') = v_digits
       OR regexp_replace(coalesce(to_jsonb(up)->>'national_id', ''), '\D', '', 'g') = v_digits
       OR regexp_replace(coalesce(to_jsonb(up)->>'license_no', ''), '\D', '', 'g') = v_digits
       OR regexp_replace(coalesce(to_jsonb(up)->>'unified_commercial_reg_no', ''), '\D', '', 'g') = v_digits
       OR regexp_replace(coalesce(to_jsonb(up)->>'commercial_reg_no', ''), '\D', '', 'g') = v_digits
    ORDER BY up.user_id
    LIMIT 1;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'account_not_found';
    END IF;
    v_uid := v_profile.user_id;
    v_blob := to_jsonb(v_profile);
    v_name := left(coalesce(
      nullif(trim(coalesce(v_blob->>'full_name_ar', '')), ''),
      nullif(trim(coalesce(v_blob->>'full_name', '')), ''),
      nullif(trim(coalesce(v_blob->>'office_name', '')), ''),
      v_name
    ), 160);
    v_phone := regexp_replace(coalesce(v_blob->>'phone', v_phone), '\D', '', 'g');
    v_email := lower(left(coalesce(nullif(v_blob->>'email', ''), v_email), 254));
  ELSE
    v_uid := NULL;
    IF length(v_name) < 2
      OR length(v_phone) < 9
      OR length(v_phone) > 15
      OR position('@' IN v_email) < 2 THEN
      RAISE EXCEPTION 'invalid_support_ticket';
    END IF;
  END IF;

  SELECT count(*)::integer INTO v_recent
  FROM public.regc_user_complaints
  WHERE created_at >= now() - interval '30 minutes'
    AND (
      details->>'guest_email' = v_email
      OR details->>'guest_phone' = v_phone
      OR details->>'lookup_identifier' = v_digits
    );
  IF v_recent >= 3 THEN
    RAISE EXCEPTION 'support_ticket_rate_limit';
  END IF;

  v_ref := public.support_next_public_ref();

  INSERT INTO public.regc_user_complaints (
    user_id, kind, subject, body, status, contact_channel, public_ref, details
  )
  VALUES (
    v_uid,
    v_kind,
    v_subject,
    v_body,
    'open',
    v_channel,
    v_ref,
    jsonb_build_object(
      'source', CASE WHEN auth.uid() IS NULL THEN 'auth_screen' ELSE 'in_app' END,
      'public_ref', v_ref,
      'topic_key', v_topic,
      'ticket_kind', v_kind,
      'account_type', v_type,
      'lookup_identifier', NULLIF(v_digits, ''),
      'guest_name', v_name,
      'guest_phone', v_phone,
      'guest_email', v_email,
      'submitter_name', v_name,
      'submitter_phone', v_phone,
      'requester_name', v_name,
      'requester_phone', v_phone,
      'user_resolution', 'open',
      'created_without_account', NOT coalesce(p_has_account, false),
      'attachments', coalesce(p_attachments, '[]'::jsonb)
    )
  )
  RETURNING id INTO v_id;

  RETURN jsonb_build_object('id', v_id, 'public_ref', v_ref);
END;
$$;

GRANT EXECUTE ON FUNCTION public.support_submit_intake_v1(
  boolean, text, text, text, text, text, text, text, text, jsonb, text, text
) TO anon, authenticated, service_role;
