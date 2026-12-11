-- صندوق المحادثات: معرّف الإعلان/الطلب لتجميع نفس الطرفين، ووقت لكل صف.

DROP FUNCTION IF EXISTS public.get_chat_list2(integer, boolean);
DROP FUNCTION IF EXISTS public.get_chat_list2(integer);

CREATE FUNCTION public.get_chat_list2(
  p_limit integer DEFAULT 80,
  p_archived_only boolean DEFAULT false
)
RETURNS TABLE (
  conversation_id uuid,
  kind text,
  title text,
  other_user_id uuid,
  other_full_name text,
  other_phone text,
  other_avatar_url text,
  last_message text,
  last_message_at timestamptz,
  unread_count bigint,
  org_id uuid,
  property_id uuid,
  market_request_id uuid
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH me AS (
    SELECT auth.uid() AS uid
  ),
  base_direct AS (
    SELECT
      c.id AS cid,
      c.kind AS k,
      c.title AS ttl,
      c.created_at AS c_created,
      CASE
        WHEN c.user_id = (SELECT uid FROM me) THEN c.counterparty_id
        ELSE c.user_id
      END AS oid,
      c.org_id AS org_pk,
      c.property_id AS property_pk,
      c.market_request_id AS request_pk
    FROM public.conversations c,
         me
    WHERE me.uid IS NOT NULL
      AND c.kind IS DISTINCT FROM 'org_team_channel'
      AND (c.user_id = me.uid OR c.counterparty_id = me.uid)
      AND NOT EXISTS (
        SELECT 1 FROM public.conversation_user_states cus
        WHERE cus.user_id = me.uid
          AND cus.conversation_id = c.id
          AND cus.is_hidden = true
      )
      AND (
        p_archived_only = COALESCE((
          SELECT cus2.is_archived
          FROM public.conversation_user_states cus2
          WHERE cus2.user_id = me.uid AND cus2.conversation_id = c.id
        ), false)
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.user_chat_blocks blk
        WHERE blk.blocker_id = me.uid
          AND blk.blocked_id = CASE
            WHEN c.user_id = me.uid THEN c.counterparty_id
            ELSE c.user_id
          END
      )
  ),
  base_org_channel AS (
    SELECT
      c.id AS cid,
      c.kind AS k,
      c.title AS ttl,
      c.created_at AS c_created,
      ou.owner_user_id AS oid,
      c.org_id AS org_pk,
      NULL::uuid AS property_pk,
      NULL::uuid AS request_pk
    FROM public.conversations c
    JOIN public.org_memberships m ON m.org_id = c.org_id
    JOIN public.org_units ou ON ou.id = c.org_id,
         me
    WHERE me.uid IS NOT NULL
      AND c.kind = 'org_team_channel'
      AND c.org_id IS NOT NULL
      AND m.user_id = me.uid
      AND m.status = 'active'
      AND NOT EXISTS (
        SELECT 1 FROM public.org_chat_member_suspensions s
        WHERE s.org_id = c.org_id
          AND s.user_id = me.uid
          AND s.suspended_until > now()
      )
      AND p_archived_only = false
  ),
  base AS (
    SELECT * FROM base_direct
    UNION ALL
    SELECT * FROM base_org_channel
  ),
  last_msg AS (
    SELECT DISTINCT ON (m.conversation_id)
      m.conversation_id AS cid,
      CASE
        WHEN m.deleted_for_everyone_at IS NOT NULL THEN '…'
        ELSE m.content
      END AS body,
      m.created_at AS ts
    FROM public.messages m,
         me
    WHERE m.conversation_id IN (SELECT b.cid FROM base b)
      AND NOT EXISTS (
        SELECT 1 FROM public.message_user_hides h
        WHERE h.message_id = m.id AND h.user_id = me.uid
      )
    ORDER BY m.conversation_id, m.created_at DESC NULLS LAST
  ),
  unread AS (
    SELECT m.conversation_id AS cid, COUNT(*)::bigint AS n
    FROM public.messages m, me
    WHERE me.uid IS NOT NULL
      AND m.receiver_id = me.uid
      AND m.read_at IS NULL
      AND m.deleted_for_everyone_at IS NULL
      AND m.conversation_id IN (SELECT b.cid FROM base b)
      AND NOT EXISTS (
        SELECT 1 FROM public.message_user_hides h
        WHERE h.message_id = m.id AND h.user_id = me.uid
      )
    GROUP BY m.conversation_id
  )
  SELECT
    b.cid AS conversation_id,
    b.k::text AS kind,
    NULLIF(btrim(b.ttl::text), '') AS title,
    b.oid AS other_user_id,
    NULLIF(btrim(COALESCE(up.full_name_ar::text, up.full_name_en::text, up.full_name::text, up.username::text, '')), '') AS other_full_name,
    NULLIF(btrim(up.phone::text), '') AS other_phone,
    NULLIF(btrim(up.avatar_url::text), '') AS other_avatar_url,
    LEFT(btrim(COALESCE(lm.body::text, '')), 500) AS last_message,
    COALESCE(lm.ts, b.c_created) AS last_message_at,
    COALESCE(u.n, 0::bigint) AS unread_count,
    b.org_pk AS org_id,
    b.property_pk AS property_id,
    b.request_pk AS market_request_id
  FROM base b
  LEFT JOIN last_msg lm ON lm.cid = b.cid
  LEFT JOIN unread u ON u.cid = b.cid
  LEFT JOIN public.users_profiles up ON up.user_id = b.oid
  ORDER BY COALESCE(lm.ts, b.c_created) DESC NULLS LAST, b.cid DESC
  LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 80), 200));
$$;

REVOKE ALL ON FUNCTION public.get_chat_list2(integer, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_chat_list2(integer, boolean) TO authenticated;

COMMENT ON FUNCTION public.get_chat_list2(integer, boolean) IS
  'صندوق المحادثات: الأحدث أولاً، مع property_id وmarket_request_id لتجميع نفس الإعلان ونفس الطرفين.';
