-- Run on an isolated copy only. Everything is rolled back.
begin;
\set u '00000000-0000-0000-0000-0000000000f1'
\set s '00000000-0000-0000-0000-0000000000f2'
set session_replication_role = replica;
insert into auth.users(id) values (:'u'), (:'s');
insert into public.users_profiles(user_id, full_name, nafath_verified, avatar_url, platform_staff)
  values (:'u', 'member test', true, 'x', false), (:'s', 'staff test', true, 'x', true);
insert into public.user_peer_ratings(rater_user_id, rated_user_id, stars)
  select gen_random_uuid(), :'u', 5 from generate_series(1, 3);
set session_replication_role = origin;

select '1 tiers = 1,2,3,4,3,2',
  public._partner_tier(0,0,0,0), public._partner_tier(250,0,0,0),
  public._partner_tier(600,0,0,0), public._partner_tier(1000,1,0,0),
  public._partner_tier(1000,0,0,0), public._partner_tier(1000,5,2.5,3);

select set_config('request.jwt.claim.sub', :'u', true);
set local role authenticated;
select '2 my card: tier 2, 386 points',
  public.get_my_partner_membership()->>'tier',
  public.get_my_partner_membership()->>'points',
  public.get_my_partner_membership()->>'member_no' like 'AQ-%';
select '3 public card has no points = f', public.get_partner_public_card(:'u') ? 'points';
select '4 staff has no membership = t', public.get_partner_public_card(:'s') is null;
select '5 table is closed', has_table_privilege('public.partner_memberships', 'select');
reset role;

update public.partner_memberships set tier = 4 where user_id = :'u';
set local role authenticated;
select '6 unexpired tier kept = 4', public.get_my_partner_membership()->>'tier';
reset role;
update public.partner_memberships set valid_until = now() - interval '1 day' where user_id = :'u';
set local role authenticated;
select '7 expired tier drops one level = 3', public.get_my_partner_membership()->>'tier';
reset role;
set session_replication_role = replica;
update public.user_peer_ratings set stars = 1 where rated_user_id = :'u';
set session_replication_role = origin;
set local role authenticated;
select '8 low rating drops at once = 1', public.get_my_partner_membership()->>'tier';
rollback;
