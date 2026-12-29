BEGIN;

ALTER TABLE public.development_deal_completion_gate
  ADD COLUMN IF NOT EXISTS subscription_required boolean;

UPDATE public.development_deal_completion_gate
SET subscription_required = NOT coalesce(enabled, true),
    updated_at = timezone('utc', now())
WHERE subscription_required IS NULL;

ALTER TABLE public.development_deal_completion_gate
  ALTER COLUMN subscription_required SET DEFAULT false,
  ALTER COLUMN subscription_required SET NOT NULL;

CREATE TABLE IF NOT EXISTS public.development_deal_completion_gate_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  changed_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE SET NULL,
  previous_subscription_required boolean NOT NULL,
  subscription_required boolean NOT NULL,
  revision bigint NOT NULL,
  status text NOT NULL CHECK (status IN ('approved','rejected','direct')),
  source text NOT NULL CHECK (source IN ('owner','delegated','system')),
  request_id uuid,
  note text,
  created_at timestamptz NOT NULL DEFAULT timezone('utc', now())
);

ALTER TABLE public.development_deal_completion_gate_history ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.development_deal_completion_gate_history FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.development_deal_completion_gate_history TO authenticated;
DROP POLICY IF EXISTS development_deal_completion_gate_history_staff ON public.development_deal_completion_gate_history;
CREATE POLICY development_deal_completion_gate_history_staff
  ON public.development_deal_completion_gate_history FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.platform_staff s
      WHERE s.user_id = auth.uid() AND s.is_active
        AND (s.is_owner OR s.can_grant OR s.can_finance)
    )
  );

CREATE TABLE IF NOT EXISTS public.development_deal_completion_bypass_usage (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  asset_type text NOT NULL CHECK (asset_type IN ('market_request','property_listing','reservation','market_offer')),
  asset_id text NOT NULL,
  gate_revision bigint NOT NULL,
  created_at timestamptz NOT NULL DEFAULT timezone('utc', now()),
  UNIQUE (asset_type, asset_id, user_id)
);

ALTER TABLE public.development_deal_completion_bypass_usage ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.development_deal_completion_bypass_usage FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.development_deal_completion_bypass_usage TO authenticated;

CREATE OR REPLACE FUNCTION public.deal_completion_subscription_required()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public AS $$
  SELECT coalesce(
    (SELECT g.subscription_required
     FROM public.development_deal_completion_gate g
     WHERE g.id),
    false
  );
$$;

CREATE OR REPLACE FUNCTION public.deal_completion_bypass_allowance(
  p_asset_type text,
  p_asset_id text,
  p_user_id uuid
)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public AS $$
  SELECT NOT public.deal_completion_subscription_required()
    OR EXISTS (
      SELECT 1
      FROM public.development_deal_completion_bypass_usage u
      WHERE u.asset_type = p_asset_type
        AND u.asset_id = p_asset_id
        AND u.user_id = p_user_id
    );
$$;

CREATE OR REPLACE FUNCTION public.active_deal_completion_allowance(p_user_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  allowance jsonb;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'has_subscription', false, 'remaining', 0);
  END IF;
  BEGIN
    allowance := public.individual_market_request_offer_allowance();
  EXCEPTION WHEN undefined_function THEN
    allowance := public.market_offer_unified_allowance(NULL);
  END;
  IF coalesce((allowance->>'ok')::boolean, false)
     AND coalesce((allowance->>'has_subscription')::boolean, false)
     AND (
       coalesce((allowance->>'unlimited')::boolean, false)
       OR coalesce((allowance->>'remaining')::int, 0) > 0
       OR coalesce((allowance->>'total_remaining')::int, 0) > 0
     ) THEN
    RETURN allowance || jsonb_build_object('allowed', true);
  END IF;
  RETURN allowance || jsonb_build_object('allowed', false);
END;
$$;

