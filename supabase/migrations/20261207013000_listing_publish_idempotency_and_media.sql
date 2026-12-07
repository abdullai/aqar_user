-- Idempotent listing publish + keep cover/video/tour attached to the same row.
-- 1) Broader storage write for the owner's prefix (fixes 403 on nested paths).
-- 2) Block identical active listing_requests / properties (not only deed match).
-- 3) Copy request payload media onto the preview property whenever payload changes.

BEGIN;

DROP POLICY IF EXISTS "listing_images_insert_own_uid_any_prefix" ON storage.objects;
CREATE POLICY "listing_images_insert_own_uid_any_prefix"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'property-images'
  AND name ~~ ((auth.uid())::text || '/%')
);

DROP POLICY IF EXISTS "listing_images_update_own_uid_any_prefix" ON storage.objects;
CREATE POLICY "listing_images_update_own_uid_any_prefix"
ON storage.objects
FOR UPDATE
TO authenticated
USING (
  bucket_id = 'property-images'
  AND name ~~ ((auth.uid())::text || '/%')
)
WITH CHECK (
  bucket_id = 'property-images'
  AND name ~~ ((auth.uid())::text || '/%')
);

DROP POLICY IF EXISTS "listing_images_delete_own_uid_any_prefix" ON storage.objects;
CREATE POLICY "listing_images_delete_own_uid_any_prefix"
ON storage.objects
FOR DELETE
TO authenticated
USING (
  bucket_id = 'property-images'
  AND name ~~ ((auth.uid())::text || '/%')
);

CREATE OR REPLACE FUNCTION public._listing_content_fingerprint(
  p_owner uuid,
  p_title text,
  p_city text,
  p_price numeric,
  p_area numeric,
  p_purpose text,
  p_deed text
) RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT md5(
    coalesce(p_owner::text, '') || '|' ||
    lower(btrim(coalesce(p_title, ''))) || '|' ||
    lower(btrim(coalesce(p_city, ''))) || '|' ||
    round(coalesce(p_price, 0)::numeric, 2)::text || '|' ||
    round(coalesce(p_area, 0)::numeric, 2)::text || '|' ||
    lower(btrim(coalesce(p_purpose, ''))) || '|' ||
    btrim(coalesce(p_deed, ''))
  );
$$;

CREATE OR REPLACE FUNCTION public.prevent_duplicate_property_publish()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_area numeric := coalesce(NEW.area, 0);
  v_purpose text := lower(btrim(coalesce(NEW.purpose, '')));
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
        OR lower(btrim(coalesce(p.purpose, ''))) IN ('', v_purpose)
      )
      AND p.created_at > (timezone('utc', now()) - interval '72 hours')
  ) THEN
    RAISE EXCEPTION 'duplicate_listing_content'
      USING ERRCODE = '23505';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.prevent_duplicate_listing_request()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  incoming jsonb := coalesce(
    public._jsonb_loose_to_object(NEW.payload_json),
    '{}'::jsonb
  );
  v_area numeric;
  v_deed text := btrim(coalesce(incoming->>'deed_number', ''));
BEGIN
  IF coalesce(NEW.status, '') IN ('cancelled', 'canceled', 'rejected', 'deleted') THEN
    RETURN NEW;
  END IF;
  BEGIN
    v_area := coalesce(nullif(btrim(coalesce(incoming->>'area', '')), '')::numeric, 0);
  EXCEPTION WHEN OTHERS THEN
    v_area := 0;
  END;
  IF EXISTS (
    SELECT 1
    FROM public.listing_requests r
    CROSS JOIN LATERAL (
      SELECT coalesce(public._jsonb_loose_to_object(r.payload_json), '{}'::jsonb) AS data
    ) j
    WHERE r.id <> coalesce(NEW.id, '00000000-0000-0000-0000-000000000000'::uuid)
      AND r.owner_id = NEW.owner_id
      AND coalesce(r.status, '') NOT IN ('cancelled', 'canceled', 'rejected', 'deleted')
      AND lower(btrim(coalesce(r.title, ''))) = lower(btrim(coalesce(NEW.title, '')))
      AND lower(btrim(coalesce(r.city, ''))) = lower(btrim(coalesce(NEW.city, '')))
      AND round(coalesce(r.price, 0)::numeric, 2) = round(coalesce(NEW.price, 0)::numeric, 2)
      AND round(
        coalesce(
          nullif(btrim(coalesce(j.data->>'area', '')), '')::numeric,
          0
        ),
        2
      ) = round(v_area, 2)
      AND (
        v_deed = ''
        OR nullif(btrim(coalesce(j.data->>'deed_number', '')), '') IS NULL
        OR btrim(coalesce(j.data->>'deed_number', '')) = v_deed
      )
      AND r.created_at > (timezone('utc', now()) - interval '72 hours')
  ) THEN
    RAISE EXCEPTION 'duplicate_listing_content' USING ERRCODE = '23505';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_listing_request_media_to_preview()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
