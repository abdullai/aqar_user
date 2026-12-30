-- Run on an isolated copy only. Everything is rolled back.
begin;
\set u '00000000-0000-0000-0000-0000000000e1'
\set o '00000000-0000-0000-0000-0000000000e2'
\set m '00000000-0000-0000-0000-0000000000e3'
\set p1 '00000000-0000-0000-0000-00000000a001'
\set p2 '00000000-0000-0000-0000-00000000a002'
\set p3 '00000000-0000-0000-0000-00000000a003'
\set p4 '00000000-0000-0000-0000-00000000a004'
set session_replication_role = replica;
insert into auth.users(id) values (:'u'), (:'o'), (:'m');
insert into public.deal_home_choices(user_id,kind,card_id,cancellations,state) values
  (:'u','listing',:'p1',1,'hide'),
  (:'u','listing',:'p2',2,'hide'),
  (:'u','listing',:'p3',0,'submitted'),
  (:'u','listing',:'p4',1,'submitted');
set session_replication_role = origin;
select set_config('request.jwt.claim.sub', :'u', true);
set local role authenticated;
select '1 restorable = p1,p4', public.get_my_deal_visibility()->'restorable_listing_ids';
select '2 restore once', public.set_my_deal_reappearance('listing', :'p1', true);
select '3 twice stays hidden', public.set_my_deal_reappearance('listing', :'p2', true);
select '4 active offer not restorable', public.set_my_deal_reappearance('listing', :'p3', true);
select '5 p1 no longer hidden', public.get_my_deal_visibility()->'hidden_listing_ids' ? :'p1';
rollback;
