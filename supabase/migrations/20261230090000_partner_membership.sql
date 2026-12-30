BEGIN;

-- Real estate partner membership: a public member number and a server-computed
-- tier. users_profiles.public_member_id is a secret join code, so it is not
-- reused here.
CREATE SEQUENCE IF NOT EXISTS public.partner_member_no_seq START 100001;

CREATE TABLE IF NOT EXISTS public.partner_memberships (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  member_no text NOT NULL UNIQUE
    DEFAULT 'AQ-' || nextval('public.partner_member_no_seq'),
  tier integer NOT NULL DEFAULT 1 CHECK (tier BETWEEN 1 AND 4),
  points integer NOT NULL DEFAULT 0,
  valid_until timestamptz NOT NULL DEFAULT now() + interval '90 days',
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  computed_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.partner_memberships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.partner_memberships FROM PUBLIC, anon, authenticated;
REVOKE ALL ON SEQUENCE public.partner_member_no_seq FROM PUBLIC, anon, authenticated;

-- 1 bronze, 2 silver, 3 platinum, 4 distinguished.
CREATE OR REPLACE FUNCTION public._partner_tier(
  p_points integer, p_deals integer, p_avg numeric, p_ratings integer)
RETURNS integer LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT CASE WHEN p_ratings >= 3 AND p_avg < 3 THEN least(t, 2) ELSE t END
  FROM (SELECT CASE
    WHEN p_points >= 1000 AND p_deals >= 1 AND (p_ratings < 3 OR p_avg >= 4) THEN 4
    WHEN p_points >= 600 THEN 3
    WHEN p_points >= 250 THEN 2
    ELSE 1 END AS t) x;
$$;

-- Upgrades apply at once. A tier is kept until it expires, then drops one level
-- at a time; a rating below 3 (three or more raters) drops it immediately.
CREATE OR REPLACE FUNCTION public._refresh_partner_membership(p_user uuid)
RETURNS public.partner_memberships
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  prof record;
  cur public.partner_memberships;
  v_verified boolean;
  v_avatar boolean;
  v_paid boolean;
  v_yearly boolean;
  v_trial boolean;
  v_listings integer;
  v_requests integer;
  v_deals integer;
  v_deals_year integer;
  v_avg numeric;
  v_ratings integer;
  s_profile integer;
  s_subscription integer;
  s_listings integer;
  s_requests integer;
  s_deals integer;
  s_rating integer;
  v_points integer;
  v_tier integer;
BEGIN
  SELECT p.verification_status, p.nafath_verified, p.avatar_url, p.platform_staff
    INTO prof FROM public.users_profiles p WHERE p.user_id = p_user;
  IF NOT FOUND OR coalesce(prof.platform_staff, false) THEN
    RETURN NULL;
  END IF;

  v_verified := coalesce(prof.nafath_verified, false)
    OR coalesce(prof.verification_status, '') LIKE 'verified%';
  v_avatar := coalesce(trim(prof.avatar_url), '') <> '';

  SELECT coalesce(bool_or(NOT s.is_trial), false),
         coalesce(bool_or(NOT s.is_trial AND s.period = 'yearly'), false),
         coalesce(bool_or(s.is_trial), false)
    INTO v_paid, v_yearly, v_trial
  FROM public.user_subscriptions s
  WHERE s.user_id = p_user AND s.status = 'active'
    AND coalesce(s.ends_at, (s.end_date + 1)::timestamptz, 'infinity') > now();

  SELECT count(*) INTO v_listings FROM public.properties x
  WHERE (x.owner_id = p_user OR x.published_by_marketer_id = p_user)
    AND x.created_at > now() - interval '365 days'
    AND NOT coalesce(x.deleted_by_user, false)
    AND NOT coalesce(x.delete_approved, false)
    AND lower(coalesce(x.status, '')) NOT IN ('draft','rejected','deleted','cancelled');

  SELECT count(*) INTO v_requests FROM public.market_property_requests m
  WHERE m.requester_id = p_user
    AND m.created_at > now() - interval '365 days'
    AND lower(coalesce(m.status, '')) NOT IN ('draft','rejected','deleted','cancelled');

  WITH done AS (
    SELECT 'listing' AS kind, x.id, coalesce(x.sold_at, x.updated_at) AS at
    FROM public.properties x
    WHERE x.status = 'sold' AND p_user IN
      (x.owner_id, x.sold_to_user_id, x.published_by_marketer_id, x.selected_marketer_id)
    UNION
    SELECT 'listing', r.property_id, coalesce(x.sold_at, r.deal_completed_at, r.created_at)
    FROM public.reservations r JOIN public.properties x ON x.id = r.property_id
    WHERE r.user_id = p_user AND r.status = 'completed'
    UNION
    SELECT 'request', m.id, coalesce(m.completed_at, m.updated_at)
    FROM public.market_property_requests m
    WHERE m.status = 'completed' AND (m.requester_id = p_user OR EXISTS (
      SELECT 1 FROM public.market_request_offers o
      WHERE o.id = m.selected_offer_id AND o.offerer_id = p_user))
  ), one AS (
    SELECT kind, id, max(at) AS at FROM done GROUP BY kind, id
  )
  SELECT count(*), count(*) FILTER (WHERE at > now() - interval '365 days')
    INTO v_deals, v_deals_year FROM one;

  SELECT coalesce(round(avg(stars), 2), 0), count(*)
    INTO v_avg, v_ratings
  FROM public.user_peer_ratings WHERE rated_user_id = p_user;

  s_profile := CASE WHEN v_verified THEN 150 ELSE 0 END
    + CASE WHEN v_avatar THEN 30 ELSE 0 END;
  s_subscription := CASE WHEN v_paid THEN 200 WHEN v_trial THEN 50 ELSE 0 END
    + CASE WHEN v_yearly THEN 100 ELSE 0 END;
  s_listings := least(v_listings * 15, 300);
  s_requests := least(v_requests * 5, 50);
  s_deals := least(v_deals_year * 100, 600);
  s_rating := CASE WHEN v_ratings >= 3
    THEN round((v_avg - 3) * 100)::integer + least(v_ratings * 2, 50) ELSE 0 END;
  v_points := greatest(0, s_profile + s_subscription + s_listings
    + s_requests + s_deals + s_rating);
  v_tier := public._partner_tier(v_points, v_deals, v_avg, v_ratings);

  INSERT INTO public.partner_memberships (user_id) VALUES (p_user)
    ON CONFLICT (user_id) DO NOTHING;
  SELECT * INTO cur FROM public.partner_memberships WHERE user_id = p_user FOR UPDATE;

  IF v_tier >= cur.tier OR (v_ratings >= 3 AND v_avg < 3) THEN
    cur.tier := v_tier;
    cur.valid_until := now() + interval '90 days';
  ELSIF cur.valid_until <= now() THEN
    cur.tier := greatest(v_tier, cur.tier - 1);
    cur.valid_until := now() + interval '90 days';
  END IF;

  UPDATE public.partner_memberships SET
    tier = cur.tier,
    valid_until = cur.valid_until,
    points = v_points,
    computed_at = now(),
    details = jsonb_build_object(
      'verified', v_verified,
      'rating_avg', v_avg,
      'rating_count', v_ratings,
      'completed_deals', v_deals,
      'listings', v_listings,
      'requests', v_requests,
      'scores', jsonb_build_object(
        'profile', s_profile,
        'subscription', s_subscription,
        'listings', s_listings,
        'requests', s_requests,
        'deals', s_deals,
        'rating', s_rating))
  WHERE user_id = p_user
  RETURNING * INTO cur;
  RETURN cur;
END;
$$;
REVOKE ALL ON FUNCTION public._refresh_partner_membership(uuid)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_my_partner_membership()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  m public.partner_memberships;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN NULL;
  END IF;
  m := public._refresh_partner_membership(auth.uid());
  IF m.user_id IS NULL THEN
    RETURN NULL;
  END IF;
  RETURN m.details || jsonb_build_object(
    'member_no', m.member_no,
    'tier', m.tier,
    'points', m.points,
    'valid_until', m.valid_until);
END;
$$;
REVOKE ALL ON FUNCTION public.get_my_partner_membership() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_partner_membership() TO authenticated;

-- Card shown to other people. No names, phones, ids or point breakdown.
CREATE OR REPLACE FUNCTION public.get_partner_public_card(p_user_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  m public.partner_memberships;
  prof record;
BEGIN
  SELECT * INTO m FROM public.partner_memberships WHERE user_id = p_user_id;
  IF NOT FOUND OR m.computed_at < now() - interval '10 minutes' THEN
    m := public._refresh_partner_membership(p_user_id);
  END IF;
  IF m.user_id IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT p.account_type, p.created_at, p.avatar_url INTO prof
    FROM public.users_profiles p WHERE p.user_id = p_user_id;
  RETURN jsonb_build_object(
    'member_no', m.member_no,
    'tier', m.tier,
    'verified', m.details->'verified',
    'rating_avg', m.details->'rating_avg',
    'rating_count', m.details->'rating_count',
    'completed_deals', m.details->'completed_deals',
    'listings', m.details->'listings',
    'account_type', prof.account_type,
    'avatar_url', prof.avatar_url,
    'member_since', prof.created_at);
END;
$$;
REVOKE ALL ON FUNCTION public.get_partner_public_card(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_partner_public_card(uuid) TO anon, authenticated;

COMMIT;
