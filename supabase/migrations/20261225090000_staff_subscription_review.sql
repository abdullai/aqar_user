-- Local draft. No entitlement creation or date adjustment is permitted here.
BEGIN;

CREATE TABLE public.staff_subscription_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_id uuid NOT NULL REFERENCES public.user_subscriptions(id) ON DELETE CASCADE,
  requested_by uuid NOT NULL,
  reason text NOT NULL CHECK (length(reason) BETWEEN 4 AND 500),
  requested_status text NOT NULL CHECK (requested_status IN ('active','cancelled')),
  requested_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  state text NOT NULL DEFAULT 'pending' CHECK (state IN ('pending','approved','rejected','expired')),
  reviewed_by uuid CHECK (reviewed_by <> requested_by),
  reviewed_at timestamptz,
  review_reason text CHECK (length(review_reason) BETWEEN 4 AND 500),
  before_state jsonb NOT NULL,
  after_state jsonb
);
CREATE UNIQUE INDEX staff_subscription_one_pending
  ON public.staff_subscription_reviews(subscription_id) WHERE state = 'pending';
CREATE INDEX staff_subscription_history
  ON public.staff_subscription_reviews(subscription_id, reviewed_at DESC);
CREATE INDEX staff_subscription_recent
  ON public.user_subscriptions(updated_at DESC,id)
  WHERE status IN ('active','cancelled') AND NOT is_lifetime
    AND NOT is_trial AND NOT is_topup AND period IN ('monthly','yearly');
CREATE INDEX staff_subscription_fulfillment
  ON public.billing_transactions(subscription_id,fulfillment_applied_at DESC,id DESC)
  WHERE fulfillment_applied_at IS NOT NULL;
ALTER TABLE public.staff_subscription_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.staff_subscription_reviews FROM PUBLIC, anon, authenticated;

