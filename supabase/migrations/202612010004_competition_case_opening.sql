begin;
alter table skylon_competition.case_probability_drafts
  add column approved_milli_percent integer check (approved_milli_percent between 0 and 100000);
update skylon_competition.case_probability_drafts set approved_milli_percent=test_milli_percent
where case_code='fragments';

alter table skylon_competition.case_catalog add column opening_enabled boolean not null default false;
create table skylon_competition.case_openings (
  owner_id uuid not null references auth.users(id),
  request_id uuid not null,
  case_code text not null references skylon_competition.case_catalog(code),
  item_code text not null,
  inventory_id uuid not null unique references skylon_competition.inventory(id),
  price_g integer not null check (price_g > 0),
  balance_after bigint not null check (balance_after >= 0),
  primary key (owner_id,request_id),
  foreign key (case_code,item_code) references skylon_competition.case_item_drafts(case_code,item_code)
);
alter table skylon_competition.case_openings enable row level security;
revoke all on skylon_competition.case_openings from public, anon, authenticated, service_role;

update skylon_competition.tiers set medal_image='/__skylon_competition/medal-'||tier||'.webp',
  skin_image='/__skylon_competition/skin-'||tier||'.webp';
update skylon_competition.case_item_drafts set image_url='/__skylon_competition/'||item_code||'.webp'
  where case_code='gift-box';
insert into skylon_competition.case_item_drafts(case_code,item_code,title,rarity,image_url)
select case_code, 'fragment-'||lower(rarity), rarity||' Fragment', rarity,
  case when rarity <> 'Epic' then '/__skylon_competition/fragment-'||lower(rarity)||'.webp' end
from skylon_competition.case_probability_drafts where case_code='fragments';

create function public.competition_cases() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Access denied' using errcode='42501'; end if;
  return (select jsonb_agg(jsonb_build_object('code',c.code,'title',c.title,'price_g',c.price_g,
    'available',c.opening_enabled,'image_url',case when c.code='fragments' then '/__skylon_competition/fragments-box.webp' end,
    'items',coalesce((select jsonb_agg(jsonb_build_object('code',i.item_code,'title',i.title,
      'image_url',i.image_url,'rarity',i.rarity,'milli_percent',p.approved_milli_percent) order by p.approved_milli_percent desc nulls last,i.item_code)
      from skylon_competition.case_item_drafts i left join skylon_competition.case_probability_drafts p
        on p.case_code=i.case_code and p.rarity=i.rarity where i.case_code=c.code),'[]'::jsonb)) order by c.code)
    from skylon_competition.case_catalog c);
end
$$;

create function public.competition_open_case(case_id text, operation_id uuid) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid(); c skylon_competition.case_catalog;
  earlier skylon_competition.case_openings; item skylon_competition.case_item_drafts;
  balance bigint; prize uuid; draw integer;
begin
  if viewer is null then raise exception 'Access denied' using errcode='42501'; end if;
  if case_id is null or operation_id is null then raise exception 'Invalid request' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-case:' || viewer,0));
  select * into earlier from skylon_competition.case_openings where owner_id=viewer and request_id=operation_id;
  if found then
    if earlier.case_code <> case_id then raise exception 'Operation already used' using errcode='22023'; end if;
    return (select (to_jsonb(i)-'owner_id'-'reference') || jsonb_build_object('item_code',earlier.item_code,
      'balance_after',earlier.balance_after) from skylon_competition.inventory i where id=earlier.inventory_id);
  end if;
  select * into c from skylon_competition.case_catalog where code=case_id for share;
  if not found or not c.opening_enabled or c.price_g is null then
    raise exception 'Opening is unavailable' using errcode='22023';
  end if;
  lock table skylon_competition.case_probability_drafts, skylon_competition.case_item_drafts in share mode;
  if coalesce((select sum(approved_milli_percent) from skylon_competition.case_probability_drafts where case_code=case_id),0) <> 100000
    or exists (select 1 from skylon_competition.case_probability_drafts p where p.case_code=case_id
      and (p.approved_milli_percent is null or (p.approved_milli_percent > 0 and not exists
        (select 1 from skylon_competition.case_item_drafts i where i.case_code=case_id and i.rarity=p.rarity and i.image_url is not null))))
    or exists (select 1 from skylon_competition.case_item_drafts i where i.case_code=case_id and
      (i.image_url is null or not exists(select 1 from skylon_competition.case_probability_drafts p
        where p.case_code=case_id and p.rarity=i.rarity and p.approved_milli_percent is not null)))
  then raise exception 'Incomplete case configuration' using errcode='22023'; end if;
  -- The displayed odds are for rarity. Items within a rarity are equiprobable.
  draw := floor(random()*100000)::integer;
  select i.* into strict item from skylon_competition.case_item_drafts i
    where i.case_code=case_id and i.rarity=(
      select r.rarity from (select rarity,sum(approved_milli_percent) over(order by rarity) ceiling
        from skylon_competition.case_probability_drafts where case_code=case_id) r
      where r.ceiling>draw order by r.ceiling,r.rarity limit 1)
    order by random() limit 1;
  update public.profiles set gold=gold-c.price_g where id=viewer and gold>=c.price_g
    and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()))
    returning gold into balance;
  if not found then raise exception 'Insufficient balance or restricted account' using errcode='22023'; end if;
  insert into skylon_competition.inventory(owner_id,category,title,image_url,rarity,source,reference)
    values (viewer,case when case_id='fragments' then 'fragments' else 'skins' end,item.title,item.image_url,
      item.rarity,'case',operation_id::text) returning id into prize;
  insert into skylon_competition.case_openings values(viewer,operation_id,case_id,item.item_code,prize,c.price_g,balance);
  return (select (to_jsonb(i)-'owner_id'-'reference') || jsonb_build_object('item_code',item.item_code,
    'balance_after',balance) from skylon_competition.inventory i where id=prize);
end
$$;

revoke all on function public.competition_cases(),public.competition_open_case(text,uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.competition_cases() to authenticated;
-- A later reviewed migration must grant authenticated execution and explicitly enable paid openings.
grant execute on function public.competition_open_case(text,uuid) to service_role;
commit;
