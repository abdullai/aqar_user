-- Independent VAT foundation and transactional renewal period claim.
-- This migration does not enable VAT or alter the existing 5% real-estate system.
BEGIN;

CREATE TABLE IF NOT EXISTS public.vat_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  registered boolean NOT NULL DEFAULT false,
  feature_enabled boolean NOT NULL DEFAULT false,
  legal_name_ar text,
  legal_name_en text,
  vat_number text,
  commercial_registration text,
  establishment_id_type text,
  branch_name text,
  branch_id text,
  registration_date date,
  registration_start_date date,
  certificate_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  national_address jsonb NOT NULL DEFAULT '{}'::jsonb,
  contact_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  vat_rate_basis_points integer NOT NULL DEFAULT 1500 CHECK (vat_rate_basis_points BETWEEN 0 AND 10000),
  rate_effective_from timestamptz,
  rate_effective_to timestamptz,
  tax_inclusive boolean NOT NULL DEFAULT false,
  electronic_invoicing_enabled boolean NOT NULL DEFAULT false,
  electronic_phase text NOT NULL DEFAULT 'disabled',
  zatca_environment text NOT NULL DEFAULT 'test',
  obligation_start date,
  linkage_status text NOT NULL DEFAULT 'not_configured',
  certificate_expires_at timestamptz,
  invoice_unit_ids jsonb NOT NULL DEFAULT '[]'::jsonb,
  last_verification_status text,
  last_submission_status text,
  error_log jsonb NOT NULL DEFAULT '[]'::jsonb,
  audit_log jsonb NOT NULL DEFAULT '[]'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT timezone('utc', now()),
  updated_by uuid
);

ALTER TABLE public.vat_settings
  ADD COLUMN IF NOT EXISTS vat_rounding_mode text NOT NULL DEFAULT 'halalas',
  ADD COLUMN IF NOT EXISTS vat_display_mode text NOT NULL DEFAULT 'separate',
  ADD COLUMN IF NOT EXISTS certificate_status text NOT NULL DEFAULT 'not_configured';

INSERT INTO public.vat_settings(id) VALUES(true)
ON CONFLICT(id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.vat_service_classifications (
  service_key text PRIMARY KEY,
  label_ar text NOT NULL,
  label_en text NOT NULL,
  tax_category text NOT NULL DEFAULT 'not_classified'
    CHECK (tax_category IN ('standard','exempt','zero','outside_scope','not_subject','not_classified')),
  exemption_reason text,
  zero_reason text,
  outside_scope_reason text,
  updated_at timestamptz NOT NULL DEFAULT timezone('utc', now()),
  updated_by uuid
);

INSERT INTO public.vat_service_classifications(service_key,label_ar,label_en,tax_category)
VALUES
  ('subscription_monthly','اشتراك شهري','Monthly subscription','not_classified'),
  ('subscription_yearly','اشتراك سنوي','Yearly subscription','not_classified'),
  ('subscription_one_time','اشتراك لمرة واحدة','One-time subscription','not_classified'),
  ('subscription_lifetime','اشتراك مدى الحياة','Lifetime subscription','not_classified'),
  ('add_on','إضافة','Add-on','not_classified'),
  ('extra_deal','صفقة إضافية','Extra deal','not_classified'),
  ('advertising','خدمة إعلان','Advertising service','not_classified'),
  ('featured_ad','إعلان مميز','Featured advertisement','not_classified'),
  ('marketing_service','خدمة تسويقية','Marketing service','not_classified'),
  ('platform_commission','عمولة المنصة','Platform commission','not_classified'),
  ('service_fee','رسوم خدمة','Service fee','not_classified'),
  ('brokerage_fee','رسوم الوساطة','Brokerage fee','not_classified'),
  ('upgrade','ترقية','Upgrade','not_classified'),
  ('auto_renew','تجديد تلقائي','Auto-renewal','not_classified'),
  ('refund','استرداد','Refund','not_classified')
ON CONFLICT(service_key) DO NOTHING;

ALTER TABLE public.billing_transactions
  ADD COLUMN IF NOT EXISTS vat_tax_classification text,
  ADD COLUMN IF NOT EXISTS vat_snapshot jsonb,
  ADD COLUMN IF NOT EXISTS vat_document_type text,
  ADD COLUMN IF NOT EXISTS tax_invoice_uuid text,
  ADD COLUMN IF NOT EXISTS invoice_hash text,
  ADD COLUMN IF NOT EXISTS seller_vat_number text,
  ADD COLUMN IF NOT EXISTS seller_legal_name_ar text;

CREATE OR REPLACE FUNCTION public._vat_staff_can_manage()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_staff s
    WHERE s.user_id = auth.uid()
      AND coalesce(s.is_active, true)
      AND (coalesce(s.is_owner, false) OR coalesce(s.can_grant, false)
           OR coalesce(s.can_finance, false))
  );
