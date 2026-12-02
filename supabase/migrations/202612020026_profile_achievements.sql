begin;

create schema skylon_achievements;
revoke all on schema skylon_achievements from public, anon, authenticated;

create table skylon_achievements.catalog (
  id text primary key check (id ~ '^[a-z][a-z0-9_]{2,46}$'),
  title text not null check (char_length(btrim(title)) between 2 and 75),
  description text not null check (char_length(btrim(description)) between 3 and 360),
  image text not null check (char_length(image) <= 500 and
    (image ~ '^/web/achievements/[a-z0-9_-]+\.(webp|png)$'
     or image ~* '^https://[a-z0-9.-]+(:[0-9]+)?/[^[:space:]<>"#]+\.(webp|png)(\?[^[:space:]<>"#]*)?$')),
  rarity text not null check (rarity in ('common','uncommon','rare','epic','legendary','mythic','immortal')),
  condition_kind text not null check (condition_kind in ('level','visit_streak','gift_types','friends','years','manual','founder')),
  target integer not null check ((case condition_kind
    when 'level' then target between 1 and 3000
    when 'visit_streak' then target between 1 and 3650
    when 'gift_types' then target between 1 and 10000
    when 'friends' then target between 1 and 10000
    when 'years' then target between 1 and 100
    else target=1 end)),
  reward_xp integer not null default 0 check (reward_xp between 0 and 10000),
  secret boolean not null default false,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

insert into skylon_achievements.catalog
  (id,title,description,image,rarity,condition_kind,target,reward_xp,secret)
values
  ('skylon_star','Звезда SKYLON','Достигните 50-го уровня на платформе.','/web/achievements/star.webp','epic','level',50,50,false),
  ('living_legend','Живая легенда','Достигните 100-го уровня.','/web/achievements/legend.webp','legendary','level',100,150,false),
  ('phoenix','Феникс','Посетите платформу 30 дней подряд.','/web/achievements/phoenix.webp','mythic','visit_streak',30,100,false),
  ('astral_collector','Астральный коллекционер','Получите 50 различных видов подарков.','/web/achievements/collector.webp','epic','gift_types',50,150,false),
  ('community_soul','Душа сообщества','Добавьте 100 подтверждённых друзей.','/web/achievements/community.webp','rare','friends',100,100,false),
  ('skylon_veteran','Ветеран SKYLON','Проведите год на платформе со дня регистрации.','/web/achievements/veteran.webp','uncommon','years',1,100,false),
  ('chosen','Избранный','Секретное достижение.','/web/achievements/chosen.webp','immortal','manual',1,100,true),
  ('skylon_founder','Основатель SKYLON','Войдите в первые 100 зарегистрированных пользователей SKYLON.','/web/achievements/founder.webp','legendary','founder',1,0,false);

create table skylon_achievements.unlocks (
  user_id uuid not null references public.profiles(id) on delete cascade,
  achievement_id text not null references skylon_achievements.catalog(id),
  unlocked_at timestamptz not null default now(),
  presented_at timestamptz,
  reward_xp integer not null check (reward_xp between 0 and 10000),
  reputation smallint not null check (reputation >= 0),
  source text not null check (source in ('automatic','manual')),
  primary key(user_id,achievement_id)
);
create index achievement_unseen on skylon_achievements.unlocks(user_id,unlocked_at,achievement_id) where presented_at is null;

create table skylon_achievements.pins (
  user_id uuid not null,
  slot smallint not null check (slot between 1 and 4),
  achievement_id text not null,
  primary key(user_id,slot),
  unique(user_id,achievement_id),
  foreign key(user_id,achievement_id) references skylon_achievements.unlocks(user_id,achievement_id) on delete cascade
);
create table skylon_achievements.players (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  last_seen timestamptz,
  last_visit date,
  current_streak integer not null default 0 check (current_streak >= 0),
  observed_friends integer not null default 0 check (observed_friends >= 0),
  banner text check (char_length(banner) <= 300000 and banner ~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/]+={0,2}$')
);
create table skylon_achievements.gift_types (
  user_id uuid not null references public.profiles(id) on delete cascade,
  gift_code text not null,
  primary key(user_id,gift_code)
);
create table skylon_achievements.founders (
  user_id uuid primary key,
  registration_order smallint not null unique check (registration_order between 1 and 100)
);
create table skylon_achievements.audit (
  id bigint generated always as identity primary key,
  happened_at timestamptz not null default now(),
  actor uuid not null,
  target_user uuid,
  achievement_id text not null references skylon_achievements.catalog(id),
  action text not null check (action in ('create','update','grant')),
  details jsonb not null
);

alter table skylon_achievements.catalog enable row level security;
alter table skylon_achievements.unlocks enable row level security;
alter table skylon_achievements.pins enable row level security;
alter table skylon_achievements.players enable row level security;
alter table skylon_achievements.gift_types enable row level security;
alter table skylon_achievements.founders enable row level security;
alter table skylon_achievements.audit enable row level security;
revoke all on all tables in schema skylon_achievements from public, anon, authenticated;

-- Remember types once acquired, including a gift that is later transferred.
create function skylon_achievements.record_gift() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if new.owner_id is not null then
    insert into skylon_achievements.gift_types(user_id,gift_code)
      select new.owner_id,new.gift_code from public.profiles where id=new.owner_id
      on conflict do nothing;
  end if;
  return new;
end
$$;
create trigger skylon_achievement_gift_type after insert or update of owner_id,gift_code on public.skylon_owned_gifts
  for each row execute function skylon_achievements.record_gift();
insert into skylon_achievements.gift_types(user_id,gift_code)
  select distinct g.owner_id,g.gift_code from public.skylon_owned_gifts g join public.profiles p on p.id=g.owner_id
  on conflict do nothing;

-- Run only after verifying that auth.users contains the original registration cohort.
-- A recorded cohort stays frozen even if an account is later removed.
create function skylon_achievements.capture_founders() returns integer
language plpgsql set search_path='' as $$
declare cutoff timestamptz; copied integer;
begin
  lock table skylon_achievements.founders in exclusive mode;
  select count(*) into copied from skylon_achievements.founders;
  if copied > 0 then return copied; end if;
  if exists(select from auth.users where created_at is null) then
    raise exception 'registration_history_incomplete' using errcode='22023';
  end if;
  select created_at into cutoff from auth.users order by created_at offset 99 limit 1;
  if cutoff is null or (select count(*) from auth.users where created_at <= cutoff)<>100 then
    raise exception 'registration_cutoff_unverified' using errcode='22023';
  end if;
  insert into skylon_achievements.founders
    select id,row_number() over(order by created_at,id)::smallint from auth.users where created_at<=cutoff;
  get diagnostics copied = row_count;
  if copied <> 100 then raise exception 'registration_cohort_changed' using errcode='40001'; end if;
  return copied;
end
$$;

create function skylon_achievements.viewer() returns uuid
language plpgsql stable set search_path='' as $$
declare uid uuid := auth.uid();
begin
  if uid is null or not exists(select from public.profiles p where p.id=uid
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))) then
    raise exception 'achievement_forbidden' using errcode='42501';
  end if;
  return uid;
