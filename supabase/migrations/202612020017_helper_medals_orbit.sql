begin;
create schema skylon_reward_features;
revoke all on schema skylon_reward_features from public, anon, authenticated;
create extension if not exists pgcrypto with schema extensions;

create table skylon_reward_features.medals (
  owner uuid not null references auth.users(id) on delete cascade,
  tier text not null check (tier in ('bronze','silver','gold','brilliant')),
  issuer uuid references auth.users(id) on delete set null,
  awarded_at timestamptz not null default now(),
  seen_at timestamptz,
  primary key(owner,tier)
);
create table skylon_reward_features.selection (
  owner uuid primary key references auth.users(id) on delete cascade,
  tier text not null,
  foreign key(owner,tier) references skylon_reward_features.medals(owner,tier) on delete cascade
);
create table skylon_reward_features.orbit_wallet (
  owner uuid primary key references auth.users(id) on delete cascade,
  cents smallint not null default 0 check(cents between 0 and 99)
);
create table skylon_reward_features.orbit_rounds (
  owner uuid not null references auth.users(id) on delete cascade,
  operation uuid not null,
  choice text not null check(choice in ('lunar','solar')),
  landed text not null check(landed in ('lunar','solar')),
  played_at timestamptz not null default now(),
  primary key(owner,operation)
);
create index orbit_last_round on skylon_reward_features.orbit_rounds(owner,played_at desc);
alter table skylon_reward_features.medals enable row level security;
alter table skylon_reward_features.selection enable row level security;
alter table skylon_reward_features.orbit_wallet enable row level security;
alter table skylon_reward_features.orbit_rounds enable row level security;
revoke all on all tables in schema skylon_reward_features from public, anon, authenticated;

create function public.skylon_grant_helper_medal(p_username text,p_tier text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare viewer uuid := auth.uid(); target uuid; granted boolean;
begin
  if viewer is null or public.is_admin() is distinct from true then
    raise exception 'reward_forbidden' using errcode='42501'; end if;
  if p_tier is null or p_tier not in ('bronze','silver','gold','brilliant') then
    raise exception 'reward_tier' using errcode='22023'; end if;
  select p.id into target from public.profiles p where lower(p.username)=lower(ltrim(btrim(p_username),'@'));
  if target is null then raise exception 'reward_username' using errcode='22023'; end if;
  insert into skylon_reward_features.medals(owner,tier,issuer) values(target,p_tier,viewer) on conflict do nothing;
  granted:=found;
  return jsonb_build_object('granted',granted);
end
$$;

create function public.skylon_player_rewards() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'reward_forbidden' using errcode='42501'; end if;
  return jsonb_build_object(
    'medals',coalesce((select jsonb_agg(jsonb_build_object('tier',m.tier,'unseen',m.seen_at is null)
      order by m.awarded_at,m.tier) from skylon_reward_features.medals m where m.owner=viewer),'[]'::jsonb),
    'equipped',(select tier from skylon_reward_features.selection where owner=viewer),
    'cents',coalesce((select cents from skylon_reward_features.orbit_wallet where owner=viewer),0));
end
$$;

create function public.skylon_helper_medal_state(p_action text,p_tier text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null or p_action is null or p_action not in ('equip','unequip','seen') then
    raise exception 'reward_forbidden' using errcode='42501'; end if;
  if p_action='unequip' then
    delete from skylon_reward_features.selection where owner=viewer; return;
  end if;
  if not exists(select 1 from skylon_reward_features.medals where owner=viewer and tier=p_tier) then
    raise exception 'reward_not_owned' using errcode='42501'; end if;
  if p_action='equip' then
    insert into skylon_reward_features.selection values(viewer,p_tier)
      on conflict(owner) do update set tier=excluded.tier;
  else
    update skylon_reward_features.medals set seen_at=now() where owner=viewer and tier=p_tier and seen_at is null;
  end if;
end
$$;

create function public.skylon_public_helper_medal(p_user uuid) returns text
language sql stable security definer set search_path = '' as $$
  select s.tier from skylon_reward_features.selection s
  where s.owner=p_user and auth.uid() is not null
    and (auth.uid()=p_user or nullif(to_jsonb(public.get_public_profile(p_user)), 'null'::jsonb) is not null)
$$;

create function public.skylon_play_orbit(p_choice text,p_operation uuid) returns jsonb
language plpgsql security definer set search_path = pg_catalog, extensions, public as $$
declare viewer uuid := auth.uid(); wallet bigint; cents_now integer;
  round skylon_reward_features.orbit_rounds; landed_on text; delta integer;
begin
  if viewer is null then raise exception 'reward_forbidden' using errcode='42501'; end if;
  if p_operation is null or p_choice is null or p_choice not in ('lunar','solar') then
    raise exception 'orbit_input' using errcode='22023'; end if;
  select p.gold into wallet from public.profiles p where p.id=viewer
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())) for update;
  if not found or wallet is null then raise exception 'reward_forbidden' using errcode='42501'; end if;
  select coalesce((select cents from skylon_reward_features.orbit_wallet where owner=viewer),0) into cents_now;
  select * into round from skylon_reward_features.orbit_rounds where owner=viewer and operation=p_operation;
  if found then
    if round.choice<>p_choice then raise exception 'orbit_input' using errcode='22023'; end if;
    return jsonb_build_object('landed',round.landed,'gold',wallet::text,'cents',cents_now);
  end if;
  if public.get_maintenance() is distinct from false then raise exception 'orbit_closed' using errcode='55000'; end if;
  if wallet<1 and cents_now<5 then raise exception 'orbit_balance' using errcode='22023'; end if;
  if exists(select 1 from skylon_reward_features.orbit_rounds where owner=viewer and played_at>clock_timestamp()-interval '1 second')
    then raise exception 'orbit_wait' using errcode='22023'; end if;

  landed_on:=case when get_byte(gen_random_bytes(1),0)%2=0 then 'lunar' else 'solar' end;
  delta:=case when landed_on=p_choice then 5 else -5 end;
  cents_now:=cents_now+delta;
  if cents_now<0 then wallet:=wallet-1; cents_now:=cents_now+100;
  elsif cents_now>=100 then wallet:=wallet+1; cents_now:=cents_now-100; end if;
  update public.profiles set gold=wallet where id=viewer and gold is distinct from wallet;
  insert into skylon_reward_features.orbit_wallet values(viewer,cents_now)
    on conflict(owner) do update set cents=excluded.cents;
  insert into skylon_reward_features.orbit_rounds values(viewer,p_operation,p_choice,landed_on,clock_timestamp());
  return jsonb_build_object('landed',landed_on,'gold',wallet::text,'cents',cents_now);
end
$$;

revoke all on function public.skylon_grant_helper_medal(text,text),public.skylon_player_rewards(),
  public.skylon_helper_medal_state(text,text),public.skylon_public_helper_medal(uuid),public.skylon_play_orbit(text,uuid) from public, anon, authenticated;
grant execute on function public.skylon_grant_helper_medal(text,text),public.skylon_player_rewards(),
  public.skylon_helper_medal_state(text,text),public.skylon_public_helper_medal(uuid),public.skylon_play_orbit(text,uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
