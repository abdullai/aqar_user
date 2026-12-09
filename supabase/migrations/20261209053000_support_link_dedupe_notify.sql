-- تذكرة واحدة مفتوحة لكل موضوع، وربط تذاكر الزائر بالحساب، وتنبيه الرد والتصعيد.

CREATE OR REPLACE FUNCTION public.support_notify_ticket_v1(
  p_user_id uuid,
  p_ref text,
  p_title text,
  p_body text,
  p_body_en text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_username text := '';
BEGIN
  IF p_user_id IS NULL OR coalesce(p_ref, '') = '' THEN
    RETURN;
  END IF;
  SELECT coalesce(up.username, '') INTO v_username
  FROM public.users_profiles up
  WHERE up.user_id = p_user_id;
  INSERT INTO public.in_app_notifications (
    user_id, username, type, title, body, data, created_at, is_read
  ) VALUES (
    p_user_id,
    nullif(v_username, ''),
    'support_ticket',
    left(coalesce(p_title, 'تذكرة الدعم'), 120),
    left(coalesce(p_body, ''), 500),
    jsonb_build_object(
      'public_ref', p_ref,
      'deep_route', 'support',
      'title_en', 'Support ticket',
      'body_en', left(coalesce(p_body_en, p_body), 500)
    ),
    now(),
    false
  );
EXCEPTION WHEN OTHERS THEN
  NULL;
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
  v_phone text;
  v_email text;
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
  v_phone := regexp_replace(coalesce(v_blob->>'phone', ''), '\D', '', 'g');
  v_email := lower(trim(coalesce(v_blob->>'email', '')));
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
    AND (
      (cardinality(v_keys) > 0 AND c.details->>'lookup_identifier' = ANY (v_keys))
      OR (
        length(v_phone) >= 9
        AND regexp_replace(coalesce(c.details->>'guest_phone', ''), '\D', '', 'g') = v_phone
      )
      OR (
        position('@' IN v_email) > 1
        AND lower(trim(coalesce(c.details->>'guest_email', ''))) = v_email
      )
    );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;

CREATE OR REPLACE FUNCTION public.support_block_duplicate_ticket_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_topic text := left(trim(coalesce(NEW.details->>'topic_key', '')), 40);
  v_phone text := regexp_replace(coalesce(NEW.details->>'guest_phone', ''), '\D', '', 'g');
  v_email text := lower(trim(coalesce(NEW.details->>'guest_email', '')));
  v_lookup text := regexp_replace(coalesce(NEW.details->>'lookup_identifier', ''), '\D', '', 'g');
  v_existing text;
BEGIN
  IF coalesce(NEW.contact_channel, '') NOT IN ('account_ticket', 'guest_ticket') THEN
    RETURN NEW;
  END IF;
  IF v_topic = '' THEN
    RETURN NEW;
  END IF;

  SELECT c.public_ref INTO v_existing
  FROM public.regc_user_complaints c
  WHERE c.public_ref IS NOT NULL
    AND c.status NOT IN ('resolved', 'closed')
    AND coalesce(c.details->>'topic_key', '') = v_topic
    AND (
      (NEW.user_id IS NOT NULL AND c.user_id = NEW.user_id)
      OR (
        length(v_phone) >= 9
        AND regexp_replace(coalesce(c.details->>'guest_phone', ''), '\D', '', 'g') = v_phone
      )
      OR (
        position('@' IN v_email) > 1
        AND lower(trim(coalesce(c.details->>'guest_email', ''))) = v_email
      )
      OR (
        length(v_lookup) >= 8
        AND coalesce(c.details->>'lookup_identifier', '') = v_lookup
      )
    )
  ORDER BY c.created_at DESC
  LIMIT 1;

  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'open_ticket_exists:%', v_existing USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS support_block_duplicate_ticket ON public.regc_user_complaints;
CREATE TRIGGER support_block_duplicate_ticket
BEFORE INSERT ON public.regc_user_complaints
FOR EACH ROW
EXECUTE FUNCTION public.support_block_duplicate_ticket_v1();

CREATE OR REPLACE FUNCTION public.support_ticket_event_notify_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_ref text := coalesce(NEW.public_ref, '');
  v_reply text := coalesce(NEW.details->>'admin_reply', '');
  v_old_reply text := coalesce(OLD.details->>'admin_reply', '');
BEGIN
  IF v_ref = '' THEN
    RETURN NEW;
  END IF;

  IF OLD.user_id IS NULL AND NEW.user_id IS NOT NULL THEN
    PERFORM public.support_notify_ticket_v1(
      NEW.user_id,
      v_ref,
      'تذكرتك داخل حسابك',
      'رقم التذكرة ' || v_ref || ' أصبح في الدعم داخل حسابك.',
      'Ticket ' || v_ref || ' is now in Support inside your account.'
    );
  END IF;

  IF NEW.user_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF v_reply IS DISTINCT FROM v_old_reply AND length(trim(v_reply)) > 1 THEN
    PERFORM public.support_notify_ticket_v1(
      NEW.user_id,
      v_ref,
      'رد على تذكرتك',
      'الإدارة ردت على التذكرة ' || v_ref || '. افتحها من الدعم.',
      'Administration replied to ticket ' || v_ref || '. Open it in Support.'
    );
  ELSIF NEW.status IS DISTINCT FROM OLD.status
        AND NEW.status IN ('in_progress', 'resolved', 'closed', 'escalated') THEN
    PERFORM public.support_notify_ticket_v1(
      NEW.user_id,
      v_ref,
      'تحديث تذكرتك',
      'حالة التذكرة ' || v_ref || ' تغيرت. افتحها من الدعم.',
      'Ticket ' || v_ref || ' changed. Open it in Support.'
    );
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS support_ticket_event_notify ON public.regc_user_complaints;
CREATE TRIGGER support_ticket_event_notify
AFTER UPDATE OF status, details, user_id ON public.regc_user_complaints
FOR EACH ROW
EXECUTE FUNCTION public.support_ticket_event_notify_v1();

CREATE OR REPLACE FUNCTION public.support_staff_new_ticket_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  s_uid uuid;
BEGIN
  IF NEW.public_ref IS NULL OR length(NEW.public_ref) <> 10 THEN
    RETURN NEW;
  END IF;
  IF coalesce(NEW.contact_channel, '') NOT IN ('account_ticket', 'guest_ticket') THEN
    RETURN NEW;
  END IF;
  IF to_regclass('public.platform_staff') IS NULL THEN
    RETURN NEW;
  END IF;
  FOR s_uid IN
    SELECT s.user_id
    FROM public.platform_staff s
    WHERE coalesce(s.can_support, true)
    LIMIT 10
  LOOP
    PERFORM public.support_notify_ticket_v1(
      s_uid,
      NEW.public_ref,
      'تذكرة دعم جديدة',
      'رقم التذكرة ' || NEW.public_ref || ' بانتظار الاستلام.',
      'Ticket ' || NEW.public_ref || ' is waiting to be received.'
    );
  END LOOP;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS support_staff_new_ticket ON public.regc_user_complaints;
CREATE TRIGGER support_staff_new_ticket
AFTER INSERT ON public.regc_user_complaints
FOR EACH ROW
EXECUTE FUNCTION public.support_staff_new_ticket_v1();

CREATE OR REPLACE FUNCTION public.support_dismiss_ticket_notice_v1(p_public_ref text)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_ref text := regexp_replace(coalesce(p_public_ref, ''), '\D', '', 'g');
  v_count integer := 0;
BEGIN
  IF v_uid IS NULL OR length(v_ref) < 8 THEN
    RETURN 0;
  END IF;
  UPDATE public.in_app_notifications
  SET is_read = true
  WHERE user_id = v_uid
    AND is_read = false
    AND type = 'support_ticket'
    AND coalesce(data->>'public_ref', '') = v_ref;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.support_notify_ticket_v1(uuid, text, text, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_block_duplicate_ticket_v1() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_ticket_event_notify_v1() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_staff_new_ticket_v1() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.support_dismiss_ticket_notice_v1(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.support_dismiss_ticket_notice_v1(text) TO authenticated, service_role;