CREATE OR REPLACE FUNCTION public.record_deal_completion_bypass_usage(
  p_asset_type text,
  p_asset_id text,
  p_user_id uuid
) RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  v_revision bigint;
BEGIN
  IF p_asset_type IS NULL OR p_asset_id IS NULL OR p_user_id IS NULL
     OR public.deal_completion_subscription_required() THEN
    RETURN 0;
  END IF;
  SELECT revision INTO v_revision
  FROM public.development_deal_completion_gate
  WHERE id;
  INSERT INTO public.development_deal_completion_bypass_usage(
    user_id, asset_type, asset_id, gate_revision
  ) VALUES (p_user_id, p_asset_type, p_asset_id, coalesce(v_revision, 0))
  ON CONFLICT (asset_type, asset_id, user_id) DO NOTHING;
  RETURN 1;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_development_deal_completion_gate()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  uid uuid := auth.uid();
  g public.development_deal_completion_gate%ROWTYPE;
BEGIN
  IF uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'subscription_required', false);
  END IF;
  SELECT * INTO g FROM public.development_deal_completion_gate WHERE id;
  RETURN jsonb_build_object(
    'ok', true,
    'enabled', NOT g.subscription_required,
    'subscription_required', g.subscription_required,
    'revision', g.revision,
    'enabled_at', g.enabled_at,
    'disabled_at', g.disabled_at,
    'updated_at', g.updated_at
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.request_development_deal_completion_gate(
  p_enabled boolean DEFAULT NULL,
  p_revision bigint DEFAULT NULL,
  p_subscription_required boolean DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  uid uuid := auth.uid();
  g public.development_deal_completion_gate%ROWTYPE;
  staff record;
  req_id uuid;
  owner record;
  v_required boolean;
  v_previous_required boolean;
BEGIN
  IF uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated');
  END IF;
  IF p_subscription_required IS NULL THEN
    IF p_enabled IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'invalid_value');
    END IF;
    v_required := NOT p_enabled;
  ELSE
    v_required := p_subscription_required;
  END IF;

  SELECT * INTO staff
  FROM public.platform_staff
  WHERE user_id = uid AND is_active
  LIMIT 1;
  IF staff.user_id IS NULL OR NOT (
    staff.is_owner OR staff.can_grant OR staff.can_finance
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;

  SELECT * INTO g FROM public.development_deal_completion_gate WHERE id FOR SHARE;
  v_previous_required := g.subscription_required;
  IF p_revision IS NOT NULL AND p_revision <> g.revision THEN
    RETURN jsonb_build_object('ok', false, 'error', 'revision_conflict');
  END IF;
  IF g.subscription_required = v_required THEN
    RETURN jsonb_build_object(
      'ok', true, 'changed', false, 'status', 'unchanged',
      'subscription_required', g.subscription_required,
      'enabled', NOT g.subscription_required,
      'revision', g.revision
    );
  END IF;

  IF staff.is_owner THEN
    UPDATE public.development_deal_completion_gate
    SET subscription_required = v_required,
        enabled = NOT v_required,
        revision = revision + 1,
        enabled_at = CASE WHEN NOT v_required THEN timezone('utc', now()) ELSE enabled_at END,
        disabled_at = CASE WHEN v_required THEN timezone('utc', now()) ELSE disabled_at END,
        updated_at = timezone('utc', now())
    WHERE id
    RETURNING * INTO g;
    INSERT INTO public.development_deal_completion_gate_history(
      changed_by, previous_subscription_required, subscription_required,
      revision, status, source, note
    ) VALUES (
      uid, v_previous_required, g.subscription_required, g.revision,
      'direct', 'owner', 'owner_direct_change'
    );
    PERFORM public._staff_audit(
      CASE WHEN v_required THEN 'require_deal_subscription'
           ELSE 'remove_deal_subscription_requirement' END,
      'development_deal_completion_gate', 'true',
      jsonb_build_object(
        'subscription_required', v_required,
        'enabled', NOT v_required,
        'revision', g.revision
      )
    );
    RETURN jsonb_build_object(
      'ok', true, 'changed', true, 'status', 'approved',
      'subscription_required', g.subscription_required,
      'enabled', NOT g.subscription_required,
      'revision', g.revision
    );
  END IF;

  DELETE FROM public.development_deal_completion_requests
  WHERE requested_by = uid AND status = 'pending';
  INSERT INTO public.development_deal_completion_requests(
    requested_by, requested_enabled, requested_revision
  ) VALUES (uid, NOT v_required, g.revision)
  RETURNING id INTO req_id;

  FOR owner IN
    SELECT s.user_id
    FROM public.platform_staff s
    WHERE s.is_owner AND s.is_active
  LOOP
    INSERT INTO public.in_app_notifications(
      user_id, username, type, title, body, data, created_at, is_read
    )
    SELECT owner.user_id,
      coalesce(nullif(trim((
        SELECT up.username FROM public.users_profiles up
        WHERE up.user_id = owner.user_id LIMIT 1
      )), ''), owner.user_id::text),
      'deal_completion_gate_request',
      CASE WHEN v_required THEN 'طلب اشتراط باقة لإتمام الصفقات'
           ELSE 'طلب إلغاء اشتراط باقة لإتمام الصفقات' END,
      'يوجد طلب تفويض إداري يحتاج موافقة مالك المنصة.',
      jsonb_build_object(
        'title_ar', CASE WHEN v_required THEN 'طلب اشتراط باقة'
                         ELSE 'طلب إلغاء اشتراط الباقة' END,
        'title_en', CASE WHEN v_required THEN 'Subscription requirement request'
                         ELSE 'Remove subscription requirement request' END,
        'request_id', req_id::text,
        'subscription_required', v_required,
        'requires_owner_review', true
      ),
      timezone('utc', now()), false;
  END LOOP;

  PERFORM public._staff_audit(
    'request_deal_completion_gate',
    'development_deal_completion_requests', req_id::text,
    jsonb_build_object(
      'subscription_required', v_required,
      'enabled', NOT v_required
    )
  );
  RETURN jsonb_build_object(
    'ok', true, 'changed', false, 'status', 'pending',
    'request_id', req_id,
    'subscription_required', g.subscription_required,
    'enabled', NOT g.subscription_required,
    'revision', g.revision
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.review_development_deal_completion_gate(
  p_request_id uuid,
  p_approve boolean,
  p_note text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  uid uuid := auth.uid();
  req public.development_deal_completion_requests%ROWTYPE;
  g public.development_deal_completion_gate%ROWTYPE;
  v_required boolean;
  v_previous_required boolean;
BEGIN
  IF uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated');
  END IF;
  PERFORM 1 FROM public.platform_staff
    WHERE user_id = uid AND is_active AND is_owner;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'owner_required');
  END IF;

  SELECT * INTO req
  FROM public.development_deal_completion_requests
  WHERE id = p_request_id
  FOR UPDATE;
  IF req.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'request_not_found');
  END IF;
  IF req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'already_reviewed');
  END IF;

  v_required := NOT req.requested_enabled;
  UPDATE public.development_deal_completion_requests
  SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
      reviewed_by = uid,
      review_note = nullif(trim(coalesce(p_note, '')), ''),
      reviewed_at = timezone('utc', now())
  WHERE id = p_request_id;

  SELECT * INTO g FROM public.development_deal_completion_gate WHERE id FOR UPDATE;
  v_previous_required := g.subscription_required;
  IF p_approve THEN
    UPDATE public.development_deal_completion_gate
    SET subscription_required = v_required,
        enabled = NOT v_required,
        revision = revision + 1,
        enabled_at = CASE WHEN NOT v_required THEN timezone('utc', now()) ELSE enabled_at END,
        disabled_at = CASE WHEN v_required THEN timezone('utc', now()) ELSE disabled_at END,
        updated_at = timezone('utc', now())
    WHERE id
    RETURNING * INTO g;
  END IF;

  INSERT INTO public.development_deal_completion_gate_history(
    changed_by, previous_subscription_required, subscription_required,
    revision, status, source, request_id, note
  ) VALUES (
    uid, v_previous_required, CASE WHEN p_approve THEN v_required ELSE v_previous_required END,
    g.revision, CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
    'delegated', req.id,
    nullif(trim(coalesce(p_note, '')), '')
  );

  INSERT INTO public.in_app_notifications(
    user_id, username, type, title, body, data, created_at, is_read
  )
  SELECT req.requested_by,
    coalesce(nullif(trim(up.username), ''), req.requested_by::text),
    'deal_completion_gate_review',
    CASE WHEN p_approve THEN 'تمت موافقة مالك المنصة'
         ELSE 'تم رفض طلب إتمام الصفقات' END,
    CASE WHEN p_approve THEN 'اعتمد مالك المنصة القرار الإداري المطلوب.'
         ELSE 'لم يعتمد مالك المنصة القرار الإداري المطلوب.' END,
    jsonb_build_object(
      'title_ar', CASE WHEN p_approve THEN 'تمت الموافقة' ELSE 'تم الرفض' END,
      'title_en', CASE WHEN p_approve THEN 'Approved' ELSE 'Rejected' END,
      'request_id', req.id::text,
      'approved', p_approve,
      'subscription_required', CASE WHEN p_approve THEN v_required ELSE NULL END
    ),
    timezone('utc', now()), false
  FROM public.users_profiles up
  WHERE up.user_id = req.requested_by
  LIMIT 1;

  PERFORM public._staff_audit(
    CASE WHEN p_approve THEN 'approve_deal_completion_gate'
         ELSE 'reject_deal_completion_gate' END,
    'development_deal_completion_requests', req.id::text,
    jsonb_build_object(
      'approved', p_approve,
      'subscription_required', v_required,
      'note', nullif(trim(coalesce(p_note, '')), '')
    )
  );
  RETURN jsonb_build_object(
    'ok', true, 'approved', p_approve,
    'subscription_required', CASE WHEN p_approve THEN v_required ELSE g.subscription_required END
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.list_development_deal_completion_requests()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  uid uuid := auth.uid();
  is_owner boolean;
  is_delegated boolean;
BEGIN
  IF uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated');
  END IF;
  SELECT exists(
    SELECT 1 FROM public.platform_staff
    WHERE user_id = uid AND is_active AND is_owner
  ) INTO is_owner;
  SELECT exists(
    SELECT 1 FROM public.platform_staff
    WHERE user_id = uid AND is_active AND (can_grant OR can_finance)
  ) INTO is_delegated;
  IF NOT (is_owner OR is_delegated) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'pending', coalesce((
      SELECT jsonb_agg(to_jsonb(r) ORDER BY r.created_at DESC)
      FROM public.development_deal_completion_requests r
      WHERE r.status = 'pending'
        AND (is_owner OR r.requested_by = uid)
    ), '[]'::jsonb),
    'history', coalesce((
      SELECT jsonb_agg(to_jsonb(h) ORDER BY h.created_at DESC)
      FROM public.development_deal_completion_gate_history h
    ), '[]'::jsonb)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.enforce_market_offer_quota_before_submit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_usage jsonb;
  v_atomic_authorized boolean := false;
BEGIN
  IF lower(coalesce(NEW.status, '')) NOT IN ('submitted', 'pending') THEN
    RETURN NEW;
  END IF;
  IF v_uid IS NULL OR NEW.offerer_id IS DISTINCT FROM v_uid THEN
    RAISE EXCEPTION 'offerer_not_authenticated_user';
  END IF;

  IF NOT public.deal_completion_subscription_required() THEN
    PERFORM public.record_deal_completion_bypass_usage(
      'market_offer', NEW.id::text, NEW.offerer_id
    );
    PERFORM public.record_deal_completion_bypass_usage(
      'market_request', NEW.market_request_id::text, NEW.offerer_id
    );
    RETURN NEW;
  END IF;

  IF coalesce(v_atomic_authorized, false)
     OR (TG_OP = 'UPDATE'
         AND lower(coalesce(OLD.status, '')) IN ('submitted', 'pending')
         AND lower(coalesce(NEW.status, '')) IN ('submitted', 'pending')) THEN
    RETURN NEW;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.market_property_requests r
    WHERE r.id = NEW.market_request_id
      AND r.requester_id <> v_uid
      AND lower(coalesce(r.status, '')) IN ('published', 'active', 'open')
  ) THEN
    RAISE EXCEPTION 'request_unavailable';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.market_request_instant_credits c
    JOIN public.market_property_requests r ON r.id = c.market_request_id
    WHERE r.id = NEW.market_request_id
      AND c.user_id = r.requester_id
      AND c.status = 'consumed'
  ) THEN
    RETURN NEW;
  END IF;

  v_usage := public.record_market_request_offer_usage(NEW.market_request_id);
  IF coalesce((v_usage->>'ok')::boolean, false) IS DISTINCT FROM true THEN
    RAISE EXCEPTION '%', coalesce(v_usage->>'error', 'offer_quota_rejected');
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tr_market_offer_quota_before_submit
  ON public.market_request_offers;
