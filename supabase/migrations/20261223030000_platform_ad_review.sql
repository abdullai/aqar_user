BEGIN;

-- Only ads in this registry are platform-managed. Preserve legacy staff ads;
-- ordinary users' existing ad rows remain outside the platform login feed.
CREATE TABLE public.platform_ad_publications (
  ad_id uuid PRIMARY KEY REFERENCES public.ads(id) ON DELETE CASCADE
);
INSERT INTO public.platform_ad_publications (ad_id)
SELECT a.id FROM public.ads a
WHERE a.created_by IS NULL OR EXISTS (
  SELECT 1 FROM public.platform_staff s WHERE s.user_id = a.created_by
);
ALTER TABLE public.platform_ad_publications ENABLE ROW LEVEL SECURITY;
CREATE POLICY platform_ad_publications_read ON public.platform_ad_publications FOR SELECT TO anon, authenticated USING (true);
GRANT SELECT ON public.platform_ad_publications TO anon, authenticated;

DROP POLICY platform_ad_media_public_read ON public.platform_ad_media;
CREATE POLICY platform_ad_media_public_read ON public.platform_ad_media
  FOR SELECT TO anon, authenticated
  USING (EXISTS (
    SELECT 1
    FROM public.platform_ad_publications p
    JOIN public.ads a ON a.id = p.ad_id
    WHERE p.ad_id = platform_ad_media.ad_id
      AND a.is_active AND a.deleted_at IS NULL
  ));

-- A published platform ad cannot be changed through legacy client-side ad
-- write policies; only the security-definer review workflow may change it.
CREATE POLICY platform_ads_no_direct_update ON public.ads AS RESTRICTIVE FOR UPDATE TO authenticated
  USING (NOT EXISTS (SELECT 1 FROM public.platform_ad_publications p WHERE p.ad_id = ads.id))
  WITH CHECK (NOT EXISTS (SELECT 1 FROM public.platform_ad_publications p WHERE p.ad_id = ads.id));
CREATE POLICY platform_ads_no_direct_delete ON public.ads AS RESTRICTIVE FOR DELETE TO authenticated
  USING (NOT EXISTS (SELECT 1 FROM public.platform_ad_publications p WHERE p.ad_id = ads.id));

-- A submitted change is a snapshot: an existing live ad is not modified until
-- a platform administrator approves it.
CREATE TABLE public.platform_ad_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ad_id uuid REFERENCES public.ads(id) ON DELETE CASCADE,
  submitted_by uuid NOT NULL REFERENCES auth.users(id),
  submitted_at timestamptz NOT NULL DEFAULT now(),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  reviewed_by uuid REFERENCES auth.users(id),
  reviewed_at timestamptz,
  title_ar text NOT NULL,
  title_en text NOT NULL,
  subtitle_ar text NOT NULL DEFAULT '',
  subtitle_en text NOT NULL DEFAULT '',
  image_url text,
  link_url text,
  placement text NOT NULL,
  kind text,
  object_path text,
  alt_ar text,
  alt_en text,
  social_url text
);
CREATE UNIQUE INDEX platform_ad_one_pending_update
  ON public.platform_ad_reviews (ad_id) WHERE status = 'pending' AND ad_id IS NOT NULL;
ALTER TABLE public.platform_ad_reviews ENABLE ROW LEVEL SECURITY;
CREATE POLICY platform_ad_reviews_staff_read ON public.platform_ad_reviews FOR SELECT TO authenticated
  USING (public.can_manage_platform_ads());
GRANT SELECT ON public.platform_ad_reviews TO authenticated;

CREATE FUNCTION public.platform_ad_media_in_use(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.platform_ad_media WHERE object_path = p_path)
      OR EXISTS (SELECT 1 FROM public.platform_ad_reviews WHERE object_path = p_path AND status = 'pending');
