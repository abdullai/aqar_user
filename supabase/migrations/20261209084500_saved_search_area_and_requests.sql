-- مطابقة البحث المحفوظ مع المساحة، ومع الطلبات العقارية المنشورة.
-- أي خطأ في التنبيه لا يوقف نشر الإعلان أو الطلب.

BEGIN;

CREATE TABLE IF NOT EXISTS public.saved_search_request_matches (
  search_id uuid NOT NULL REFERENCES public.saved_property_searches (id) ON DELETE CASCADE,
  request_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT timezone('utc', now()),
  PRIMARY KEY (search_id, request_id)
);

ALTER TABLE public.saved_search_request_matches ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.notify_saved_search_matches()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_public constant text[] := ARRAY[
    'published', 'active', 'available', 'live', 'approved', 'listed',
    'open', 'visible', 'for_sale', 'for_rent', 'forsale', 'forrent'
  ];
  j jsonb := to_jsonb(NEW);
  v_status text := lower(coalesce(j ->> 'status', ''));
  v_type text := lower(coalesce(j ->> 'type', ''));
  v_purpose text := lower(coalesce(j ->> 'purpose', ''));
  v_price numeric := nullif(j ->> 'price', '')::numeric;
  v_beds integer := nullif(j ->> 'bedrooms', '')::integer;
  v_area numeric;
  v_owner uuid := nullif(j ->> 'owner_id', '')::uuid;
  v_hay text;
  v_title text := coalesce(nullif(trim(j ->> 'title'), ''), 'عقار جديد');
  s record;
  v_ok boolean;
  k text;
  v_rows integer;
  v_reason text;
  v_title_ar text;
  v_body_ar text;
  v_username text;
  v_num numeric;
