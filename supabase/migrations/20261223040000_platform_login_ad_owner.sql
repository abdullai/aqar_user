BEGIN;

-- These fields are reserved for the platform feed. They do not themselves
-- schedule publication; until the feed enforces them, leave them NULL.
ALTER TABLE public.ads
  ADD COLUMN platform_starts_at timestamptz,
  ADD COLUMN platform_ends_at timestamptz,
  ADD CONSTRAINT platform_ads_schedule_order CHECK (
    platform_starts_at IS NULL OR platform_ends_at IS NULL
    OR platform_starts_at < platform_ends_at
  );

-- Preserve the existing validation and snapshot implementation, but make it
-- inaccessible to clients except through the wrapper below.
ALTER FUNCTION public.platform_staff_save_ad_media(text,text,text,text,text,text,uuid,text,text,text,text,text,text)
  RENAME TO _platform_staff_submit_ad_media;
REVOKE ALL ON FUNCTION public._platform_staff_submit_ad_media(text,text,text,text,text,text,uuid,text,text,text,text,text,text)
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.platform_staff_save_ad_media(
  p_title_ar text, p_title_en text, p_subtitle_ar text, p_subtitle_en text,
  p_image_url text, p_link_url text, p_id uuid, p_placement text,
  p_kind text, p_object_path text, p_alt_ar text, p_alt_en text, p_social_url text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_owner boolean;
  v_previous uuid;
  v_submission jsonb;
  v_decision jsonb;
BEGIN
  IF NOT public.can_manage_platform_ads() THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  SELECT EXISTS (
    SELECT 1 FROM public.platform_staff
    WHERE user_id = auth.uid() AND coalesce(is_active, true)
      AND coalesce(is_owner, false)
  ) INTO v_owner;

  IF NOT v_owner OR p_placement IS DISTINCT FROM 'login' THEN
    RETURN public._platform_staff_submit_ad_media(
      p_title_ar, p_title_en, p_subtitle_ar, p_subtitle_en, p_image_url,
      p_link_url, p_id, p_placement, p_kind, p_object_path, p_alt_ar,
      p_alt_en, p_social_url);
  END IF;

  -- An owner's replacement supersedes a pending update, atomically: any
  -- validation or publication failure rolls the rejection back as well.
  IF p_id IS NOT NULL THEN
    SELECT id INTO v_previous FROM public.platform_ad_reviews
      WHERE ad_id = p_id AND status = 'pending' FOR UPDATE;
    IF v_previous IS NOT NULL THEN
      v_decision := public.platform_staff_review_ad(v_previous, false);
      IF coalesce((v_decision->>'ok')::boolean, false) IS NOT TRUE THEN
        RAISE EXCEPTION 'could not supersede pending review: %', v_decision->>'error';
      END IF;
      PERFORM public._staff_audit('supersede_ad_review', 'platform_ad_reviews',
        v_previous::text, jsonb_build_object('reason', 'owner_immediate_change'));
    END IF;
  END IF;

  v_submission := public._platform_staff_submit_ad_media(
    p_title_ar, p_title_en, p_subtitle_ar, p_subtitle_en, p_image_url,
    p_link_url, p_id, p_placement, p_kind, p_object_path, p_alt_ar,
    p_alt_en, p_social_url);
  IF coalesce((v_submission->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'ad submission failed: %', v_submission->>'error';
  END IF;
  v_decision := public.platform_staff_review_ad((v_submission->>'id')::uuid, true);
  IF coalesce((v_decision->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'ad approval failed: %', v_decision->>'error';
  END IF;
  PERFORM public._staff_audit('owner_immediate_ad_approval', 'platform_ad_reviews',
    v_submission->>'id', jsonb_build_object(
      'reason', 'owner_immediate_change', 'ad_id', v_decision->>'ad_id'));
  RETURN v_submission || jsonb_build_object(
    'status', 'approved', 'ad_id', v_decision->>'ad_id');
END;
$$;
REVOKE ALL ON FUNCTION public.platform_staff_save_ad_media(text,text,text,text,text,text,uuid,text,text,text,text,text,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.platform_staff_save_ad_media(text,text,text,text,text,text,uuid,text,text,text,text,text,text)
  TO authenticated;

COMMIT;
