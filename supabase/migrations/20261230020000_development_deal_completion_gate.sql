BEGIN;

CREATE TABLE IF NOT EXISTS public.development_deal_completion_gate (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  enabled boolean NOT NULL DEFAULT true,
  subscription_required boolean NOT NULL DEFAULT false,
  revision bigint NOT NULL DEFAULT 0 CHECK (revision >= 0),
  enabled_at timestamptz,
  disabled_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT timezone('utc', now())
);

INSERT INTO public.development_deal_completion_gate(id, enabled)
VALUES (true, true)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.development_deal_completion_gate ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.development_deal_completion_gate FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.development_deal_completion_gate TO authenticated;
DROP POLICY IF EXISTS development_deal_completion_gate_read ON public.development_deal_completion_gate;
CREATE POLICY development_deal_completion_gate_read
  ON public.development_deal_completion_gate FOR SELECT TO authenticated
  USING (auth.uid() IS NOT NULL);

CREATE TABLE IF NOT EXISTS public.development_deal_completion_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  requested_enabled boolean NOT NULL,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','approved','rejected')),
  requested_revision bigint NOT NULL DEFAULT 0,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  review_note text,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT timezone('utc', now())
);

ALTER TABLE public.development_deal_completion_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.development_deal_completion_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.development_deal_completion_requests TO authenticated;
DROP POLICY IF EXISTS development_deal_completion_requests_staff_read ON public.development_deal_completion_requests;
CREATE POLICY development_deal_completion_requests_staff_read
  ON public.development_deal_completion_requests FOR SELECT TO authenticated
  USING (
    requested_by = auth.uid()
    OR EXISTS (
      SELECT 1 FROM public.platform_staff s
      WHERE s.user_id = auth.uid() AND s.is_active AND s.is_owner
    )
  );

CREATE OR REPLACE FUNCTION public.get_development_deal_completion_gate()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  uid uuid := auth.uid();
  g public.development_deal_completion_gate%ROWTYPE;
