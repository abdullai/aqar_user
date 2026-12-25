-- Draft for an isolated, backed-up development database with synthetic data.
-- Requires two authorized staff and one eligible user with a settled subscription.
-- Run as the test database administrator. Never point this test at production.
BEGIN;
DO $$
DECLARE
  target public.user_subscriptions%ROWTYPE;
  staff uuid[];
  response jsonb;
  rid uuid;
BEGIN
  SELECT s.* INTO STRICT target FROM public.user_subscriptions s
    WHERE s.status = 'active' AND public._staff_subscription_state(s.id,false) IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.platform_staff f WHERE f.user_id = s.user_id)
      AND NOT EXISTS (SELECT 1 FROM public.staff_subscription_reviews q
                      WHERE q.subscription_id = s.id AND q.state = 'pending')
    LIMIT 1;
  SELECT array_agg(user_id ORDER BY user_id) INTO staff FROM public.platform_staff
    WHERE is_active AND (is_owner OR can_finance);
  IF coalesce(cardinality(staff),0) < 2 THEN RAISE EXCEPTION 'two staff required'; END IF;
  IF has_table_privilege('authenticated','public.staff_subscription_reviews','UPDATE')
      OR has_table_privilege('authenticated','public.staff_subscription_reviews','SELECT')
      OR has_function_privilege('authenticated','public._staff_subscription_state(uuid,boolean)','EXECUTE')
      OR has_function_privilege('anon','public.platform_staff_subscription_desk(uuid)','EXECUTE')
  THEN RAISE EXCEPTION 'unexpected grants'; END IF;

  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub',target.user_id::text,true);
  response := public.platform_staff_subscription_desk(target.user_id);
  IF response->>'error' IS DISTINCT FROM 'forbidden' THEN RAISE EXCEPTION 'nonstaff read'; END IF;
  response := public.platform_staff_set_subscription_status(target.id,'cancelled','test cancellation');
  IF response->>'error' IS DISTINCT FROM 'forbidden' THEN RAISE EXCEPTION 'nonstaff request'; END IF;

  PERFORM set_config('request.jwt.claim.sub',staff[1]::text,true);
  response := public.platform_staff_set_subscription_status(target.id,'expired','test bypass');
  IF response->>'error' IS DISTINCT FROM 'bad_status' THEN RAISE EXCEPTION 'expired accepted'; END IF;
  response := public.platform_staff_set_subscription_status(target.id,'cancelled','test cancellation');
  rid := (response->>'request_id')::uuid;
  IF rid IS NULL THEN RAISE EXCEPTION 'submission failed'; END IF;
  response := public.platform_staff_set_subscription_status(target.id,'cancelled','duplicate request');
  IF response->>'error' IS DISTINCT FROM 'request_pending' THEN RAISE EXCEPTION 'duplicate'; END IF;
  response := public.platform_staff_review_subscription(rid,true,'same reviewer');
  IF response->>'error' IS DISTINCT FROM 'review_required' THEN RAISE EXCEPTION 'self review'; END IF;
  RESET ROLE;
  IF NOT EXISTS (SELECT 1 FROM public.user_subscriptions
                 WHERE id = target.id AND status = 'active') THEN
    RAISE EXCEPTION 'request changed entitlement before review';
  END IF;

  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub',staff[2]::text,true);
  response := public.platform_staff_review_subscription(rid,true,'confirm cancellation');
  IF response->>'ok' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'cancellation failed'; END IF;
  response := public.platform_staff_review_subscription(rid,true,'duplicate review');
  IF response->>'error' IS DISTINCT FROM 'stale_request' THEN RAISE EXCEPTION 'review replay'; END IF;

  PERFORM set_config('request.jwt.claim.sub',staff[1]::text,true);
  response := public.platform_staff_set_subscription_status(target.id,'active','restore original period');
  rid := (response->>'request_id')::uuid;
  IF rid IS NULL THEN RAISE EXCEPTION 'restore request failed'; END IF;
  RESET ROLE;
  BEGIN
    UPDATE public.user_subscriptions SET ends_at = clock_timestamp() - interval '1 minute'
      WHERE id = target.id;
    PERFORM set_config('request.jwt.claim.sub',staff[2]::text,true);
    response := public.platform_staff_review_subscription(rid,true,'expired subscription');
    IF response->>'error' IS DISTINCT FROM 'stale_request' THEN RAISE EXCEPTION 'expired restored'; END IF;
    RAISE EXCEPTION 'rollback simulated expiry' USING ERRCODE = 'P9101';
  EXCEPTION WHEN SQLSTATE 'P9101' THEN NULL;
  END;
  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub',staff[2]::text,true);
  response := public.platform_staff_review_subscription(rid,true,'confirm restoration');
  IF response->>'ok' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'restoration failed'; END IF;
  RESET ROLE;
  IF NOT EXISTS (SELECT 1 FROM public.user_subscriptions
      WHERE id = target.id AND status = 'active' AND NOT auto_renew AND cancelled_at IS NULL
        AND starts_at IS NOT DISTINCT FROM target.starts_at AND ends_at IS NOT DISTINCT FROM target.ends_at
        AND start_date = target.start_date AND end_date IS NOT DISTINCT FROM target.end_date)
  THEN RAISE EXCEPTION 'changed dates or auto renewal'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.platform_staff_audit_log
    WHERE staff_id = staff[2] AND action = 'review_subscription_status'
      AND payload->>'request_id' = rid::text)
  THEN RAISE EXCEPTION 'review audit missing'; END IF;
  IF (SELECT count(*) FROM public.in_app_notifications
      WHERE user_id = target.user_id AND type = 'subscription_status'
      AND data->>'review_id' = rid::text AND NOT (data::jsonb ? 'reason')) <> 1 THEN
    RAISE EXCEPTION 'expected one private account notice';
  END IF;
END;
$$;
ROLLBACK;
