-- أرشيف إقرارات العروض للإدارة: بحث برقم الإعلان، مشاهدة، وأرشفة.

BEGIN;

CREATE TABLE IF NOT EXISTS public.listing_offer_liability_acks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL,
  offer_id uuid,
  marketer_id uuid NOT NULL,
  marketer_legal_name text NOT NULL,
  advertiser_legal_name text NOT NULL,
  acknowledged_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.listing_offer_liability_acks
  ADD COLUMN IF NOT EXISTS seen_at timestamptz,
  ADD COLUMN IF NOT EXISTS seen_by uuid,
  ADD COLUMN IF NOT EXISTS archived_at timestamptz,
  ADD COLUMN IF NOT EXISTS archive_reason text;

CREATE OR REPLACE FUNCTION public.record_listing_offer_liability_ack(
  p_request_id uuid,
  p_offer_id uuid,
  p_marketer_legal_name text,
  p_advertiser_legal_name text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
SET row_security = off
AS $$
DECLARE
  uid uuid := auth.uid();
  v_amount numeric;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'auth_required';
  END IF;
  IF coalesce(trim(p_marketer_legal_name), '') = '' THEN
    RAISE EXCEPTION 'marketer_name_required';
  END IF;

  INSERT INTO public.listing_offer_liability_acks (
    request_id,
    offer_id,
    marketer_id,
    marketer_legal_name,
    advertiser_legal_name
  ) VALUES (
    p_request_id,
    p_offer_id,
    uid,
    trim(p_marketer_legal_name),
    coalesce(trim(p_advertiser_legal_name), '')
  );

  SELECT o.offer_amount INTO v_amount
  FROM public.listing_offers o
  WHERE o.id = p_offer_id;

  IF v_amount IS NOT NULL AND v_amount > 0 THEN
    UPDATE public.listing_requests r
       SET marketing_commission_amount = v_amount,
           updated_at = now()
     WHERE r.id = p_request_id
       AND lower(coalesce(r.marketing_commission_kind, 'none')) = 'none';
  END IF;

  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.staff_list_offer_liability_acks(
  p_query text DEFAULT '',
  p_include_archived boolean DEFAULT false
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
SET row_security = off
AS $$
DECLARE
  uid uuid := auth.uid();
  q text := lower(trim(coalesce(p_query, '')));
BEGIN
  IF uid IS NULL OR NOT public.is_platform_staff() THEN
    RAISE EXCEPTION 'staff_required';
  END IF;

  RETURN coalesce((
    SELECT jsonb_agg(row_to_json(x) ORDER BY x.acknowledged_at DESC)
    FROM (
      SELECT
        a.id,
        a.request_id,
        a.offer_id,
        a.marketer_id,
        a.marketer_legal_name,
        a.advertiser_legal_name,
        a.acknowledged_at,
        a.seen_at,
        a.archived_at,
        a.archive_reason,
        coalesce(lr.listing_request_public_code, '') AS listing_code,
        coalesce(lr.title, '') AS listing_title,
        coalesce(lr.workflow_stage, '') AS workflow_stage,
        o.offer_amount
      FROM public.listing_offer_liability_acks a
      LEFT JOIN public.listing_requests lr ON lr.id = a.request_id
      LEFT JOIN public.listing_offers o ON o.id = a.offer_id
      WHERE (p_include_archived OR a.archived_at IS NULL)
        AND (
          q = ''
          OR lower(coalesce(lr.listing_request_public_code, '')) LIKE '%' || q || '%'
          OR lower(a.marketer_legal_name) LIKE '%' || q || '%'
          OR lower(a.advertiser_legal_name) LIKE '%' || q || '%'
          OR a.request_id::text = q
        )
      ORDER BY a.acknowledged_at DESC
      LIMIT 200
    ) x
  ), '[]'::jsonb);
END;
$$;

CREATE OR REPLACE FUNCTION public.staff_mark_offer_liability_ack(
  p_id uuid,
  p_seen boolean DEFAULT true,
  p_archive boolean DEFAULT false,
  p_reason text DEFAULT ''
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
SET row_security = off
AS $$
DECLARE
  uid uuid := auth.uid();
BEGIN
  IF uid IS NULL OR NOT public.is_platform_staff() THEN
    RAISE EXCEPTION 'staff_required';
  END IF;

  UPDATE public.listing_offer_liability_acks
     SET seen_at = CASE WHEN p_seen AND seen_at IS NULL THEN now() ELSE seen_at END,
         seen_by = CASE WHEN p_seen AND seen_by IS NULL THEN uid ELSE seen_by END,
         archived_at = CASE
           WHEN p_archive THEN coalesce(archived_at, now())
           ELSE archived_at
         END,
         archive_reason = CASE
           WHEN p_archive AND trim(coalesce(p_reason, '')) <> '' THEN trim(p_reason)
           ELSE archive_reason
         END
   WHERE id = p_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.record_listing_offer_liability_ack(uuid, uuid, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_listing_offer_liability_ack(uuid, uuid, text, text)
  TO authenticated;

REVOKE ALL ON FUNCTION public.staff_list_offer_liability_acks(text, boolean)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_list_offer_liability_acks(text, boolean)
  TO authenticated;

REVOKE ALL ON FUNCTION public.staff_mark_offer_liability_ack(uuid, boolean, boolean, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_mark_offer_liability_ack(uuid, boolean, boolean, text)
  TO authenticated;

COMMIT;