-- Private snapshot. Lock dependencies only for writes. The desk preview grants nothing.
CREATE FUNCTION public._staff_subscription_state(p_id uuid, p_lock boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  s public.user_subscriptions%ROWTYPE;
  snap jsonb;
  prior jsonb;
BEGIN
  IF p_lock THEN
    SELECT * INTO s FROM public.user_subscriptions WHERE id = p_id FOR UPDATE;
    IF NOT FOUND THEN RETURN NULL; END IF;
    PERFORM 1 FROM public.users_profiles WHERE user_id = s.user_id FOR SHARE;
    PERFORM 1 FROM public.subscription_plans WHERE id = s.plan_id FOR SHARE;
    IF s.service_audience = 'photographer' THEN
      PERFORM 1 FROM public.photographer_profiles WHERE user_id = s.user_id FOR SHARE;
    END IF;
    PERFORM 1 FROM public.billing_transactions WHERE subscription_id = p_id
      AND fulfillment_applied_at IS NOT NULL ORDER BY id FOR SHARE;
  END IF;

  -- xmin detects intervening writes even when visible field values have reverted.
  -- Keep the snapshot private and exclude gateway details and personal data.
  SELECT jsonb_build_object(
    'user', u.user_id, 'organization', u.organization_id, 'type', up.account_type,
    'plan', plan.id, 'plan_version', plan.xmin::text,
    'version', u.xmin::text, 'status', u.status, 'period', u.period,
    'start_date', u.start_date, 'end_date', u.end_date,
    'starts', extract(epoch FROM u.starts_at), 'ends', extract(epoch FROM u.ends_at),
    'cancelled', extract(epoch FROM u.cancelled_at), 'renew', u.auto_renew,
    'payment', paid.id, 'payment_version', paid.version
  ) INTO snap
  FROM public.user_subscriptions u
  JOIN public.subscription_plans plan ON plan.id = u.plan_id
  JOIN public.users_profiles up ON up.user_id = u.user_id
  JOIN LATERAL (
    SELECT b.id, b.xmin::text AS version, b.user_id, b.plan_id, b.billing_period,
      b.status, b.refunded_at, b.refund_amount, b.paid_at, b.review_required,
      b.amount, b.currency, b.gateway_transaction_id
    FROM public.billing_transactions b WHERE b.subscription_id = u.id
      AND b.fulfillment_applied_at IS NOT NULL
      AND b.purpose IN ('subscribe_new','subscribe','subscription_checkout','upgrade',
                        'renew','period_switch','auto_renew')
    ORDER BY b.fulfillment_applied_at DESC, b.id DESC LIMIT 1
  ) paid ON paid.user_id = u.user_id AND paid.plan_id = u.plan_id
    AND paid.billing_period = u.period AND paid.paid_at IS NOT NULL
    AND paid.status = 'success' AND paid.refunded_at IS NULL
    AND coalesce(paid.refund_amount,0) = 0 AND NOT paid.review_required
    AND paid.amount > 0 AND paid.currency = 'SAR'
    AND nullif(trim(paid.gateway_transaction_id),'') IS NOT NULL
    AND lower(trim(paid.gateway_transaction_id)) NOT LIKE 'mock%'
  WHERE u.id = p_id AND u.status IN ('active','cancelled')
    AND u.period IN ('monthly','yearly') AND NOT u.is_lifetime
    AND NOT u.is_topup AND NOT u.is_trial AND NOT plan.is_trial_plan
    AND plan.sort_order NOT IN (15,16,23,24) AND plan.plan_program IN ('monthly','yearly')
    AND plan.is_active AND u.service_audience = lower(trim(plan.user_type))
    AND public.subscription_assert_plan_allowed(u.user_id,plan.id)->>'ok' = 'true'
    AND coalesce(u.starts_at, u.start_date::timestamp AT TIME ZONE 'UTC') <= clock_timestamp()
    AND coalesce(u.ends_at, (u.end_date + 1)::timestamp AT TIME ZONE 'UTC') > clock_timestamp()
    AND (u.status = 'active' OR (u.cancelled_at IS NOT NULL AND NOT u.auto_renew
      AND NOT EXISTS (SELECT 1 FROM public.user_subscriptions other
        WHERE other.user_id = u.user_id AND other.service_audience = u.service_audience
          AND other.status = 'active' AND NOT other.is_topup AND other.id <> u.id)));
  IF snap->>'status' = 'cancelled' THEN
    SELECT after_state INTO prior FROM public.staff_subscription_reviews
      WHERE subscription_id = p_id AND state = 'approved'
      ORDER BY reviewed_at DESC, id DESC LIMIT 1;
    IF prior IS DISTINCT FROM snap THEN RETURN NULL; END IF;
  END IF;
  RETURN snap;
END;
$$;
REVOKE ALL ON FUNCTION public._staff_subscription_state(uuid,boolean)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.platform_staff_set_subscription_status(
  p_subscription_id uuid, p_status text, p_reason text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  snap jsonb;
  rid uuid;
BEGIN
  PERFORM 1 FROM public.platform_staff WHERE user_id = actor
    AND is_active AND (is_owner OR can_finance) FOR SHARE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','forbidden'); END IF;
  IF p_status IS NULL OR p_status NOT IN ('active','cancelled') THEN
    RETURN jsonb_build_object('ok',false,'error','bad_status');
  END IF;
  IF coalesce(length(trim(p_reason)),0) NOT BETWEEN 4 AND 500 THEN
    RETURN jsonb_build_object('ok',false,'error','reason_required');
  END IF;
  snap := public._staff_subscription_state(p_subscription_id,true);
  IF snap IS NULL OR snap->>'user' = actor::text OR snap->>'status' = p_status THEN
    RETURN jsonb_build_object('ok',false,'error','not_eligible');
  END IF;
  UPDATE public.staff_subscription_reviews SET state = 'expired'
    WHERE subscription_id = p_subscription_id AND state = 'pending'
      AND requested_at <= clock_timestamp() - interval '24 hours';
  INSERT INTO public.staff_subscription_reviews(subscription_id,requested_by,
      requested_status,reason,before_state)
    VALUES (p_subscription_id,actor,p_status,trim(p_reason),snap)
    ON CONFLICT (subscription_id) WHERE state = 'pending' DO NOTHING RETURNING id INTO rid;
  IF rid IS NULL THEN RETURN jsonb_build_object('ok',false,'error','request_pending'); END IF;
  PERFORM public._staff_audit('request_subscription_status','user_subscriptions',
    p_subscription_id::text,jsonb_build_object('request_id',rid,'to',p_status));
  RETURN jsonb_build_object('ok',true,'pending',true,'request_id',rid);
END;
$$;

CREATE FUNCTION public.platform_staff_review_subscription(
  p_request_id uuid, p_approve boolean, p_reason text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  req public.staff_subscription_reviews%ROWTYPE;
  snap jsonb;
  changed jsonb;
BEGIN
  PERFORM 1 FROM public.platform_staff WHERE user_id = actor
    AND is_active AND (is_owner OR can_finance) FOR SHARE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','forbidden'); END IF;
  IF p_approve IS NULL OR coalesce(length(trim(p_reason)),0) NOT BETWEEN 4 AND 500 THEN
    RETURN jsonb_build_object('ok',false,'error','reason_required');
  END IF;
  SELECT * INTO req FROM public.staff_subscription_reviews WHERE id = p_request_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','not_found'); END IF;
  IF req.requested_by = actor OR req.before_state->>'user' IN (actor::text,req.requested_by::text) THEN
    RETURN jsonb_build_object('ok',false,'error','review_required');
  END IF;
  PERFORM 1 FROM public.platform_staff WHERE user_id = req.requested_by
    AND is_active AND (is_owner OR can_finance) FOR SHARE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','forbidden'); END IF;

  -- Same lock order as submission. Concurrent approvals serialize here.
  IF p_approve THEN
    snap := public._staff_subscription_state(req.subscription_id,true);
  END IF;
  SELECT * INTO req FROM public.staff_subscription_reviews
    WHERE id = p_request_id AND state = 'pending'
      AND requested_at > clock_timestamp() - interval '24 hours' FOR UPDATE;
  IF NOT FOUND OR (p_approve AND snap IS DISTINCT FROM req.before_state) THEN
    RETURN jsonb_build_object('ok',false,'error','stale_request');
  END IF;
  IF p_approve THEN
    UPDATE public.user_subscriptions AS s
    SET status = req.requested_status, auto_renew = false, updated_at = clock_timestamp(),
        cancelled_at = CASE WHEN req.requested_status = 'cancelled' THEN clock_timestamp() END
    WHERE id = req.subscription_id AND status = snap->>'status'
      AND user_id NOT IN (actor,req.requested_by)
      AND coalesce(ends_at,(end_date + 1)::timestamp AT TIME ZONE 'UTC') > clock_timestamp()
    RETURNING snap || jsonb_build_object('version',s.xmin::text,'status',s.status,
      'cancelled',extract(epoch FROM s.cancelled_at),'renew',s.auto_renew) INTO changed;
    IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','stale_request'); END IF;
  END IF;
  UPDATE public.staff_subscription_reviews
    SET state = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
        reviewed_by = actor, reviewed_at = clock_timestamp(), review_reason = trim(p_reason),
        after_state = changed
    WHERE id = p_request_id;
  IF p_approve THEN
    -- Never include staff identities, reasons or payment details in a device notice.
    INSERT INTO public.in_app_notifications
      (user_id, username, type, title, body, data, created_at, is_read)
    SELECT up.user_id, coalesce(nullif(trim(up.username),''),up.user_id::text),
      'subscription_status', 'تحديث الاشتراك', msg.ar,
      jsonb_build_object('title_ar','تحديث الاشتراك','title_en','Subscription update',
        'body_ar',msg.ar,'body_en',msg.en,'deep_route','subscriptions_hub',
        'subscription_id',req.subscription_id,'review_id',req.id,'channel','in_app'),
      clock_timestamp(),false
    FROM public.users_profiles up
    CROSS JOIN (SELECT
      CASE WHEN req.requested_status = 'active'
        THEN 'أُعيد تفعيل اشتراكك للمدة المتبقية دون تشغيل التجديد التلقائي.'
        ELSE 'أوقفت الإدارة اشتراكك والتجديد التلقائي. يمكنك التواصل مع الدعم للمراجعة.' END AS ar,
      CASE WHEN req.requested_status = 'active'
        THEN 'Your subscription was restored for the remaining term. Automatic renewal stays off.'
        ELSE 'Your subscription and automatic renewal were stopped. Contact support for a review.' END AS en
    ) msg
    WHERE up.user_id = (snap->>'user')::uuid;
  END IF;
  PERFORM public._staff_audit('review_subscription_status','user_subscriptions',
    req.subscription_id::text,jsonb_build_object('request_id',p_request_id,
      'approved',p_approve,'requested_by',req.requested_by,'to',req.requested_status));
  RETURN jsonb_build_object('ok',true,'approved',p_approve);
EXCEPTION WHEN unique_violation THEN
  -- A competing activation can win the unique active-per-audience index.
  RETURN jsonb_build_object('ok',false,'error','stale_request');
END;
$$;

CREATE FUNCTION public.platform_staff_subscription_desk(p_user_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  result jsonb;
BEGIN
  PERFORM 1 FROM public.platform_staff WHERE user_id = actor
    AND is_active AND (is_owner OR can_finance) FOR SHARE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','forbidden'); END IF;
  WITH pending AS MATERIALIZED (
    SELECT r.* FROM public.staff_subscription_reviews r
    JOIN public.user_subscriptions subs ON subs.id = r.subscription_id
    WHERE r.state = 'pending' AND r.requested_at > clock_timestamp() - interval '24 hours'
      AND (p_user_id IS NULL OR subs.user_id = p_user_id)
    ORDER BY r.requested_at, r.id LIMIT 50
  ), candidates AS (
    SELECT subscription_id AS id FROM pending
    UNION
    (SELECT s.id FROM public.user_subscriptions s
      WHERE (p_user_id IS NULL OR s.user_id = p_user_id)
        AND s.status IN ('active','cancelled') AND NOT s.is_lifetime
        AND NOT s.is_trial AND NOT s.is_topup AND s.period IN ('monthly','yearly')
      ORDER BY s.updated_at DESC, s.id LIMIT 50)
  )
  SELECT jsonb_agg(jsonb_build_object(
      'id',s.id,'user_id',s.user_id,'name_ar',p.name_ar,'name_en',p.name_en,
      'status',s.status,'end_date',s.end_date,'request_id',r.id,
      'requested_by',r.requested_by,'reason',r.reason,'requested_status',r.requested_status,
      'can_request',r.id IS NULL AND s.user_id <> actor
          AND public._staff_subscription_state(s.id,false) IS NOT NULL,
      'can_review',r.id IS NOT NULL AND actor NOT IN (s.user_id,r.requested_by)
          AND EXISTS (SELECT 1 FROM public.platform_staff a
             WHERE a.user_id = r.requested_by AND a.is_active AND (a.is_owner OR a.can_finance))
    ) ORDER BY r.requested_at NULLS LAST,s.updated_at DESC,s.id)
    INTO result FROM candidates c
    JOIN public.user_subscriptions s ON s.id = c.id
    JOIN public.subscription_plans p ON p.id = s.plan_id
    LEFT JOIN public.staff_subscription_reviews r ON r.subscription_id = s.id
      AND r.state = 'pending' AND r.requested_at > clock_timestamp() - interval '24 hours'
    WHERE NOT s.is_lifetime AND p.sort_order <> 15 AND p.plan_program IN ('monthly','yearly');
  RETURN jsonb_build_object('ok',true,'rows',coalesce(result,'[]'::jsonb));
END;
$$;

REVOKE ALL ON FUNCTION public.platform_staff_set_subscription_status(uuid,text,text),
  public.platform_staff_review_subscription(uuid,boolean,text),
  public.platform_staff_subscription_desk(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.platform_staff_set_subscription_status(uuid,text,text),
  public.platform_staff_review_subscription(uuid,boolean,text),
  public.platform_staff_subscription_desk(uuid) TO authenticated;

COMMIT;
