-- مهلة التصريح: أول انتهاء ينقل الطلب إلى «بدون إجراء» ويبقي المسوق المختار.
-- بعد 72 ساعة أخرى دون نشر يُفسخ هذا المسوق فقط، وتعود البطاقة للسوق.
-- عروض المسوقين الآخرين المعلقة تبقى، ولا تُزاد جولة التسويق.

CREATE OR REPLACE FUNCTION public.cron_expire_permit_pending_72h()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  n int := 0;
  r record;
  v_anchor timestamptz;
  v_payload jsonb;
  v_blocked jsonb;
  v_forfeit jsonb;
  v_retry jsonb;
  v_others boolean;
BEGIN
  FOR r IN
    SELECT lr.*
    FROM public.listing_requests lr
    WHERE coalesce(lr.workflow_stage, '') IN (
        'permit_pending',
        'awaiting_permits',
        'pending_permits',
        'permit_issued',
        'contract_signed',
        'marketer_selected',
        'inactive_72h',
        'inactive72h',
        'owner_action_required'
      )
      AND coalesce(lr.workflow_stage, '') NOT IN ('published', 'reserved', 'live')
      AND coalesce(lr.status, '') NOT IN ('published', 'reserved', 'live')
    FOR UPDATE OF lr SKIP LOCKED
  LOOP
    v_anchor := coalesce(
      r.permit_deadline_at,
      r.inactive_72h_at,
      r.owner_action_required_at
    );
    IF v_anchor IS NULL OR v_anchor > now() THEN
      CONTINUE;
    END IF;

    IF now() < v_anchor + interval '72 hours' THEN
      IF coalesce(r.workflow_stage, '') NOT IN (
        'inactive_72h', 'inactive72h', 'owner_action_required'
      ) THEN
        UPDATE public.listing_requests
        SET workflow_stage = 'inactive_72h',
            status = 'inactive_72h',
            inactive_72h_at = coalesce(inactive_72h_at, v_anchor),
            owner_action_required_at = coalesce(owner_action_required_at, v_anchor),
            updated_at = now()
        WHERE id = r.id;
        n := n + 1;
      END IF;
      CONTINUE;
    END IF;

    IF r.selected_marketer_id IS NULL THEN
      CONTINUE;
    END IF;

    v_payload := coalesce(r.payload_json, '{}'::jsonb);
    v_blocked := coalesce(v_payload->'marketing_blocked_marketer_ids', '[]'::jsonb);
    v_forfeit := coalesce(v_payload->'permit_forfeit_marketer_ids', '[]'::jsonb);
    v_retry := coalesce(v_payload->'marketing_retry_marketer_ids', '[]'::jsonb);

    IF jsonb_typeof(v_blocked) <> 'array' THEN
      v_blocked := '[]'::jsonb;
    END IF;
    IF jsonb_typeof(v_forfeit) <> 'array' THEN
      v_forfeit := '[]'::jsonb;
    END IF;
    IF jsonb_typeof(v_retry) <> 'array' THEN
      v_retry := '[]'::jsonb;
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM jsonb_array_elements_text(v_blocked) e
      WHERE e = r.selected_marketer_id::text
    ) THEN
      v_blocked := v_blocked || to_jsonb(r.selected_marketer_id::text);
    END IF;
    IF NOT EXISTS (
      SELECT 1
      FROM jsonb_array_elements_text(v_forfeit) e
      WHERE e = r.selected_marketer_id::text
    ) THEN
      v_forfeit := v_forfeit || to_jsonb(r.selected_marketer_id::text);
    END IF;
    SELECT coalesce(jsonb_agg(to_jsonb(e)), '[]'::jsonb)
      INTO v_retry
    FROM jsonb_array_elements_text(v_retry) e
    WHERE e <> r.selected_marketer_id::text;

    v_payload := v_payload || jsonb_build_object(
      'marketing_blocked_marketer_ids', v_blocked,
      'permit_forfeit_marketer_ids', v_forfeit,
      'marketing_retry_marketer_ids', v_retry
    );

    UPDATE public.listing_offers o
    SET status = 'owner_rejected',
        updated_at = now()
    WHERE o.request_id = r.id
      AND o.marketer_id = r.selected_marketer_id
      AND lower(coalesce(o.status, '')) IN (
        'owner_accepted',
        'selected',
        'approved',
        'submitted',
        'pending',
        'converted_to_contract'
      );

    SELECT EXISTS (
      SELECT 1
      FROM public.listing_offers o
      WHERE o.request_id = r.id
        AND o.marketer_id IS DISTINCT FROM r.selected_marketer_id
        AND lower(coalesce(o.status, '')) IN ('submitted', 'pending', '')
    ) INTO v_others;

    UPDATE public.listing_requests
    SET workflow_stage = 'waiting_marketers',
        status = CASE WHEN v_others THEN 'offers_received' ELSE 'waiting_marketers' END,
        selected_offer_id = NULL,
        selected_marketer_id = NULL,
        prev_selected_marketer_id = r.selected_marketer_id,
        allow_previous_marketers_retry = false,
        payload_json = v_payload,
        updated_at = now()
    WHERE id = r.id;

    n := n + 1;

    BEGIN
      IF r.owner_id IS NOT NULL THEN
        PERFORM public.workflow_create_notification(
          r.owner_id,
          'permit_deadline_forfeited',
          'انتهت مهلة بدون إجراء',
          'لم يُنشر الإعلان بعد المهلة الإضافية. عاد الطلب لاختيار مسوق آخر.',
          'listing_request',
          r.id,
          jsonb_build_object('request_id', r.id, 'role', 'owner')
        );
      END IF;
      PERFORM public.workflow_create_notification(
        r.selected_marketer_id,
        'permit_deadline_forfeited',
        'انتهت المهلة وأُلغي التصريح',
        'انتقل الطلب إلى المفسوخ. يلزم إلغاء التصريح لدى الجهة المختصة، ولا يمكن تسويق هذا الطلب مرة أخرى.',
        'listing_request',
        r.id,
        jsonb_build_object('request_id', r.id, 'role', 'marketer')
      );
    EXCEPTION WHEN undefined_function THEN
      NULL;
    END;
  END LOOP;

  RETURN n;
END;
$$;

REVOKE ALL ON FUNCTION public.cron_expire_permit_pending_72h() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cron_expire_permit_pending_72h() TO service_role;
