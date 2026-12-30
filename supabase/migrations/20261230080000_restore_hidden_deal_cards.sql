BEGIN;

-- A card the bidder withdrew from once stays off Home until they restore it from
-- advanced search. A second withdrawal stays permanent.
CREATE OR REPLACE FUNCTION public._my_restorable_deal_cards()
RETURNS TABLE(kind text, card_id uuid)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT c.kind, c.card_id FROM public.deal_home_choices c
  WHERE c.user_id = auth.uid() AND c.cancellations = 1 AND c.state <> 'show'
    AND CASE WHEN c.kind = 'listing' THEN
      NOT EXISTS (SELECT 1 FROM public.reservations r
        WHERE r.user_id = c.user_id AND r.property_id = c.card_id
          AND (r.status IN ('pending','accepted','paid','completed')
            OR r.owner_rejected_at IS NOT NULL))
      AND NOT EXISTS (SELECT 1 FROM public.properties p
        WHERE p.id = c.card_id AND p.status = 'sold')
    ELSE
      NOT EXISTS (SELECT 1 FROM public.market_request_offers o
        WHERE o.offerer_id = c.user_id AND o.market_request_id = c.card_id
          AND (o.status IN ('submitted','accepted')
            OR o.owner_rejected_at IS NOT NULL))
      AND NOT EXISTS (SELECT 1 FROM public.market_property_requests m
        WHERE m.id = c.card_id AND m.status = 'completed')
    END;
$$;
REVOKE ALL ON FUNCTION public._my_restorable_deal_cards() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.set_my_deal_reappearance(p_kind text, p_card_id uuid, p_show boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  bidder uuid := auth.uid();
  choice public.deal_home_choices%ROWTYPE;
BEGIN
  IF bidder IS NULL OR p_show IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'visible', false);
  END IF;
  SELECT * INTO choice FROM public.deal_home_choices
    WHERE user_id = bidder AND kind = p_kind AND card_id = p_card_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'visible', false);
  END IF;
  IF p_show AND EXISTS (SELECT 1 FROM public._my_restorable_deal_cards() r
      WHERE r.kind = p_kind AND r.card_id = p_card_id) THEN
    UPDATE public.deal_home_choices SET state = 'show'
      WHERE user_id = bidder AND kind = p_kind AND card_id = p_card_id
      RETURNING * INTO choice;
  ELSIF choice.state = 'decide' THEN
    UPDATE public.deal_home_choices SET state = 'hide'
      WHERE user_id = bidder AND kind = p_kind AND card_id = p_card_id
      RETURNING * INTO choice;
  ELSIF choice.state = 'submitted' THEN
    RETURN jsonb_build_object('ok', false, 'visible', false);
  END IF;
  RETURN jsonb_build_object('ok', true, 'visible', choice.state = 'show');
END;
$$;

-- Completed listings: owner/advertiser, buyer and the listing's marketer.
DROP POLICY IF EXISTS completed_property_participants ON public.properties;
CREATE POLICY completed_property_participants ON public.properties AS RESTRICTIVE
  FOR SELECT TO authenticated, anon USING (
    lower(trim(coalesce(status, ''))) <> 'sold'
    OR auth.uid() = owner_id
    OR auth.uid() = sold_to_user_id
    OR auth.uid() = published_by_marketer_id
    OR auth.uid() = selected_marketer_id);

CREATE OR REPLACE FUNCTION public.get_my_deal_visibility()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH done AS (
    SELECT 'listing' AS kind, p.id FROM public.properties p
    WHERE p.status = 'sold' AND auth.uid() IN
      (p.owner_id, p.sold_to_user_id, p.published_by_marketer_id, p.selected_marketer_id)
    UNION ALL
    SELECT 'request', r.id FROM public.market_property_requests r
    WHERE r.status = 'completed' AND (r.requester_id = auth.uid()
      OR public._selected_request_bidder(r.id, r.selected_offer_id))
  ), hidden AS (
    SELECT kind, id FROM done
    UNION
    SELECT c.kind, c.card_id FROM public.deal_home_choices c
    WHERE c.user_id = auth.uid() AND (c.state <> 'show' OR c.cancellations <> 1)
  ), restorable AS (
    SELECT * FROM public._my_restorable_deal_cards()
  )
  SELECT jsonb_build_object(
    'hidden_listing_ids', ARRAY(SELECT id FROM hidden WHERE kind = 'listing'),
    'hidden_request_ids', ARRAY(SELECT id FROM hidden WHERE kind = 'request'),
    'completed_listing_ids', ARRAY(SELECT id FROM done WHERE kind = 'listing'),
    'completed_request_ids', ARRAY(SELECT id FROM done WHERE kind = 'request'),
    'restorable_listing_ids', ARRAY(SELECT card_id FROM restorable WHERE kind = 'listing'),
    'restorable_request_ids', ARRAY(SELECT card_id FROM restorable WHERE kind = 'request')
  ) WHERE auth.uid() IS NOT NULL;
$$;

COMMIT;
