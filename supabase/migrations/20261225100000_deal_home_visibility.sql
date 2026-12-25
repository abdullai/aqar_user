-- Local draft. Preferences belong to the bidder and card, never the device.
BEGIN;
CREATE TABLE public.deal_home_choices (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('listing','request')),
  card_id uuid NOT NULL,
  cancellations integer NOT NULL DEFAULT 0 CHECK (cancellations >= 0),
  state text NOT NULL CHECK (state IN ('submitted','decide','show','hide')),
  PRIMARY KEY (user_id,kind,card_id)
);
ALTER TABLE public.deal_home_choices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.deal_home_choices FROM PUBLIC,anon,authenticated;

-- No historical opt-in is inferred. Old cancellations count against the same card.
INSERT INTO public.deal_home_choices(user_id,kind,card_id,cancellations,state)
SELECT user_id,'listing',property_id,
  count(*) FILTER (WHERE status='cancelled' AND owner_rejected_at IS NULL),
  'submitted'
FROM public.reservations WHERE user_id IS NOT NULL AND property_id IS NOT NULL
GROUP BY user_id,property_id;
INSERT INTO public.deal_home_choices(user_id,kind,card_id,cancellations,state)
SELECT offerer_id,'request',market_request_id,0,'submitted'
FROM public.market_request_offers WHERE offerer_id IS NOT NULL AND market_request_id IS NOT NULL
GROUP BY offerer_id,market_request_id;
INSERT INTO public.deal_home_choices(user_id,kind,card_id,cancellations,state)
SELECT user_id,'request',market_request_id,withdrawn_count,'submitted'
FROM public.market_request_offer_user_withdrawals WHERE withdrawn_count > 0
ON CONFLICT (user_id,kind,card_id) DO UPDATE SET cancellations = excluded.cancellations;

CREATE FUNCTION public._sync_deal_home_choice()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  k text := TG_ARGV[0];
  bidder uuid;
  card uuid;
  withdrawn boolean := false;
  prior public.deal_home_choices%ROWTYPE;
BEGIN
  IF k = 'listing' THEN
    bidder := NEW.user_id;
    card := NEW.property_id;
    withdrawn := TG_OP='UPDATE' AND NEW.status='cancelled'
      AND OLD.status IN ('pending','accepted','paid') AND NEW.owner_rejected_at IS NULL;
  ELSE
    bidder := NEW.offerer_id;
    card := NEW.market_request_id;
    withdrawn := TG_OP='UPDATE' AND NEW.status='withdrawn'
      AND OLD.status IN ('submitted','pending') AND NEW.owner_rejected_at IS NULL;
  END IF;
  IF bidder IS NULL OR card IS NULL THEN RETURN NEW; END IF;
  IF TG_OP='UPDATE' AND NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  IF TG_OP='INSERT' OR (OLD.status IN ('withdrawn','cancelled','rejected','expired')
      AND NEW.status IN ('pending','submitted','paid')) THEN
    INSERT INTO public.deal_home_choices(user_id,kind,card_id,state)
      VALUES (bidder,k,card,'submitted')
      ON CONFLICT (user_id,kind,card_id) DO NOTHING;
    IF NOT FOUND THEN
      SELECT * INTO STRICT prior FROM public.deal_home_choices
        WHERE user_id=bidder AND kind=k AND card_id=card FOR UPDATE;
      IF prior.state='hide' OR prior.cancellations >= 2 THEN
        RAISE EXCEPTION 'card_retry_unavailable';
      END IF;
      UPDATE public.deal_home_choices SET state='submitted'
        WHERE user_id=bidder AND kind=k AND card_id=card;
    END IF;
  ELSIF withdrawn AND auth.uid() = bidder THEN
    UPDATE public.deal_home_choices
    SET cancellations=cancellations+1,
        state=CASE WHEN cancellations>=1 OR state='hide' THEN 'hide' ELSE 'decide' END
    WHERE user_id=bidder AND kind=k AND card_id=card;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public._sync_deal_home_choice() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER listing_deal_home_choice AFTER INSERT OR UPDATE OF status ON public.reservations
  FOR EACH ROW EXECUTE FUNCTION public._sync_deal_home_choice('listing');
CREATE TRIGGER request_deal_home_choice AFTER INSERT OR UPDATE OF status ON public.market_request_offers
  FOR EACH ROW EXECUTE FUNCTION public._sync_deal_home_choice('request');

