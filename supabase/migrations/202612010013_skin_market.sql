begin;
create table skylon_web_cases.skin_listings (
  id uuid primary key,
  origin_owner uuid not null,
  origin_operation uuid not null,
  case_code text not null,
  item_code text not null,
  seller uuid references auth.users(id) on delete set null,
  buyer uuid references auth.users(id) on delete set null,
  price bigint not null check (price between 1 and 9007199254740991),
  state text not null default 'active' check (state in ('active','sold','cancelled')),
  created_at timestamptz not null default now(),
  sold_at timestamptz,
  foreign key(case_code,item_code) references skylon_web_cases.items(case_code,item_code)
);
create unique index skin_one_active_listing on skylon_web_cases.skin_listings(origin_owner,origin_operation) where state='active';
create index skin_latest_sale on skylon_web_cases.skin_listings(origin_owner,origin_operation,sold_at desc) where state='sold';
alter table skylon_web_cases.skin_listings enable row level security;
revoke all on skylon_web_cases.skin_listings from public, anon, authenticated;

create view skylon_web_cases.skin_inventory as
select o.owner as origin_owner,o.operation as origin_operation,o.case_code,o.item_code,
  case when last_sale.sold_at is null then o.owner else last_sale.buyer end as holder,
  exists(select 1 from skylon_web_cases.skin_listings l where l.origin_owner=o.owner
    and l.origin_operation=o.operation and l.state='active' and l.seller is not null) as listed
from (
  select holder.owner,holder.operation,holder.case_code,holder.item_code from skylon_web_cases.openings holder
  union
  select l.origin_owner,l.origin_operation,l.case_code,l.item_code from skylon_web_cases.skin_listings l
) o
left join lateral (select l.buyer,l.sold_at from skylon_web_cases.skin_listings l where l.origin_owner=o.owner
  and l.origin_operation=o.operation and l.state='sold' order by l.sold_at desc,l.id desc limit 1) last_sale on true;
revoke all on skylon_web_cases.skin_inventory from public, anon, authenticated;

create function public.skylon_skin_market(p_case text default null,p_item text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'market_forbidden' using errcode='42501'; end if;
  return jsonb_build_object(
    'catalog',coalesce((select jsonb_agg(to_jsonb(c)) from (
      select l.case_code,l.item_code,min(l.price) as price,count(*) as offers
      from skylon_web_cases.skin_listings l
      where l.state='active' and l.seller is not null group by l.case_code,l.item_code
    ) c),'[]'::jsonb),
    'available', (select count(*) from skylon_web_cases.skin_inventory i
      where i.holder=viewer and not i.listed and i.case_code=p_case and i.item_code=p_item),
    'offers',coalesce((select jsonb_agg(to_jsonb(t) order by t.price,t.id) from (
      select l.id,l.price,l.seller=viewer as mine
      from skylon_web_cases.skin_listings l
      where l.state='active' and l.seller is not null and l.case_code=p_case and l.item_code=p_item
      order by l.price,l.id limit 100
    ) t),'[]'::jsonb),
    'mine', coalesce((select jsonb_agg(to_jsonb(m) order by m.created_at desc) from (
      select l.id,l.price,l.state,l.created_at,l.case_code,l.item_code,l.buyer=viewer as purchased from skylon_web_cases.skin_listings l
      where l.seller=viewer or (l.buyer=viewer and l.state='sold') order by (l.state='active') desc,l.created_at desc limit 100
    ) m),'[]'::jsonb));
end
$$;

create function public.skylon_skin_trade(p_action text,p_id uuid,p_case text default null,p_item text default null,p_price bigint default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare viewer uuid := auth.uid(); offer skylon_web_cases.skin_listings; item record;
begin
  if viewer is null or not exists(select 1 from public.profiles p where p.id=viewer and
    not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())))
    then raise exception 'market_forbidden' using errcode='42501'; end if;
  if p_id is null or p_action is null or p_action not in ('list','cancel','buy')
    then raise exception 'market_invalid' using errcode='22023'; end if;
  if p_action<>'cancel' and public.get_maintenance() is distinct from false
    then raise exception 'market_closed' using errcode='55000'; end if;

  perform pg_advisory_xact_lock(hashtextextended('skylon-skin-market',0));
  select * into offer from skylon_web_cases.skin_listings where id=p_id for update;
  if p_action='list' then
    if offer.id is not null then
      if offer.seller is distinct from viewer or offer.price is distinct from p_price or offer.case_code is distinct from p_case or offer.item_code is distinct from p_item then raise exception 'market_invalid' using errcode='22023'; end if;
    else
      if p_price is null or p_price not between 1 and 9007199254740991
        then raise exception 'market_invalid' using errcode='22023'; end if;
      select i.origin_owner,i.origin_operation into item from skylon_web_cases.skin_inventory i
        where i.holder=viewer and not i.listed and i.case_code=p_case and i.item_code=p_item
        order by i.origin_operation limit 1;
      if not found then raise exception 'market_no_item' using errcode='22023'; end if;
      insert into skylon_web_cases.skin_listings(id,origin_owner,origin_operation,case_code,item_code,seller,price)
        values(p_id,item.origin_owner,item.origin_operation,p_case,p_item,viewer,p_price);
    end if;
  elsif p_action='cancel' then
    if offer.seller is distinct from viewer or offer.state not in ('active','cancelled')
      then raise exception 'market_unavailable' using errcode='22023'; end if;
    update skylon_web_cases.skin_listings set state='cancelled' where id=p_id and state='active';
  else
    if offer.id is null or offer.seller is null or offer.seller=viewer or offer.price is distinct from p_price
      then raise exception 'market_unavailable' using errcode='22023'; end if;
    if offer.state='active' then
      perform 1 from public.profiles where id in (viewer,offer.seller) order by id for update;
      if not exists(select 1 from public.profiles p where p.id=offer.seller and
        not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())))
        then raise exception 'market_unavailable' using errcode='22023'; end if;
      update public.profiles set gold=gold-offer.price where id=viewer and gold>=offer.price
        and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()));
      if not found then raise exception 'market_balance' using errcode='22023'; end if;
      update public.profiles set gold=gold+offer.price where id=offer.seller;
      update skylon_web_cases.skin_listings set state='sold',buyer=viewer,sold_at=clock_timestamp() where id=p_id;
    elsif offer.state<>'sold' or offer.buyer is distinct from viewer then
      raise exception 'market_unavailable' using errcode='22023';
    end if;
  end if;
  return jsonb_build_object('balance',(select p.gold::text from public.profiles p where p.id=viewer));
end
$$;
revoke all on function public.skylon_skin_market(text,text),public.skylon_skin_trade(text,uuid,text,text,bigint) from public, anon, authenticated;
grant execute on function public.skylon_skin_market(text,text),public.skylon_skin_trade(text,uuid,text,text,bigint) to authenticated;
create or replace function public.skylon_web_cases() returns jsonb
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
      from (select o.case_code,o.item_code,count(*) as quantity from skylon_web_cases.skin_inventory o
        where o.holder=viewer group by o.case_code,o.item_code) owned),'[]'::jsonb));
end
$$;

notify pgrst, 'reload schema';
commit;