$$;

CREATE OR REPLACE FUNCTION public.get_vat_settings()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE WHEN public._vat_staff_can_manage() THEN
    coalesce((SELECT to_jsonb(v) - 'updated_by' FROM public.vat_settings v WHERE v.id), '{}'::jsonb)
  ELSE '{}'::jsonb END;
$$;

CREATE OR REPLACE FUNCTION public.get_vat_service_classifications()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE WHEN public._vat_staff_can_manage() THEN
    coalesce((SELECT jsonb_agg(to_jsonb(c) ORDER BY c.service_key)
              FROM public.vat_service_classifications c), '[]'::jsonb)
  ELSE '[]'::jsonb END;
$$;

CREATE OR REPLACE FUNCTION public.upsert_vat_settings(p_patch jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_number text;
BEGIN
  IF auth.uid() IS NULL OR NOT public._vat_staff_can_manage() THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  IF p_patch IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_payload');
  END IF;

  v_number := nullif(trim(coalesce(p_patch->>'vat_number','')), '');
  IF v_number IS NOT NULL AND NOT (v_number ~ '^3[0-9]{13}3$') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_vat_number_format');
  END IF;
  IF coalesce(p_patch->>'feature_enabled','false')::boolean
     AND coalesce(p_patch->>'registered','false')::boolean
     AND v_number IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'vat_number_required');
  END IF;
  IF coalesce(p_patch->>'feature_enabled','false')::boolean
     AND coalesce(p_patch->>'registered','false')::boolean
     AND NOT EXISTS (
       SELECT 1 FROM public.vat_settings s
       WHERE s.id
         AND coalesce(p_patch->>'legal_name_ar', s.legal_name_ar) IS NOT NULL
         AND btrim(coalesce(p_patch->>'legal_name_ar', s.legal_name_ar)) <> ''
     ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'legal_name_ar_required');
  END IF;

  UPDATE public.vat_settings
  SET registered = coalesce((p_patch->>'registered')::boolean, registered),
      feature_enabled = coalesce((p_patch->>'feature_enabled')::boolean, feature_enabled),
      legal_name_ar = coalesce(p_patch->>'legal_name_ar', legal_name_ar),
      legal_name_en = coalesce(p_patch->>'legal_name_en', legal_name_en),
      vat_number = coalesce(v_number, vat_number),
      commercial_registration = coalesce(p_patch->>'commercial_registration', commercial_registration),
      establishment_id_type = coalesce(p_patch->>'establishment_id_type', establishment_id_type),
      branch_name = coalesce(p_patch->>'branch_name', branch_name),
      branch_id = coalesce(p_patch->>'branch_id', branch_id),
      registration_date = coalesce((p_patch->>'registration_date')::date, registration_date),
      registration_start_date = coalesce((p_patch->>'registration_start_date')::date, registration_start_date),
      national_address = coalesce(p_patch->'national_address', national_address),
      contact_json = coalesce(p_patch->'contact_json', contact_json),
      vat_rate_basis_points = coalesce((p_patch->>'vat_rate_basis_points')::integer, vat_rate_basis_points),
      rate_effective_from = coalesce((p_patch->>'rate_effective_from')::timestamptz, rate_effective_from),
      rate_effective_to = coalesce((p_patch->>'rate_effective_to')::timestamptz, rate_effective_to),
      tax_inclusive = coalesce((p_patch->>'tax_inclusive')::boolean, tax_inclusive),
      vat_rounding_mode = coalesce(p_patch->>'vat_rounding_mode', vat_rounding_mode),
      vat_display_mode = coalesce(p_patch->>'vat_display_mode', vat_display_mode),
      certificate_status = coalesce(p_patch->>'certificate_status', certificate_status),
      electronic_invoicing_enabled = coalesce((p_patch->>'electronic_invoicing_enabled')::boolean, electronic_invoicing_enabled),
      electronic_phase = coalesce(p_patch->>'electronic_phase', electronic_phase),
      zatca_environment = coalesce(p_patch->>'zatca_environment', zatca_environment),
      obligation_start = coalesce((p_patch->>'obligation_start')::date, obligation_start),
      linkage_status = coalesce(p_patch->>'linkage_status', linkage_status),
      certificate_expires_at = coalesce((p_patch->>'certificate_expires_at')::timestamptz, certificate_expires_at),
      invoice_unit_ids = coalesce(p_patch->'invoice_unit_ids', invoice_unit_ids),
      audit_log = vat_settings.audit_log || jsonb_build_array(jsonb_build_object(
        'at', timezone('utc', now()),
        'actor', auth.uid(),
        'action', 'settings_updated'
      )),
      updated_at = timezone('utc', now()),
      updated_by = auth.uid()
  WHERE id;

  RETURN public.get_vat_settings();
