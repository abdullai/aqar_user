-- Rollback-only, isolated development database and two disposable users required.
BEGIN;
DO $$
DECLARE
  users uuid[];
  card uuid := gen_random_uuid();
  response jsonb;
  k text;
BEGIN
  SELECT array_agg(id) INTO users FROM (SELECT id FROM auth.users LIMIT 2) u;
  IF coalesce(cardinality(users),0) <> 2 THEN RAISE EXCEPTION 'two test users required'; END IF;
  IF has_table_privilege('authenticated','public.deal_home_choices','UPDATE')
      OR has_function_privilege('anon','public.get_my_deal_visibility()','EXECUTE')
  THEN RAISE EXCEPTION 'unexpected grants'; END IF;

  FOREACH k IN ARRAY ARRAY['listing','request'] LOOP
    INSERT INTO public.deal_home_choices(user_id,kind,card_id,cancellations,state)
      VALUES(users[1],k,card,1,'decide'),(users[2],k,card,1,'decide');
    SET LOCAL ROLE authenticated;
    PERFORM set_config('request.jwt.claim.sub',users[1]::text,true);
    IF NOT ((public.get_my_deal_visibility()->('hidden_'||k||'_ids')) ? card::text)
      THEN RAISE EXCEPTION 'visible before opt in'; END IF;
    response := public.set_my_deal_reappearance(k,card,false);
    response := public.set_my_deal_reappearance(k,card,true);
    IF response->>'visible' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'permanent opt out changed'; END IF;
    PERFORM set_config('request.jwt.claim.sub',users[2]::text,true);
    response := public.set_my_deal_reappearance(k,card,true);
    IF response->>'visible' IS DISTINCT FROM 'true' OR
        ((public.get_my_deal_visibility()->('hidden_'||k||'_ids')) ? card::text)
      THEN RAISE EXCEPTION 'cross-account or opt-in failure'; END IF;
    RESET ROLE;
    UPDATE public.deal_home_choices SET cancellations=2,state='hide'
      WHERE user_id=users[2] AND kind=k AND card_id=card;
    response := public.set_my_deal_reappearance(k,card,true);
    IF response->>'visible' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'retry limit ignored'; END IF;
  END LOOP;
END;
$$;
ROLLBACK;
