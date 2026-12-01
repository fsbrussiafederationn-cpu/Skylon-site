begin;

create schema skylon_web_progression;
revoke all on schema skylon_web_progression from public, anon, authenticated;
create table skylon_web_progression.profile_state (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  supplemental_xp bigint not null default 0 check (supplemental_xp >= 0),
  hidden_frame integer check (hidden_frame between 20 and 3000 and hidden_frame % 20 = 0)
);
alter table skylon_web_progression.profile_state enable row level security;
revoke all on skylon_web_progression.profile_state from public, anon, authenticated;

-- The first 50 levels retain the existing XP curve. From level 50, each
-- subsequent level requires 540 XP. Legacy prestige and medals stay separate.
create function skylon_web_progression.threshold(p_level integer) returns bigint
language sql immutable strict set search_path = ''
as $$
  select case when p_level <= 50
    then (p_level::bigint - 1) * (5 * p_level::bigint + 40)
    else 14210 + (p_level::bigint - 50) * 540 end
$$;

create function skylon_web_progression.legacy_xp(p_level integer, p_xp integer) returns bigint
language sql immutable set search_path = ''
as $$
  select skylon_web_progression.threshold(greatest(1, least(3000, coalesce(p_level,1))))
    + greatest(0,coalesce(p_xp,0))
$$;

-- Legacy prestige can reset the visible level. Keep earned web progression
-- by carrying the lost XP into the server-owned supplemental balance.
create function skylon_web_progression.carry_prestige_xp() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare lost_xp bigint;
begin
  if coalesce(new.prestige,0) <= coalesce(old.prestige,0) then return new; end if;
  lost_xp := skylon_web_progression.legacy_xp(old.level,old.xp)
    - skylon_web_progression.legacy_xp(new.level,new.xp);
  if lost_xp > 0 then
    insert into skylon_web_progression.profile_state (user_id,supplemental_xp)
      values (new.id,lost_xp)
      on conflict (user_id) do update set supplemental_xp =
        skylon_web_progression.profile_state.supplemental_xp + excluded.supplemental_xp;
  end if;
  return new;
end
$$;
revoke all on function skylon_web_progression.carry_prestige_xp() from public, anon, authenticated;
create trigger skylon_web_carry_prestige_xp
  after update of prestige on public.profiles
  for each row execute function skylon_web_progression.carry_prestige_xp();

create function skylon_web_progression.snapshot(p_user uuid) returns jsonb
language sql stable set search_path = ''
as $$
  with points as (
    select least(skylon_web_progression.threshold(3000),
      skylon_web_progression.legacy_xp(p.level,p.xp) + coalesce(s.supplemental_xp,0)) as total,
      s.hidden_frame
    from public.profiles p
    left join skylon_web_progression.profile_state s on s.user_id = p.id
    where p.id = p_user
  ), stage as (
    select *, case when total >= 14210 then 50 + (total-14210)/540
      else floor((-45 + sqrt(2025 + 20*total))/10)::bigint + 1 end as current_level
    from points
  )
  select jsonb_build_object(
    'level', current_level,
    'xp', total - skylon_web_progression.threshold(current_level::integer),
    'required_xp', case when current_level = 3000 then 0
      else skylon_web_progression.threshold(current_level::integer + 1)
        - skylon_web_progression.threshold(current_level::integer) end,
    'frame_level', current_level / 20 * 20,
    'frame_on', current_level >= 20 and hidden_frame is distinct from current_level / 20 * 20
  ) from stage
$$;

create function public.skylon_web_level(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  if viewer is distinct from p_user
    and nullif(to_jsonb(public.get_public_profile(p_user)), 'null'::jsonb) is null then return null; end if;
  return skylon_web_progression.snapshot(p_user);
end
$$;

create function public.skylon_web_equip_frame(p_level integer, p_equipped boolean) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid(); frame_level integer;
begin
  if viewer is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  perform 1 from public.profiles where id=viewer
    and not (coalesce(is_banned,false) and (ban_until is null or ban_until > now()))
    for update;
  if not found then raise exception 'Profile unavailable' using errcode = '42501'; end if;
  frame_level := (skylon_web_progression.snapshot(viewer)->>'frame_level')::integer;
  if p_equipped is null or frame_level < 20 or p_level is distinct from frame_level then
    raise exception 'Frame changed. Refresh your profile.' using errcode = '22023';
  end if;
  insert into skylon_web_progression.profile_state (user_id,hidden_frame)
    values (viewer,case when p_equipped then null else frame_level end)
    on conflict (user_id) do update set hidden_frame=excluded.hidden_frame;
  return skylon_web_progression.snapshot(viewer);
end
$$;

-- Delegate payout and existing business rules to the original routine. Its
-- definition and execute permissions remain intact. Supplement only XP the
-- existing routine could not award, after a confirmed change to last_bonus.
create function public.skylon_web_claim_daily() returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid(); before_bonus public.profiles; after_bonus public.profiles; credited bigint;
begin
  if viewer is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  if public.get_maintenance() is distinct from false then
    raise exception 'Maintenance' using errcode = '55000';
  end if;
  select * into before_bonus from public.profiles where id=viewer for update;
  if not found or (coalesce(before_bonus.is_banned,false)
      and (before_bonus.ban_until is null or before_bonus.ban_until > now())) then
    raise exception 'Profile unavailable' using errcode = '42501';
  end if;
  if before_bonus.last_bonus > now() - interval '24 hours' then
    raise exception 'Daily bonus already claimed' using errcode = '22023';
  end if;
  perform public.claim_daily();
  select * into strict after_bonus from public.profiles where id=viewer;
  if after_bonus.last_bonus is null or
     (before_bonus.last_bonus is not null and after_bonus.last_bonus <= before_bonus.last_bonus) then
    raise exception 'Daily bonus was not credited' using errcode = '55000';
  end if;
  credited := skylon_web_progression.legacy_xp(after_bonus.level,after_bonus.xp)
    - skylon_web_progression.legacy_xp(before_bonus.level,before_bonus.xp);
  if coalesce(after_bonus.prestige,0) > coalesce(before_bonus.prestige,0) then
    credited := greatest(0,credited);
  end if;
  if credited < 50 then
    insert into skylon_web_progression.profile_state (user_id,supplemental_xp)
      values (viewer,50 - credited)
      on conflict (user_id) do update set supplemental_xp =
        skylon_web_progression.profile_state.supplemental_xp + excluded.supplemental_xp;
  end if;
  return skylon_web_progression.snapshot(viewer);
end
$$;

revoke all on function public.skylon_web_level(uuid), public.skylon_web_equip_frame(integer,boolean),
  public.skylon_web_claim_daily() from public, anon, authenticated;
grant execute on function public.skylon_web_level(uuid), public.skylon_web_equip_frame(integer,boolean),
  public.skylon_web_claim_daily() to authenticated;
notify pgrst, 'reload schema';
commit;
