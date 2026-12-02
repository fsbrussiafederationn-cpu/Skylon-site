\set ON_ERROR_STOP on
-- Run with psql in a new, empty PostgreSQL database.
do $$ begin create role anon; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated; exception when duplicate_object then null; end $$;
grant usage on schema public to authenticated,anon;
create schema auth;
grant usage on schema auth to authenticated;
create table auth.users(id uuid primary key, created_at timestamptz not null default now());
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
create table public.profiles (
  id uuid primary key references auth.users on delete cascade, nickname text, username text,
  display_id bigint, custom_id text, avatar_url text, gold bigint default 1200, skycoin bigint default 350,
  level integer default 1, xp integer default 0, prestige integer default 0,
  is_admin boolean default false, is_banned boolean default false, ban_until timestamptz, last_bonus timestamptz
);
alter table public.profiles enable row level security;
grant select on public.profiles to authenticated;
create policy read_own_profile on public.profiles for select to authenticated using (id=auth.uid());
create table public.skylon_owned_gifts (gift_code text, serial bigint, owner_id uuid, pinned boolean default false, primary key(gift_code,serial));
create table public.admin_logs(admin_id uuid,admin_nickname text,target_user_id uuid,target_nickname text,action_type text,details text);
create table public.legacy_friends(sender bigint, recipient bigint, state text);
create function public.is_admin() returns boolean language sql stable security definer set search_path='' as $$
  select exists(select from public.profiles where id=auth.uid() and is_admin)
$$;
create function public.get_public_profile(p_user uuid) returns public.profiles language sql stable security definer set search_path='' as $$
  select * from public.profiles where id=p_user and not is_banned
$$;
create function public.v113_action(a text,t text,v text) returns jsonb language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(to_jsonb(f)),'[]') from public.legacy_friends f where a='friends'
    and (select display_id from public.profiles where id=auth.uid()) in(f.sender,f.recipient)
$$;
create function public.get_maintenance() returns boolean language sql stable as $$ select false $$;
create function public.claim_daily() returns void language sql as $$ update public.profiles set last_bonus=now() where id=auth.uid() $$;

insert into auth.users(id,created_at) values
 ('11111111-1111-4111-8111-111111111111',now()-interval '3 years'),
 ('22222222-2222-4222-8222-222222222222',now()-interval '13 months'),
 ('33333333-3333-4333-8333-333333333333',now()-interval '6 months'),
 ('44444444-4444-4444-8444-444444444444',now()-interval '4 months');
insert into public.profiles(id,nickname,username,display_id,level,xp,prestige,is_admin,is_banned) values
 ('11111111-1111-4111-8111-111111111111','Admin','skylon',101,1,0,0,true,false),
 ('22222222-2222-4222-8222-222222222222','Player','nebula',102,50,40,1,false,false),
 ('33333333-3333-4333-8333-333333333333','Scout','scout',103,1,0,0,false,false),
 ('44444444-4444-4444-8444-444444444444','Hidden','hidden',104,1,0,0,false,true);
insert into public.legacy_friends values(102,103,'accepted'),(103,102,'accepted'),(104,102,'pending');
insert into public.skylon_owned_gifts values ('crown',1,'22222222-2222-4222-8222-222222222222',true),
  ('crown',2,'22222222-2222-4222-8222-222222222222',true);

\ir ../supabase/migrations/202612010010_website_progression.sql
\ir ../supabase/migrations/202612020022_friend_inbox.sql
\ir ../supabase/migrations/202612020026_profile_achievements.sql

create function pg_temp.expect(p_assertion boolean,p_message text) returns void language plpgsql as $$
begin
  if p_assertion is distinct from true then raise exception '%',p_message; end if;
end
$$;

do $$
begin
  perform skylon_achievements.capture_founders();
  raise exception 'An unverified founder cohort was captured';
exception when invalid_parameter_value then
  if sqlerrm<>'registration_cutoff_unverified' then raise; end if;
end
$$;

set role anon;
select pg_temp.expect(not has_function_privilege(current_user,'public.skylon_achievement_tick()','execute'),'Anonymous has RPC access');
reset role;

set role authenticated;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
select pg_temp.expect(not has_schema_privilege(current_user,'skylon_achievements','usage'),'Private tables are exposed');
do $$
begin
  perform skylon_achievements.evaluate(auth.uid());
  raise exception 'Private issuer is exposed';
exception when insufficient_privilege then null;
end
$$;
do $$
begin
  perform public.skylon_achievement_admin('grant','{"user":"102","id":"chosen","reason":"test"}');
  raise exception 'Player can issue achievements';
exception when insufficient_privilege then null;
end
$$;
select pg_temp.expect((public.skylon_achievement_tick()->>'unseen')::boolean,'Legacy award not discovered');
select pg_temp.expect((public.skylon_achievement_tick()->>'unseen')::boolean,'Pending reveal lost on retry');
select pg_temp.expect((select count(*)=2 from jsonb_array_elements(public.skylon_achievement_list()) m
  where m->>'unlocked_at' is not null),'Expected level 50 and one year awards');
select pg_temp.expect((select (m->>'progress')::integer=1 from jsonb_array_elements(public.skylon_achievement_list()) m
  where m->>'id'='astral_collector'),'Duplicate gift series counted as different types');
select pg_temp.expect((select (m->>'progress')::integer=1 from jsonb_array_elements(public.skylon_achievement_list()) m
  where m->>'id'='community_soul'),'Legacy friend deduplication failed');
select pg_temp.expect((select m->>'condition' is null and m->>'progress' is null and m->>'image' is null
  from jsonb_array_elements(public.skylon_achievement_list()) m where m->>'id'='chosen'),'Secret criteria leaked');
