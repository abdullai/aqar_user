-- إشعار رقم التذكرة: يُحفظ لبريد التذكرة نفسه، ويظهر داخل الحساب إن وُجد.
-- فشل البريد أو الإشعار لا يمنع حفظ التذكرة.

CREATE TABLE IF NOT EXISTS public.support_receipt_outbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  complaint_id uuid NOT NULL,
  public_ref text NOT NULL UNIQUE,
  email text NOT NULL,
  subject_line text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'pending',
  attempt_count integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz
);

ALTER TABLE public.support_receipt_outbox ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.support_receipt_outbox FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.support_queue_receipt_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_email text := lower(left(trim(coalesce(NEW.details->>'guest_email', '')), 254));
  v_username text := '';
BEGIN
  IF NEW.public_ref IS NULL OR length(NEW.public_ref) <> 10 THEN
    RETURN NEW;
  END IF;

  IF position('@' IN v_email) > 1 THEN
    BEGIN
      INSERT INTO public.support_receipt_outbox (complaint_id, public_ref, email, subject_line)
      VALUES (NEW.id, NEW.public_ref, v_email, left(coalesce(NEW.subject, ''), 180))
      ON CONFLICT (public_ref) DO NOTHING;
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
  END IF;

  IF NEW.user_id IS NOT NULL THEN
    BEGIN
      SELECT coalesce(up.username, '') INTO v_username
      FROM public.users_profiles up
      WHERE up.user_id = NEW.user_id;
      INSERT INTO public.in_app_notifications (
        user_id, username, type, title, body, data, created_at, is_read
      ) VALUES (
        NEW.user_id,
        nullif(v_username, ''),
        'support_ticket',
        'تذكرة الدعم',
        'رقم تذكرتك ' || NEW.public_ref || '. احتفظ به وتابعه من الدعم برمز جوالك.',
        jsonb_build_object(
          'public_ref', NEW.public_ref,
          'title_en', 'Support ticket',
          'body_en', 'Your ticket number is ' || NEW.public_ref || '. Keep it and follow it from Support with your mobile code.'
        ),
        now(),
        false
      );
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS support_queue_receipt ON public.regc_user_complaints;
CREATE TRIGGER support_queue_receipt
AFTER INSERT ON public.regc_user_complaints
FOR EACH ROW
EXECUTE FUNCTION public.support_queue_receipt_v1();

REVOKE ALL ON FUNCTION public.support_queue_receipt_v1() FROM PUBLIC;
