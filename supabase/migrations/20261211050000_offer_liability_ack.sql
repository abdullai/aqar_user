-- إقرار المسوق عند إرسال العرض: يُحفظ لدى الإدارة مع الاسم والمعلن والطلب.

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

ALTER TABLE public.listing_offer_liability_acks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS listing_offer_liability_acks_staff
  ON public.listing_offer_liability_acks;
CREATE POLICY listing_offer_liability_acks_staff
  ON public.listing_offer_liability_acks
  FOR SELECT TO authenticated
  USING (public.is_platform_staff());

REVOKE INSERT, UPDATE, DELETE
  ON public.listing_offer_liability_acks
  FROM PUBLIC, anon, authenticated;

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

  RETURN jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.record_listing_offer_liability_ack(uuid, uuid, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_listing_offer_liability_ack(uuid, uuid, text, text)
  TO authenticated;

COMMIT;
