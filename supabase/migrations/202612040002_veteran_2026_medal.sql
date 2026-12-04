begin;

-- Use the same level condition and evaluator as the other progression medals.
alter table skylon_achievements.catalog
  drop constraint if exists catalog_veteran_2026_progression,
  add constraint catalog_veteran_2026_progression check (
    id <> 'veteran_2026' or (condition_kind = 'level' and target = 3000 and reward_xp = 0)
  );

insert into skylon_achievements.catalog
  (id,title,description,image,rarity,condition_kind,target,reward_xp)
values ('veteran_2026','Veteran 2026','Достигните максимального 3000-го уровня в SKYLON.',
  '/web/achievements/veteran-2026.webp','mythic','level',3000,0)
on conflict (id) do nothing;

create or replace function skylon_achievements.require_veteran_2026_level()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.source is distinct from 'automatic'
    or (skylon_web_progression.snapshot(new.user_id)->>'level')::integer is distinct from 3000 then
    raise exception 'achievement_veteran_2026_level_required' using errcode = '42501';
  end if;
  return new;
end
$$;
revoke all on function skylon_achievements.require_veteran_2026_level() from public, anon, authenticated;
create or replace trigger skylon_veteran_2026_level_award
  before insert on skylon_achievements.unlocks
  for each row when (new.achievement_id = 'veteran_2026')
  execute function skylon_achievements.require_veteran_2026_level();

-- Award existing eligible players without running the evaluator for other medals.
insert into skylon_achievements.unlocks
  (user_id,achievement_id,reward_xp,reputation,source)
select p.id,c.id,c.reward_xp,skylon_achievements.reputation_for(c.rarity),'automatic'
from public.profiles p
join auth.users a on a.id = p.id
join skylon_achievements.catalog c on c.id = 'veteran_2026' and c.active
where not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until > now()))
  and (skylon_web_progression.snapshot(p.id)->>'level')::integer = c.target
  and not exists (
    select from skylon_achievements.unlocks u
    where u.user_id = p.id and u.achievement_id = c.id
  )
on conflict (user_id,achievement_id) do nothing;

commit;

select 'veteran_2026_ready' as status;
