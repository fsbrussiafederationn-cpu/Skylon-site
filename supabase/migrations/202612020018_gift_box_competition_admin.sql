begin;

-- Gift Box rarity and weighted draws.
create table skylon_web_cases.gift_box_tiers (
  rarity text primary key,
  weight integer not null check (weight between 1 and 100000)
);
alter table skylon_web_cases.gift_box_tiers enable row level security;
revoke all on skylon_web_cases.gift_box_tiers from public, anon, authenticated;
insert into skylon_web_cases.gift_box_tiers values
  ('common',40000),('uncommon',30000),('rare',20000),('arcane',9000),('nameless',1000);

alter table skylon_web_cases.items add column rarity text references skylon_web_cases.gift_box_tiers;
update skylon_web_cases.items i set rarity=classified.rarity from (values
  ('g22-pixel-camouflage','common'),
  ('desert-eagle-blood','uncommon'),
  ('akr12-pixel-camouflage','rare'),('desert-eagle-predator','rare'),
  ('g22-nest','arcane'),('m9-bayonet-ancient','arcane'),('m9-bayonet-dragon-glass','arcane'),
  ('m9-bayonet-scratch','arcane'),('m9-bayonet-universe','arcane'),
  ('izobrazhenie_2026-07-22_180902774','nameless'),('izobrazhenie_2026-07-28_223741701','nameless'),
  ('izobrazhenie_2026-07-28_223832814','nameless'),('izobrazhenie_2026-07-28_224034774','nameless'),
  ('izobrazhenie_2026-07-28_224049020','nameless'),('izobrazhenie_2026-07-28_224154248','nameless'),
  ('izobrazhenie_2026-07-28_224227021','nameless')
) classified(item_code,rarity) where i.case_code='gift-box' and i.item_code=classified.item_code;
alter table skylon_web_cases.items add constraint gift_box_items_have_rarity
  check (case_code <> 'gift-box' or rarity is not null);

create function skylon_web_cases.draw_below(p_limit integer) returns integer
language plpgsql volatile set search_path = pg_catalog, extensions, public as $$
declare entropy bigint;
begin
  loop
    entropy := ('x'||encode(gen_random_bytes(4),'hex'))::bit(32)::bigint;
    exit when entropy < 4294967296 - (4294967296 % p_limit);
  end loop;
  return (entropy % p_limit)::integer;
end
$$;
revoke all on function skylon_web_cases.draw_below(integer) from public, anon, authenticated;

create or replace function public.skylon_web_open_case(p_case text,p_operation uuid) returns jsonb
language plpgsql security definer set search_path = pg_catalog, extensions, public
as $$
declare
  viewer uuid := auth.uid();
  selected skylon_web_cases.catalog;
  prize text;
  previous skylon_web_cases.openings;
  balance_after bigint;
  draw bigint;
  tier text;
  candidate_count integer;
begin
  if viewer is null or not exists(select 1 from public.profiles p where p.id=viewer
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())))
    then raise exception 'case_forbidden' using errcode='42501'; end if;
  if p_case is null or p_operation is null then raise exception 'case_invalid' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-web-cases:'||viewer,0));
  select * into previous from skylon_web_cases.openings where owner=viewer and operation=p_operation;
  if found then
    if previous.case_code<>p_case then raise exception 'case_operation_used' using errcode='22023'; end if;
    return jsonb_build_object('item',previous.item_code,'balance',
      (select gold::text from public.profiles where id=viewer));
  end if;
  select * into selected from skylon_web_cases.catalog where code=p_case for share;
  if not found or not selected.enabled or public.get_maintenance() is distinct from false
    then raise exception 'case_closed' using errcode='55000'; end if;
  lock table skylon_web_cases.items in share mode;
  draw := skylon_web_cases.draw_below(100000);
  if p_case='gift-box' then
    lock table skylon_web_cases.gift_box_tiers in share mode;
    if (select coalesce(sum(weight),0) from skylon_web_cases.gift_box_tiers)<>100000
      then raise exception 'case_config' using errcode='55000'; end if;
    select rarity into strict tier from (
      select rarity,sum(weight) over(order by rarity) as ceiling
      from skylon_web_cases.gift_box_tiers
    ) stops where ceiling>draw order by ceiling limit 1;
    select count(*) into candidate_count from skylon_web_cases.items where case_code=p_case and rarity=tier;
    if candidate_count=0 then raise exception 'case_config' using errcode='55000'; end if;
    select item_code into strict prize from skylon_web_cases.items
      where case_code=p_case and rarity=tier order by item_code
      offset skylon_web_cases.draw_below(candidate_count) limit 1;
  else
    if (select coalesce(sum(weight),0) from skylon_web_cases.items where case_code=p_case)<>100000
      then raise exception 'case_config' using errcode='55000'; end if;
    select item_code into strict prize from (
      select item_code,sum(weight) over(order by item_code) as ceiling
      from skylon_web_cases.items where case_code=p_case
    ) stops where ceiling>draw order by ceiling limit 1;
  end if;

  update public.profiles set gold=gold-selected.price where id=viewer and gold>=selected.price
    and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()))
    returning gold into balance_after;
  if not found then raise exception 'case_balance' using errcode='22023'; end if;
  insert into skylon_web_cases.openings(owner,operation,case_code,item_code,price)
    values(viewer,p_operation,p_case,prize,selected.price);
  return jsonb_build_object('item',prize,'balance',balance_after::text);