$$;
REVOKE ALL ON FUNCTION public.platform_ad_media_in_use(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.platform_ad_media_in_use(text) TO authenticated;

CREATE FUNCTION public.platform_ad_media_is_valid(p_kind text, p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM storage.objects o
    WHERE o.bucket_id = 'platform-ads' AND o.name = p_path
      AND CASE WHEN o.metadata->>'size' ~ '^[0-9]+$' THEN
        (o.metadata->>'size')::numeric > 0 AND
        (o.metadata->>'size')::numeric <= CASE WHEN p_kind = 'video' THEN 26214400 ELSE 10485760 END
      ELSE false END
      AND ((p_kind = 'image' AND (
               (o.name ~ '\.(jpg|jpeg)$' AND o.metadata->>'mimetype' = 'image/jpeg')
            OR (o.name ~ '\.png$' AND o.metadata->>'mimetype' = 'image/png')
            OR (o.name ~ '\.webp$' AND o.metadata->>'mimetype' = 'image/webp')))
        OR (p_kind = 'video' AND (
               (o.name ~ '\.mp4$' AND o.metadata->>'mimetype' = 'video/mp4')
            OR (o.name ~ '\.webm$' AND o.metadata->>'mimetype' = 'video/webm')))
        OR (p_kind = 'pdf' AND o.name ~ '\.pdf$' AND o.metadata->>'mimetype' = 'application/pdf'))
  );
$$;
REVOKE ALL ON FUNCTION public.platform_ad_media_is_valid(text,text) FROM PUBLIC;

-- Existing permissive policies in a deployment must not grant access to this
-- bucket to anonymous users or to non-ad staff.
CREATE POLICY platform_ads_guard_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (bucket_id <> 'platform-ads' OR (
    public.can_manage_platform_ads()
    AND name ~ ('^' || auth.uid()::text || '/[0-9]+\.(jpg|jpeg|png|webp|mp4|webm|pdf)$')
  ));
CREATE POLICY platform_ads_guard_select ON storage.objects AS RESTRICTIVE FOR SELECT TO anon, authenticated
  USING (bucket_id <> 'platform-ads' OR public.can_manage_platform_ads() OR EXISTS (
    SELECT 1
    FROM public.platform_ad_media m
    JOIN public.platform_ad_publications p ON p.ad_id = m.ad_id
    JOIN public.ads a ON a.id = m.ad_id
    WHERE m.object_path = storage.objects.name
      AND a.is_active AND a.deleted_at IS NULL
  ));
CREATE POLICY platform_ads_guard_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO authenticated
  USING (bucket_id <> 'platform-ads') WITH CHECK (bucket_id <> 'platform-ads');
CREATE POLICY platform_ads_guard_delete ON storage.objects AS RESTRICTIVE FOR DELETE TO authenticated
  USING (bucket_id <> 'platform-ads' OR (
    public.can_manage_platform_ads() AND (storage.foldername(name))[1] = auth.uid()::text
    AND NOT public.platform_ad_media_in_use(name)
  ));
CREATE POLICY platform_ads_anon_no_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO anon
  WITH CHECK (bucket_id <> 'platform-ads');
CREATE POLICY platform_ads_anon_no_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO anon
  USING (bucket_id <> 'platform-ads') WITH CHECK (bucket_id <> 'platform-ads');
CREATE POLICY platform_ads_anon_no_delete ON storage.objects AS RESTRICTIVE FOR DELETE TO anon
  USING (bucket_id <> 'platform-ads');

-- The old direct-publish RPC remains callable by the privileged review
-- function, but no longer by logged-in clients.
REVOKE ALL ON FUNCTION public.platform_staff_upsert_login_ad(text,text,text,text,text,text,uuid,text) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.platform_staff_save_ad_media(
  p_title_ar text, p_title_en text, p_subtitle_ar text, p_subtitle_en text,
  p_image_url text, p_link_url text, p_id uuid, p_placement text,
  p_kind text, p_object_path text, p_alt_ar text, p_alt_en text, p_social_url text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  review_id uuid;
BEGIN
  IF NOT public.can_manage_platform_ads() THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  IF nullif(trim(p_title_ar), '') IS NULL OR nullif(trim(p_title_en), '') IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'titles_required');
  END IF;
  IF p_placement NOT IN ('login', 'in_app', 'team', 'support_card') OR p_placement IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_placement');
  END IF;
  IF (nullif(trim(p_image_url), '') IS NOT NULL AND p_image_url !~* '^https://[^/@[:space:]]+([/?#][^[:space:]]*)?$')
     OR (nullif(trim(p_link_url), '') IS NOT NULL AND p_link_url !~* '^https://[^/@[:space:]]+([/?#][^[:space:]]*)?$')
     OR (nullif(trim(p_social_url), '') IS NOT NULL AND p_social_url !~* '^https://[^/@[:space:]]+([/?#][^[:space:]]*)?$') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'https_required');
  END IF;
  IF p_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.ads a
      JOIN public.platform_ad_publications p ON p.ad_id = a.id
    WHERE a.id = p_id AND a.deleted_at IS NULL
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'ad_not_found');
  END IF;
  IF p_object_path IS NOT NULL THEN
    IF p_kind IS NULL OR p_kind NOT IN ('image', 'video', 'pdf')
       OR nullif(trim(p_alt_ar), '') IS NULL OR nullif(trim(p_alt_en), '') IS NULL
       OR NOT public.platform_ad_media_is_valid(p_kind, p_object_path)
       OR (p_kind = 'image' AND (p_image_url IS NULL OR
            right(p_image_url, length('/storage/v1/object/public/platform-ads/' || p_object_path))
              <> '/storage/v1/object/public/platform-ads/' || p_object_path))
       OR (p_kind <> 'image' AND nullif(trim(p_image_url), '') IS NOT NULL) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'invalid_media');
    END IF;
  ELSIF p_kind IS NOT NULL OR nullif(trim(p_social_url), '') IS NOT NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_media');
  END IF;
  BEGIN
    INSERT INTO public.platform_ad_reviews (
      ad_id, submitted_by, title_ar, title_en, subtitle_ar, subtitle_en, image_url,
      link_url, placement, kind, object_path, alt_ar, alt_en, social_url
    ) VALUES (
      p_id, auth.uid(), trim(p_title_ar), trim(p_title_en), coalesce(p_subtitle_ar, ''),
      coalesce(p_subtitle_en, ''), nullif(trim(p_image_url), ''), nullif(trim(p_link_url), ''),
      p_placement, p_kind, p_object_path, p_alt_ar, p_alt_en, nullif(trim(p_social_url), '')
    ) RETURNING id INTO review_id;
  EXCEPTION WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'error', 'review_already_pending');
  END;
  PERFORM public._staff_audit('submit_ad_review', 'platform_ad_reviews', review_id::text, '{}'::jsonb);
  RETURN jsonb_build_object('ok', true, 'id', review_id, 'status', 'pending');
