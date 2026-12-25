-- Local draft. Replace the existing write paths; no separate role registry.
BEGIN;

REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.platform_staff,
  public.platform_staff_audit_log FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._staff_audit(text, text, text, jsonb)
  FROM PUBLIC, anon, authenticated;

-- Protect an active owner even when auth.users deletion cascades. Lock another
-- active owner until commit so concurrent removals cannot both succeed.
CREATE FUNCTION public._guard_last_active_owner()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF OLD.is_owner AND OLD.is_active THEN
    IF TG_OP = 'UPDATE' AND NEW.is_owner AND NEW.is_active
        AND NEW.user_id = OLD.user_id THEN
      RETURN NEW;
    END IF;
    PERFORM 1 FROM public.platform_staff
      WHERE is_owner AND is_active AND user_id <> OLD.user_id
      ORDER BY user_id LIMIT 1 FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'last_active_owner' USING ERRCODE = '23514';
    END IF;
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public._guard_last_active_owner() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER protect_last_active_owner
  BEFORE UPDATE OR DELETE ON public.platform_staff
  FOR EACH ROW EXECUTE FUNCTION public._guard_last_active_owner();

CREATE OR REPLACE FUNCTION public.platform_staff_grant_ops(
  p_user_id uuid, p_support boolean DEFAULT true, p_moderate boolean DEFAULT false,
  p_finance boolean DEFAULT false, p_grant boolean DEFAULT false,
  p_active boolean DEFAULT true, p_ads boolean DEFAULT false,
  p_promo boolean DEFAULT false, p_ban boolean DEFAULT false,
  p_team_comms boolean DEFAULT false
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  previous public.platform_staff%ROWTYPE;
  assigned jsonb;
  revoke_all boolean;
BEGIN
  PERFORM 1 FROM public.platform_staff
    WHERE user_id = actor AND is_active AND is_owner FOR SHARE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'forbidden'); END IF;
  IF p_user_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'user_required');
  END IF;
  IF p_user_id = actor THEN
    RETURN jsonb_build_object('ok', false, 'error', 'self_change');
  END IF;
  IF array_position(ARRAY[p_support,p_moderate,p_finance,p_grant,p_active,
         p_ads,p_promo,p_ban,p_team_comms], NULL::boolean) IS NOT NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_permissions');
  END IF;
  assigned := to_jsonb(array_remove(ARRAY[
    CASE WHEN p_support THEN 'support' END,
    CASE WHEN p_moderate THEN 'compliance' END,
    CASE WHEN p_finance THEN 'finance' END,
    CASE WHEN p_grant THEN 'deputy' END,
    CASE WHEN p_ads THEN 'ads' END,
    CASE WHEN p_promo THEN 'promo' END,
    CASE WHEN p_ban THEN 'ban' END,
    CASE WHEN p_team_comms THEN 'team' END
  ], NULL::text));
  revoke_all := assigned = '[]'::jsonb;
  IF p_active AND revoke_all THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_permissions');
  END IF;

  -- Serialize even first-time assignments to a given user.
  PERFORM 1 FROM auth.users WHERE id = p_user_id FOR NO KEY UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'user_not_found'); END IF;
  SELECT * INTO previous FROM public.platform_staff WHERE user_id = p_user_id FOR UPDATE;
  IF previous.is_owner THEN
    RETURN jsonb_build_object('ok', false, 'error', 'protected_owner');
  END IF;
  IF NOT p_active AND previous.user_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'user_not_found');
  END IF;

  -- Retain role names for reactivation, but no live capabilities while inactive.
  INSERT INTO public.platform_staff AS s (
    user_id, role, roles, is_active, is_owner, can_grant, can_support,
    can_moderate, can_finance, can_ads, can_promo, can_ban, can_team_comms, can_refund
  ) VALUES (
    p_user_id, CASE WHEN NOT p_active THEN 'staff' WHEN p_grant THEN 'deputy'
      WHEN p_finance THEN 'finance' WHEN p_moderate THEN 'compliance' ELSE 'staff' END,
    assigned, p_active, false, p_active AND p_grant, p_active AND p_support,
    p_active AND p_moderate, p_active AND p_finance, p_active AND p_ads,
    p_active AND p_promo, p_active AND p_ban, p_active AND p_team_comms, false
  )
  ON CONFLICT (user_id) DO UPDATE SET
    role = excluded.role, roles = excluded.roles, is_active = excluded.is_active,
    can_grant = excluded.can_grant, can_support = excluded.can_support,
    can_moderate = excluded.can_moderate, can_finance = excluded.can_finance,
    can_ads = excluded.can_ads, can_promo = excluded.can_promo,
    can_ban = excluded.can_ban, can_team_comms = excluded.can_team_comms,
    can_refund = s.can_refund AND s.is_active AND s.can_finance AND excluded.can_finance
  WHERE NOT s.is_owner;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'protected_owner');
  END IF;
  PERFORM public._staff_audit(
    CASE WHEN revoke_all THEN 'revoke_ops' ELSE 'grant_ops' END,
    'platform_staff', p_user_id::text,
    jsonb_build_object('previous_roles', previous.roles, 'previous_active', previous.is_active,
      'roles', assigned, 'active', p_active));
  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.platform_staff_revoke_ops(p_user_id uuid)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path = '' AS $$
  SELECT public.platform_staff_grant_ops(
    p_user_id, false, false, false, false, false, false, false, false, false);
$$;

-- Include obsolete overloads if present on a previously upgraded installation.
DO $$
DECLARE
  signature regprocedure;
BEGIN
  FOR signature IN
    SELECT p.oid::regprocedure FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.prokind = 'f'
      AND p.proname IN ('platform_staff_grant_ops', 'platform_staff_revoke_ops')
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', signature);
  END LOOP;
END;
$$;
GRANT EXECUTE ON FUNCTION public.platform_staff_grant_ops(uuid,boolean,boolean,
  boolean,boolean,boolean,boolean,boolean,boolean,boolean),
  public.platform_staff_revoke_ops(uuid) TO authenticated;

COMMIT;
