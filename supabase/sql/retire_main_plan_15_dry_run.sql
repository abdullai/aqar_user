-- Draft for a verified development database only. Always roll back.
-- Keep existing invoices, paid subscriptions and operation credits intact.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '15s';

-- Populate a test database with one existing owner before this rehearsal.
CREATE TEMP TABLE retained_access ON COMMIT DROP AS
SELECT s.id, s.user_id, s.plan_id, s.status, s.ends_at, s.end_date, s.is_lifetime
FROM public.user_subscriptions s JOIN public.subscription_plans p ON p.id = s.plan_id
WHERE p.sort_order = 15 AND p.user_type = 'individual'
  AND s.status = 'active' AND s.is_lifetime
  AND NOT coalesce(s.is_topup, false) AND NOT coalesce(s.is_trial, false);

DO $$
BEGIN
  IF (SELECT count(DISTINCT user_id) FROM retained_access) <> 1 THEN
    RAISE EXCEPTION 'expected exactly one existing owner; review before proceeding';
  END IF;
END;
$$;

CREATE TEMP TABLE credit_snapshot ON COMMIT DROP AS
SELECT id, is_active, price_monthly, plan_program
FROM public.subscription_plans WHERE sort_order IN (16, 23, 24);

UPDATE public.subscription_plans
SET is_active = false
WHERE is_active AND (sort_order = 15 OR
  (plan_program = 'lifetime_one_time' AND coalesce(sort_order, 0) NOT IN (16, 23, 24)));

ALTER TABLE public.subscription_plans
  ADD CONSTRAINT active_subscription_program_check CHECK (
    NOT coalesce(is_active, false) OR (
      coalesce(sort_order, 0) <> 15 AND
      (plan_program <> 'lifetime_one_time' OR coalesce(sort_order, 0) IN (16, 23, 24))
    )
  );

-- Reject direct writes using stale plan IDs, including old client versions.
CREATE FUNCTION public.reject_retired_subscription_plan()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.plan_id IS NOT DISTINCT FROM OLD.plan_id THEN
    RETURN NEW;
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.subscription_plans p WHERE p.id = NEW.plan_id
      AND (p.sort_order = 15 OR (p.plan_program = 'lifetime_one_time'
        AND coalesce(p.sort_order, 0) NOT IN (16, 23, 24)))
  ) THEN
    RAISE EXCEPTION 'plan_unavailable' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.reject_retired_subscription_plan() FROM PUBLIC;

CREATE TRIGGER guard_new_billing_plan BEFORE INSERT OR UPDATE OF plan_id
ON public.billing_transactions FOR EACH ROW
EXECUTE FUNCTION public.reject_retired_subscription_plan();
CREATE TRIGGER guard_new_subscription_plan BEFORE INSERT OR UPDATE OF plan_id
ON public.user_subscriptions FOR EACH ROW
EXECUTE FUNCTION public.reject_retired_subscription_plan();

-- Exercise the same trigger without generating an actual bill.
CREATE TEMP TABLE plan_probe (plan_id uuid) ON COMMIT DROP;
CREATE TRIGGER guard_probe BEFORE INSERT ON plan_probe FOR EACH ROW
EXECUTE FUNCTION public.reject_retired_subscription_plan();
DO $$
DECLARE retired uuid;
BEGIN
  IF EXISTS (
    SELECT * FROM retained_access EXCEPT
    SELECT id, user_id, plan_id, status, ends_at, end_date, is_lifetime
    FROM public.user_subscriptions
  ) THEN RAISE EXCEPTION 'existing subscription changed'; END IF;
  SELECT id INTO STRICT retired FROM public.subscription_plans
    WHERE user_type = 'individual' AND sort_order = 15 LIMIT 1;
  BEGIN
    INSERT INTO plan_probe VALUES (retired);
    RAISE EXCEPTION 'retired plan accepted';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM <> 'plan_unavailable' THEN RAISE; END IF;
  END;
  IF NOT EXISTS (SELECT 1 FROM credit_snapshot) THEN
    RAISE EXCEPTION 'missing credit fixtures';
  END IF;
  INSERT INTO plan_probe SELECT id FROM credit_snapshot;
  IF EXISTS (
    SELECT * FROM credit_snapshot EXCEPT
    SELECT id, is_active, price_monthly, plan_program FROM public.subscription_plans
  ) THEN RAISE EXCEPTION 'credit rows changed'; END IF;
END;
$$;
ROLLBACK;