end
$$;
create or replace function public.skylon_web_cases() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'case_forbidden' using errcode='42501'; end if;
  return jsonb_build_object(
    'catalog',(select jsonb_agg(jsonb_build_object('code',c.code,'price',c.price,
      'enabled',c.enabled and public.get_maintenance() is false,
      'rarities',case when c.code='gift-box' then
        (select jsonb_object_agg(t.rarity,t.weight) from skylon_web_cases.gift_box_tiers t) end,
      'items',(select jsonb_object_agg(i.item_code,i.weight) from skylon_web_cases.items i where i.case_code=c.code))
      order by c.code) from skylon_web_cases.catalog c),
    'inventory',coalesce((select jsonb_agg(to_jsonb(owned) order by owned.case_code,owned.item_code)
      from (select o.case_code,o.item_code,count(*) as quantity from skylon_web_cases.skin_inventory o
        where o.holder=viewer group by o.case_code,o.item_code) owned),'[]'::jsonb));
end
$$;

-- Competition Pack checkout and inventory.
-- Catalog entry for the existing inventory and market, never openable as a case.
insert into skylon_web_cases.catalog(code,price,enabled) values ('competition',1,false);
insert into skylon_web_cases.items(case_code,item_code,weight)
  select 'competition','competition-'||(tier-1),1 from generate_series(1,5) as tier;

create table skylon_web_cases.competition_packs (
  tier integer primary key check (tier between 1 and 5),
  price bigint not null check (price > 0),
  item_code text not null unique
);
insert into skylon_web_cases.competition_packs values
  (1,50,'competition-0'),(2,100,'competition-1'),(3,500,'competition-2'),
  (4,899,'competition-3'),(5,1999,'competition-4');
create table skylon_web_cases.competition_purchases (
  owner uuid not null references auth.users(id) on delete cascade,
  operation uuid not null,
  tier integer not null references skylon_web_cases.competition_packs(tier),
  price bigint not null,
  bought_at timestamptz not null default now(),
  primary key (owner, tier),
  unique (owner, operation),
  foreign key (owner,operation) references skylon_web_cases.openings(owner,operation) on delete cascade
);
alter table skylon_web_cases.competition_packs enable row level security;
alter table skylon_web_cases.competition_purchases enable row level security;
revoke all on skylon_web_cases.competition_packs, skylon_web_cases.competition_purchases from public, anon, authenticated;

create function public.skylon_competition() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'pack_forbidden' using errcode='42501'; end if;
  return jsonb_build_object('enabled', public.get_maintenance() is false,
    'prices',(select jsonb_object_agg(tier,price) from skylon_web_cases.competition_packs),
    'owned',coalesce((select jsonb_agg(tier order by tier) from skylon_web_cases.competition_purchases where owner=viewer),'[]'::jsonb));
end
$$;

