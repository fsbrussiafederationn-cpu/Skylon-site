begin;
create schema skylon_web_cases;
revoke all on schema skylon_web_cases from public, anon, authenticated;
create table skylon_web_cases.catalog (
  code text primary key,
  price bigint not null check (price > 0),
  enabled boolean not null default true
);
create table skylon_web_cases.items (
  case_code text not null references skylon_web_cases.catalog(code),
  item_code text not null,
  weight integer not null check (weight between 1 and 100000),
  primary key (case_code,item_code)
);
create table skylon_web_cases.openings (
  owner uuid not null references auth.users(id) on delete cascade,
  operation uuid not null,
  case_code text not null,
  item_code text not null,
  price bigint not null,
  created_at timestamptz not null default now(),
  primary key(owner,operation),
  foreign key(case_code,item_code) references skylon_web_cases.items(case_code,item_code)
);
create index web_case_inventory on skylon_web_cases.openings(owner,case_code,item_code);
alter table skylon_web_cases.catalog enable row level security;
alter table skylon_web_cases.items enable row level security;
alter table skylon_web_cases.openings enable row level security;
revoke all on all tables in schema skylon_web_cases from public, anon, authenticated;

insert into skylon_web_cases.catalog(code,price) values ('fragments',10),('gift-box',100);
insert into skylon_web_cases.items values
 ('fragments','uncommon-fragment',82118),
 ('fragments','rare-fragment',12620),
 ('fragments','epic-fragment',4730),
 ('fragments','legendary-fragment',470),
 ('fragments','arcane-fragment',60),
 ('fragments','nameless-fragment',2),
 ('gift-box','akr12-pixel-camouflage',12000),
 ('gift-box','desert-eagle-blood',12000),
 ('gift-box','g22-nest',12000),
 ('gift-box','g22-pixel-camouflage',12000),
 ('gift-box','izobrazhenie_2026-07-28_223832814',12000),
 ('gift-box','desert-eagle-predator',6000),
 ('gift-box','izobrazhenie_2026-07-28_223741701',6000),
 ('gift-box','izobrazhenie_2026-07-28_224154248',6000),
 ('gift-box','izobrazhenie_2026-07-28_224227021',6000),
 ('gift-box','m9-bayonet-scratch',6000),
 ('gift-box','izobrazhenie_2026-07-28_224034774',2000),
 ('gift-box','m9-bayonet-ancient',2000),
 ('gift-box','m9-bayonet-dragon-glass',2000),
 ('gift-box','m9-bayonet-universe',2000),
 ('gift-box','izobrazhenie_2026-07-22_180902774',1000),
 ('gift-box','izobrazhenie_2026-07-28_224049020',1000);

create function public.skylon_web_cases() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'case_forbidden' using errcode='42501'; end if;
  return jsonb_build_object(
    'catalog',(select jsonb_agg(jsonb_build_object('code',c.code,'price',c.price,
      'enabled',c.enabled and public.get_maintenance() is false,
      'items',(select jsonb_object_agg(i.item_code,i.weight) from skylon_web_cases.items i where i.case_code=c.code))
      order by c.code) from skylon_web_cases.catalog c),
    'inventory',coalesce((select jsonb_agg(to_jsonb(owned) order by owned.case_code,owned.item_code)
      from (select o.case_code,o.item_code,count(*) as quantity from skylon_web_cases.openings o
        where o.owner=viewer group by o.case_code,o.item_code) owned),'[]'::jsonb));
end
$$;

create function public.skylon_web_open_case(p_case text,p_operation uuid) returns jsonb
language plpgsql security definer set search_path = pg_catalog, extensions, public
as $$
declare
  viewer uuid := auth.uid();
  selected skylon_web_cases.catalog;
  prize text;
  previous skylon_web_cases.openings;
  balance_after bigint;
  draw bigint;
  entropy bigint;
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
  if (select coalesce(sum(weight),0) from skylon_web_cases.items where case_code=p_case)<>100000
    then raise exception 'case_config' using errcode='55000'; end if;
  -- Discard the incomplete final bucket to give each of 100,000 values equal weight.
  loop
    entropy := ('x'||encode(gen_random_bytes(4),'hex'))::bit(32)::bigint;
    exit when entropy<4294900000;
  end loop;
  draw := entropy%100000;
  select item_code into strict prize from (
    select item_code,sum(weight) over(order by item_code) as ceiling
    from skylon_web_cases.items where case_code=p_case
  ) stops where ceiling>draw order by ceiling limit 1;

  update public.profiles set gold=gold-selected.price where id=viewer and gold>=selected.price
    and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()))
    returning gold into balance_after;
  if not found then raise exception 'case_balance' using errcode='22023'; end if;
  insert into skylon_web_cases.openings(owner,operation,case_code,item_code,price)
    values(viewer,p_operation,p_case,prize,selected.price);
  return jsonb_build_object('item',prize,'balance',balance_after::text);
end
$$;
revoke all on function public.skylon_web_cases(),public.skylon_web_open_case(text,uuid) from public, anon, authenticated;
grant execute on function public.skylon_web_cases(),public.skylon_web_open_case(text,uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
