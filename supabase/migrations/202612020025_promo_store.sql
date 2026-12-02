begin;

create schema skylon_promos;
revoke all on schema skylon_promos from public, anon, authenticated;

create table skylon_promos.stock (
  id bigint generated always as identity primary key,
  code text not null unique check (code ~ '^[A-Z0-9]{6,32}$'),
  active boolean not null default true
);
create table skylon_promos.orders (
  id uuid primary key default gen_random_uuid(),
  owner uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now()+interval '30 minutes'),
  payer bigint,
  checkout_id text unique,
  checkout_at timestamptz,
  stock_id bigint unique references skylon_promos.stock(id),
  charge_id text unique,
  paid_at timestamptz,
  read_at timestamptz,
  notified_at timestamptz,
  refunded_at timestamptz,
  check ((checkout_id is null)=(checkout_at is null)),
  check ((charge_id is null)=(paid_at is null))
);
create index promo_orders_by_owner on skylon_promos.orders(owner,created_at desc);
alter table skylon_promos.stock enable row level security;
alter table skylon_promos.orders enable row level security;
revoke all on skylon_promos.stock,skylon_promos.orders from public, anon, authenticated;

create function skylon_promos.available() returns bigint
language sql stable set search_path='' as $$
  select count(*) from skylon_promos.stock s
  where s.active and not exists (
    select from skylon_promos.orders o where o.stock_id=s.id
       and (o.paid_at is not null or o.checkout_at>now()-interval '30 minutes')
  )
$$;

create function skylon_promos.allowed(p_user uuid) returns boolean
language sql stable set search_path='' as $$
  select exists (select from public.profiles p where p.id=p_user and
    not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())))
$$;

create function public.skylon_promo_store(p_owner uuid,p_create boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare purchase skylon_promos.orders;
begin
  if not skylon_promos.allowed(p_owner) then return jsonb_build_object('state','profile'); end if;
  if not p_create then
    return jsonb_build_object('remaining',case when public.get_maintenance() is false
      then skylon_promos.available() else 0 end,'stars',99,
      'orders',(select coalesce(jsonb_agg(jsonb_build_object(
        'id',id,'state',case when refunded_at is not null then 'refunded'
          when paid_at is not null and stock_id is not null then 'paid'
          when paid_at is not null then 'refund_pending'
          when checkout_at>now()-interval '30 minutes' then 'checkout'
          when expires_at<=now() then 'expired' else 'pending' end
      ) order by created_at desc),'[]'::jsonb)
      from (select * from skylon_promos.orders where owner=p_owner order by created_at desc limit 12) recent));
  end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-promos',0));
  if public.get_maintenance() is distinct from false or skylon_promos.available()=0
    then return jsonb_build_object('state','sold_out'); end if;
  select * into purchase from skylon_promos.orders where owner=p_owner and checkout_id is null
    and expires_at>now() order by created_at desc limit 1;
  if not found then
    if exists (select from skylon_promos.orders where owner=p_owner and paid_at is null
      and checkout_at>now()-interval '30 minutes') then return jsonb_build_object('state','checkout'); end if;
    insert into skylon_promos.orders(owner) values(p_owner) returning * into purchase;
  end if;
  return jsonb_build_object('state','ready','id',purchase.id,'stars',99);
end
$$;

create function public.skylon_promo_purchase(p_action text,p_order uuid,p_payer bigint,
  p_stars integer default null,p_currency text default null,p_receipt text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare purchase skylon_promos.orders; selected bigint;
begin
  if p_payer is null or p_payer<=0 then return jsonb_build_object('state','invalid'); end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-promos',0));
  select * into purchase from skylon_promos.orders where id=p_order;
  if not found then return jsonb_build_object('state','invalid'); end if;
  if p_action='bind' then
    if purchase.owner is null or (purchase.payer is not null and purchase.payer<>p_payer)
      then return jsonb_build_object('state','invalid'); end if;
    if purchase.paid_at is not null then return jsonb_build_object('state','paid'); end if;
    if purchase.expires_at<=now() or purchase.checkout_id is not null
      then return jsonb_build_object('state','expired'); end if;
    if public.get_maintenance() is distinct from false or skylon_promos.available()=0
      then return jsonb_build_object('state','sold_out'); end if;
    update skylon_promos.orders set payer=p_payer where id=p_order and payer is null;
    return jsonb_build_object('state','ready','stars',99);
  end if;

  if purchase.payer is distinct from p_payer or p_receipt is null or length(p_receipt) not between 1 and 512
    then return jsonb_build_object('state','invalid'); end if;
  if p_action='notified' then
    update skylon_promos.orders set notified_at=now()
      where id=p_order and charge_id=p_receipt and notified_at is null;
    return jsonb_build_object('state','ok');
  end if;
  if p_action='refunded' then
    update skylon_promos.orders set refunded_at=now()
      where id=p_order and charge_id=p_receipt and refunded_at is null;
    return jsonb_build_object('state','ok');
  end if;
  if p_currency is distinct from 'XTR' or p_stars is distinct from 99
    then return jsonb_build_object('state','invalid'); end if;

  if p_action='checkout' then
    if purchase.expires_at<=now() or purchase.paid_at is not null
      or public.get_maintenance() is distinct from false or not skylon_promos.allowed(purchase.owner)
      then return jsonb_build_object('state','invalid'); end if;
    if purchase.checkout_id is not null then
      return jsonb_build_object('state',case when purchase.checkout_id=p_receipt and purchase.stock_id is not null
        then 'ok' else 'invalid' end);
    end if;
    if exists (select from skylon_promos.orders where owner=purchase.owner and id<>p_order
      and paid_at is null and checkout_at>now()-interval '30 minutes')
      then return jsonb_build_object('state','invalid'); end if;

    -- An abandoned checkout can release its code. A late charge is refunded if the code was reassigned.
    update skylon_promos.orders set stock_id=null
      where stock_id is not null and paid_at is null and checkout_at<=now()-interval '30 minutes';
    select id into selected from skylon_promos.stock s where active and not exists(
      select from skylon_promos.orders o where o.stock_id=s.id
    ) order by id limit 1;
    if not found then return jsonb_build_object('state','sold_out'); end if;
    begin
      update skylon_promos.orders set stock_id=selected,checkout_id=p_receipt,checkout_at=now() where id=p_order;
    exception when unique_violation then return jsonb_build_object('state','invalid');
    end;
    return jsonb_build_object('state','ok');
  end if;

  if p_action is distinct from 'credit' or purchase.checkout_id is null
    then return jsonb_build_object('state','invalid'); end if;
  if purchase.paid_at is not null and purchase.charge_id is distinct from p_receipt
    then return jsonb_build_object('state','invalid'); end if;
  if purchase.paid_at is null then
    begin
      update skylon_promos.orders set paid_at=now(),charge_id=p_receipt,
        stock_id=case when purchase.owner is not null and exists (
          select from skylon_promos.stock where id=purchase.stock_id and active
        ) then purchase.stock_id else null end
        where id=p_order returning * into purchase;
    exception when unique_violation then return jsonb_build_object('state','invalid');
    end;
  end if;
  return jsonb_build_object('state',case when purchase.refunded_at is not null then 'refunded'
    when purchase.stock_id is null then 'refund_pending' else 'paid' end,'notify',purchase.notified_at is null);
end
$$;

create function public.skylon_promo_inbox(p_seen uuid[] default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare viewer uuid:=auth.uid();
begin
  if viewer is null then raise exception 'promo_forbidden' using errcode='42501'; end if;
  if p_seen is not null then
    update skylon_promos.orders set read_at=now() where owner=viewer and id=any(p_seen)
      and paid_at is not null and stock_id is not null and read_at is null;
  end if;
  return jsonb_build_object(
    'unread',exists(select from skylon_promos.orders where owner=viewer and paid_at is not null
      and stock_id is not null and read_at is null),
    'codes',(select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'code',s.code,'paid_at',o.paid_at,
      'unread',o.read_at is null) order by o.paid_at desc),'[]'::jsonb)
      from skylon_promos.orders o join skylon_promos.stock s on s.id=o.stock_id
      where o.owner=viewer and o.paid_at is not null));