CREATE TRIGGER tr_market_offer_quota_before_submit
  BEFORE INSERT OR UPDATE OF status ON public.market_request_offers
  FOR EACH ROW EXECUTE FUNCTION public.enforce_market_offer_quota_before_submit();

CREATE OR REPLACE FUNCTION public.mark_reservation_deal_completion_policy()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.user_id IS NOT NULL
     AND NOT public.deal_completion_subscription_required() THEN
    PERFORM public.record_deal_completion_bypass_usage(
      'reservation', NEW.id::text, NEW.user_id
    );
    PERFORM public.record_deal_completion_bypass_usage(
      'property_listing', NEW.property_id::text, NEW.user_id
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tr_reservation_deal_completion_policy
  ON public.reservations;
CREATE TRIGGER tr_reservation_deal_completion_policy
  AFTER INSERT OR UPDATE OF status ON public.reservations
  FOR EACH ROW EXECUTE FUNCTION public.mark_reservation_deal_completion_policy();

CREATE OR REPLACE FUNCTION public.submit_market_request_offer_with_quota(
  p_request_id uuid,
  p_message text DEFAULT NULL,
  p_price_offer numeric DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_requester uuid;
  v_request_status text;
  v_existing_id uuid;
  v_existing_status text;
  v_is_instant_paid boolean := false;
  v_usage jsonb;
  v_updated boolean := false;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'auth_required');
  END IF;
  IF p_request_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'bad_request');
  END IF;
  PERFORM pg_advisory_xact_lock(hashtext(v_uid::text));

  SELECT r.requester_id, lower(coalesce(r.status, '')),
         coalesce(r.request_priority, 'standard') = 'immediate'
           AND c.status = 'consumed'
           AND c.market_request_id = r.id AS is_instant_paid
    INTO v_requester, v_request_status, v_is_instant_paid
  FROM public.market_property_requests r
  LEFT JOIN public.market_request_instant_credits c
    ON c.id = r.instant_credit_id AND c.user_id = r.requester_id
  WHERE r.id = p_request_id
  FOR SHARE OF r;
  IF NOT FOUND OR v_requester = v_uid
     OR v_request_status NOT IN ('published', 'active', 'open') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'request_unavailable');
  END IF;

  SELECT id, lower(coalesce(status, ''))
    INTO v_existing_id, v_existing_status
  FROM public.market_request_offers
  WHERE market_request_id = p_request_id AND offerer_id = v_uid
  FOR UPDATE;
  IF FOUND THEN
    IF v_existing_status IN ('submitted', 'pending') THEN
      RETURN jsonb_build_object('ok', false, 'error', 'offer_already_active');
    END IF;
    IF v_existing_status NOT IN
      ('withdrawn', 'rejected', 'declined',
       'cancelled', 'canceled') THEN
      RETURN jsonb_build_object('ok', false, 'error', 'offer_already_active');
    END IF;
    v_updated := true;
  END IF;

  IF NOT public.deal_completion_subscription_required()
     OR coalesce(v_is_instant_paid, false) THEN
    v_usage := jsonb_build_object('ok', true, 'bypass',
      NOT public.deal_completion_subscription_required());
  ELSE
    v_usage := public.record_market_request_offer_usage(p_request_id);
    IF coalesce((v_usage->>'ok')::boolean, false) IS DISTINCT FROM true THEN
      RETURN jsonb_build_object('ok', false,
        'error', coalesce(v_usage->>'error', 'quota_rejected'));
    END IF;
  END IF;

  INSERT INTO public.market_request_offer_atomic_authorizations (
    backend_pid, transaction_id, user_id, market_request_id
  ) VALUES (pg_backend_pid(), txid_current(), v_uid, p_request_id);

  IF v_updated THEN
    UPDATE public.market_request_offers
    SET message = nullif(trim(coalesce(p_message, '')), ''),
        price_offer = p_price_offer,
        status = 'submitted'
    WHERE id = v_existing_id;
  ELSE
    INSERT INTO public.market_request_offers (
      market_request_id, offerer_id, message, price_offer, status
    ) VALUES (
      p_request_id, v_uid, nullif(trim(coalesce(p_message, '')), ''), p_price_offer, 'submitted'
    );
  END IF;
  DELETE FROM public.market_request_offer_atomic_authorizations
  WHERE backend_pid = pg_backend_pid()
    AND transaction_id = txid_current()
    AND user_id = v_uid
    AND market_request_id = p_request_id;

  RETURN jsonb_build_object('ok', true, 'updated', v_updated,
    'quota', v_usage);
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_property_sale(p_property_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  prop record;
  rsrv record;
  v_active_subscription boolean := false;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;
  SELECT * INTO prop FROM public.properties WHERE id = p_property_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'property_not_found'; END IF;
  IF lower(trim(coalesce(prop.status, ''))) = 'sold' THEN RETURN; END IF;

  SELECT * INTO rsrv
  FROM public.reservations res
  WHERE res.property_id = p_property_id
    AND res.status = 'accepted'
    AND (res.expires_at IS NULL OR res.expires_at > now())
  ORDER BY res.created_at DESC
  LIMIT 1
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'no_accepted_reservation'; END IF;

  IF NOT (
    uid = rsrv.user_id OR uid = prop.owner_id
    OR (prop.published_by_marketer_id IS NOT NULL
        AND uid = prop.published_by_marketer_id)
  ) THEN RAISE EXCEPTION 'not_authorized'; END IF;

  IF public.deal_completion_subscription_required()
     AND NOT public.deal_completion_bypass_allowance(
       'reservation', rsrv.id::text, rsrv.user_id
     ) THEN
    SELECT exists(
      SELECT 1
      FROM public.user_subscriptions s
      WHERE s.user_id = rsrv.user_id
        AND lower(trim(coalesce(s.status, ''))) = 'active'
        AND (
          s.ends_at IS NULL
          OR s.ends_at >= now()
        )
        AND (
          s.end_date IS NULL
          OR s.end_date >= current_date
        )
    ) INTO v_active_subscription;
    IF NOT v_active_subscription THEN
      RAISE EXCEPTION 'deal_subscription_required';
    END IF;
  END IF;

  UPDATE public.properties
  SET status = 'sold', workflow_stage = 'archived',
      sold_at = now(), sold_to_user_id = rsrv.user_id,
      reservation_expires_at = NULL, updated_at = now()
  WHERE id = p_property_id;

  UPDATE public.reservations
  SET status = 'completed', deal_completed_at = now(), updated_at = now()
  WHERE id = rsrv.id;

  UPDATE public.reservations
  SET status = 'cancelled', updated_at = now()
  WHERE property_id = p_property_id
    AND id IS DISTINCT FROM rsrv.id
    AND status IN ('pending', 'accepted', 'paid');
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_market_property_request(
  p_request_id uuid,
  p_offer_id uuid,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_offer_id uuid;
  v_offerer uuid;
  v_req public.market_property_requests%ROWTYPE;
  v_note text := nullif(trim(coalesce(p_note, '')), '');
  v_active_subscription boolean := false;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  SELECT * INTO v_req
  FROM public.market_property_requests
  WHERE id = p_request_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'request_not_found_or_not_owner'; END IF;

  IF p_offer_id IS NOT NULL THEN
    SELECT o.id, o.offerer_id INTO v_offer_id, v_offerer
    FROM public.market_request_offers o
    WHERE o.id = p_offer_id
      AND o.market_request_id = p_request_id
    LIMIT 1;
    IF v_offer_id IS NULL THEN RAISE EXCEPTION 'offer_not_found_for_request'; END IF;
  ELSE
    v_offer_id := v_req.selected_offer_id;
    SELECT o.offerer_id INTO v_offerer
    FROM public.market_request_offers o
    WHERE o.id = v_offer_id
    LIMIT 1;
  END IF;

  IF NOT (
    v_req.requester_id = v_uid
    OR EXISTS (
      SELECT 1 FROM public.market_request_offers o
      WHERE o.id = v_offer_id
        AND o.offerer_id = v_uid
        AND lower(trim(coalesce(o.status, ''))) IN ('accepted','approved','selected')
    )
  ) THEN RAISE EXCEPTION 'not_authorized'; END IF;

  IF public.deal_completion_subscription_required()
     AND v_offerer IS NOT NULL
     AND NOT public.deal_completion_bypass_allowance(
       'market_request', p_request_id::text, v_offerer
     ) THEN
    SELECT exists(
      SELECT 1
      FROM public.user_subscriptions s
      WHERE s.user_id = v_offerer
        AND lower(trim(coalesce(s.status, ''))) = 'active'
        AND (s.ends_at IS NULL OR s.ends_at >= now())
        AND (s.end_date IS NULL OR s.end_date >= current_date)
    ) INTO v_active_subscription;
    IF NOT v_active_subscription THEN
      RAISE EXCEPTION 'deal_subscription_required';
    END IF;
  END IF;

  IF v_offer_id IS NOT NULL THEN
    UPDATE public.market_request_offers
    SET status = 'accepted', updated_at = now()
    WHERE id = v_offer_id;
    UPDATE public.market_request_offers
    SET status = 'rejected', updated_at = now()
    WHERE market_request_id = p_request_id
      AND id <> v_offer_id
      AND coalesce(status, '') IN ('submitted','pending','accepted','approved','selected');
  END IF;

  UPDATE public.market_property_requests
  SET status = 'completed',
      selected_offer_id = coalesce(v_offer_id, selected_offer_id),
      completed_at = now(),
      completed_by = v_uid,
      deal_completion_note = coalesce(v_note, deal_completion_note),
      updated_at = now()
  WHERE id = p_request_id;

  RETURN jsonb_build_object(
    'ok', true, 'status', 'completed', 'selected_offer_id', v_offer_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_development_deal_completion_gate(),
  public.request_development_deal_completion_gate(boolean,bigint,boolean),
  public.review_development_deal_completion_gate(uuid,boolean,text),
  public.list_development_deal_completion_requests(),
  public.deal_completion_subscription_required(),
  public.deal_completion_bypass_allowance(text,text,uuid),
  public.active_deal_completion_allowance(uuid),
  public.record_deal_completion_bypass_usage(text,text,uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_development_deal_completion_gate(),
  public.request_development_deal_completion_gate(boolean,bigint,boolean),
  public.review_development_deal_completion_gate(uuid,boolean,text),
  public.list_development_deal_completion_requests(),
  public.deal_completion_subscription_required(),
  public.record_deal_completion_bypass_usage(text,text,uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.complete_market_property_request(
  p_request_id uuid,
  p_offer_id uuid
)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.complete_market_property_request(p_request_id, p_offer_id, NULL);
$$;

REVOKE ALL ON FUNCTION public.submit_market_request_offer_with_quota(uuid,text,numeric),
  public.complete_property_sale(uuid),
  public.complete_market_property_request(uuid,uuid,text),
  public.complete_market_property_request(uuid,uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_market_request_offer_with_quota(uuid,text,numeric),
  public.complete_property_sale(uuid),
  public.complete_market_property_request(uuid,uuid,text),
  public.complete_market_property_request(uuid,uuid)
  TO authenticated;

COMMIT;
