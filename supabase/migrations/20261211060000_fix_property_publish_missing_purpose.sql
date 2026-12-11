-- النشر كان يسقط بـ: record "new" has no field "purpose" (42703).
-- جدول properties لا يملك عمود purpose (الغرض يبقى في payload_json).
-- دالة منع التكرار التي أُعيدت في 20261207013000 كانت تقرأ NEW.purpose
-- و p.purpose مباشرة، فتفشل كل INSERT/UPDATE يطلق المحفّز.
-- to_jsonb يُرجع المفتاح فقط إن كان العمود موجوداً.

BEGIN;

CREATE OR REPLACE FUNCTION public.prevent_duplicate_property_publish()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_new jsonb := to_jsonb(NEW);
  v_area numeric := coalesce(NEW.area, 0);
  v_purpose text := lower(btrim(coalesce(v_new->>'purpose', '')));
  v_deed text := btrim(coalesce(NEW.deed_number, ''));
BEGIN
  IF coalesce(NEW.deleted_by_user, false) THEN
    RETURN NEW;
  END IF;
  IF EXISTS (
    SELECT 1
    FROM public.properties p
    WHERE p.id <> coalesce(NEW.id, '00000000-0000-0000-0000-000000000000'::uuid)
      AND p.owner_id = NEW.owner_id
      AND coalesce(p.deleted_by_user, false) = false
      AND lower(btrim(coalesce(p.title, ''))) = lower(btrim(coalesce(NEW.title, '')))
      AND lower(btrim(coalesce(p.city, ''))) = lower(btrim(coalesce(NEW.city, '')))
      AND round(coalesce(p.price, 0)::numeric, 2) = round(coalesce(NEW.price, 0)::numeric, 2)
      AND round(coalesce(p.area, 0)::numeric, 2) = round(v_area::numeric, 2)
      AND (
        v_deed = ''
        OR nullif(btrim(coalesce(p.deed_number, '')), '') IS NULL
        OR btrim(coalesce(p.deed_number, '')) = v_deed
      )
      AND (
        v_purpose = ''
        OR lower(btrim(coalesce(to_jsonb(p)->>'purpose', ''))) IN ('', v_purpose)
      )
      AND p.created_at > (timezone('utc', now()) - interval '72 hours')
  ) THEN
    RAISE EXCEPTION 'duplicate_listing_content'
      USING ERRCODE = '23505';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.prevent_duplicate_property_publish() FROM PUBLIC;

COMMIT;
