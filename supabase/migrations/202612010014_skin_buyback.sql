begin;
create extension if not exists pg_cron;
alter table skylon_web_cases.skin_listings
  add column buyback_at timestamptz,
  add column bought_by_skylon boolean not null default false,
  add constraint skin_buyback_sale check (not bought_by_skylon or (state='sold' and buyer is null and sold_at is not null));
create index skin_due_buyback on skylon_web_cases.skin_listings(buyback_at,id)
  where state='active' and buyback_at is not null;
create index skin_completed_buyback on skylon_web_cases.skin_listings(sold_at,seller) where bought_by_skylon;

create function skylon_web_cases.buyback_limit(p_case text) returns bigint
language sql stable set search_path = '' as $$
  select least(price/2,50) from skylon_web_cases.catalog where code=p_case
$$;

create function public.skylon_skin_list(p_id uuid,p_case text,p_item text,p_price bigint,p_auto boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare viewer uuid := auth.uid(); offer skylon_web_cases.skin_listings; result jsonb;
begin
  if viewer is null then raise exception 'market_forbidden' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-skin-market',0));
  select * into offer from skylon_web_cases.skin_listings where id=p_id;
  if offer.id is not null and (offer.buyback_at is not null) is distinct from coalesce(p_auto,false)
    then raise exception 'market_invalid' using errcode='22023'; end if;
  if offer.id is null and p_auto and
    (p_price is null or p_price>coalesce(skylon_web_cases.buyback_limit(p_case),0))
    then raise exception 'market_buyback_price' using errcode='22023'; end if;
  result:=public.skylon_skin_trade('list',p_id,p_case,p_item,p_price);
  if offer.id is null and p_auto then
    update skylon_web_cases.skin_listings set buyback_at=created_at+interval '24 hours' where id=p_id and seller=viewer;
  end if;
  return result;
end
$$;

create function skylon_web_cases.run_skin_buyback() returns integer
language plpgsql security definer set search_path = '' as $$
declare offer skylon_web_cases.skin_listings;
  cutoff timestamptz := statement_timestamp()-interval '24 hours';
  allowance bigint;
  completed integer := 0;
begin
  if public.get_maintenance() is distinct from false then return 0; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('skylon-skin-market',0)) then return 0; end if;
  select 5000-coalesce(sum(l.price),0) into allowance from skylon_web_cases.skin_listings l
    where l.bought_by_skylon and l.sold_at>cutoff;
  -- Skip capped sellers before batching so one seller cannot stall the queue.
  for offer in
    select l.* from skylon_web_cases.skin_listings l join public.profiles p on p.id=l.seller
    where l.state='active' and l.buyback_at<=statement_timestamp() and l.price<=allowance
      and l.price<=skylon_web_cases.buyback_limit(l.case_code)
      and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))
      and (select count(*) from skylon_web_cases.skin_listings done
        where done.seller=l.seller and done.bought_by_skylon and done.sold_at>cutoff)<5
    order by l.buyback_at,l.id limit 100
  loop
    if offer.price>allowance or (select count(*) from skylon_web_cases.skin_listings done
        where done.seller=offer.seller and done.bought_by_skylon and done.sold_at>cutoff)>=5 then continue; end if;
    perform 1 from public.profiles where id=offer.seller for update skip locked;
    if not found then continue; end if;
    update public.profiles set gold=gold+offer.price where id=offer.seller
      and gold<=9223372036854775807-offer.price
      and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()));
    if not found then continue; end if;
    -- The sale with no player buyer removes the unit from player inventories.
    update skylon_web_cases.skin_listings set state='sold',buyer=null,
      sold_at=clock_timestamp(),bought_by_skylon=true where id=offer.id and state='active';
    allowance:=allowance-offer.price;
    completed:=completed+1;
  end loop;
  return completed;
end
$$;
revoke all on function skylon_web_cases.buyback_limit(text),skylon_web_cases.run_skin_buyback() from public, anon, authenticated;
revoke all on function public.skylon_skin_list(uuid,text,text,bigint,boolean) from public, anon, authenticated;
grant execute on function public.skylon_skin_list(uuid,text,text,bigint,boolean) to authenticated;
create or replace function public.skylon_skin_market(p_case text default null,p_item text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'market_forbidden' using errcode='42501'; end if;
  return jsonb_build_object(
    'buyback_limit',skylon_web_cases.buyback_limit(p_case),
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
      select l.id,l.price,l.state,l.created_at,l.case_code,l.item_code,l.buyer=viewer as purchased,l.buyback_at,l.bought_by_skylon from skylon_web_cases.skin_listings l
      where l.seller=viewer or (l.buyer=viewer and l.state='sold') order by (l.state='active') desc,l.created_at desc limit 100
    ) m),'[]'::jsonb));
end
$$;

select cron.schedule('skylon-skin-buyback','*/10 * * * *','select skylon_web_cases.run_skin_buyback()');
notify pgrst, 'reload schema';
commit;