END;
$$;

CREATE OR REPLACE FUNCTION public.upsert_vat_service_classification(
  p_service_key text,
  p_tax_category text,
  p_exemption_reason text DEFAULT NULL,
  p_zero_reason text DEFAULT NULL,
  p_outside_scope_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public._vat_staff_can_manage() THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;
  IF p_service_key IS NULL OR trim(p_service_key) = '' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'service_key_required');
  END IF;
  IF p_tax_category NOT IN ('standard','exempt','zero','outside_scope','not_subject','not_classified') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_tax_category');
  END IF;
  UPDATE public.vat_service_classifications
  SET tax_category = p_tax_category,
      exemption_reason = p_exemption_reason,
      zero_reason = p_zero_reason,
      outside_scope_reason = p_outside_scope_reason,
      updated_at = timezone('utc', now()),
      updated_by = auth.uid()
  WHERE service_key = trim(p_service_key);
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'service_not_found');
  END IF;
  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.calculate_vat_charge(
  p_service_key text,
  p_amount_sar numeric,
  p_discount_sar numeric DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_settings public.vat_settings%ROWTYPE;
  v_class public.vat_service_classifications%ROWTYPE;
  v_amount numeric := greatest(0, round(coalesce(p_amount_sar,0),2));
  v_discount numeric := greatest(0, round(coalesce(p_discount_sar,0),2));
  v_net numeric;
  v_base numeric;
  v_vat numeric;
  v_rate numeric;
BEGIN
  SELECT * INTO v_settings FROM public.vat_settings WHERE id;
  SELECT * INTO v_class FROM public.vat_service_classifications WHERE service_key=trim(coalesce(p_service_key,''));
  IF NOT FOUND THEN
    v_class.tax_category := 'not_classified';
  END IF;
  v_net := greatest(0, v_amount-v_discount);
  v_vat := 0;
  v_base := v_net;
  v_rate := coalesce(v_settings.vat_rate_basis_points,1500)/100.0;

  IF coalesce(v_settings.feature_enabled,false)
     AND coalesce(v_settings.registered,false)
     AND v_class.tax_category='standard' THEN
    IF coalesce(v_settings.tax_inclusive,false) THEN
      v_base := round(v_net/(1+(v_rate/100)),2);
      v_vat := round(v_net-v_base,2);
    ELSE
      v_vat := round(v_net*(v_rate/100),2);
      v_base := v_net;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'ok',true,
    'feature_enabled',coalesce(v_settings.feature_enabled,false),
    'tax_category',v_class.tax_category,
    'base_sar',v_base,
    'discount_sar',v_discount,
    'net_sar',v_net,
    'vat_rate_percent',CASE WHEN v_class.tax_category='standard' THEN v_rate ELSE 0 END,
    'vat_sar',v_vat,
    'gross_sar',round(v_base+v_vat,2),
    'snapshot',jsonb_build_object(
      'tax_category',v_class.tax_category,
      'vat_rate_basis_points',coalesce(v_settings.vat_rate_basis_points,1500),
      'tax_inclusive',coalesce(v_settings.tax_inclusive,false),
      'feature_enabled',coalesce(v_settings.feature_enabled,false)
    )
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_public_vat_snapshot()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT coalesce((
    SELECT jsonb_build_object(
      'feature_enabled', v.feature_enabled,
      'registered', v.registered,
      'vat_number', v.vat_number,
      'legal_name_ar', v.legal_name_ar,
      'legal_name_en', v.legal_name_en,
      'vat_rate_basis_points', v.vat_rate_basis_points,
      'tax_inclusive', v.tax_inclusive,
      'electronic_invoicing_enabled', v.electronic_invoicing_enabled,
      'electronic_phase', v.electronic_phase,
      'zatca_environment', v.zatca_environment,
      'linkage_status', v.linkage_status,
      'national_address', v.national_address,
      'vat_rounding_mode', v.vat_rounding_mode,
      'vat_display_mode', v.vat_display_mode
    )
    FROM public.vat_settings v
    WHERE v.id
  ), '{}'::jsonb);
$$;

CREATE OR REPLACE FUNCTION public.validate_payment_intent(
  p_plan_id uuid,
  p_period text,
  p_amount_sar numeric,
  p_with_auto_pay boolean DEFAULT false,
  p_upgrade_subscription_id uuid DEFAULT NULL,
  p_idempotency_key text DEFAULT NULL,
  p_promo_code text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_can jsonb;
  v_offer jsonb;
  v_expected numeric(10,2);
  v_diff numeric(10,2);
  v_rate jsonb;
  v_sort int := 0;
  v_addon boolean := false;
  v_hold jsonb;
  v_assert jsonb;
  v_period text := public._normalize_billing_period(p_period);
  v_pid uuid;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'auth_required');
  END IF;
  v_assert := public.subscription_assert_plan_allowed(v_uid,p_plan_id);
  IF coalesce((v_assert->>'ok')::boolean,false) IS DISTINCT FROM true THEN
    RETURN jsonb_build_object('ok',false,'error',coalesce(v_assert->>'error','plan_account_mismatch'),'detail',v_assert);
  END IF;
  v_rate := public._payment_rate_limit_check(v_uid,'subscribe',10,10);
  IF coalesce((v_rate->>'allowed')::boolean,false) IS FALSE THEN
    RETURN jsonb_build_object('ok',false,'error','rate_limited','retry_after_minutes',10);
  END IF;
  SELECT coalesce(sort_order,0) INTO v_sort FROM public.subscription_plans WHERE id=p_plan_id;
  v_addon := coalesce(v_sort IN (11,12,13,21,22,23),false);
  IF p_upgrade_subscription_id IS NULL THEN
    v_can := public.subscription_can_subscribe(p_plan_id);
    IF coalesce((v_can->>'can_subscribe')::boolean,false) IS FALSE THEN
      IF NOT (v_addon AND coalesce(v_can->>'reason','') IN ('already_active_subscription','upgrade_only')) THEN
        RETURN jsonb_build_object('ok',false,'error',coalesce(v_can->>'reason','not_allowed'),'detail',v_can);
      END IF;
    END IF;
  END IF;
  v_offer := public.quote_checkout_offer_with_vat(
    p_plan_id,v_period,p_with_auto_pay,p_promo_code,p_upgrade_subscription_id,'subscribe_new'
  );
  IF coalesce((v_offer->>'ok')::boolean,false) IS DISTINCT FROM true THEN
    RETURN v_offer;
  END IF;
  v_expected := coalesce((v_offer->>'final_amount')::numeric(10,2),0);
  IF p_amount_sar IS NOT NULL THEN
    v_diff := abs(round(coalesce(p_amount_sar,0)-v_expected,2));
    IF v_diff>0.05 THEN
      RETURN jsonb_build_object(
        'ok',false,'error','amount_mismatch','submitted',p_amount_sar,
        'expected',v_expected,'offer',v_offer
      );
    END IF;
  END IF;
  IF coalesce(v_offer->>'promo_code','')<>'' THEN
    SELECT id INTO v_pid FROM public.subscription_promotions
     WHERE lower(code)=lower(v_offer->>'promo_code') LIMIT 1;
    IF v_pid IS NOT NULL THEN
      v_hold:=public._promo_hold_for_user(v_pid,v_uid);
      IF coalesce((v_hold->>'ok')::boolean,false) IS DISTINCT FROM true THEN
        RETURN v_hold;
      END IF;
    END IF;
  END IF;
  RETURN jsonb_build_object(
    'ok',true,'plan_id',p_plan_id,'period',v_period,
    'with_auto_pay',coalesce((v_offer->>'show_auto_pay')::boolean,false),
    'expected_amount',v_expected,'submitted_amount',p_amount_sar,
    'offer',v_offer,'breakdown',v_offer->'breakdown','promo',v_offer->'promo',
    'rate',v_rate,'addon',v_addon
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.quote_checkout_offer_with_vat(
  p_plan_id uuid,
  p_period text,
  p_with_auto_pay boolean DEFAULT false,
  p_promo_code text DEFAULT NULL,
  p_upgrade_subscription_id uuid DEFAULT NULL,
  p_purpose text DEFAULT 'subscribe_new'
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path=public
AS $$
DECLARE
  v_quote jsonb;
  v_purpose text := lower(trim(coalesce(p_purpose,'subscribe_new')));
  v_period text := public._normalize_billing_period(p_period);
  v_service_key text;
  v_tax jsonb;
  v_final numeric(12,2);
  v_base numeric(12,2);
  v_discount numeric(12,2);
BEGIN
  v_quote := public.quote_checkout_offer(
    p_plan_id,p_period,p_with_auto_pay,p_promo_code,p_upgrade_subscription_id,v_purpose
  );
  IF coalesce((v_quote->>'ok')::boolean,false) IS DISTINCT FROM true THEN
    RETURN v_quote;
  END IF;

  v_service_key := CASE
    WHEN v_purpose='upgrade' THEN 'upgrade'
    WHEN v_purpose='auto_renew' THEN 'auto_renew'
    WHEN v_purpose='refund' THEN 'refund'
    WHEN v_period='yearly' THEN 'subscription_yearly'
    WHEN v_period='one_time' THEN 'subscription_one_time'
    ELSE 'subscription_monthly'
  END;
  v_final := coalesce((v_quote->>'final_amount')::numeric,0);
  v_base := coalesce((v_quote->>'base_price')::numeric,v_final);
  v_discount := coalesce((v_quote->>'discount_sar')::numeric,0);
  v_tax := public.calculate_vat_charge(v_service_key,v_base,v_discount);
  v_final := coalesce((v_tax->>'gross_sar')::numeric, v_final);

  RETURN v_quote || jsonb_build_object(
    'final_amount',v_final,
    'vat_gross_sar',v_final,
    'vat_snapshot',v_tax->'snapshot',
    'vat_feature_enabled',coalesce(v_tax->>'feature_enabled','false')::boolean,
    'vat_tax_category',v_tax->>'tax_category',
    'vat_rate_percent',coalesce((v_tax->>'vat_rate_percent')::numeric,0),
    'vat_sar',coalesce((v_tax->>'vat_sar')::numeric,0),
    'vat_base_sar',coalesce((v_tax->>'base_sar')::numeric,0),
    'vat_gross_sar',coalesce((v_tax->>'gross_sar')::numeric,0)
  );
END;
$$;

CREATE TABLE IF NOT EXISTS public.subscription_period_claims (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_id uuid NOT NULL,
  period_start timestamptz NOT NULL,
  period_end timestamptz,
  billing_transaction_id uuid,
  status text NOT NULL DEFAULT 'claimed',
  claimed_at timestamptz NOT NULL DEFAULT timezone('utc',now()),
  UNIQUE(subscription_id, period_start)
);

CREATE OR REPLACE FUNCTION public.claim_subscription_renewal_period(
  p_subscription_id uuid,
  p_period_start timestamptz,
  p_period_end timestamptz,
  p_billing_transaction_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=public
AS $$
DECLARE v_id uuid;
BEGIN
  IF p_subscription_id IS NULL OR p_period_start IS NULL THEN
    RETURN jsonb_build_object('ok',false,'error','period_required');
  END IF;
  INSERT INTO public.subscription_period_claims(subscription_id,period_start,period_end,billing_transaction_id)
  VALUES(p_subscription_id,p_period_start,p_period_end,p_billing_transaction_id)
  ON CONFLICT(subscription_id,period_start) DO NOTHING
  RETURNING id INTO v_id;
  IF v_id IS NULL THEN
    RETURN jsonb_build_object('ok',true,'claimed',false,'reason','period_already_claimed');
  END IF;
  RETURN jsonb_build_object('ok',true,'claimed',true,'claim_id',v_id);
END;
$$;

CREATE OR REPLACE FUNCTION public._snapshot_billing_vat()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=public
AS $$
DECLARE
  v_purpose text := lower(trim(coalesce(NEW.purpose, NEW.gateway_response->>'purpose', 'subscribe_new')));
  v_service_key text;
  v_charge jsonb;
BEGIN
  v_service_key := CASE
    WHEN v_purpose = 'auto_renew' THEN 'auto_renew'
    WHEN v_purpose = 'upgrade' THEN 'upgrade'
    WHEN v_purpose IN ('subscribe_new','subscribe','subscription_checkout','renew','period_switch') THEN
      CASE lower(trim(coalesce(NEW.billing_period,'')))
        WHEN 'yearly' THEN 'subscription_yearly'
        WHEN 'one_time' THEN 'subscription_one_time'
        ELSE 'subscription_monthly'
      END
    WHEN v_purpose = 'refund' THEN 'refund'
    ELSE 'add_on'
  END;

  v_charge := public.calculate_vat_charge(
    v_service_key,
    greatest(coalesce(NEW.subtotal_sar, NEW.amount, 0),0),
    greatest(coalesce(NEW.discount_sar,0),0)
  );

  NEW.vat_tax_classification := coalesce(v_charge->>'tax_category','not_classified');
  NEW.vat_sar := coalesce((v_charge->>'vat_sar')::numeric,0);
  NEW.vat_snapshot := coalesce(v_charge->'snapshot','{}'::jsonb);
  NEW.seller_vat_number := (
    SELECT vat_number FROM public.vat_settings WHERE id
  );
  NEW.seller_legal_name_ar := (
    SELECT legal_name_ar FROM public.vat_settings WHERE id
  );
  NEW.vat_document_type := CASE
    WHEN coalesce(v_charge->>'tax_category','') = 'standard'
      AND coalesce((SELECT feature_enabled FROM public.vat_settings WHERE id),false)
      AND coalesce((SELECT registered FROM public.vat_settings WHERE id),false)
      THEN 'tax_invoice'
    ELSE 'non_tax_document'
  END;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS billing_vat_snapshot_trigger ON public.billing_transactions;
CREATE TRIGGER billing_vat_snapshot_trigger
BEFORE INSERT ON public.billing_transactions
FOR EACH ROW
EXECUTE FUNCTION public._snapshot_billing_vat();

ALTER TABLE public.vat_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vat_service_classifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscription_period_claims ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.vat_settings FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.vat_service_classifications FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.subscription_period_claims FROM PUBLIC, anon;
GRANT SELECT ON public.vat_settings TO authenticated;
GRANT SELECT ON public.vat_service_classifications TO authenticated;

REVOKE ALL ON FUNCTION public.get_vat_settings() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_public_vat_snapshot() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_vat_service_classifications() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.upsert_vat_settings(jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.upsert_vat_service_classification(text,text,text,text,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.calculate_vat_charge(text,numeric,numeric) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.quote_checkout_offer_with_vat(uuid,text,boolean,text,uuid,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.validate_payment_intent(uuid,text,numeric,boolean,uuid,text,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.claim_subscription_renewal_period(uuid,timestamptz,timestamptz,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_vat_settings() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_vat_snapshot() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_vat_service_classifications() TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_vat_settings(jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_vat_service_classification(text,text,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.calculate_vat_charge(text,numeric,numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.quote_checkout_offer_with_vat(uuid,text,boolean,text,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.validate_payment_intent(uuid,text,numeric,boolean,uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_subscription_renewal_period(uuid,timestamptz,timestamptz,uuid) TO service_role;

COMMIT;