end
$$;

create function public.skylon_promo_has_unread() returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select from skylon_promos.orders where owner=auth.uid() and paid_at is not null
    and stock_id is not null and read_at is null)
$$;

create function public.skylon_admin_promo_stock(p_action text default 'summary', p_codes text[] default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare affected integer:=0;
begin
  if not skylon_promos.allowed(auth.uid()) or public.is_admin() is distinct from true
    then raise exception 'promo_forbidden' using errcode='42501'; end if;
  if p_action in ('import','disable') then
    if coalesce(cardinality(p_codes),0) not between 1 and 500 or exists (
      select from unnest(p_codes) c(code) where code is null or upper(btrim(code)) !~ '^[A-Z0-9]{6,32}$'
    ) then raise exception 'promo_codes_invalid' using errcode='22023'; end if;
    perform pg_advisory_xact_lock(hashtextextended('skylon-promos',0));
    if p_action='import' then
      insert into skylon_promos.stock(code)
      select upper(btrim(code)) from unnest(p_codes) c(code) on conflict (code) do nothing;
      get diagnostics affected=row_count;
    else
      update skylon_promos.stock s set active=false where s.active and s.code=any(
        select upper(btrim(code)) from unnest(p_codes) c(code)
      ) and not exists(select from skylon_promos.orders o where o.stock_id=s.id
        and (o.paid_at is not null or o.checkout_at>now()-interval '30 minutes'));
      get diagnostics affected=row_count;
    end if;
  elsif p_action is distinct from 'summary' then
    raise exception 'promo_action_invalid' using errcode='22023';
  end if;
  return jsonb_build_object('affected',affected,'remaining',skylon_promos.available(),
    'issued',(select count(*) from skylon_promos.orders where stock_id is not null and paid_at is not null),
    'reserved',(select count(*) from skylon_promos.orders where stock_id is not null and paid_at is null
      and checkout_at>now()-interval '30 minutes'));
end
$$;

revoke all on function public.skylon_promo_store(uuid,boolean),
  public.skylon_promo_purchase(text,uuid,bigint,integer,text,text),
  public.skylon_promo_inbox(uuid[]), public.skylon_promo_has_unread(),
  public.skylon_admin_promo_stock(text,text[]) from public,anon,authenticated;
grant execute on function public.skylon_promo_store(uuid,boolean),
  public.skylon_promo_purchase(text,uuid,bigint,integer,text,text) to service_role;
grant execute on function public.skylon_promo_inbox(uuid[]),public.skylon_promo_has_unread(),
  public.skylon_admin_promo_stock(text,text[]) to authenticated;
notify pgrst,'reload schema';

commit;