SET row_security = off
AS $$
DECLARE
  v_pid uuid := NEW.preview_property_id;
  v_payload jsonb := coalesce(
    public._jsonb_loose_to_object(NEW.payload_json),
    public._jsonb_loose_to_object(NEW.payload),
    '{}'::jsonb
  );
  v_guidance jsonb := '{}'::jsonb;
  v_images jsonb := '[]'::jsonb;
  v_item jsonb;
  v_path text;
  v_first_image text;
  v_video text;
  v_tour text;
  v_sort_order bigint;
BEGIN
  IF v_pid IS NULL THEN
    SELECT p.id INTO v_pid
    FROM public.properties p
    WHERE p.request_id = NEW.id
    ORDER BY p.created_at DESC
    LIMIT 1;
  END IF;
  IF v_pid IS NULL THEN
    RETURN NEW;
  END IF;

  v_guidance := CASE
    WHEN jsonb_typeof(v_payload -> 'listing_guidance') = 'object'
    THEN v_payload -> 'listing_guidance'
    ELSE '{}'::jsonb
  END;

  v_images := coalesce(
    nullif(v_payload -> 'request_image_paths', '[]'::jsonb),
    nullif(v_payload -> 'image_paths', '[]'::jsonb),
    nullif(v_payload -> 'image_urls', '[]'::jsonb),
    nullif(v_payload -> 'images', '[]'::jsonb),
    nullif(v_guidance -> 'image_paths', '[]'::jsonb),
    '[]'::jsonb
  );
  IF jsonb_typeof(v_images) = 'string' THEN
    BEGIN
      v_images := (v_images #>> '{}')::jsonb;
    EXCEPTION WHEN OTHERS THEN
      v_images := '[]'::jsonb;
    END;
  END IF;
  IF jsonb_typeof(v_images) <> 'array' THEN
    v_images := '[]'::jsonb;
  END IF;

  v_video := coalesce(
    nullif(trim(v_payload ->> 'request_video_path'), ''),
    nullif(trim(v_payload ->> 'video_url'), ''),
    nullif(trim(v_guidance ->> 'video_path'), '')
  );
  v_tour := coalesce(
    nullif(trim(v_payload ->> 'virtual_tour_url'), ''),
    nullif(trim(v_payload ->> 'tour_url'), ''),
    nullif(trim(v_guidance ->> 'virtual_tour_url'), '')
  );

  FOR v_item, v_sort_order IN
    SELECT item.value, item.ordinality
    FROM jsonb_array_elements(v_images) WITH ORDINALITY AS item(value, ordinality)
  LOOP
    v_path := CASE
      WHEN jsonb_typeof(v_item) = 'object'
      THEN coalesce(v_item ->> 'path', v_item ->> 'url', v_item ->> 'file_name', '')
      ELSE coalesce(v_item #>> '{}', '')
    END;
    v_path := nullif(trim(v_path), '');
    IF v_path IS NULL THEN
      CONTINUE;
    END IF;
    IF v_first_image IS NULL THEN
      v_first_image := v_path;
    END IF;
    INSERT INTO public.property_images (property_id, path, file_name, sort_order)
    SELECT v_pid, v_path, regexp_replace(v_path, '^.*/', ''), (v_sort_order - 1)::integer
    WHERE NOT EXISTS (
      SELECT 1
      FROM public.property_images pi
      WHERE pi.property_id = v_pid
        AND lower(trim(coalesce(pi.path, pi.file_name, ''))) = lower(trim(v_path))
    );
  END LOOP;

  UPDATE public.properties p
  SET
    image_url = coalesce(v_first_image, nullif(trim(p.image_url), '')),
    video_url = coalesce(nullif(trim(v_video), ''), nullif(trim(p.video_url), '')),
    virtual_tour_url = coalesce(nullif(trim(v_tour), ''), nullif(trim(p.virtual_tour_url), '')),
    listing_guidance = CASE
      WHEN jsonb_typeof(p.listing_guidance) = 'object'
      THEN p.listing_guidance || v_guidance ||
        CASE
          WHEN v_first_image IS NOT NULL THEN jsonb_build_object('image_paths', v_images)
          ELSE '{}'::jsonb
        END
      ELSE v_guidance
    END,
    default_cover_used = CASE
      WHEN v_first_image IS NOT NULL OR v_video IS NOT NULL OR v_tour IS NOT NULL
      THEN false
      ELSE p.default_cover_used
    END,
    updated_at = now()
  WHERE p.id = v_pid;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_listing_request_media_to_preview
  ON public.listing_requests;
CREATE TRIGGER trg_sync_listing_request_media_to_preview
AFTER INSERT OR UPDATE OF payload_json, payload, preview_property_id
ON public.listing_requests
FOR EACH ROW
EXECUTE FUNCTION public.sync_listing_request_media_to_preview();

REVOKE ALL ON FUNCTION public._listing_content_fingerprint(uuid, text, text, numeric, numeric, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.sync_listing_request_media_to_preview() FROM PUBLIC;

COMMIT;
