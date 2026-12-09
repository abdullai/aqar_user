-- متابعة التذكرة برمز الجوال. لا تُعاد التفاصيل إلا بعد الرمز، وضمن تذاكر ذلك الجوال فقط.
-- المزود internal يعيد الرمز للتطبيق كما في الدخول. عند ربط SMS يبقى dev_code فارغاً.

CREATE TABLE IF NOT EXISTS public.support_follow_challenges (
  id uuid PRIMARY KEY,
  mode text NOT NULL CHECK (mode IN ('account', 'ticket')),
  scope_key text NOT NULL,
  user_id uuid,
  phone_digits text NOT NULL,
  otp_hash text NOT NULL,
  expires_at timestamptz NOT NULL,
  attempt_count integer NOT NULL DEFAULT 0,
  max_attempts integer NOT NULL DEFAULT 5,
  consumed_at timestamptz,
  follow_token_hash text,
  follow_expires_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS support_follow_challenges_scope_idx
  ON public.support_follow_challenges (scope_key, created_at DESC);

ALTER TABLE public.support_follow_challenges ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.support_follow_challenges FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.support_ticket_public_json(c public.regc_user_complaints)
RETURNS jsonb
LANGUAGE sql
STABLE
AS $$
  SELECT jsonb_build_object(
    'id', c.id,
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
  );
$$;

CREATE OR REPLACE FUNCTION public.support_follow_start_v1(
  p_mode text,
  p_query text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_mode text := lower(trim(coalesce(p_mode, '')));
  v_digits text := regexp_replace(coalesce(p_query, ''), '\D', '', 'g');
  v_profile public.users_profiles%ROWTYPE;
  v_blob jsonb;
  v_row public.regc_user_complaints%ROWTYPE;
  v_phone text := '';
  v_uid uuid;
  v_recent integer;
  v_code text;
  v_id uuid := gen_random_uuid();
  v_ttl integer := public.auth_cfg_int('otp_ttl_seconds', 90);
  v_expires timestamptz;
  v_internal boolean := public.auth_otp_provider() IN ('internal', 'internal_dev');
BEGIN
  IF v_mode = 'account' THEN
    IF length(v_digits) < 8 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'invalid_query');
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
      RETURN jsonb_build_object('ok', false, 'error', 'not_found');
    END IF;
    v_uid := v_profile.user_id;
    v_blob := to_jsonb(v_profile);
    v_phone := regexp_replace(coalesce(v_blob->>'phone', ''), '\D', '', 'g');
  ELSIF v_mode = 'ticket' THEN
    IF length(v_digits) <> 10 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'invalid_query');
    END IF;
    SELECT * INTO v_row
    FROM public.regc_user_complaints
    WHERE public_ref = v_digits;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'error', 'not_found');
    END IF;
    IF v_row.user_id IS NOT NULL THEN
      SELECT * INTO v_profile FROM public.users_profiles WHERE user_id = v_row.user_id;
      IF FOUND THEN
        v_phone := regexp_replace(coalesce(to_jsonb(v_profile)->>'phone', ''), '\D', '', 'g');
        v_uid := v_row.user_id;
      END IF;
    END IF;
    IF length(v_phone) < 9 THEN
      v_phone := regexp_replace(coalesce(v_row.details->>'guest_phone', ''), '\D', '', 'g');
      v_uid := NULL;
    END IF;
  ELSE
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_query');
  END IF;

  IF length(v_phone) < 9 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'phone_unavailable');
  END IF;

  SELECT count(*)::integer INTO v_recent
  FROM public.support_follow_challenges
  WHERE scope_key = v_digits
    AND created_at >= now() - interval '10 minutes';
  IF v_recent >= 5 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'rate_limited');
  END IF;

  v_code := public.auth_generate_otp6();
  v_expires := now() + make_interval(secs => v_ttl);

  INSERT INTO public.support_follow_challenges (
    id, mode, scope_key, user_id, phone_digits, otp_hash, expires_at
  ) VALUES (
    v_id,
    v_mode,
    v_digits,
    v_uid,
    v_phone,
    encode(digest(convert_to(v_code || ':' || v_id::text || ':' || v_phone, 'utf8'), 'sha256'), 'hex'),
    v_expires
  );

  RETURN jsonb_build_object(
    'ok', true,
    'challenge_id', v_id,
    'masked_phone', public.support_mask_phone(v_phone),
    'expires_at', v_expires,
    'otp_len', 6,
    'dev_code', CASE WHEN v_internal THEN v_code ELSE NULL END
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.support_follow_tickets_for_challenge(
  p_row public.support_follow_challenges
)
RETURNS jsonb
LANGUAGE sql
STABLE
AS $$
  SELECT coalesce(jsonb_agg(item ORDER BY item->>'created_at' DESC), '[]'::jsonb)
  FROM (
    SELECT public.support_ticket_public_json(c) AS item
    FROM public.regc_user_complaints c
    WHERE c.public_ref IS NOT NULL
      AND (
        (p_row.mode = 'ticket' AND c.public_ref = p_row.scope_key)
        OR (
          p_row.mode = 'account'
          AND (
            (p_row.user_id IS NOT NULL AND c.user_id = p_row.user_id)
            OR (
              c.user_id IS NULL
              AND c.details->>'lookup_identifier' = p_row.scope_key
            )
          )
        )
      )
    ORDER BY c.created_at DESC
    LIMIT 20
  ) s;
$$;

CREATE OR REPLACE FUNCTION public.support_follow_verify_v1(
  p_challenge_id uuid,
  p_code text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_row public.support_follow_challenges%ROWTYPE;
  v_digits text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  v_hash text;
  v_token text;
BEGIN
  IF p_challenge_id IS NULL OR length(v_digits) <> 6 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_code');
  END IF;

  SELECT * INTO v_row
  FROM public.support_follow_challenges
  WHERE id = p_challenge_id
  FOR UPDATE;

  IF NOT FOUND OR v_row.consumed_at IS NOT NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'otp_expired');
  END IF;
  IF now() > v_row.expires_at THEN
    RETURN jsonb_build_object('ok', false, 'error', 'otp_expired');
  END IF;
  IF v_row.attempt_count >= v_row.max_attempts THEN
    RETURN jsonb_build_object('ok', false, 'error', 'otp_locked');
  END IF;

  v_hash := encode(
    digest(convert_to(v_digits || ':' || v_row.id::text || ':' || v_row.phone_digits, 'utf8'), 'sha256'),
    'hex'
  );
  IF v_hash IS DISTINCT FROM v_row.otp_hash THEN
    UPDATE public.support_follow_challenges
    SET attempt_count = attempt_count + 1
    WHERE id = v_row.id;
    IF v_row.attempt_count + 1 >= v_row.max_attempts THEN
      RETURN jsonb_build_object('ok', false, 'error', 'otp_locked');
    END IF;
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_code');
  END IF;

  v_token := encode(gen_random_bytes(24), 'hex');
  UPDATE public.support_follow_challenges
  SET consumed_at = now(),
      follow_token_hash = encode(digest(convert_to(v_token, 'utf8'), 'sha256'), 'hex'),
      follow_expires_at = now() + interval '45 minutes',
      attempt_count = attempt_count + 1
  WHERE id = v_row.id;

  SELECT * INTO v_row FROM public.support_follow_challenges WHERE id = p_challenge_id;

  RETURN jsonb_build_object(
    'ok', true,
    'token', v_token,
    'tickets', public.support_follow_tickets_for_challenge(v_row)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.support_follow_list_v1(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_hash text := encode(digest(convert_to(coalesce(p_token, ''), 'utf8'), 'sha256'), 'hex');
  v_row public.support_follow_challenges%ROWTYPE;
BEGIN
  SELECT * INTO v_row
  FROM public.support_follow_challenges
  WHERE follow_token_hash = v_hash
    AND consumed_at IS NOT NULL
    AND follow_expires_at IS NOT NULL
    AND now() < follow_expires_at
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'follow_expired');
  END IF;
  RETURN jsonb_build_object(
    'ok', true,
    'tickets', public.support_follow_tickets_for_challenge(v_row)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.support_follow_action_v1(
  p_token text,
  p_public_ref text,
  p_action text,
  p_note text DEFAULT NULL,
  p_attachments jsonb DEFAULT '[]'::jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_hash text := encode(digest(convert_to(coalesce(p_token, ''), 'utf8'), 'sha256'), 'hex');
  v_ch public.support_follow_challenges%ROWTYPE;
  v_ref text := regexp_replace(coalesce(p_public_ref, ''), '\D', '', 'g');
  v_action text := lower(trim(coalesce(p_action, '')));
  v_note text := left(trim(coalesce(p_note, '')), 4000);
  v_row public.regc_user_complaints%ROWTYPE;
  v_details jsonb;
  v_received boolean;
  v_next timestamptz;
BEGIN
  SELECT * INTO v_ch
  FROM public.support_follow_challenges
  WHERE follow_token_hash = v_hash
    AND consumed_at IS NOT NULL
    AND follow_expires_at IS NOT NULL
    AND now() < follow_expires_at
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'follow_expired');
  END IF;

  SELECT * INTO v_row
  FROM public.regc_user_complaints
  WHERE public_ref = v_ref
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_found');
  END IF;

  IF v_ch.mode = 'ticket' AND v_row.public_ref IS DISTINCT FROM v_ch.scope_key THEN
    RETURN jsonb_build_object('ok', false, 'error', 'ticket_not_in_scope');
  END IF;
  IF v_ch.mode = 'account' AND NOT (
    (v_ch.user_id IS NOT NULL AND v_row.user_id = v_ch.user_id)
    OR (
      v_row.user_id IS NULL
      AND v_row.details->>'lookup_identifier' = v_ch.scope_key
    )
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'ticket_not_in_scope');
  END IF;

  v_details := coalesce(v_row.details, '{}'::jsonb);
  v_received := v_details ? 'received_at'
    OR nullif(v_details->>'received_by_name', '') IS NOT NULL
    OR nullif(v_details->>'admin_reply', '') IS NOT NULL
    OR v_row.status IN ('in_progress', 'awaiting_user', 'resolved', 'closed', 'escalated');

  IF v_action = 'escalate' THEN
    IF v_row.status IN ('resolved', 'closed', 'escalated') OR v_received THEN
      RETURN jsonb_build_object('ok', false, 'error', 'escalate_not_allowed');
    END IF;
    IF v_row.created_at IS NULL OR now() < v_row.created_at + interval '72 hours' THEN
      RETURN jsonb_build_object('ok', false, 'error', 'sla_not_elapsed');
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
    RETURN jsonb_build_object('ok', true);
  END IF;

  IF v_action = 'unresolved' THEN
    IF length(v_note) < 10 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'note_required');
    END IF;
    IF NOT (
      v_row.status IN ('resolved', 'closed', 'awaiting_user')
      OR nullif(v_details->>'admin_reply', '') IS NOT NULL
    ) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'staff_reply_required');
    END IF;
    IF nullif(v_details->>'unresolved_next_at', '') IS NOT NULL
      AND now() < (v_details->>'unresolved_next_at')::timestamptz THEN
      RETURN jsonb_build_object('ok', false, 'error', 'unresolved_cooling_down');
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
    IF jsonb_typeof(coalesce(p_attachments, '[]'::jsonb)) = 'array'
       AND jsonb_array_length(coalesce(p_attachments, '[]'::jsonb)) > 0 THEN
      v_details := jsonb_set(
        v_details,
        '{attachments}',
        coalesce(v_details->'attachments', '[]'::jsonb) || p_attachments
      );
    END IF;
    UPDATE public.regc_user_complaints
    SET status = 'open',
        body = left(v_row.body || E'\n\n—\n' || v_note, 8000),
        details = v_details
    WHERE id = v_row.id;
    RETURN jsonb_build_object('ok', true);
  END IF;

  RETURN jsonb_build_object('ok', false, 'error', 'invalid_action');
END;
$$;

CREATE OR REPLACE FUNCTION public.support_my_tickets_v1(p_query text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_digits text := regexp_replace(coalesce(p_query, ''), '\D', '', 'g');
  v_profile public.users_profiles%ROWTYPE;
  v_blob jsonb;
  v_keys text[];
  v_out jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated', 'tickets', '[]'::jsonb);
  END IF;
  SELECT * INTO v_profile FROM public.users_profiles WHERE user_id = v_uid;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', true, 'tickets', '[]'::jsonb);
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

  SELECT coalesce(jsonb_agg(item ORDER BY item->>'created_at' DESC), '[]'::jsonb)
  INTO v_out
  FROM (
    SELECT public.support_ticket_public_json(c) AS item
    FROM public.regc_user_complaints c
    WHERE c.user_id = v_uid
      AND c.public_ref IS NOT NULL
      AND (
        (length(v_digits) = 10 AND c.public_ref = v_digits)
        OR (length(v_digits) >= 8 AND v_digits = ANY (v_keys))
      )
    ORDER BY c.created_at DESC
    LIMIT 20
  ) s;

  RETURN jsonb_build_object('ok', true, 'tickets', coalesce(v_out, '[]'::jsonb));
END;
$$;

CREATE OR REPLACE FUNCTION public.support_my_ticket_reopen_v1(
  p_complaint_id uuid,
  p_note text,
  p_attachments jsonb DEFAULT '[]'::jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_row public.regc_user_complaints%ROWTYPE;
  v_details jsonb;
  v_note text := left(trim(coalesce(p_note, '')), 4000);
  v_next timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated');
  END IF;
  SELECT * INTO v_row
  FROM public.regc_user_complaints
  WHERE id = p_complaint_id AND user_id = v_uid
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_found');
  END IF;
  IF length(v_note) < 10 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'note_required');
  END IF;
  v_details := coalesce(v_row.details, '{}'::jsonb);
  IF NOT (
    v_row.status IN ('resolved', 'closed', 'awaiting_user')
    OR nullif(v_details->>'admin_reply', '') IS NOT NULL
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'staff_reply_required');
  END IF;
  IF nullif(v_details->>'unresolved_next_at', '') IS NOT NULL
    AND now() < (v_details->>'unresolved_next_at')::timestamptz THEN
    RETURN jsonb_build_object('ok', false, 'error', 'unresolved_cooling_down');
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
  IF jsonb_typeof(coalesce(p_attachments, '[]'::jsonb)) = 'array'
     AND jsonb_array_length(coalesce(p_attachments, '[]'::jsonb)) > 0 THEN
    v_details := jsonb_set(
      v_details,
      '{attachments}',
      coalesce(v_details->'attachments', '[]'::jsonb) || p_attachments
    );
  END IF;
  UPDATE public.regc_user_complaints
  SET status = 'open',
      body = left(v_row.body || E'\n\n—\n' || v_note, 8000),
      details = v_details
  WHERE id = v_row.id AND user_id = v_uid;
  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.support_track_tickets_v1(p_query text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION 'follow_otp_required';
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
BEGIN
  RAISE EXCEPTION 'follow_otp_required';
END;
$$;

REVOKE ALL ON FUNCTION public.support_ticket_public_json(public.regc_user_complaints) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_follow_tickets_for_challenge(public.support_follow_challenges) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_follow_start_v1(text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_follow_verify_v1(uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_follow_list_v1(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_follow_action_v1(text, text, text, text, jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_my_tickets_v1(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_my_ticket_reopen_v1(uuid, text, jsonb) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.support_follow_start_v1(text, text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_follow_verify_v1(uuid, text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_follow_list_v1(text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_follow_action_v1(text, text, text, text, jsonb) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_my_tickets_v1(text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.support_my_ticket_reopen_v1(uuid, text, jsonb) TO authenticated, service_role;
