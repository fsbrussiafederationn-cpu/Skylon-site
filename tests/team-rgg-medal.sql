\ir profile-achievements.sql

create table public.test_clans(id bigint primary key,name text not null);
create table public.test_clan_members(player uuid primary key,clan bigint references public.test_clans);
insert into public.test_clans values (42,'SKYLON'), (50,'Other clan');
insert into public.test_clan_members values
  ('22222222-2222-4222-8222-222222222222',42),
  ('33333333-3333-4333-8333-333333333333',50);

create function public.skylon_next(a text,v jsonb) returns jsonb
language sql stable security definer set search_path='' as $$
  select case when a='clans' and auth.uid() is not null then jsonb_agg(to_jsonb(c)) end
  from public.test_clans c
$$;
create or replace function public.v113_action(a text,t text,v text) returns jsonb
language sql stable security definer set search_path='' as $$
  select case when a='my_clan' then
    (select jsonb_build_object('id',c.id,'name',c.name) from public.test_clans c
      join public.test_clan_members m on m.clan=c.id where m.player=auth.uid())
  else coalesce((select jsonb_agg(to_jsonb(f)) from public.legacy_friends f where a='friends'
    and (select display_id from public.profiles where id=auth.uid()) in(f.sender,f.recipient)),'[]') end
$$;

\ir ../supabase/migrations/202612020027_team_rgg_medal.sql

set role authenticated;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
select public.skylon_achievement_tick();
select pg_temp.expect((select m->>'unlocked_at' is null from jsonb_array_elements(public.skylon_achievement_list()) m
  where m->>'id'='team_rgg'),'Unbound medal awarded');
do $$
begin
  perform public.skylon_achievement_team_rgg_clan(true);
  raise exception 'Ordinary user was allowed to bind the clan';
exception when insufficient_privilege then null;
end
$$;
reset role;

insert into public.test_clans values (88,' skylon ');
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
do $$
begin
  perform public.skylon_achievement_team_rgg_clan(true);
  raise exception 'Ambiguous clan names were allowed';
exception when invalid_parameter_value then
  if sqlerrm<>'achievement_team_clan_missing' then raise; end if;
end
$$;
reset role;
delete from public.test_clans where id=88;

set role authenticated;
select pg_temp.expect(public.skylon_achievement_team_rgg_clan(true)=42,'Verified clan not bound');
select pg_temp.expect(public.skylon_achievement_team_rgg_clan(true)=42,'Binding not idempotent');
do $$
begin
  perform public.skylon_achievement_admin('grant','{"id":"team_rgg","user":"103","reason":"test"}');
  raise exception 'Manual award bypassed membership';
exception when insufficient_privilege then
  if sqlerrm<>'achievement_team_automatic_only' then raise; end if;
end
$$;
do $$
declare violated text;
begin
  perform public.skylon_achievement_admin('save','{"id":"team_rgg","title":"Team RGG","description":"Change condition","image":"/web/achievements/team-rgg.webp","rarity":"legendary","condition_kind":"level","target":1,"reward_xp":0,"mode":"update"}');
  raise exception 'Medal condition changed to bypass membership';
exception when check_violation then
  get stacked diagnostics violated=constraint_name;
  if violated<>'catalog_team_rgg_condition' then raise; end if;
end
$$;
reset role;

update public.test_clans set name='SKYLON Veterans' where id=42;
update public.test_clans set name='SKYLON' where id=50;

set role authenticated;
select set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',false);
select public.skylon_achievement_tick();
select pg_temp.expect((select m->>'unlocked_at' is null and m->>'progress'='0' from jsonb_array_elements(public.skylon_achievement_list()) m
  where m->>'id'='team_rgg'),'Renaming an unrelated clan awarded the medal');

select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
select public.skylon_achievement_tick();
select public.skylon_achievement_tick();
select pg_temp.expect((select m->>'unlocked_at' is not null and m->>'progress'='1' and m->>'rarity'='legendary'
  from jsonb_array_elements(public.skylon_achievement_list()) m where m->>'id'='team_rgg'),'Verified member did not earn medal');
select public.skylon_achievement_pin('skylon_star',false);
select pg_temp.expect((select exists(select from jsonb_array_elements(public.skylon_achievement_pin('team_rgg',true)->'pinned') m
  where m->>'id'='team_rgg')),'Team RGG cannot be pinned');
reset role;

delete from public.test_clan_members where player='22222222-2222-4222-8222-222222222222';
select pg_temp.expect((select count(*)=1 and min(reward_xp)=0 from skylon_achievements.unlocks
  where user_id='22222222-2222-4222-8222-222222222222' and achievement_id='team_rgg'),'Duplicate or unexpected XP');
select 'Team RGG membership and award checks passed' as result;