BEGIN
  IF v_status <> ALL (v_public) THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'UPDATE' AND lower(coalesce(to_jsonb(OLD) ->> 'status', '')) = ANY (v_public) THEN
    RETURN NEW;
  END IF;
  IF coalesce((j ->> 'home_feed_suppressed')::boolean, false) THEN
    RETURN NEW;
  END IF;

  BEGIN
    v_area := nullif(
      regexp_replace(coalesce(j ->> 'area', j ->> 'land_area', ''), '[^0-9.]', '', 'g'),
      ''
    )::numeric;
  EXCEPTION WHEN OTHERS THEN
    v_area := NULL;
  END;

  v_hay := public.aqar_norm_ar(concat_ws(' ',
    j ->> 'title', j ->> 'description', j ->> 'city', j ->> 'location',
    j ->> 'address_line', j ->> 'location_text', j ->> 'region',
    j ->> 'governorate', j ->> 'district', j ->> 'neighborhood',
    j ->> 'area', j ->> 'land_area', j ->> 'building_area'
  ));

  FOR s IN
    SELECT *
    FROM public.saved_property_searches
    WHERE notify
      AND (v_owner IS NULL OR user_id <> v_owner)
      AND (property_type IS NULL OR property_type = v_type)
    LIMIT 500
  LOOP
    v_ok := true;

    IF s.purpose IS NOT NULL THEN
      v_ok := CASE s.purpose
        WHEN 'rent' THEN v_purpose LIKE '%rent%'
        WHEN 'auction' THEN v_purpose LIKE '%auction%'
        WHEN 'investment' THEN v_purpose LIKE '%invest%'
        ELSE v_purpose NOT LIKE '%rent%' AND v_purpose NOT LIKE '%auction%'
      END;
    END IF;

    IF v_ok AND s.price_max IS NOT NULL THEN
      v_ok := v_price IS NOT NULL AND v_price <= s.price_max;
    END IF;
    IF v_ok AND s.price_min IS NOT NULL THEN
      v_ok := v_price IS NOT NULL AND v_price >= s.price_min;
    END IF;
    IF v_ok AND s.bedrooms_min IS NOT NULL THEN
      v_ok := v_beds IS NOT NULL AND v_beds >= s.bedrooms_min;
    END IF;

    IF v_ok AND s.keywords IS NOT NULL THEN
      FOREACH k IN ARRAY s.keywords LOOP
        IF position(public.aqar_norm_ar(k) IN v_hay) > 0 THEN
          CONTINUE;
        END IF;
        v_num := NULL;
        BEGIN
          IF public.aqar_norm_ar(k) ~ '^[0-9]+(\.[0-9]+)?$' THEN
            v_num := public.aqar_norm_ar(k)::numeric;
          END IF;
        EXCEPTION WHEN OTHERS THEN
          v_num := NULL;
        END;
        IF v_num IS NOT NULL AND v_area IS NOT NULL
           AND abs(v_area - v_num) <= greatest(v_area, v_num) * 0.2 THEN
          CONTINUE;
        END IF;
        v_ok := false;
        EXIT;
      END LOOP;
    END IF;

    CONTINUE WHEN NOT v_ok;

    INSERT INTO public.saved_search_matches (search_id, property_id)
    VALUES (s.id, NEW.id)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    CONTINUE WHEN v_rows = 0;

    UPDATE public.saved_property_searches
    SET last_matched_at = timezone('utc', now())
    WHERE id = s.id;

    v_reason := concat_ws(' · ',
      CASE s.property_type
        WHEN 'villa' THEN 'فيلا' WHEN 'apartment' THEN 'شقة' WHEN 'land' THEN 'أرض'
      END,
      CASE s.purpose
        WHEN 'rent' THEN 'للإيجار' WHEN 'sale' THEN 'للبيع'
        WHEN 'auction' THEN 'مزاد' WHEN 'investment' THEN 'استثمار'
      END,
      CASE WHEN s.price_max IS NOT NULL
        THEN 'ضمن ميزانيتك حتى ' || to_char(s.price_max, 'FM999,999,999,999') END,
      CASE WHEN s.bedrooms_min IS NOT NULL
        THEN s.bedrooms_min::text || '+ غرف' END,
      CASE WHEN array_length(s.keywords, 1) > 0
        THEN array_to_string(s.keywords, ' ') END
    );

    v_title_ar := 'عقار جديد يطابق بحثك';
    v_body_ar := left(v_title, 80)
      || CASE WHEN v_price IS NOT NULL
           THEN ' — ' || to_char(v_price, 'FM999,999,999,999') || ' ﷼' ELSE '' END
      || CASE WHEN v_reason <> '' THEN E'\nسبب الاقتراح: ' || v_reason ELSE '' END
      || E'\nالمطابقة تقديرية بحسب بيانات الإعلان.';

    SELECT username INTO v_username
    FROM public.users_profiles WHERE user_id = s.user_id LIMIT 1;

    INSERT INTO public.in_app_notifications (
      user_id, username, type, title, body, data, created_at, is_read
    ) VALUES (
      s.user_id,
      coalesce(nullif(trim(v_username), ''), s.user_id::text),
      'saved_search_match',
      v_title_ar,
      v_body_ar,
      jsonb_build_object(
        'title_ar', v_title_ar,
        'body_ar', v_body_ar,
        'entity_type', 'property',
        'entity_id', NEW.id,
        'deep_route', 'saved_searches',
        'preview_property_id', NEW.id,
        'property_id', NEW.id,
        'saved_search_id', s.id,
        'match_reason', v_reason,
        'channel', 'in_app'
      ),
      timezone('utc', now()),
      false
    );
  END LOOP;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_saved_search_matches() FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.notify_saved_search_request_matches()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_public constant text[] := ARRAY['published', 'active', 'open', 'live', 'approved'];
  j jsonb := to_jsonb(NEW);
  v_status text := lower(coalesce(j ->> 'status', ''));
  v_type text := lower(coalesce(j ->> 'property_type', j ->> 'type', ''));
  v_purpose text := lower(coalesce(j ->> 'purpose', ''));
  v_budget_max numeric;
  v_budget_min numeric;
  v_area numeric;
  v_owner uuid := nullif(coalesce(j ->> 'requester_id', j ->> 'user_id'), '')::uuid;
  v_hay text;
  v_title text := coalesce(nullif(trim(j ->> 'title'), ''), 'طلب عقاري');
  s record;
  v_ok boolean;
  k text;
  v_rows integer;
  v_reason text;
  v_title_ar text;
  v_body_ar text;
  v_username text;
  v_num numeric;
