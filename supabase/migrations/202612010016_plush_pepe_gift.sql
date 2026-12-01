begin;
alter table public.skylon_gift_catalog add column if not exists release_price_rub bigint
  check (release_price_rub>0);
alter table public.skylon_gift_catalog add column if not exists release_price_sc bigint
  check (release_price_sc>0);

insert into public.skylon_gift_catalog(code,name,rarity,price,supply,sold,release_price_rub,release_price_sc)
values ('plush_pepe','Plush Pepe','Immortal',3000,100,0,6524000,3000);

-- Keep the existing Gold RPC's return type while gating Skycoin-only editions.
do $migration$
declare signature regprocedure := 'public.skylon_buy_gift(text)'::regprocedure;
  return_type text := pg_get_function_result(signature);
  returns_set boolean;
  forward_call text;
begin
  select proretset into strict returns_set from pg_catalog.pg_proc where oid=signature;
  alter function public.skylon_buy_gift(text) rename to skylon_buy_gift_gold_internal;
  revoke all on function public.skylon_buy_gift_gold_internal(text) from public, anon, authenticated;
  forward_call := case when returns_set then 'return query select * from public.skylon_buy_gift_gold_internal(gift_code);'
    when return_type='void' then 'perform public.skylon_buy_gift_gold_internal(gift_code); return;'
    else 'return public.skylon_buy_gift_gold_internal(gift_code);' end;
  execute format($create$
    create function public.skylon_buy_gift(gift_code text) returns %s
    language plpgsql security definer set search_path = '' as $body$
    begin
      if auth.uid() is null then raise exception 'gift_forbidden' using errcode='42501'; end if;
      if exists(select 1 from public.skylon_gift_catalog g
         where g.code=lower(btrim(gift_code)) and g.release_price_sc is not null)
        then raise exception 'gift_skycoin_only' using errcode='22023'; end if;
      %s
    end
    $body$;
  $create$,return_type,forward_call);
end
$migration$;
revoke all on function public.skylon_buy_gift(text) from public, anon, authenticated;
grant execute on function public.skylon_buy_gift(text) to authenticated;

create schema skylon_gift_checkout;
revoke all on schema skylon_gift_checkout from public, anon, authenticated;
create table skylon_gift_checkout.skycoin_receipts (
  owner uuid not null references auth.users(id) on delete cascade,
  operation uuid not null,
  serial integer not null,
  price bigint not null check (price>0),
  purchased_at timestamptz not null default now(),
  primary key(owner,operation)
);
alter table skylon_gift_checkout.skycoin_receipts enable row level security;
revoke all on skylon_gift_checkout.skycoin_receipts from public, anon, authenticated;

create function public.skylon_buy_plush_pepe(p_operation uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
  item public.skylon_gift_catalog;
  receipt skylon_gift_checkout.skycoin_receipts;
  new_balance bigint;
  next_serial integer;
begin
  if viewer is null or p_operation is null then raise exception 'gift_forbidden' using errcode='42501'; end if;
  select * into strict item from public.skylon_gift_catalog where code='plush_pepe' for update;
  select * into receipt from skylon_gift_checkout.skycoin_receipts where owner=viewer and operation=p_operation;
  if found then
    return jsonb_build_object('serial',receipt.serial,'balance',
      (select skycoin::text from public.profiles where id=viewer));
  end if;
  if public.get_maintenance() is distinct from false then
    raise exception 'gift_closed' using errcode='55000';
  end if;
  if item.sold>=item.supply then raise exception 'gift_sold_out' using errcode='22023'; end if;
  if item.release_price_sc is distinct from 3000 then raise exception 'gift_price_changed' using errcode='22023'; end if;
  update public.profiles p set skycoin=p.skycoin-item.release_price_sc where p.id=viewer
    and p.skycoin>=item.release_price_sc and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))
    returning skycoin into new_balance;
  if not found then raise exception 'gift_balance' using errcode='22023'; end if;
  next_serial:=item.sold+1;
  insert into public.skylon_owned_gifts(gift_code,serial,owner_id,pinned)
    values ('plush_pepe',next_serial,viewer,false);
  update public.skylon_gift_catalog set sold=next_serial where code='plush_pepe';
  insert into skylon_gift_checkout.skycoin_receipts(owner,operation,serial,price)
    values (viewer,p_operation,next_serial,item.release_price_sc);
  return jsonb_build_object('serial',next_serial,'balance',new_balance::text);
end
$$;
revoke all on function public.skylon_buy_plush_pepe(uuid) from public, anon, authenticated;
grant execute on function public.skylon_buy_plush_pepe(uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
