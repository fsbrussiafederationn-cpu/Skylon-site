begin;

-- Keep the clan identity pinned even if someone changes its display name.
create table skylon_achievements.team_rgg_clan (
  singleton boolean primary key default true check (singleton),
  clan_id bigint not null check (clan_id > 0)
);
alter table skylon_achievements.team_rgg_clan enable row level security;
revoke all on skylon_achievements.team_rgg_clan from public,anon,authenticated;

alter table skylon_achievements.catalog drop constraint catalog_condition_kind_check;
alter table skylon_achievements.catalog
  add constraint catalog_condition_kind_check check (condition_kind in (
    'level','visit_streak','gift_types','friends','years','manual','founder','clan_membership'
  )),
  add constraint catalog_team_rgg_condition check (
    (id='team_rgg') = (condition_kind='clan_membership')
  );
insert into skylon_achievements.catalog
  (id,title,description,image,rarity,condition_kind,target,reward_xp)
values ('team_rgg','Team RGG','Легендарная медаль за членство в клане SKYLON.',
  '/web/achievements/team-rgg.webp','legendary','clan_membership',1,0);

-- The existing clan directory is authoritative for the initial binding.
create function public.skylon_achievement_team_rgg_clan(p_bind boolean default false)
returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid := skylon_achievements.viewer(); bound bigint; candidates bigint[]; directory jsonb;
begin
  if public.is_admin() is distinct from true then
    raise exception 'achievement_forbidden' using errcode='42501';
  end if;
  if p_bind then
    lock table skylon_achievements.team_rgg_clan in share row exclusive mode;
  end if;
  select clan_id into bound from skylon_achievements.team_rgg_clan;
  if bound is not null or p_bind is distinct from true then return bound; end if;
  directory := to_jsonb(public.skylon_next('clans','{}'::jsonb));
  if jsonb_typeof(directory) is distinct from 'array' then
    raise exception 'achievement_team_clan_missing' using errcode='22023';
  end if;
  select array_agg(distinct case when item->>'id' ~ '^[1-9][0-9]{0,17}$' then (item->>'id')::bigint end)
    into candidates from jsonb_array_elements(directory) item
    where upper(btrim(item->>'name'))='SKYLON';
  if coalesce(cardinality(candidates),0)<>1 or candidates[1] is null then
    raise exception 'achievement_team_clan_missing' using errcode='22023';
  end if;
  insert into skylon_achievements.team_rgg_clan(clan_id) values(candidates[1]);
  insert into skylon_achievements.audit(actor,achievement_id,action,details)
    values(actor,'team_rgg','update',jsonb_build_object('before','{}'::jsonb,'after',jsonb_build_object('clan_id',candidates[1])));
  return candidates[1];
end
$$;
revoke all on function public.skylon_achievement_team_rgg_clan(boolean) from public,anon,authenticated;
grant execute on function public.skylon_achievement_team_rgg_clan(boolean) to authenticated;

create function skylon_achievements.is_team_rgg_member(p_user uuid)
returns boolean language plpgsql stable set search_path='' as $$
declare required_clan bigint; membership jsonb;
begin
  if p_user is null or p_user is distinct from auth.uid() then return false; end if;
  select clan_id into required_clan from skylon_achievements.team_rgg_clan;
  if required_clan is null then return false; end if;
  membership := to_jsonb(public.v113_action('my_clan','',''));
  return coalesce(membership->>'id'=required_clan::text,false);
exception when insufficient_privilege or raise_exception then
  return false;
end
$$;
revoke all on function skylon_achievements.is_team_rgg_member(uuid) from public,anon,authenticated;

create or replace function skylon_achievements.conditions(p_user uuid)
returns table(id text,value integer,goal integer)
language sql stable set search_path='' as $$
  with player as (
    select coalesce((skylon_web_progression.snapshot(p_user)->>'level')::integer,1) as level,
      coalesce(s.current_streak,0) as streak,s.last_visit,coalesce(s.observed_friends,0) as friends,
      (select count(*)::integer from skylon_achievements.gift_types where user_id=p_user) as gifts,
      (a.created_at at time zone 'UTC')::date as registered,
      (now() at time zone 'UTC')::date as today,
      exists(select from skylon_achievements.founders where user_id=p_user) as founder
    from auth.users a left join skylon_achievements.players s on s.user_id=a.id where a.id=p_user
  )
  select c.id,least(metric.current_value,metric.goal),metric.goal
  from skylon_achievements.catalog c cross join player p
  cross join lateral (
    select (p.registered+make_interval(years=>case when c.condition_kind='years' then c.target else 1 end))::date as anniversary
  ) dates
  cross join lateral (
    select case c.condition_kind
      when 'level' then p.level
      when 'visit_streak' then case when p.last_visit >= p.today-1 then p.streak else 0 end
      when 'gift_types' then p.gifts
      when 'friends' then p.friends
      when 'years' then greatest(p.today-p.registered,0)
      when 'founder' then p.founder::integer
      when 'clan_membership' then case when exists(
        select from skylon_achievements.unlocks u where u.user_id=p_user and u.achievement_id=c.id
      ) then 0 else skylon_achievements.is_team_rgg_member(p_user)::integer end
      else 0 end as current_value,
      case when c.condition_kind='years' then coalesce(dates.anniversary-p.registered,365) else c.target end as goal
  ) metric
$$;

-- The shared evaluator is the only award path for this catalog item.
create function skylon_achievements.require_team_rgg_membership_award()
returns trigger language plpgsql set search_path='' as $$
begin
  if new.source is distinct from 'automatic' then
    raise exception 'achievement_team_automatic_only' using errcode='42501';
  end if;
  if not skylon_achievements.is_team_rgg_member(new.user_id) then
    raise exception 'achievement_team_membership_required' using errcode='42501';
  end if;
  return new;
end
$$;
revoke all on function skylon_achievements.require_team_rgg_membership_award() from public,anon,authenticated;
create trigger skylon_team_rgg_automatic_award
  before insert on skylon_achievements.unlocks
  for each row when (new.achievement_id='team_rgg')
  execute function skylon_achievements.require_team_rgg_membership_award();

notify pgrst,'reload schema';
commit;
