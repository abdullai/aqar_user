-- دردشة واحدة لكل طرفين ونفس الإعلان أو الطلب، وحذفها عند انتهاء الغرض.

CREATE OR REPLACE FUNCTION public.ensure_property_conversation_v1(
  p_property_id uuid,
  p_other uuid,
  p_title text DEFAULT NULL,
  p_reservation_id uuid DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_id uuid;
BEGIN
  IF v_uid IS NULL OR p_property_id IS NULL OR p_other IS NULL OR p_other = v_uid THEN
    RAISE EXCEPTION 'invalid_conversation';
  END IF;
  SELECT c.id INTO v_id
  FROM public.conversations c
  WHERE c.kind = 'property'
    AND c.property_id = p_property_id
    AND (
      (c.user_id = v_uid AND c.counterparty_id = p_other)
      OR (c.user_id = p_other AND c.counterparty_id = v_uid)
    )
  ORDER BY c.created_at ASC
  LIMIT 1;
  IF v_id IS NOT NULL THEN
    RETURN v_id;
  END IF;
  INSERT INTO public.conversations (kind, property_id, reservation_id, user_id, counterparty_id, title)
  VALUES ('property', p_property_id, p_reservation_id, v_uid, p_other, left(coalesce(p_title, ''), 180))
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.ensure_property_conversation_v1(uuid, uuid, text, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ensure_property_conversation_v1(uuid, uuid, text, uuid) TO authenticated, service_role;

DO $$
DECLARE
  r record;
  keeper uuid;
BEGIN
  FOR r IN
    SELECT (array_agg(id ORDER BY created_at ASC))[1] AS keep_id,
           array_agg(id ORDER BY created_at ASC) AS ids
    FROM public.conversations
    WHERE kind = 'property' AND property_id IS NOT NULL
      AND user_id IS NOT NULL AND counterparty_id IS NOT NULL
    GROUP BY property_id, LEAST(user_id, counterparty_id), GREATEST(user_id, counterparty_id)
    HAVING count(*) > 1
  LOOP
    keeper := r.keep_id;
    UPDATE public.messages
    SET conversation_id = keeper
    WHERE conversation_id = ANY (r.ids) AND conversation_id <> keeper;
    IF to_regclass('public.conversation_user_states') IS NOT NULL THEN
      DELETE FROM public.conversation_user_states
      WHERE conversation_id = ANY (r.ids) AND conversation_id <> keeper;
    END IF;
    DELETE FROM public.conversations
    WHERE id = ANY (r.ids) AND id <> keeper;
  END LOOP;
END $$;

DO $$
DECLARE
  r record;
  keeper uuid;
BEGIN
  FOR r IN
    SELECT (array_agg(id ORDER BY created_at ASC))[1] AS keep_id,
           array_agg(id ORDER BY created_at ASC) AS ids
    FROM public.conversations
    WHERE kind = 'market_request' AND market_request_id IS NOT NULL
      AND user_id IS NOT NULL AND counterparty_id IS NOT NULL
    GROUP BY market_request_id, LEAST(user_id, counterparty_id), GREATEST(user_id, counterparty_id)
    HAVING count(*) > 1
  LOOP
    keeper := r.keep_id;
    UPDATE public.messages
    SET conversation_id = keeper
    WHERE conversation_id = ANY (r.ids) AND conversation_id <> keeper;
    DELETE FROM public.conversations
    WHERE id = ANY (r.ids) AND id <> keeper;
  END LOOP;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS conversations_market_request_pair_uidx
  ON public.conversations (
    market_request_id,
    LEAST(user_id, counterparty_id),
    GREATEST(user_id, counterparty_id)
  )
  WHERE kind = 'market_request' AND market_request_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS conversations_property_pair_uidx
  ON public.conversations (
    property_id,
    LEAST(user_id, counterparty_id),
    GREATEST(user_id, counterparty_id)
  )
  WHERE kind = 'property' AND property_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.purge_property_chat_data(p_property_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF p_property_id IS NULL THEN
    RETURN;
  END IF;
  DELETE FROM public.in_app_notifications n
  WHERE n.data->>'conversation_id' IN (
    SELECT c.id::text FROM public.conversations c WHERE c.property_id = p_property_id
  );
  DELETE FROM public.messages m
  USING public.conversations c
  WHERE m.conversation_id = c.id AND c.property_id = p_property_id;
  DELETE FROM public.conversations WHERE property_id = p_property_id;
EXCEPTION WHEN OTHERS THEN
  NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_property_chat_cleanup()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_status text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.purge_property_chat_data(OLD.id);
    RETURN OLD;
  END IF;
  v_status := lower(trim(coalesce(NEW.status::text, '')));
  IF v_status IN ('sold', 'deleted', 'archived', 'archive', 'removed', 'inactive', 'closed', 'hidden') THEN
    PERFORM public.purge_property_chat_data(NEW.id);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_property_chat_cleanup ON public.properties;
CREATE TRIGGER trg_property_chat_cleanup
AFTER DELETE OR UPDATE OF status ON public.properties
FOR EACH ROW
EXECUTE FUNCTION public.trg_property_chat_cleanup();

CREATE OR REPLACE FUNCTION public.purge_market_request_chat_data(p_request_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF p_request_id IS NULL OR to_regclass('public.conversations') IS NULL THEN
    RETURN;
  END IF;
  DELETE FROM public.in_app_notifications n
  WHERE n.data->>'conversation_id' IN (
    SELECT c.id::text
    FROM public.conversations c
    WHERE c.kind = 'market_request' AND c.market_request_id = p_request_id
  );
  DELETE FROM public.messages m
  USING public.conversations c
  WHERE m.conversation_id = c.id
    AND c.kind = 'market_request'
    AND c.market_request_id = p_request_id;
  DELETE FROM public.conversations
  WHERE kind = 'market_request' AND market_request_id = p_request_id;
EXCEPTION WHEN OTHERS THEN
  NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_market_request_chat_cleanup()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.purge_market_request_chat_data(OLD.id);
    RETURN OLD;
  END IF;
  IF lower(trim(coalesce(NEW.status::text, ''))) IN ('closed', 'deleted') THEN
    PERFORM public.purge_market_request_chat_data(NEW.id);
  END IF;
  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.market_property_requests') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_market_request_chat_cleanup ON public.market_property_requests;
    CREATE TRIGGER trg_market_request_chat_cleanup
    AFTER UPDATE OF status OR DELETE ON public.market_property_requests
    FOR EACH ROW
    EXECUTE FUNCTION public.trg_market_request_chat_cleanup();
  END IF;
END $$;