BEGIN
  IF v_status <> ALL (v_public) THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'UPDATE' AND lower(coalesce(to_jsonb(OLD) ->> 'status', '')) = ANY (v_public) THEN
    RETURN NEW;
  END IF;

  BEGIN
    v_budget_max := nullif(j ->> 'budget_max', '')::numeric;
  EXCEPTION WHEN OTHERS THEN
    v_budget_max := NULL;
  END;
  BEGIN
    v_budget_min := nullif(j ->> 'budget_min', '')::numeric;
  EXCEPTION WHEN OTHERS THEN
    v_budget_min := NULL;
  END;
  BEGIN
    v_area := nullif(
      regexp_replace(coalesce(j ->> 'area_min_m2', j ->> 'area', ''), '[^0-9.]', '', 'g'),
      ''
    )::numeric;
  EXCEPTION WHEN OTHERS THEN
    v_area := NULL;
  END;

  v_hay := public.aqar_norm_ar(concat_ws(' ',
    j ->> 'title', j ->> 'description', j ->> 'city', j ->> 'location',
    j ->> 'region', j ->> 'governorate', j ->> 'district', j ->> 'neighborhood',
    COALESCE(j ->> 'districts', (j -> 'districts')::text),
    j ->> 'area_min_m2', j ->> 'budget_min', j ->> 'budget_max'
  ));

  FOR s IN
    SELECT *
    FROM public.saved_property_searches
    WHERE notify
      AND (v_owner IS NULL OR user_id <> v_owner)
      AND (property_type IS NULL OR lower(property_type) = v_type)
    LIMIT 500
  LOOP
    v_ok := true;

    IF s.purpose IS NOT NULL THEN
      v_ok := CASE s.purpose
        WHEN 'rent' THEN v_purpose LIKE '%rent%'
        WHEN 'auction' THEN false
        WHEN 'investment' THEN v_purpose LIKE '%invest%'
        ELSE v_purpose LIKE '%purch%' OR v_purpose LIKE '%buy%' OR v_purpose LIKE '%sale%'
      END;
    END IF;

    IF v_ok AND s.price_max IS NOT NULL THEN
      v_ok := (v_budget_max IS NOT NULL AND v_budget_max <= s.price_max)
        OR (v_budget_min IS NOT NULL AND v_budget_min <= s.price_max);
    END IF;
    IF v_ok AND s.price_min IS NOT NULL THEN
      v_ok := (v_budget_max IS NULL AND v_budget_min IS NULL)
        OR (v_budget_max IS NOT NULL AND v_budget_max >= s.price_min)
        OR (v_budget_min IS NOT NULL AND v_budget_min >= s.price_min);
    END IF;

    IF v_ok AND s.keywords IS NOT NULL THEN
      FOREACH k IN ARRAY s.keywords LOOP
        IF position(public.aqar_norm_ar(k) IN v_hay) > 0 THEN
          CONTINUE;
        END IF;
        v_num := NULL;
        BEGIN
          IF public.aqar_norm_ar(k) ~ '^[0-9]+(\.[0-9]+)?$' THEN
            v_num := public.aqar_norm_ar(k)::numeric;
          END IF;
        EXCEPTION WHEN OTHERS THEN
          v_num := NULL;
        END;
        IF v_num IS NOT NULL AND v_area IS NOT NULL
           AND abs(v_area - v_num) <= greatest(v_area, v_num) * 0.2 THEN
          CONTINUE;
        END IF;
        v_ok := false;
        EXIT;
      END LOOP;
    END IF;

    CONTINUE WHEN NOT v_ok;

    INSERT INTO public.saved_search_request_matches (search_id, request_id)
    VALUES (s.id, NEW.id)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    CONTINUE WHEN v_rows = 0;

    UPDATE public.saved_property_searches
    SET last_matched_at = timezone('utc', now())
    WHERE id = s.id;

    v_reason := concat_ws(' · ',
      CASE s.property_type
        WHEN 'villa' THEN 'فيلا' WHEN 'apartment' THEN 'شقة' WHEN 'land' THEN 'أرض'
      END,
      CASE s.purpose
        WHEN 'rent' THEN 'للإيجار' WHEN 'sale' THEN 'للشراء'
      END,
      CASE WHEN array_length(s.keywords, 1) > 0
        THEN array_to_string(s.keywords, ' ') END
    );

    v_title_ar := 'طلب يطابق بحثك';
    v_body_ar := left(v_title, 80)
      || CASE WHEN v_reason <> '' THEN E'\nسبب الاقتراح: ' || v_reason ELSE '' END;

    SELECT username INTO v_username
    FROM public.users_profiles WHERE user_id = s.user_id LIMIT 1;

    INSERT INTO public.in_app_notifications (
      user_id, username, type, title, body, data, created_at, is_read
    ) VALUES (
      s.user_id,
      coalesce(nullif(trim(v_username), ''), s.user_id::text),
      'saved_search_match',
      v_title_ar,
      v_body_ar,
      jsonb_build_object(
        'title_ar', v_title_ar,
        'body_ar', v_body_ar,
        'entity_type', 'market_request',
        'entity_id', NEW.id,
        'deep_route', 'saved_searches',
        'market_request_id', NEW.id,
        'saved_search_id', s.id,
        'match_reason', v_reason,
        'channel', 'in_app'
      ),
      timezone('utc', now()),
      false
    );
  END LOOP;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_saved_search_request_matches() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_notify_saved_search_request_matches ON public.market_property_requests;
CREATE TRIGGER trg_notify_saved_search_request_matches
  AFTER INSERT OR UPDATE OF status ON public.market_property_requests
  FOR EACH ROW EXECUTE FUNCTION public.notify_saved_search_request_matches();

COMMIT;
