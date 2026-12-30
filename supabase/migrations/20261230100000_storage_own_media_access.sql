-- Storage: uploads that need more than the existing INSERT policies.
-- 1) Upsert (profile photo, occasion theme) also needs SELECT on the object.
-- 2) Photographer certificates and shoot deliveries had no INSERT policy.

BEGIN;

DROP POLICY IF EXISTS "own_media_select" ON storage.objects;
CREATE POLICY "own_media_select"
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id IN ('property-images', 'property-videos')
  AND (
    name ~~ ((auth.uid())::text || '/%')
    OR name ~~ ('user-avatars/' || (auth.uid())::text || '/%')
    OR name ~~ ('photographer/' || (auth.uid())::text || '/%')
  )
);

DROP POLICY IF EXISTS "photographer_media_insert_own" ON storage.objects;
CREATE POLICY "photographer_media_insert_own"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id IN ('property-images', 'property-videos')
  AND name ~~ ('photographer/' || (auth.uid())::text || '/%')
);

DROP POLICY IF EXISTS "occasion_theme_media_staff" ON storage.objects;
CREATE POLICY "occasion_theme_media_staff"
ON storage.objects
FOR ALL
TO authenticated
USING (
  bucket_id = 'property-images'
  AND name ~~ 'occasion-themes/%'
  AND public.is_platform_staff(auth.uid())
)
WITH CHECK (
  bucket_id = 'property-images'
  AND name ~~ 'occasion-themes/%'
  AND public.is_platform_staff(auth.uid())
);

COMMIT;
