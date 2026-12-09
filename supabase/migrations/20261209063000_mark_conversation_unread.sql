-- تعليم آخر رسالة واردة كغير مقروءة حتى يظهر العد والتمييز في الصندوق.

CREATE OR REPLACE FUNCTION public.mark_conversation_unread(p_cid uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_me uuid := auth.uid();
  v_id uuid;
BEGIN
  IF v_me IS NULL OR p_cid IS NULL THEN
    RETURN;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.conversations c
    WHERE c.id = p_cid
      AND (c.user_id = v_me OR c.counterparty_id = v_me)
  ) THEN
    RETURN;
  END IF;

  SELECT m.id INTO v_id
  FROM public.messages m
  WHERE m.conversation_id = p_cid
    AND m.receiver_id = v_me
    AND m.deleted_for_everyone_at IS NULL
  ORDER BY m.created_at DESC NULLS LAST
  LIMIT 1;

  IF v_id IS NULL THEN
    RETURN;
  END IF;

  UPDATE public.messages
  SET read_at = NULL
  WHERE id = v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_conversation_unread(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mark_conversation_unread(uuid) TO authenticated;
