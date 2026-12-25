BEGIN;

CREATE TABLE IF NOT EXISTS public.real_estate_tax_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  feature_enabled boolean NOT NULL DEFAULT true,
  registered_tax boolean NOT NULL DEFAULT true,
  rate_basis_points integer NOT NULL DEFAULT 500
    CHECK (rate_basis_points BETWEEN 0 AND 10000),
  tax_inclusive boolean NOT NULL DEFAULT true,
  effective_from timestamptz,
  effective_to timestamptz,
  legal_name_ar text,
  legal_name_en text,
  tax_scope text NOT NULL DEFAULT 'real_estate_consideration',
  reasons_json jsonb NOT NULL DEFAULT '[]'::jsonb,
  exemption_rules_json jsonb NOT NULL DEFAULT '[]'::jsonb,
  rounding_mode text NOT NULL DEFAULT 'halalas',
  display_mode text NOT NULL DEFAULT 'separate',
  audit_log jsonb NOT NULL DEFAULT '[]'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT timezone('utc', now()),
  updated_by uuid
);

INSERT INTO public.real_estate_tax_settings(id) VALUES(true)
ON CONFLICT(id) DO NOTHING;

ALTER TABLE public.real_estate_tax_settings
  ADD COLUMN IF NOT EXISTS display_mode text NOT NULL DEFAULT 'separate';

CREATE OR REPLACE FUNCTION public._real_estate_tax_staff_can_manage()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path=public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_staff s
    WHERE s.user_id=auth.uid()
      AND coalesce(s.is_active,true)
      AND (coalesce(s.is_owner,false)
           OR coalesce(s.can_grant,false)
           OR coalesce(s.can_finance,false))
  );
$$;

CREATE OR REPLACE FUNCTION public._apply_current_real_estate_tax_to_listing()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=public
AS $$
DECLARE
  t public.real_estate_tax_settings%ROWTYPE;
BEGIN
  SELECT * INTO t FROM public.real_estate_tax_settings WHERE id;
  IF TG_OP='INSERT' AND coalesce(t.feature_enabled,true)
     AND NEW.vat_rate IS NOT DISTINCT FROM 0.0500::numeric THEN
    NEW.vat_rate := round(coalesce(t.rate_basis_points,500)/100.0/100.0,4);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS apply_current_real_estate_tax_properties ON public.properties;
CREATE TRIGGER apply_current_real_estate_tax_properties
BEFORE INSERT ON public.properties
FOR EACH ROW EXECUTE FUNCTION public._apply_current_real_estate_tax_to_listing();

DROP TRIGGER IF EXISTS apply_current_real_estate_tax_requests ON public.listing_requests;
CREATE TRIGGER apply_current_real_estate_tax_requests
BEFORE INSERT ON public.listing_requests
FOR EACH ROW EXECUTE FUNCTION public._apply_current_real_estate_tax_to_listing();

CREATE OR REPLACE FUNCTION public.get_public_real_estate_tax_snapshot()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path=public
AS $$
  SELECT coalesce((
    SELECT jsonb_build_object(
      'feature_enabled',t.feature_enabled,
      'registered_tax',t.registered_tax,
      'rate_basis_points',t.rate_basis_points,
      'tax_inclusive',t.tax_inclusive,
      'effective_from',t.effective_from,
      'effective_to',t.effective_to,
      'legal_name_ar',t.legal_name_ar,
      'legal_name_en',t.legal_name_en,
      'tax_scope',t.tax_scope,
      'rounding_mode',t.rounding_mode,
      'display_mode',t.display_mode
    )
    FROM public.real_estate_tax_settings t
    WHERE t.id
  ),'{}'::jsonb);
$$;

CREATE OR REPLACE FUNCTION public.get_real_estate_tax_settings()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path=public
AS $$
  SELECT CASE WHEN public._real_estate_tax_staff_can_manage() THEN
    coalesce((SELECT to_jsonb(t)-'updated_by'
              FROM public.real_estate_tax_settings t
              WHERE t.id),'{}'::jsonb)
  ELSE '{}'::jsonb END;
$$;

