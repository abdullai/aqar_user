BEGIN;

-- Review-only records. Nothing in this migration publishes or schedules delivery.
CREATE TABLE public.platform_notification_proposals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  submitted_by uuid NOT NULL,
  submitted_at timestamptz NOT NULL DEFAULT now(),
  audience text NOT NULL CHECK (audience IN ('all_users', 'platform_team')),
  bell boolean NOT NULL,
  device_push boolean NOT NULL,
  title_ar text NOT NULL CHECK (length(btrim(title_ar)) BETWEEN 1 AND 120),
  title_en text NOT NULL CHECK (length(btrim(title_en)) BETWEEN 1 AND 120),
  body_ar text NOT NULL CHECK (length(btrim(body_ar)) BETWEEN 1 AND 1000),
  body_en text NOT NULL CHECK (length(btrim(body_en)) BETWEEN 1 AND 1000),
  intended_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  reviewed_by uuid,
  reviewed_at timestamptz,
  CHECK (bell OR device_push),
  CHECK ((status = 'pending' AND reviewed_by IS NULL AND reviewed_at IS NULL)
      OR (status <> 'pending' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL))
);

ALTER TABLE public.platform_notification_proposals ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.platform_notification_proposals FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.platform_notification_can_propose()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_staff s
    WHERE s.user_id = auth.uid() AND coalesce(s.is_active, false)
      AND (coalesce(s.is_owner, false) OR coalesce(s.can_ads, false))
  );
$$;
REVOKE ALL ON FUNCTION public.platform_notification_can_propose() FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.platform_notification_capabilities()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object(
    'can_submit', public.platform_notification_can_propose(),
    'can_review', public._staff_can_grant(auth.uid())
  );
$$;
REVOKE ALL ON FUNCTION public.platform_notification_capabilities() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.platform_notification_capabilities() TO authenticated;

CREATE FUNCTION public.platform_notification_submit(
  p_audience text, p_bell boolean, p_device_push boolean,
  p_title_ar text, p_title_en text, p_body_ar text, p_body_en text,
  p_intended_riyadh timestamp without time zone
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_id uuid;
  v_intended_at timestamptz;
BEGIN
  IF auth.uid() IS NULL OR NOT public.platform_notification_can_propose() THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  IF p_audience IS NULL OR p_audience NOT IN ('all_users', 'platform_team')
    OR p_bell IS NULL OR p_device_push IS NULL OR NOT (p_bell OR p_device_push)
    OR length(btrim(coalesce(p_title_ar, ''))) NOT BETWEEN 1 AND 120
    OR length(btrim(coalesce(p_title_en, ''))) NOT BETWEEN 1 AND 120
    OR length(btrim(coalesce(p_body_ar, ''))) NOT BETWEEN 1 AND 1000
    OR length(btrim(coalesce(p_body_en, ''))) NOT BETWEEN 1 AND 1000
    OR p_intended_riyadh IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_input');
  END IF;
  v_intended_at := p_intended_riyadh AT TIME ZONE 'Asia/Riyadh';
  IF v_intended_at <= now() THEN
    RETURN jsonb_build_object('ok', false, 'error', 'time_must_be_future');
  END IF;
  INSERT INTO public.platform_notification_proposals
    (submitted_by, audience, bell, device_push, title_ar, title_en, body_ar, body_en, intended_at)
  VALUES (auth.uid(), p_audience, p_bell, p_device_push, btrim(p_title_ar),
    btrim(p_title_en), btrim(p_body_ar), btrim(p_body_en), v_intended_at)
  RETURNING id INTO v_id;
  RETURN jsonb_build_object('ok', true, 'id', v_id, 'status', 'pending');
END;
$$;

CREATE FUNCTION public.platform_notification_list()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT (public.platform_notification_can_propose()
      OR public._staff_can_grant(auth.uid())) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  RETURN jsonb_build_object('ok', true, 'rows', coalesce((
    SELECT jsonb_agg(to_jsonb(p) ORDER BY p.submitted_at DESC)
    FROM public.platform_notification_proposals p
  ), '[]'::jsonb));
END;
$$;

CREATE FUNCTION public.platform_notification_review(p_id uuid, p_approve boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_proposal public.platform_notification_proposals%ROWTYPE;
  v_status text;
BEGIN
  IF auth.uid() IS NULL OR NOT public._staff_can_grant(auth.uid()) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  IF p_id IS NULL OR p_approve IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_input');
  END IF;
  SELECT * INTO v_proposal FROM public.platform_notification_proposals
    WHERE id = p_id FOR UPDATE;
  IF NOT FOUND OR v_proposal.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_pending');
  END IF;
  IF v_proposal.submitted_by = auth.uid() THEN
    RETURN jsonb_build_object('ok', false, 'error', 'self_review_forbidden');
  END IF;
  v_status := CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END;
  UPDATE public.platform_notification_proposals
    SET status = v_status, reviewed_by = auth.uid(), reviewed_at = now()
    WHERE id = p_id;
  RETURN jsonb_build_object('ok', true, 'status', v_status);
END;
$$;

REVOKE ALL ON FUNCTION public.platform_notification_submit(text,boolean,boolean,text,text,text,text,timestamp without time zone) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.platform_notification_list() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.platform_notification_review(uuid,boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.platform_notification_submit(text,boolean,boolean,text,text,text,text,timestamp without time zone) TO authenticated;
GRANT EXECUTE ON FUNCTION public.platform_notification_list() TO authenticated;
GRANT EXECUTE ON FUNCTION public.platform_notification_review(uuid,boolean) TO authenticated;

COMMIT;