select pg_temp.expect((select (m->>'progress')::integer=1 from jsonb_array_elements(public.skylon_achievement_list()) m
  where m->>'id'='phoenix'),'Same-day activity incremented twice');
select pg_temp.expect(public.skylon_achievement_present() is not null,'First reveal missing');
select pg_temp.expect(public.skylon_achievement_present() is not null,'Second reveal missing');
select pg_temp.expect(public.skylon_achievement_present() is null,'Reveal replayed');
select pg_temp.expect((public.skylon_achievement_pin('skylon_star',true)->'pinned'->0->>'id')='skylon_star','Pin not saved');
do $$
begin
  perform public.skylon_achievement_pin('chosen',true);
  raise exception 'Locked medal pinned';
exception when invalid_parameter_value then null;
end
$$;
select pg_temp.expect(public.skylon_achievement_profile('44444444-4444-4444-8444-444444444444') is null,'Hidden account exposed');
select public.skylon_achievement_banner('data:image/jpeg;base64,/9j/AA==');
select pg_temp.expect(public.skylon_achievement_profile(auth.uid())->>'banner' is not null,'Banner not persisted');
select public.skylon_achievement_banner(null);
select pg_temp.expect(public.skylon_achievement_profile(auth.uid())->>'banner' is null,'Banner not reset');
reset role;

select pg_temp.expect((select (p.level,p.xp,p.prestige,p.gold,p.skycoin)=(50,40,1,1200,350)
  from public.profiles p where p.display_id=102),'Legacy profile changed');
select pg_temp.expect((select supplemental_xp=150 from skylon_web_progression.profile_state
  where user_id='22222222-2222-4222-8222-222222222222'),'Rewards not credited once');
select pg_temp.expect((select count(*)=2 from public.skylon_owned_gifts where pinned),'Existing gifts changed');
update skylon_achievements.players set current_streak=29,last_visit=(now() at time zone 'UTC')::date-1
  where user_id='22222222-2222-4222-8222-222222222222';
update public.skylon_owned_gifts set owner_id='33333333-3333-4333-8333-333333333333' where gift_code='crown';
insert into public.skylon_owned_gifts
  select 'gift_'||i,1,'22222222-2222-4222-8222-222222222222',false from generate_series(1,49) i;
insert into auth.users(id,created_at) select gen_random_uuid(),now()-interval '5 days'+i*interval '1 second' from generate_series(1,101) i;
insert into public.profiles(id) select id from auth.users where id not in(select id from public.profiles);
insert into skylon_friend_inbox.requests(sender,recipient,state)
  select '22222222-2222-4222-8222-222222222222',u.id,'accepted' from auth.users u
  where created_at>now()-interval '6 days' order by created_at limit 99;
select pg_temp.expect(skylon_achievements.capture_founders()=100,'Verified registration cohort not recorded');
select pg_temp.expect(skylon_achievements.capture_founders()=100,'Cohort reissued');
update skylon_web_progression.profile_state set supplemental_xp=27000 where user_id='22222222-2222-4222-8222-222222222222';

set role authenticated;
select public.skylon_achievement_tick();
select pg_temp.expect((select count(*)=7 from jsonb_array_elements(public.skylon_achievement_list()) m
  where m->>'unlocked_at' is not null),'Real criteria did not unlock the seven automatic medals');
select pg_temp.expect((public.skylon_achievement_profile(auth.uid())->>'friends')::integer=100,'Public friend count incorrect');
select pg_temp.expect((public.skylon_achievement_profile(auth.uid())->>'gifts')::integer=49,'Current and historical gifts conflated');
select public.skylon_achievement_pin('phoenix',true);
select public.skylon_achievement_pin('living_legend',true);
select public.skylon_achievement_pin('skylon_veteran',true);
do $$
begin
  perform public.skylon_achievement_pin('astral_collector',true);
  raise exception 'Fifth pin permitted';
exception when invalid_parameter_value then
  if sqlerrm<>'achievement_pins_full' then raise; end if;
end
$$;
select public.skylon_achievement_pin('phoenix',false);
select pg_temp.expect(jsonb_array_length(public.skylon_achievement_pin('astral_collector',true)->'pinned')=4,'Freed slot not reused');
select set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',false);
select pg_temp.expect(jsonb_array_length(public.skylon_achievement_list('22222222-2222-4222-8222-222222222222'))=7,
  'Public catalog leaked locked medals or hid earned ones');
select pg_temp.expect(jsonb_array_length(public.skylon_achievement_profile('22222222-2222-4222-8222-222222222222')->'pinned')=4,
  'Public pin view incorrect');

select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
select pg_temp.expect((public.skylon_achievement_admin('grant','{"id":"chosen","user":"@nebula","reason":"Проверка"}')->>'granted')::boolean,'Authorized grant failed');
select pg_temp.expect(not (public.skylon_achievement_admin('grant','{"id":"chosen","user":"102","reason":"Повтор"}')->>'granted')::boolean,'Manual retry duplicated grant');
select public.skylon_achievement_admin('save','{"id":"test_medal","title":"Медаль теста","description":"Достижение для проверки","image":"/web/achievements/shield.webp","rarity":"common","condition_kind":"level","target":20,"reward_xp":2,"mode":"create"}');
select public.skylon_achievement_admin('save','{"id":"test_medal","title":"Медаль теста","description":"Условие изменено","image":"/web/achievements/shield.webp","rarity":"uncommon","condition_kind":"friends","target":1,"reward_xp":2,"mode":"update"}');
select pg_temp.expect(jsonb_array_length(public.skylon_achievement_admin('audit'))=3,'Admin audit missing or duplicate');
reset role;
select 'Profile achievements DB checks passed' as result;