create function public.skylon_buy_competition(p_tier integer,p_operation uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare viewer uuid := auth.uid();
  profile public.profiles;
  pack skylon_web_cases.competition_packs;
  receipt skylon_web_cases.competition_purchases;
  balance_after bigint;
begin
  if viewer is null or p_operation is null then raise exception 'pack_forbidden' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-web-cases:'||viewer,0));
  select * into profile from public.profiles where id=viewer for update;
  if not found or (coalesce(profile.is_banned,false) and (profile.ban_until is null or profile.ban_until>now()))
    then raise exception 'pack_forbidden' using errcode='42501'; end if;
  select * into receipt from skylon_web_cases.competition_purchases where owner=viewer and operation=p_operation;
  if found then
    if receipt.tier is distinct from p_tier then raise exception 'pack_operation_used' using errcode='22023'; end if;
    return jsonb_build_object('tier',receipt.tier,'balance',profile.skycoin::text);
  end if;
  if exists(select from skylon_web_cases.openings where owner=viewer and operation=p_operation)
    then raise exception 'pack_operation_used' using errcode='22023'; end if;
  if public.get_maintenance() is distinct from false then raise exception 'pack_closed' using errcode='55000'; end if;
  select * into pack from skylon_web_cases.competition_packs where tier=p_tier;
  if not found then raise exception 'pack_invalid' using errcode='22023'; end if;
  if exists(select from skylon_web_cases.competition_purchases where owner=viewer and tier=p_tier)
    then raise exception 'pack_owned' using errcode='22023'; end if;
  if p_tier>1 and not exists(select from skylon_web_cases.competition_purchases where owner=viewer and tier=p_tier-1)
    then raise exception 'pack_order' using errcode='22023'; end if;
  update public.profiles set skycoin=skycoin-pack.price where id=viewer and skycoin>=pack.price
    returning skycoin into balance_after;
  if not found then raise exception 'pack_balance' using errcode='22023'; end if;
  insert into skylon_web_cases.openings(owner,operation,case_code,item_code,price)
    values(viewer,p_operation,'competition',pack.item_code,pack.price);
  insert into skylon_web_cases.competition_purchases(owner,operation,tier,price)
    values(viewer,p_operation,p_tier,pack.price);
  return jsonb_build_object('tier',p_tier,'balance',balance_after::text);
end
$$;

revoke all on function public.skylon_competition(),public.skylon_buy_competition(integer,uuid) from public, anon, authenticated;
grant execute on function public.skylon_competition(),public.skylon_buy_competition(integer,uuid) to authenticated;

-- Administrator controls for the web progression.
alter table skylon_web_progression.profile_state add column admin_xp_adjustment bigint not null default 0;

create or replace function skylon_web_progression.snapshot(p_user uuid) returns jsonb
language sql stable set search_path = ''
as $$
  with points as (
    select least(skylon_web_progression.threshold(3000),
      greatest(0,skylon_web_progression.legacy_xp(p.level,p.xp)
        + coalesce(s.supplemental_xp,0) + coalesce(s.admin_xp_adjustment,0))) as total,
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

create function public.skylon_admin_web_levels(p_users uuid[]) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if auth.uid() is null or public.is_admin() is distinct from true
    then raise exception 'level_forbidden' using errcode='42501'; end if;
  if cardinality(p_users)>1000 then raise exception 'level_invalid' using errcode='22023'; end if;
  return coalesce((select jsonb_object_agg(p.id,skylon_web_progression.snapshot(p.id))
    from public.profiles p where p.id=any(p_users)),'{}'::jsonb);
end
$$;

create function public.skylon_admin_web_progress(p_user uuid,p_level integer default null,p_delta integer default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare admin uuid := auth.uid();
  target public.profiles;
  old_state jsonb;
  next_state jsonb;
  next_total bigint;
begin
  if admin is null or public.is_admin() is distinct from true
    then raise exception 'level_forbidden' using errcode='42501'; end if;
  if (p_level is null)=(p_delta is null) or p_level not between 1 and 3000
    or p_delta=0 or p_delta not between -1000000 and 1000000
    then raise exception 'level_invalid' using errcode='22023'; end if;

  select * into target from public.profiles where id=p_user for update;
  if not found then raise exception 'level_profile' using errcode='22023'; end if;
  old_state := skylon_web_progression.snapshot(p_user);
  next_total := case when p_level is not null then skylon_web_progression.threshold(p_level)
    else greatest(0,least(skylon_web_progression.threshold(3000),
      skylon_web_progression.threshold((old_state->>'level')::integer)+(old_state->>'xp')::bigint+p_delta)) end;

  insert into skylon_web_progression.profile_state as state(user_id,admin_xp_adjustment)
    values(p_user,next_total-skylon_web_progression.legacy_xp(target.level,target.xp))
    on conflict(user_id) do update set admin_xp_adjustment=excluded.admin_xp_adjustment-state.supplemental_xp;
  next_state := skylon_web_progression.snapshot(p_user);
  insert into public.admin_logs(admin_id,admin_nickname,target_user_id,target_nickname,action_type,details)
    values(admin,coalesce((select nickname from public.profiles where id=admin),'Admin'),
      p_user,coalesce(target.nickname,'Без ника'),case when p_level is null then 'xp' else 'level' end,
      format('Уровень %s → %s · XP %s → %s',old_state->>'level',next_state->>'level',old_state->>'xp',next_state->>'xp'));
  return next_state;
end
$$;

revoke all on function public.skylon_admin_web_levels(uuid[]), public.skylon_admin_web_progress(uuid,integer,integer) from public, anon, authenticated;
grant execute on function public.skylon_admin_web_levels(uuid[]), public.skylon_admin_web_progress(uuid,integer,integer) to authenticated;

notify pgrst, 'reload schema';
commit;
