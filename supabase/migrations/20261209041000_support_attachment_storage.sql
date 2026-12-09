-- مرفقات الدعم: حساب مسجّل تحت support-uploads/{uid}/ وزائر تحت support-guest/.

DROP POLICY IF EXISTS "support_uploads_insert_owner" ON storage.objects;
CREATE POLICY "support_uploads_insert_owner"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'property-images'
  AND name ~~ ('support-uploads/' || (auth.uid())::text || '/%')
);

DROP POLICY IF EXISTS "support_guest_insert" ON storage.objects;
CREATE POLICY "support_guest_insert"
ON storage.objects
FOR INSERT
TO anon, authenticated
WITH CHECK (
  bucket_id = 'property-images'
  AND name ~~ 'support-guest/%'
);

DROP POLICY IF EXISTS "support_uploads_read" ON storage.objects;
CREATE POLICY "support_uploads_read"
ON storage.objects
FOR SELECT
TO anon, authenticated
USING (
  bucket_id = 'property-images'
  AND (
    name ~~ 'support-guest/%'
    OR name ~~ 'support-uploads/%'
  )
);