BEGIN
  IF uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'enabled', true);
  END IF;
  SELECT * INTO g FROM public.development_deal_completion_gate WHERE id;
  RETURN jsonb_build_object(
    'ok', true,
    'enabled', g.enabled,
    'revision', g.revision,
    'enabled_at', g.enabled_at,
    'disabled_at', g.disabled_at,
    'updated_at', g.updated_at
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.request_development_deal_completion_gate(
  p_enabled boolean,
  p_revision bigint DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  uid uuid := auth.uid();
  g public.development_deal_completion_gate%ROWTYPE;
  staff record;
  req_id uuid;
  owner record;
BEGIN
  IF uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated');
  END IF;
  IF p_enabled IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_value');
  END IF;
  SELECT * INTO staff
  FROM public.platform_staff
  WHERE user_id = uid AND is_active
  LIMIT 1;
  IF staff.user_id IS NULL OR NOT (
    staff.is_owner OR staff.can_grant OR staff.can_finance
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;

  SELECT * INTO g FROM public.development_deal_completion_gate WHERE id FOR SHARE;
  IF p_revision IS NOT NULL AND p_revision <> g.revision THEN
    RETURN jsonb_build_object('ok', false, 'error', 'revision_conflict');
  END IF;
  IF g.enabled = p_enabled THEN
    RETURN jsonb_build_object('ok', true, 'changed', false, 'status', 'unchanged',
      'enabled', g.enabled, 'revision', g.revision);
  END IF;

  IF staff.is_owner THEN
    UPDATE public.development_deal_completion_gate
    SET enabled = p_enabled,
        revision = revision + 1,
        enabled_at = CASE WHEN p_enabled THEN timezone('utc', now()) ELSE enabled_at END,
        disabled_at = CASE WHEN NOT p_enabled THEN timezone('utc', now()) ELSE disabled_at END,
        updated_at = timezone('utc', now())
    WHERE id
    RETURNING * INTO g;
    PERFORM public._staff_audit(
      CASE WHEN p_enabled THEN 'enable_deal_completion_gate'
           ELSE 'disable_deal_completion_gate' END,
      'development_deal_completion_gate', 'true',
      jsonb_build_object('enabled', p_enabled, 'revision', g.revision));
    RETURN jsonb_build_object('ok', true, 'changed', true, 'status', 'approved',
      'enabled', g.enabled, 'revision', g.revision);
  END IF;

  DELETE FROM public.development_deal_completion_requests
  WHERE requested_by = uid AND status = 'pending';

  INSERT INTO public.development_deal_completion_requests(
    requested_by, requested_enabled, requested_revision
  ) VALUES (uid, p_enabled, g.revision)
  RETURNING id INTO req_id;

  FOR owner IN
    SELECT s.user_id
    FROM public.platform_staff s
    WHERE s.is_owner AND s.is_active
  LOOP
    INSERT INTO public.in_app_notifications(
      user_id, username, type, title, body, data, created_at, is_read
    )
    SELECT owner.user_id,
      coalesce(nullif(trim((
        SELECT up.username
        FROM public.users_profiles up
        WHERE up.user_id = owner.user_id
        LIMIT 1
      )), ''), owner.user_id::text),
      'deal_completion_gate_request',
      CASE WHEN p_enabled THEN 'طلب تفعيل إتمام الصفقات' ELSE 'طلب إيقاف إتمام الصفقات' END,
      CASE WHEN p_enabled THEN 'طلب اعتماد تفعيل إتمام الصفقات للجميع في مرحلة التطوير.'
                       ELSE 'طلب اعتماد إيقاف إتمام الصفقات بالجميع في مرحلة التطوير.' END,
      jsonb_build_object(
        'title_ar', CASE WHEN p_enabled THEN 'طلب تفعيل إتمام الصفقات' ELSE 'طلب إيقاف إتمام الصفقات' END,
        'title_en', CASE WHEN p_enabled THEN 'Deal completion enable request' ELSE 'Deal completion disable request' END,
        'request_id', req_id::text,
        'enabled', p_enabled,
        'requires_owner_review', true
      ),
      timezone('utc', now()), false;
  END LOOP;

  PERFORM public._staff_audit(
    'request_deal_completion_gate',
    'development_deal_completion_requests', req_id::text,
    jsonb_build_object('enabled', p_enabled));
  RETURN jsonb_build_object('ok', true, 'changed', false, 'status', 'pending',
    'request_id', req_id, 'enabled', g.enabled, 'revision', g.revision);
END;
$$;

CREATE OR REPLACE FUNCTION public.review_development_deal_completion_gate(
  p_request_id uuid,
  p_approve boolean,
  p_note text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  uid uuid := auth.uid();
  req public.development_deal_completion_requests%ROWTYPE;
  g public.development_deal_completion_gate%ROWTYPE;
  requester_name text;
BEGIN
  IF uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated');
  END IF;
  IF p_request_id IS NULL OR p_approve IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_request');
  END IF;
  PERFORM 1 FROM public.platform_staff
    WHERE user_id = uid AND is_active AND is_owner;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'owner_required');
  END IF;

  SELECT * INTO req
  FROM public.development_deal_completion_requests
  WHERE id = p_request_id
  FOR UPDATE;
  IF req.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'request_not_found');
  END IF;
  IF req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'already_reviewed');
  END IF;

  UPDATE public.development_deal_completion_requests
  SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
      reviewed_by = uid,
      review_note = nullif(trim(coalesce(p_note, '')), ''),
      reviewed_at = timezone('utc', now())
  WHERE id = p_request_id;

  IF p_approve THEN
    SELECT * INTO g FROM public.development_deal_completion_gate WHERE id FOR UPDATE;
    UPDATE public.development_deal_completion_gate
    SET enabled = req.requested_enabled,
        revision = revision + 1,
        enabled_at = CASE WHEN req.requested_enabled THEN timezone('utc', now()) ELSE enabled_at END,
        disabled_at = CASE WHEN NOT req.requested_enabled THEN timezone('utc', now()) ELSE disabled_at END,
        updated_at = timezone('utc', now())
    WHERE id
    RETURNING * INTO g;
  END IF;

  SELECT coalesce(nullif(trim(username), ''), req.requested_by::text)
  INTO requester_name
  FROM public.users_profiles
  WHERE user_id = req.requested_by
  LIMIT 1;

  INSERT INTO public.in_app_notifications(
    user_id, username, type, title, body, data, created_at, is_read
  ) VALUES (
    req.requested_by,
    coalesce(requester_name, req.requested_by::text),
    'deal_completion_gate_review',
    CASE WHEN p_approve THEN 'تمت الموافقة على طلب إتمام الصفقات'
         ELSE 'تم رفض طلب إتمام الصفقات' END,
    CASE WHEN p_approve THEN 'تم اعتماد قرار إتمام الصفقات المطلوب.'
         ELSE 'لم تتم الموافقة على قرار إتمام الصفقات المطلوب.' END,
    jsonb_build_object(
      'title_ar', CASE WHEN p_approve THEN 'تمت الموافقة' ELSE 'تم الرفض' END,
      'title_en', CASE WHEN p_approve THEN 'Approved' ELSE 'Rejected' END,
      'request_id', req.id::text,
      'approved', p_approve,
      'enabled', CASE WHEN p_approve THEN req.requested_enabled ELSE NULL END
    ),
    timezone('utc', now()), false
  );

  PERFORM public._staff_audit(
    CASE WHEN p_approve THEN 'approve_deal_completion_gate'
         ELSE 'reject_deal_completion_gate' END,
    'development_deal_completion_requests', req.id::text,
    jsonb_build_object('approved', p_approve, 'enabled', req.requested_enabled,
      'note', nullif(trim(coalesce(p_note, '')), '')));
  RETURN jsonb_build_object('ok', true, 'approved', p_approve,
    'enabled', CASE WHEN p_approve THEN req.requested_enabled ELSE NULL END);
END;
$$;

CREATE OR REPLACE FUNCTION public.list_development_deal_completion_requests()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  uid uuid := auth.uid();
  is_owner boolean;
BEGIN
  IF uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated');
  END IF;
  SELECT exists(
    SELECT 1 FROM public.platform_staff
    WHERE user_id = uid AND is_active AND is_owner
  ) INTO is_owner;
  IF NOT is_owner THEN
    RETURN jsonb_build_object(
      'ok', true,
      'pending', coalesce((
        SELECT jsonb_agg(to_jsonb(r) ORDER BY r.created_at DESC)
        FROM public.development_deal_completion_requests r
        WHERE r.requested_by = uid AND r.status = 'pending'
      ), '[]'::jsonb)
    );
  END IF;
  RETURN jsonb_build_object(
    'ok', true,
    'pending', coalesce((
      SELECT jsonb_agg(to_jsonb(r) ORDER BY r.created_at DESC)
      FROM public.development_deal_completion_requests r
      WHERE r.status = 'pending'
    ), '[]'::jsonb)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_development_deal_completion_gate(),
  public.request_development_deal_completion_gate(boolean,bigint),
  public.review_development_deal_completion_gate(uuid,boolean,text),
  public.list_development_deal_completion_requests()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_development_deal_completion_gate(),
  public.request_development_deal_completion_gate(boolean,bigint),
  public.review_development_deal_completion_gate(uuid,boolean,text),
  public.list_development_deal_completion_requests()
  TO authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = 'development_deal_completion_gate'
    ) THEN
      ALTER PUBLICATION supabase_realtime
        ADD TABLE public.development_deal_completion_gate;
    END IF;
  END IF;
END;
$$;

COMMIT;
