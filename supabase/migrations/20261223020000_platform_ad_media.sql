BEGIN;

-- Separate from user listing media and from the legacy ads write policies.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('platform-ads', 'platform-ads', false, 26214400,
        ARRAY['image/jpeg','image/png','image/webp','video/mp4','video/webm','application/pdf'])
ON CONFLICT (id) DO UPDATE SET public = false, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

CREATE OR REPLACE FUNCTION public.can_manage_platform_ads()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT auth.uid() IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.platform_staff s
    WHERE s.user_id = auth.uid() AND coalesce(s.is_active, true)
      AND (coalesce(s.is_owner, false) OR coalesce(s.can_ads, false)
           OR coalesce(s.can_moderate, false))
  );
$$;
REVOKE ALL ON FUNCTION public.can_manage_platform_ads() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.can_manage_platform_ads() TO anon, authenticated;

CREATE POLICY platform_ads_staff_read ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'platform-ads' AND public.can_manage_platform_ads());
CREATE POLICY platform_ads_staff_insert ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'platform-ads' AND public.can_manage_platform_ads()
    AND name ~ ('^' || auth.uid()::text || '/[0-9]+\.(jpg|jpeg|png|webp|mp4|webm|pdf)$')
  );
CREATE POLICY platform_ads_staff_delete ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'platform-ads' AND public.can_manage_platform_ads()
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

CREATE TABLE public.platform_ad_media (
  ad_id uuid PRIMARY KEY REFERENCES public.ads(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('image', 'video', 'pdf')),
  object_path text NOT NULL,
  alt_ar text NOT NULL DEFAULT '',
  alt_en text NOT NULL DEFAULT '',
  social_url text
);
ALTER TABLE public.platform_ad_media ENABLE ROW LEVEL SECURITY;
CREATE POLICY platform_ad_media_public_read ON public.platform_ad_media FOR SELECT TO anon, authenticated
  USING (EXISTS (SELECT 1 FROM public.ads a WHERE a.id = ad_id AND a.is_active AND a.deleted_at IS NULL));
GRANT SELECT ON public.platform_ad_media TO anon, authenticated;

CREATE POLICY platform_ads_published_read ON storage.objects FOR SELECT TO anon, authenticated
  USING (
    bucket_id = 'platform-ads' AND EXISTS (
      SELECT 1
      FROM public.platform_ad_media m
      JOIN public.ads a ON a.id = m.ad_id
      WHERE m.object_path = storage.objects.name
        AND a.is_active AND a.deleted_at IS NULL
    )
  );

REVOKE ALL ON FUNCTION public.platform_staff_upsert_login_ad(text,text,text,text,text,text,uuid,text)
  FROM PUBLIC, anon, authenticated;

COMMIT;
