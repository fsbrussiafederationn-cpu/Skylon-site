\ir team-rgg-medal.sql

-- Scout reached the web cap through supplemental XP, despite a lower legacy level.
update public.profiles set level=50,xp=0 where username='scout';
insert into skylon_web_progression.profile_state(user_id,supplemental_xp)
select id,skylon_web_progression.threshold(3000)-skylon_web_progression.threshold(50)
from public.profiles where username='scout'
on conflict (user_id) do update set supplemental_xp=excluded.supplemental_xp;
update public.profiles set level=2999,xp=539 where username='nebula';
update skylon_web_progression.profile_state set supplemental_xp=0
where user_id=(select id from public.profiles where username='nebula');
update public.profiles set level=3000 where username='hidden';

\ir ../supabase/migrations/202612040002_veteran_2026_medal.sql
\ir ../supabase/migrations/202612040002_veteran_2026_medal.sql

select pg_temp.expect((select count(*)=1 and bool_and(p.username='scout' and u.source='automatic'
  and u.reward_xp=0 and u.reputation=90)
  from skylon_achievements.unlocks u join public.profiles p on p.id=u.user_id
  where u.achievement_id='veteran_2026'),'Backfill did not grant exactly one medal at the web cap');

set role authenticated;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
select public.skylon_achievement_tick();
select pg_temp.expect((select m->>'unlocked_at' is null and m->>'progress'='2999' and m->>'goal'='3000'
  from jsonb_array_elements(public.skylon_achievement_list()) m where m->>'id'='veteran_2026'),
  'Medal should be locked at level 2999');

select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',false);
do $$
begin
  perform public.skylon_achievement_admin('grant','{"user":"@nebula","id":"veteran_2026","reason":"Проверка"}');
  raise exception 'Manual award was accepted';
exception when insufficient_privilege then
  if sqlerrm<>'achievement_veteran_2026_level_required' then raise; end if;
end
$$;
reset role;

update public.profiles set xp=540 where username='nebula';
set role authenticated;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',false);
select public.skylon_achievement_tick();
select public.skylon_achievement_tick();
select pg_temp.expect((select m->>'unlocked_at' is not null and m->>'image'='/web/achievements/veteran-2026.webp'
  from jsonb_array_elements(public.skylon_achievement_list()) m where m->>'id'='veteran_2026'),
  'Level 3000 did not unlock the correct medal');
select pg_temp.expect((select m->>'unlocked_at' is not null
  from jsonb_array_elements(public.skylon_achievement_list()) m where m->>'id'='skylon_veteran'),
  'The anniversary medal changed');
select public.skylon_achievement_pin('team_rgg',false);
select pg_temp.expect(exists(
  select from jsonb_array_elements(public.skylon_achievement_pin('veteran_2026',true)->'pinned') m
  where m->>'id'='veteran_2026'),'New medal cannot be pinned');
reset role;

select pg_temp.expect((select count(*)=2 and sum(reward_xp)=0 from skylon_achievements.unlocks
  where achievement_id='veteran_2026'),'Repeated checks duplicated the award or changed XP');
select 'Veteran 2026 medal checks passed' as result;
