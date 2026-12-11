-- طلب المعاينة: إعلان منشور فقط، طلب واحد قائم، وحذف/أرشفة الإشعار بمالك الصف.

BEGIN;

WITH ranked AS (
  SELECT id,
         row_number() OVER (
           PARTITION BY property_id, requester_id
           ORDER BY created_at DESC
         ) AS n
  FROM public.property_viewing_requests
  WHERE status IN ('pending', 'counter_proposed', 'confirmed')
)
UPDATE public.property_viewing_requests r
SET status = 'cancelled',
    updated_at = timezone('utc', now())
FROM ranked
WHERE r.id = ranked.id
  AND ranked.n > 1;

DROP INDEX IF EXISTS public.uq_viewing_requests_one_active;
CREATE UNIQUE INDEX uq_viewing_requests_one_active
  ON public.property_viewing_requests (property_id, requester_id)
  WHERE status IN ('pending', 'counter_proposed', 'confirmed');

CREATE OR REPLACE FUNCTION public._viewing_notify(
  p_user_id uuid,
  p_type text,
  p_title text,
  p_body text,
  p_property_id uuid,
  p_request_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_username text;
  v_title_en text := CASE p_type
    WHEN 'viewing_requested' THEN 'New viewing request'
    WHEN 'viewing_confirmed' THEN 'Viewing time confirmed'
    WHEN 'viewing_declined' THEN 'Viewing request declined'
    WHEN 'viewing_counter_proposed' THEN 'Another viewing time'
    WHEN 'viewing_cancelled' THEN 'Viewing request cancelled'
    ELSE 'Viewing update'
  END;
  v_body_en text := CASE p_type
    WHEN 'viewing_requested' THEN 'Open the notice to approve, decline, or suggest another time.'
    WHEN 'viewing_confirmed' THEN 'The viewing time is confirmed.'
    WHEN 'viewing_declined' THEN 'The advertiser declined this time. You can request another after this one closes.'
    WHEN 'viewing_counter_proposed' THEN 'Open the notice to accept or decline the other time.'
    WHEN 'viewing_cancelled' THEN 'The viewing request was cancelled.'
    ELSE 'Open the notice to respond.'
  END;
BEGIN
  SELECT username INTO v_username
  FROM public.users_profiles WHERE user_id = p_user_id LIMIT 1;

  INSERT INTO public.in_app_notifications (
    user_id, username, type, title, body, data, created_at, is_read
  ) VALUES (
    p_user_id,
    coalesce(nullif(trim(v_username), ''), p_user_id::text),
    p_type,
    p_title,
    p_body,
    jsonb_build_object(
      'title_ar', p_title,
      'title_en', v_title_en,
      'body_ar', p_body,
      'body_en', v_body_en,
      'entity_type', 'property',
      'entity_id', p_property_id,
      'deep_route', 'property_details',
      'preview_property_id', p_property_id,
      'property_id', p_property_id,
      'viewing_request_id', p_request_id,
      'channel', 'in_app'
    ),
    timezone('utc', now()),
    false
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.request_property_viewing(
  p_property_id uuid,
  p_proposed_at timestamptz,
  p_note text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_owner uuid;
  v_title text;
  v_status text;
  v_stage text;
  v_publisher text;
  v_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '28000';
  END IF;
  IF p_proposed_at IS NULL
     OR p_proposed_at < now() + interval '1 hour'
     OR p_proposed_at > now() + interval '60 days' THEN
    RAISE EXCEPTION 'invalid_viewing_time' USING ERRCODE = 'P0001';
  END IF;

  SELECT nullif(to_jsonb(p) ->> 'owner_id', '')::uuid,
         coalesce(nullif(trim(to_jsonb(p) ->> 'title'), ''), 'عقار'),
         lower(coalesce(to_jsonb(p) ->> 'status', '')),
         lower(coalesce(to_jsonb(p) ->> 'workflow_stage', '')),
         nullif(trim(to_jsonb(p) ->> 'published_by_marketer_id'), '')
  INTO v_owner, v_title, v_status, v_stage, v_publisher
  FROM public.properties p
  WHERE p.id = p_property_id
    AND lower(coalesce(to_jsonb(p) ->> 'status', '')) <> 'deleted';

  IF v_owner IS NULL THEN
    RAISE EXCEPTION 'property_not_found' USING ERRCODE = 'P0001';
  END IF;
  IF v_owner = v_uid
     OR lower(coalesce(v_publisher, '')) = lower(v_uid::text) THEN
    RAISE EXCEPTION 'cannot_request_own_property' USING ERRCODE = 'P0001';
  END IF;
  IF v_stage IN (
       'waiting_marketers', 'inactive_72h', 'inactive72h', 'owner_action_required'
     )
     OR (
       v_status NOT IN ('published', 'live')
       AND v_stage <> 'published'
     ) THEN
    RAISE EXCEPTION 'property_not_published' USING ERRCODE = 'P0001';
  END IF;

  IF (SELECT count(*) FROM public.property_viewing_requests
      WHERE requester_id = v_uid
        AND created_at > now() - interval '24 hours') >= 10 THEN
    RAISE EXCEPTION 'viewing_rate_limited' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.property_viewing_requests (
    property_id, owner_id, requester_id, proposed_at, requester_note
  ) VALUES (
    p_property_id, v_owner, v_uid, p_proposed_at,
    nullif(left(trim(coalesce(p_note, '')), 300), '')
  )
  RETURNING id INTO v_id;

  PERFORM public._viewing_notify(
    v_owner, 'viewing_requested', 'طلب معاينة جديد',
    left(v_title, 80) || E'\nالموعد المقترح: ' || public._viewing_fmt(p_proposed_at)
      || E'\nافتح الإشعار للموافقة أو الرفض أو اقتراح وقت آخر.',
    p_property_id, v_id
  );
  RETURN v_id;
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'viewing_already_active' USING ERRCODE = 'P0001';
END;
$$;

DROP POLICY IF EXISTS in_app_notifications_delete_own_uid ON public.in_app_notifications;
CREATE POLICY in_app_notifications_delete_own_uid
  ON public.in_app_notifications
  FOR DELETE
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS in_app_notifications_update_own_uid ON public.in_app_notifications;
CREATE POLICY in_app_notifications_update_own_uid
  ON public.in_app_notifications
  FOR UPDATE
  TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

COMMIT;