CREATE FUNCTION public.set_my_deal_reappearance(p_kind text,p_card_id uuid,p_show boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  bidder uuid := auth.uid();
  choice public.deal_home_choices%ROWTYPE;
BEGIN
  IF bidder IS NULL OR p_show IS NULL THEN
    RETURN jsonb_build_object('ok',false,'visible',false);
  END IF;
  SELECT * INTO choice FROM public.deal_home_choices
    WHERE user_id=bidder AND kind=p_kind AND card_id=p_card_id FOR UPDATE;
  IF NOT FOUND OR choice.state NOT IN ('decide','hide','show') THEN
    RETURN jsonb_build_object('ok',false,'visible',false);
  END IF;
  IF choice.state='decide' THEN
    UPDATE public.deal_home_choices
      SET state=CASE WHEN p_show AND cancellations=1 THEN 'show' ELSE 'hide' END
      WHERE user_id=bidder AND kind=p_kind AND card_id=p_card_id
      RETURNING * INTO choice;
  END IF;
  RETURN jsonb_build_object('ok',true,'visible',choice.state='show');
END;
$$;

-- Completed requests: requester and the exact selected offerer only.
CREATE FUNCTION public._selected_request_bidder(p_request uuid,p_offer uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.market_request_offers o
    WHERE o.id=p_offer AND o.market_request_id=p_request AND o.offerer_id=auth.uid());
$$;
REVOKE ALL ON FUNCTION public._selected_request_bidder(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public._selected_request_bidder(uuid,uuid) TO authenticated,anon;

ALTER TABLE public.properties ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.market_property_requests ENABLE ROW LEVEL SECURITY;
CREATE POLICY completed_property_participants ON public.properties AS RESTRICTIVE
  FOR SELECT TO authenticated,anon USING (
    lower(trim(coalesce(status,''))) <> 'sold' OR auth.uid() IN (owner_id,sold_to_user_id));
CREATE POLICY completed_request_participants ON public.market_property_requests AS RESTRICTIVE
  FOR SELECT TO authenticated,anon USING (
    lower(trim(coalesce(status,''))) <> 'completed' OR requester_id=auth.uid()
      OR public._selected_request_bidder(id,selected_offer_id));

CREATE OR REPLACE FUNCTION public.market_property_request_for_participant(p_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT to_jsonb(r) FROM public.market_property_requests r
  WHERE r.id=p_id AND auth.uid() IS NOT NULL AND (
    r.requester_id=auth.uid() OR EXISTS (
      SELECT 1 FROM public.market_request_offers o
      WHERE o.market_request_id=r.id AND o.offerer_id=auth.uid()
        AND (lower(trim(coalesce(r.status,''))) <> 'completed' OR o.id=r.selected_offer_id)));
$$;

CREATE FUNCTION public.get_my_deal_visibility()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH done AS (
    SELECT 'listing' AS kind,p.id FROM public.properties p
    WHERE p.status='sold' AND auth.uid() IN (p.owner_id,p.sold_to_user_id)
    UNION ALL
    SELECT 'request',r.id FROM public.market_property_requests r
    WHERE r.status='completed' AND (r.requester_id=auth.uid()
      OR public._selected_request_bidder(r.id,r.selected_offer_id))
  ), hidden AS (
    SELECT kind,id FROM done
    UNION
    SELECT c.kind,c.card_id FROM public.deal_home_choices c
    WHERE c.user_id=auth.uid() AND (c.state<>'show' OR c.cancellations<>1)
  )
  SELECT jsonb_build_object(
    'hidden_listing_ids',ARRAY(SELECT id FROM hidden WHERE kind='listing'),
    'hidden_request_ids',ARRAY(SELECT id FROM hidden WHERE kind='request'),
    'completed_listing_ids',ARRAY(SELECT id FROM done WHERE kind='listing'),
    'completed_request_ids',ARRAY(SELECT id FROM done WHERE kind='request')
  ) WHERE auth.uid() IS NOT NULL;
$$;
REVOKE ALL ON FUNCTION public.get_my_deal_visibility(),
  public.set_my_deal_reappearance(text,uuid,boolean),
  public.market_property_request_for_participant(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_deal_visibility(),
  public.set_my_deal_reappearance(text,uuid,boolean),
  public.market_property_request_for_participant(uuid) TO authenticated;
COMMIT;
