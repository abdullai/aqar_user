-- تذكرة موحّدة: رقم عام من 10 أرقام، ربطها بالحساب، ومتابعة وتصعيد بعد 72 ساعة.

ALTER TABLE public.regc_user_complaints
  ADD COLUMN IF NOT EXISTS public_ref text;

CREATE UNIQUE INDEX IF NOT EXISTS regc_user_complaints_public_ref_uidx
  ON public.regc_user_complaints (public_ref)
  WHERE public_ref IS NOT NULL;

CREATE OR REPLACE FUNCTION public.support_next_public_ref()
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
  v_ref text;
  v_try integer := 0;
BEGIN
  LOOP
    v_try := v_try + 1;
    v_ref := lpad(((floor(random() * 9000000000) + 1000000000)::bigint)::text, 10, '0');
    EXIT WHEN NOT EXISTS (
      SELECT 1 FROM public.regc_user_complaints WHERE public_ref = v_ref
    );
    IF v_try >= 30 THEN
      RAISE EXCEPTION 'public_ref_exhausted';
    END IF;
  END LOOP;
  RETURN v_ref;
END;
$$;

CREATE OR REPLACE FUNCTION public.support_mask_phone(p_phone text)
RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN length(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g')) < 4 THEN ''
    ELSE repeat('•', greatest(length(regexp_replace(p_phone, '\D', '', 'g')) - 4, 0))
      || right(regexp_replace(p_phone, '\D', '', 'g'), 4)
  END;
$$;

CREATE OR REPLACE FUNCTION public.support_mask_email(p_email text)
RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN position('@' IN coalesce(p_email, '')) < 2 THEN ''
    ELSE left(p_email, 1) || '•••@' || split_part(p_email, '@', 2)
  END;
$$;

CREATE OR REPLACE FUNCTION public.support_preview_account_v1(
  p_account_type text,
  p_identifier text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_digits text := regexp_replace(coalesce(p_identifier, ''), '\D', '', 'g');
  v_row public.users_profiles%ROWTYPE;
  v_blob jsonb;
BEGIN
  IF length(v_digits) < 8 THEN
    RETURN jsonb_build_object('found', false);
  END IF;

  SELECT * INTO v_row
  FROM public.users_profiles up
  WHERE regexp_replace(coalesce(up.username, ''), '\D', '', 'g') = v_digits
     OR regexp_replace(coalesce(to_jsonb(up)->>'national_id', ''), '\D', '', 'g') = v_digits
     OR regexp_replace(coalesce(to_jsonb(up)->>'license_no', ''), '\D', '', 'g') = v_digits
     OR regexp_replace(coalesce(to_jsonb(up)->>'unified_commercial_reg_no', ''), '\D', '', 'g') = v_digits
     OR regexp_replace(coalesce(to_jsonb(up)->>'commercial_reg_no', ''), '\D', '', 'g') = v_digits
  ORDER BY up.user_id
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('found', false);
  END IF;

  v_blob := to_jsonb(v_row);
  RETURN jsonb_build_object(
    'found', true,
    'masked_phone', public.support_mask_phone(coalesce(v_blob->>'phone', '')),
    'masked_email', public.support_mask_email(coalesce(v_blob->>'email', '')),
    'name', left(coalesce(
      nullif(v_blob->>'full_name_ar', ''),
      nullif(v_blob->>'full_name', ''),
      nullif(v_blob->>'office_name', ''),
      ''
    ), 120)
  );
END;
$$;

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
  p_attachments jsonb DEFAULT '[]'::jsonb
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
  v_profile public.users_profiles%ROWTYPE;
  v_blob jsonb;
  v_uid uuid;
  v_recent integer;
  v_id uuid;
  v_ref text;
BEGIN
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
    'technical',
    v_subject,
    v_body,
    'open',
    CASE WHEN coalesce(p_has_account, false) THEN 'account_ticket' ELSE 'guest_ticket' END,
    v_ref,
    jsonb_build_object(
      'source', CASE WHEN auth.uid() IS NULL THEN 'auth_screen' ELSE 'in_app' END,
      'public_ref', v_ref,
      'topic_key', v_topic,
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

CREATE OR REPLACE FUNCTION public.support_track_tickets_v1(p_query text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_q text := trim(coalesce(p_query, ''));
  v_digits text := regexp_replace(v_q, '\D', '', 'g');
  v_out jsonb;
BEGIN
  IF length(v_digits) < 8 AND length(v_q) < 8 THEN
    RAISE EXCEPTION 'invalid_ticket_query';
  END IF;

  SELECT coalesce(jsonb_agg(item ORDER BY item->>'created_at' DESC), '[]'::jsonb)
  INTO v_out
  FROM (
    SELECT jsonb_build_object(
      'public_ref', c.public_ref,
      'subject', c.subject,
      'body', c.body,
      'status', c.status,
      'created_at', c.created_at,
      'user_resolution', coalesce(c.details->>'user_resolution', 'open'),
      'received', (
        c.details ? 'received_at'
        OR nullif(c.details->>'received_by_name', '') IS NOT NULL
        OR nullif(c.details->>'admin_reply', '') IS NOT NULL
        OR c.status IN ('in_progress', 'awaiting_user', 'resolved', 'closed', 'escalated')
      ),
      'escalated', c.status = 'escalated' OR coalesce(c.details->>'user_resolution', '') = 'escalated',
      'resolved', c.status IN ('resolved', 'closed'),
      'unresolved_next_at', c.details->>'unresolved_next_at',
      'admin_reply', nullif(c.details->>'admin_reply', '')
    ) AS item
    FROM public.regc_user_complaints c
    WHERE c.public_ref IS NOT NULL
      AND (
        c.public_ref = v_digits
        OR (
          length(v_digits) >= 8
          AND c.details->>'lookup_identifier' = v_digits
        )
      )
    ORDER BY c.created_at DESC
    LIMIT 20
  ) s;

  RETURN v_out;
END;
$$;

CREATE OR REPLACE FUNCTION public.support_public_ticket_action_v1(
  p_public_ref text,
  p_action text,
  p_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_ref text := regexp_replace(coalesce(p_public_ref, ''), '\D', '', 'g');
  v_action text := lower(trim(coalesce(p_action, '')));
  v_note text := left(trim(coalesce(p_note, '')), 4000);
  v_row public.regc_user_complaints%ROWTYPE;
  v_details jsonb;
  v_received boolean;
  v_next timestamptz;
BEGIN
  SELECT * INTO v_row
  FROM public.regc_user_complaints
  WHERE public_ref = v_ref
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'complaint_not_found';
  END IF;

  v_details := coalesce(v_row.details, '{}'::jsonb);
  v_received := v_details ? 'received_at'
    OR nullif(v_details->>'received_by_name', '') IS NOT NULL
    OR nullif(v_details->>'admin_reply', '') IS NOT NULL
    OR v_row.status IN ('in_progress', 'awaiting_user', 'resolved', 'closed', 'escalated');

  IF v_action = 'escalate' THEN
    IF v_row.status IN ('resolved', 'closed', 'escalated') OR v_received THEN
      RAISE EXCEPTION 'escalate_not_allowed';
    END IF;
    IF v_row.created_at IS NULL OR now() < v_row.created_at + interval '72 hours' THEN
      RAISE EXCEPTION 'sla_not_elapsed';
    END IF;
    v_details := v_details || jsonb_build_object(
      'user_resolution', 'escalated',
      'escalated_at', to_jsonb(now())
    );
    UPDATE public.regc_user_complaints
    SET status = 'escalated', details = v_details
    WHERE id = v_row.id;
    INSERT INTO public.regc_complaint_escalations (complaint_id, escalated_to, notes)
    VALUES (v_row.id, 'platform_admin', 'Escalated from ticket follow-up after 72 hours');
    RETURN;
  END IF;

  IF v_action = 'unresolved' THEN
    IF length(v_note) < 10 THEN
      RAISE EXCEPTION 'note_required';
    END IF;
    IF NOT (
      v_row.status IN ('resolved', 'closed', 'awaiting_user')
      OR nullif(v_details->>'admin_reply', '') IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'staff_reply_required';
    END IF;
    IF nullif(v_details->>'unresolved_next_at', '') IS NOT NULL
      AND now() < (v_details->>'unresolved_next_at')::timestamptz THEN
      RAISE EXCEPTION 'unresolved_cooling_down';
    END IF;
    v_next := now() + interval '72 hours';
    v_details := v_details || jsonb_build_object(
      'user_resolution', 'unresolved',
      'reopened_at', to_jsonb(now()),
      'unresolved_next_at', to_jsonb(v_next),
      'reopen_note', v_note
    );
    v_details := jsonb_set(
      v_details,
      '{chat_thread}',
      coalesce(v_details->'chat_thread', '[]'::jsonb) || jsonb_build_array(
        jsonb_build_object('role', 'user', 'text', v_note, 'at', to_jsonb(now()), 'kind', 'reopen')
      )
    );
    UPDATE public.regc_user_complaints
    SET status = 'open',
        body = left(v_row.body || E'\n\n—\n' || v_note, 8000),
        details = v_details
    WHERE id = v_row.id;
    RETURN;
  END IF;

  RAISE EXCEPTION 'invalid_action';
END;
$$;

CREATE OR REPLACE FUNCTION public.support_claim_my_tickets_v1()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_profile public.users_profiles%ROWTYPE;
  v_blob jsonb;
  v_keys text[];
  v_count integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RETURN 0;
  END IF;
  SELECT * INTO v_profile FROM public.users_profiles WHERE user_id = v_uid;
  IF NOT FOUND THEN
    RETURN 0;
  END IF;
  v_blob := to_jsonb(v_profile);
  v_keys := ARRAY(
    SELECT DISTINCT d
    FROM unnest(ARRAY[
      regexp_replace(coalesce(v_blob->>'username', ''), '\D', '', 'g'),
      regexp_replace(coalesce(v_blob->>'national_id', ''), '\D', '', 'g'),
      regexp_replace(coalesce(v_blob->>'license_no', ''), '\D', '', 'g'),
      regexp_replace(coalesce(v_blob->>'unified_commercial_reg_no', ''), '\D', '', 'g'),
      regexp_replace(coalesce(v_blob->>'commercial_reg_no', ''), '\D', '', 'g')
    ]) AS d
    WHERE length(d) >= 8
  );
  UPDATE public.regc_user_complaints c
  SET user_id = v_uid
  WHERE c.user_id IS NULL
    AND c.details->>'lookup_identifier' = ANY (v_keys);
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;

CREATE OR REPLACE FUNCTION public.support_complaint_user_feedback_v1(
  p_complaint_id uuid,
  p_action text,
  p_rating int DEFAULT NULL,
  p_feedback text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_row public.regc_user_complaints%ROWTYPE;
  v_action text := lower(trim(coalesce(p_action, '')));
  v_details jsonb;
  v_status text;
  v_has_staff boolean := false;
  v_staff_text text;
  v_elem jsonb;
  v_note text := left(trim(coalesce(p_feedback, '')), 4000);
  v_received boolean;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;
  IF p_complaint_id IS NULL THEN
    RAISE EXCEPTION 'invalid_complaint_id';
  END IF;

  SELECT * INTO v_row
  FROM public.regc_user_complaints
  WHERE id = p_complaint_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'complaint_not_found';
  END IF;

  v_details := coalesce(v_row.details, '{}'::jsonb);
  v_staff_text := nullif(trim(coalesce(v_details->>'admin_reply', '')), '');
  IF v_staff_text IS NOT NULL THEN
    v_has_staff := true;
  ELSE
    FOR v_elem IN
      SELECT e FROM jsonb_array_elements(coalesce(v_details->'chat_thread', '[]'::jsonb)) AS e
    LOOP
      IF lower(trim(coalesce(v_elem->>'role', ''))) = 'staff'
         AND length(trim(coalesce(v_elem->>'text', ''))) > 0 THEN
        v_has_staff := true;
        EXIT;
      END IF;
    END LOOP;
  END IF;

  v_received := v_details ? 'received_at'
    OR nullif(v_details->>'received_by_name', '') IS NOT NULL
    OR v_has_staff
    OR lower(trim(coalesce(v_row.status, ''))) IN ('in_progress', 'awaiting_user', 'resolved', 'closed', 'escalated');

  IF v_action = 'resolved' THEN
    IF NOT v_has_staff THEN
      RAISE EXCEPTION 'staff_reply_required';
    END IF;
    v_status := 'resolved';
    v_details := v_details || jsonb_build_object(
      'user_resolution', 'resolved',
      'resolved_at', to_jsonb(now()),
      'rating', p_rating,
      'user_feedback', nullif(v_note, '')
    );
  ELSIF v_action = 'unresolved' THEN
    IF NOT (v_has_staff OR lower(trim(coalesce(v_row.status, ''))) IN ('resolved', 'closed')) THEN
      RAISE EXCEPTION 'staff_reply_required';
    END IF;
    IF length(v_note) < 10 THEN
      RAISE EXCEPTION 'note_required';
    END IF;
    IF nullif(v_details->>'unresolved_next_at', '') IS NOT NULL
      AND now() < (v_details->>'unresolved_next_at')::timestamptz THEN
      RAISE EXCEPTION 'unresolved_cooling_down';
    END IF;
    v_status := 'open';
    v_details := v_details || jsonb_build_object(
      'user_resolution', 'unresolved',
      'reopened_at', to_jsonb(now()),
      'unresolved_next_at', to_jsonb(now() + interval '72 hours'),
      'reopen_note', v_note
    );
  ELSIF v_action = 'escalate' THEN
    IF lower(trim(coalesce(v_row.status, ''))) IN ('resolved', 'closed') THEN
      RAISE EXCEPTION 'already_resolved';
    END IF;
    IF lower(trim(coalesce(v_row.status, ''))) = 'escalated' OR v_received THEN
      RAISE EXCEPTION 'already_escalated';
    END IF;
    IF v_row.created_at IS NULL OR now() < (v_row.created_at + interval '72 hours') THEN
      RAISE EXCEPTION 'sla_not_elapsed';
    END IF;
    v_status := 'escalated';
    v_details := v_details || jsonb_build_object(
      'user_resolution', 'escalated',
      'escalated_at', to_jsonb(now())
    );
    INSERT INTO public.regc_complaint_escalations (complaint_id, escalated_to, notes)
    VALUES (
      p_complaint_id,
      'platform_admin',
      coalesce(nullif(v_note, ''), 'User requested escalation after 72 hours without receipt')
    );
  ELSE
    RAISE EXCEPTION 'invalid_action';
  END IF;

  UPDATE public.regc_user_complaints
  SET status = v_status, details = v_details
  WHERE id = p_complaint_id AND user_id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.support_preview_account_v1(text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_submit_intake_v1(boolean, text, text, text, text, text, text, text, text, jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_track_tickets_v1(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_public_ticket_action_v1(text, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_claim_my_tickets_v1() FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.support_preview_account_v1(text, text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_submit_intake_v1(boolean, text, text, text, text, text, text, text, text, jsonb) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_track_tickets_v1(text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_public_ticket_action_v1(text, text, text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_claim_my_tickets_v1() TO authenticated, service_role;

COMMENT ON FUNCTION public.support_complaint_user_feedback_v1(uuid, text, int, text) IS
  'User ticket feedback. Escalate only after 72h if the ticket was not received. Unresolved requires a note and then cools down for 72h.';
