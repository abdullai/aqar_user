-- Local draft. Enable only in a verified non-production database by setting
-- auth_runtime_config.development_payments_allowed to 'true' server-side.
-- Never infer permission from OTP mode. These flags grant no billing rights.
BEGIN;

-- Supabase installations can have explicit role grants in addition to PUBLIC.
-- These helpers only serve internal security-definer routines.
REVOKE ALL ON FUNCTION public.auth_cfg_bool(text, boolean),
  public.auth_cfg_int(text, integer) FROM PUBLIC, anon, authenticated;

CREATE TABLE public.development_payment_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  enabled boolean NOT NULL DEFAULT false,
  cards_visible boolean NOT NULL DEFAULT false,
  revision bigint NOT NULL DEFAULT 0 CHECK (revision >= 0),
  CHECK (enabled OR NOT cards_visible)
);

INSERT INTO public.development_payment_settings DEFAULT VALUES;
ALTER TABLE public.development_payment_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.development_payment_settings FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.development_payment_settings TO authenticated;
CREATE POLICY read_development_payment_settings
  ON public.development_payment_settings FOR SELECT TO authenticated
  USING (auth.uid() IS NOT NULL);

-- Revoke both switches on any change to the deployment permission. Restoring
-- that permission must never silently reactivate a previous owner's choice.
CREATE FUNCTION public._reset_development_payments()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF TG_OP <> 'TRUNCATE' THEN
    IF TG_OP = 'UPDATE' AND OLD.key = NEW.key AND OLD.value = NEW.value THEN
      RETURN NULL;
    END IF;
    IF OLD.key IS DISTINCT FROM 'development_payments_allowed'
       AND NEW.key IS DISTINCT FROM 'development_payments_allowed' THEN
      RETURN NULL;
    END IF;
  END IF;
  UPDATE public.development_payment_settings
  SET enabled = false, cards_visible = false, revision = revision + 1
  WHERE id;
  RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION public._reset_development_payments()
  FROM PUBLIC, anon, authenticated;
CREATE TRIGGER reset_development_payments
  AFTER INSERT OR UPDATE OR DELETE ON public.auth_runtime_config
  FOR EACH ROW EXECUTE FUNCTION public._reset_development_payments();
CREATE TRIGGER reset_development_payments_on_truncate
  AFTER TRUNCATE ON public.auth_runtime_config
  FOR EACH STATEMENT EXECUTE FUNCTION public._reset_development_payments();

CREATE FUNCTION public.get_development_payment_settings()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT jsonb_build_object(
    'enabled', s.enabled AND cfg.allowed,
    'cards_visible', s.cards_visible AND cfg.allowed,
    'revision', s.revision)
  FROM public.development_payment_settings s
  CROSS JOIN (SELECT EXISTS (
    SELECT 1 FROM public.auth_runtime_config
    WHERE key = 'development_payments_allowed' AND value = 'true'
  ) AS allowed) cfg
  WHERE s.id AND auth.uid() IS NOT NULL;
$$;

CREATE FUNCTION public.set_development_payment_settings(
  p_enabled boolean, p_cards_visible boolean, p_revision bigint
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  previous public.development_payment_settings%ROWTYPE;
  result jsonb;
BEGIN
  PERFORM 1 FROM public.platform_staff
  WHERE user_id = auth.uid() AND is_active AND is_owner FOR SHARE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  IF p_enabled IS NULL OR p_cards_visible IS NULL OR p_revision IS NULL
      OR p_revision < 0 OR (p_cards_visible AND NOT p_enabled) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_settings');
  END IF;
  IF p_enabled THEN
    PERFORM 1 FROM public.auth_runtime_config
      WHERE key = 'development_payments_allowed' AND value = 'true' FOR SHARE;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'error', 'development_only');
    END IF;
  END IF;

  SELECT * INTO STRICT previous FROM public.development_payment_settings
  WHERE id FOR UPDATE;
  IF previous.revision <> p_revision THEN
    RETURN jsonb_build_object('ok', false, 'error', 'revision_conflict');
  END IF;

  UPDATE public.development_payment_settings
  SET enabled = p_enabled, cards_visible = p_cards_visible, revision = revision + 1
  WHERE id
  RETURNING jsonb_build_object('enabled', enabled, 'cards_visible', cards_visible,
                               'revision', revision) INTO result;

  PERFORM public._staff_audit('change_development_payment_settings',
    'development_payment_settings', 'true',
    jsonb_build_object('before', to_jsonb(previous) - 'id', 'after', result));
  RETURN result || jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.get_development_payment_settings(),
  public.set_development_payment_settings(boolean, boolean, bigint)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_development_payment_settings(),
  public.set_development_payment_settings(boolean, boolean, bigint)
  TO authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime')
    AND NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
        AND tablename = 'development_payment_settings'
    ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.development_payment_settings;
  END IF;
END;
$$;

COMMIT;