END;
$$;
REVOKE ALL ON FUNCTION public.platform_staff_save_ad_media(text,text,text,text,text,text,uuid,text,text,text,text,text,text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.platform_staff_save_ad_media(text,text,text,text,text,text,uuid,text,text,text,text,text,text)
  TO authenticated;

CREATE FUNCTION public.platform_staff_review_ad(p_review_id uuid, p_approve boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  draft public.platform_ad_reviews%ROWTYPE;
  result jsonb;
  saved_id uuid;
BEGIN
  IF NOT public.can_manage_platform_ads() OR NOT public._staff_can_grant(auth.uid()) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  IF p_approve IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_decision');
  END IF;
  SELECT * INTO draft FROM public.platform_ad_reviews WHERE id = p_review_id FOR UPDATE;
  IF NOT FOUND OR draft.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'review_not_pending');
  END IF;
  IF p_approve THEN
    IF draft.object_path IS NOT NULL AND NOT public.platform_ad_media_is_valid(draft.kind, draft.object_path) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'media_missing_or_invalid');
    END IF;
    result := public.platform_staff_upsert_login_ad(
      draft.title_ar, draft.title_en, draft.subtitle_ar, draft.subtitle_en,
      draft.image_url, draft.link_url, draft.ad_id, draft.placement);
    IF coalesce((result->>'ok')::boolean, false) IS NOT TRUE OR result->>'id' IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'ad_not_saved');
    END IF;
    saved_id := (result->>'id')::uuid;
    INSERT INTO public.platform_ad_publications (ad_id) VALUES (saved_id)
      ON CONFLICT (ad_id) DO NOTHING;
    IF draft.object_path IS NULL THEN
      DELETE FROM public.platform_ad_media WHERE ad_id = saved_id;
    ELSE
      INSERT INTO public.platform_ad_media (ad_id, kind, object_path, alt_ar, alt_en, social_url)
      VALUES (saved_id, draft.kind, draft.object_path, draft.alt_ar, draft.alt_en, draft.social_url)
      ON CONFLICT (ad_id) DO UPDATE SET kind = excluded.kind, object_path = excluded.object_path,
        alt_ar = excluded.alt_ar, alt_en = excluded.alt_en, social_url = excluded.social_url;
    END IF;
  END IF;
  UPDATE public.platform_ad_reviews SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
    reviewed_by = auth.uid(), reviewed_at = now() WHERE id = draft.id;
  PERFORM public._staff_audit('review_ad', 'platform_ad_reviews', draft.id::text,
    jsonb_build_object('approved', p_approve, 'ad_id', saved_id));
  RETURN jsonb_build_object('ok', true, 'ad_id', saved_id);
END;
$$;
REVOKE ALL ON FUNCTION public.platform_staff_review_ad(uuid,boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.platform_staff_review_ad(uuid,boolean) TO authenticated;

COMMIT;