CREATE OR REPLACE FUNCTION public.upsert_real_estate_tax_settings(p_patch jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=public
AS $$
DECLARE
  v_basis integer;
BEGIN
  IF auth.uid() IS NULL OR NOT public._real_estate_tax_staff_can_manage() THEN
    RETURN jsonb_build_object('ok',false,'error','forbidden');
  END IF;
  IF p_patch IS NULL THEN
    RETURN jsonb_build_object('ok',false,'error','invalid_payload');
  END IF;
  v_basis := coalesce((p_patch->>'rate_basis_points')::integer,500);
  IF v_basis<0 OR v_basis>10000 THEN
    RETURN jsonb_build_object('ok',false,'error','invalid_tax_rate');
  END IF;

  UPDATE public.real_estate_tax_settings
  SET feature_enabled=coalesce((p_patch->>'feature_enabled')::boolean,feature_enabled),
      registered_tax=coalesce((p_patch->>'registered_tax')::boolean,registered_tax),
      rate_basis_points=v_basis,
      tax_inclusive=coalesce((p_patch->>'tax_inclusive')::boolean,tax_inclusive),
      effective_from=coalesce((p_patch->>'effective_from')::timestamptz,effective_from),
      effective_to=coalesce((p_patch->>'effective_to')::timestamptz,effective_to),
      legal_name_ar=coalesce(p_patch->>'legal_name_ar',legal_name_ar),
      legal_name_en=coalesce(p_patch->>'legal_name_en',legal_name_en),
      tax_scope=coalesce(p_patch->>'tax_scope',tax_scope),
      reasons_json=coalesce(p_patch->'reasons_json',reasons_json),
      exemption_rules_json=coalesce(p_patch->'exemption_rules_json',exemption_rules_json),
      rounding_mode=coalesce(p_patch->>'rounding_mode',rounding_mode),
      display_mode=coalesce(p_patch->>'display_mode',display_mode),
      audit_log=real_estate_tax_settings.audit_log || jsonb_build_array(jsonb_build_object(
        'at',timezone('utc',now()),
        'actor',auth.uid(),
        'action','real_estate_tax_settings_updated',
        'rate_basis_points',v_basis
      )),
      updated_at=timezone('utc',now()),
      updated_by=auth.uid()
  WHERE id;

  RETURN public.get_real_estate_tax_settings();
END;
$$;

CREATE OR REPLACE FUNCTION public.calculate_real_estate_tax(p_consideration_sar numeric)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path=public
AS $$
DECLARE
  t public.real_estate_tax_settings%ROWTYPE;
  v_consideration numeric:=greatest(0,round(coalesce(p_consideration_sar,0),2));
  v_base numeric;
  v_tax numeric:=0;
BEGIN
  SELECT * INTO t FROM public.real_estate_tax_settings WHERE id;
  v_base:=v_consideration;
  IF coalesce(t.feature_enabled,true) AND coalesce(t.rate_basis_points,500)>0 THEN
    IF coalesce(t.tax_inclusive,true) THEN
      v_base:=round(v_consideration/(1+(coalesce(t.rate_basis_points,500)/100.0/100)),2);
      v_tax:=round(v_consideration-v_base,2);
    ELSE
      v_tax:=round(v_consideration*(coalesce(t.rate_basis_points,500)/100.0/100),2);
    END IF;
  ELSE
    v_tax:=0;
  END IF;
  RETURN jsonb_build_object(
    'feature_enabled',coalesce(t.feature_enabled,true),
    'rate_basis_points',coalesce(t.rate_basis_points,500),
    'rate_percent',coalesce(t.rate_basis_points,500)/100.0,
    'tax_inclusive',coalesce(t.tax_inclusive,true),
    'consideration_sar',v_consideration,
    'base_sar',v_base,
    'tax_sar',v_tax,
    'gross_sar',round(v_base+v_tax,2),
    'snapshot',jsonb_build_object(
      'feature_enabled',coalesce(t.feature_enabled,true),
      'rate_basis_points',coalesce(t.rate_basis_points,500),
      'tax_inclusive',coalesce(t.tax_inclusive,true)
    )
  );
END;
$$;

ALTER TABLE public.real_estate_tax_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.real_estate_tax_settings FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_public_real_estate_tax_snapshot() FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_real_estate_tax_settings() FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.upsert_real_estate_tax_settings(jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.calculate_real_estate_tax(numeric) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_public_real_estate_tax_snapshot() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_real_estate_tax_settings() TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_real_estate_tax_settings(jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.calculate_real_estate_tax(numeric) TO authenticated;

COMMIT;