end
$$;

create function skylon_achievements.reputation_for(p_rarity text) returns smallint
language sql immutable strict set search_path='' as $$
  select (case p_rarity when 'common' then 5 when 'uncommon' then 10 when 'rare' then 20
    when 'epic' then 35 when 'legendary' then 60 when 'mythic' then 90 else 150 end)::smallint
$$;

create function skylon_achievements.credit_xp() returns trigger
language plpgsql set search_path='' as $$
begin
  if new.reward_xp > 0 then
    insert into skylon_web_progression.profile_state(user_id,supplemental_xp) values(new.user_id,new.reward_xp)
      on conflict (user_id) do update set supplemental_xp =
        skylon_web_progression.profile_state.supplemental_xp + excluded.supplemental_xp;
  end if;
  return new;
end
$$;
create trigger skylon_achievement_xp after insert on skylon_achievements.unlocks
  for each row execute function skylon_achievements.credit_xp();

create function skylon_achievements.lock_player(p_user uuid) returns void
language plpgsql set search_path='' as $$
begin
  perform 1 from public.profiles p where p.id=p_user
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())) for no key update;
  if not found then raise exception 'achievement_user_unavailable' using errcode='22023'; end if;
end
$$;

create function skylon_achievements.conditions(p_user uuid)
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
      else 0 end as current_value,
      case when c.condition_kind='years' then coalesce(dates.anniversary-p.registered,365) else c.target end as goal
  ) metric
$$;

create function skylon_achievements.evaluate(p_user uuid) returns void
language plpgsql set search_path='' as $$
declare added integer;
begin
  -- The caller holds the profile row lock. Repeat if awarded XP reaches another milestone.
  loop
    insert into skylon_achievements.unlocks(user_id,achievement_id,reward_xp,reputation,source)
      select p_user,c.id,c.reward_xp,skylon_achievements.reputation_for(c.rarity),'automatic'
      from skylon_achievements.conditions(p_user) m join skylon_achievements.catalog c using(id)
      where c.active and m.value>=m.goal
      order by c.created_at,c.id on conflict do nothing;
    get diagnostics added = row_count;
    exit when added=0;
  end loop;
end
$$;

create function skylon_achievements.medal(
  p_catalog skylon_achievements.catalog,p_unlock skylon_achievements.unlocks,p_slot smallint,p_progress integer,p_goal integer
) returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object(
    'id',p_catalog.id,'title',case when p_catalog.secret and p_unlock.unlocked_at is null then 'Секретное достижение' else p_catalog.title end,
    'description',case when p_catalog.secret and p_unlock.unlocked_at is null then 'Условие пока скрыто.' else p_catalog.description end,
    'image',case when p_catalog.secret and p_unlock.unlocked_at is null then null else p_catalog.image end,
    'rarity',p_catalog.rarity,'unlocked_at',p_unlock.unlocked_at,'slot',p_slot,
    'reward_xp',case when p_catalog.secret and p_unlock.unlocked_at is null then null else coalesce(p_unlock.reward_xp,p_catalog.reward_xp) end,
    'reputation',case when p_catalog.secret and p_unlock.unlocked_at is null then null else
      coalesce(p_unlock.reputation,skylon_achievements.reputation_for(p_catalog.rarity)) end,
    'progress',case when p_catalog.secret and p_unlock.unlocked_at is null then null
      when p_unlock.unlocked_at is not null then p_goal else p_progress end,
    'goal',case when p_catalog.secret and p_unlock.unlocked_at is null then null else p_goal end,
    'condition',case when p_catalog.secret then null else p_catalog.condition_kind end)
$$;

create function skylon_achievements.may_view(p_viewer uuid,p_user uuid) returns boolean
language sql stable set search_path='' as $$
  select p_user=p_viewer or nullif(to_jsonb(public.get_public_profile(p_user)),'null'::jsonb) is not null
$$;

-- Use the same native/legacy precedence as the inbox without loading avatars.
create function skylon_achievements.friend_count(p_user uuid) returns integer
language sql stable set search_path='' as $$
  with native as (
    select case when r.sender=p_user then r.recipient else r.sender end as friend,r.state
    from skylon_friend_inbox.requests r where p_user in(r.sender,r.recipient)
  ), previous as (
    select case when r.sender=p_user then r.recipient else r.sender end as friend
    from skylon_friend_inbox.legacy_rows() r
    where p_user=auth.uid() and p_user in(r.sender,r.recipient) and r.state='accepted'
  ), confirmed as (
    select friend from native where state='accepted'
    union
    select p.friend from previous p where not exists(select from native n where n.friend=p.friend)
  )
  select count(*)::integer from confirmed c join public.profiles p on p.id=c.friend
$$;

create function public.skylon_achievement_tick() returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid := skylon_achievements.viewer(); day date := (now() at time zone 'UTC')::date;
  accepted integer;
begin
  perform skylon_achievements.lock_player(uid);
  accepted := skylon_achievements.friend_count(uid);
  insert into skylon_achievements.players as s(user_id,last_seen,last_visit,current_streak,observed_friends)
    values(uid,now(),day,1,accepted)
    on conflict (user_id) do update set
      last_seen=greatest(s.last_seen,now()),
      current_streak=case when s.last_visit>=day then s.current_streak when s.last_visit=day-1 then s.current_streak+1 else 1 end,
      last_visit=greatest(s.last_visit,day),
      observed_friends=accepted;
  perform skylon_achievements.evaluate(uid);
  return jsonb_build_object('unseen',exists(select from skylon_achievements.unlocks where user_id=uid and presented_at is null));
end
$$;

create function public.skylon_achievement_profile(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare viewer uuid := skylon_achievements.viewer();
begin
  if p_user is null or not skylon_achievements.may_view(viewer,p_user) then return null; end if;
  return (
    select jsonb_build_object(
      'online',coalesce(s.last_seen>now()-interval '3 minutes',false),'banner',s.banner,
      'friends',greatest(coalesce(s.observed_friends,0),(select count(*) from skylon_friend_inbox.requests f
        where f.state='accepted' and p_user in(f.sender,f.recipient))),
      'gifts',(select count(*) from public.skylon_owned_gifts where owner_id=p_user),
      'reputation',(select coalesce(sum(reputation),0) from skylon_achievements.unlocks where user_id=p_user),
      'pinned',coalesce((select jsonb_agg(skylon_achievements.medal(c,u,p.slot,null,null) order by p.slot)
        from skylon_achievements.pins p
        join skylon_achievements.unlocks u using(user_id,achievement_id)
        join skylon_achievements.catalog c on c.id=p.achievement_id where p.user_id=p_user),'[]'::jsonb))
    from public.profiles a left join skylon_achievements.players s on s.user_id=a.id where a.id=p_user
  );
end
$$;

create function public.skylon_achievement_list(p_user uuid default null) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare viewer uuid := skylon_achievements.viewer(); subject uuid := coalesce(p_user,viewer);
begin
  if not skylon_achievements.may_view(viewer,subject) then return null; end if;
  return (
    select coalesce(jsonb_agg(skylon_achievements.medal(c,u,p.slot,m.value,m.goal) order by c.created_at,c.id),'[]'::jsonb)
    from skylon_achievements.catalog c
    left join skylon_achievements.unlocks u on u.achievement_id=c.id and u.user_id=subject
    left join skylon_achievements.pins p on p.user_id=u.user_id and p.achievement_id=c.id
    left join lateral (select value,goal from skylon_achievements.conditions(subject) where id=c.id and subject=viewer) m on true
    where u.user_id is not null or (subject=viewer and c.active)
  );
end
$$;

create function public.skylon_achievement_present() returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid := skylon_achievements.viewer(); medal skylon_achievements.unlocks;
begin
  perform skylon_achievements.lock_player(uid);
  update skylon_achievements.unlocks u set presented_at=now()
    where u.user_id=uid and u.achievement_id=(
      select achievement_id from skylon_achievements.unlocks
      where user_id=uid and presented_at is null order by unlocked_at,achievement_id limit 1
    ) returning u.* into medal;
  if not found then return null; end if;
  return (select skylon_achievements.medal(c,medal,null,null,null)
    from skylon_achievements.catalog c where c.id=medal.achievement_id);
end
$$;

create function public.skylon_achievement_pin(p_id text,p_pin boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid := skylon_achievements.viewer(); vacant smallint;
begin
  perform skylon_achievements.lock_player(uid);
  if p_pin is null or not exists(select from skylon_achievements.unlocks where user_id=uid and achievement_id=p_id) then
    raise exception 'achievement_not_owned' using errcode='22023';
  end if;
  if not p_pin then
    delete from skylon_achievements.pins where user_id=uid and achievement_id=p_id;
  elsif not exists(select from skylon_achievements.pins where user_id=uid and achievement_id=p_id) then
    select i into vacant from generate_series(1,4) i where not exists(
      select from skylon_achievements.pins where user_id=uid and slot=i) order by i limit 1;
    if vacant is null then raise exception 'achievement_pins_full' using errcode='22023'; end if;
    insert into skylon_achievements.pins values(uid,vacant,p_id);
  end if;
  return public.skylon_achievement_profile(uid);
end
$$;

create function public.skylon_achievement_banner(p_image text) returns void
language plpgsql security definer set search_path='' as $$
declare uid uuid := skylon_achievements.viewer();
begin
  if p_image is not null and (char_length(p_image)>300000 or
    p_image !~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/]+={0,2}$') then
    raise exception 'achievement_banner_invalid' using errcode='22023';
  end if;
  insert into skylon_achievements.players(user_id,banner) values(uid,p_image)
    on conflict (user_id) do update set banner=excluded.banner;
end
$$;

create function public.skylon_achievement_admin(p_action text,p_payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid := skylon_achievements.viewer(); member uuid; found_id text := p_payload->>'id';
  old_row skylon_achievements.catalog; entry skylon_achievements.catalog;
  action_name text; reason text := btrim(p_payload->>'reason');
begin
  if public.is_admin() is distinct from true then raise exception 'achievement_forbidden' using errcode='42501'; end if;
  if p_action='list' then
    return (select coalesce(jsonb_agg(to_jsonb(c) order by c.created_at,c.id),'[]'::jsonb) from skylon_achievements.catalog c);
  elsif p_action='audit' then
    return (select coalesce(jsonb_agg(to_jsonb(l) order by l.id desc),'[]'::jsonb)
      from (select * from skylon_achievements.audit order by id desc limit 50) l);
  elsif p_action='save' then
    perform pg_advisory_xact_lock(hashtextextended('skylon-achievement:'||coalesce(found_id,''),0));
    select * into old_row from skylon_achievements.catalog where id=found_id;
    if old_row.id is not null and p_payload->>'mode'='create' then
      raise exception 'achievement_id_taken' using errcode='22023';
    elsif old_row.id is null and p_payload->>'mode'='update' then
      raise exception 'achievement_id_missing' using errcode='22023';
    end if;
    action_name := case when old_row.id is null then 'create' else 'update' end;
    if (p_payload->>'condition_kind'='founder' and found_id<>'skylon_founder')
      or (found_id='skylon_founder' and p_payload->>'condition_kind' is distinct from 'founder') then
      raise exception 'achievement_founder_reserved' using errcode='22023';
    end if;
    insert into skylon_achievements.catalog as c
      (id,title,description,image,rarity,condition_kind,target,reward_xp,secret,active)
      values(found_id,btrim(p_payload->>'title'),btrim(p_payload->>'description'),btrim(p_payload->>'image'),
        p_payload->>'rarity',p_payload->>'condition_kind',(p_payload->>'target')::integer,
        (p_payload->>'reward_xp')::integer,coalesce((p_payload->>'secret')::boolean,false),coalesce((p_payload->>'active')::boolean,true))
      on conflict (id) do update set title=excluded.title,description=excluded.description,image=excluded.image,
        rarity=excluded.rarity,condition_kind=excluded.condition_kind,target=excluded.target,
        reward_xp=excluded.reward_xp,secret=excluded.secret,active=excluded.active
      returning c.* into entry;
    insert into skylon_achievements.audit(actor,achievement_id,action,details)
      values(actor,entry.id,action_name,jsonb_build_object('before',to_jsonb(old_row),'after',to_jsonb(entry)));
    return to_jsonb(entry);
  elsif p_action='grant' then
    if reason is null or char_length(reason) not between 3 and 300 then
      raise exception 'achievement_reason_required' using errcode='22023';
    end if;
    select p.id into member from public.profiles p
      where p.id::text=p_payload->>'user' or p.display_id::text=p_payload->>'user'
        or lower(p.custom_id)=lower(p_payload->>'user')
        or (left(p_payload->>'user',1)='@' and lower(p.username)=lower(substr(p_payload->>'user',2)))
      order by (p.id::text=p_payload->>'user') desc,(p.display_id::text=p_payload->>'user') desc nulls last,
        (lower(p.custom_id)=lower(p_payload->>'user')) desc nulls last
      limit 1;
    perform skylon_achievements.lock_player(member);
    select * into entry from skylon_achievements.catalog c where c.id=found_id;
    if entry.id is null or not entry.active then raise exception 'achievement_unavailable' using errcode='22023'; end if;
    if entry.condition_kind='founder' and not exists(select from skylon_achievements.founders where user_id=member) then
      raise exception 'achievement_founder_reserved' using errcode='22023';
    end if;
    insert into skylon_achievements.unlocks(user_id,achievement_id,reward_xp,reputation,source)
      values(member,entry.id,entry.reward_xp,skylon_achievements.reputation_for(entry.rarity),'manual')
      on conflict do nothing;
    if not found then return jsonb_build_object('granted',false); end if;
    insert into skylon_achievements.audit(actor,target_user,achievement_id,action,details)
      values(actor,member,entry.id,'grant',jsonb_build_object('reason',reason,'reward_xp',entry.reward_xp));
    perform skylon_achievements.evaluate(member);
    return jsonb_build_object('granted',true);
  end if;
  raise exception 'achievement_unknown_action' using errcode='22023';
end
$$;

revoke all on all functions in schema skylon_achievements from public, anon, authenticated;
revoke all on function public.skylon_achievement_tick(),public.skylon_achievement_profile(uuid),
  public.skylon_achievement_list(uuid),public.skylon_achievement_present(),public.skylon_achievement_pin(text,boolean),
  public.skylon_achievement_banner(text),public.skylon_achievement_admin(text,jsonb) from public,anon,authenticated;
grant execute on function public.skylon_achievement_tick(),public.skylon_achievement_profile(uuid),
  public.skylon_achievement_list(uuid),public.skylon_achievement_present(),public.skylon_achievement_pin(text,boolean),
  public.skylon_achievement_banner(text),public.skylon_achievement_admin(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
