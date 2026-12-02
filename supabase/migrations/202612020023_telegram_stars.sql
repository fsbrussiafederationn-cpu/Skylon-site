begin;

create schema skylon_stars;
revoke all on schema skylon_stars from public, anon, authenticated;

create table skylon_stars.packs (
  sc integer primary key check (sc>0),
  stars integer not null check (stars>0)
);
insert into skylon_stars.packs(sc,stars) values (100,99),(500,480),(1000,890);

create table skylon_stars.orders (
  id uuid primary key default gen_random_uuid(),
  owner uuid references auth.users(id) on delete set null,
  sc integer not null check (sc>0),
  stars integer not null check (stars>0),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now()+interval '45 minutes'),
  payer bigint,
  checkout_id text unique,
  charge_id text unique,
  paid_at timestamptz,
  notified_at timestamptz,
  check ((charge_id is null)=(paid_at is null))
);
create index skylon_stars_by_owner on skylon_stars.orders(owner,created_at desc);
alter table skylon_stars.packs enable row level security;
alter table skylon_stars.orders enable row level security;
revoke all on skylon_stars.packs,skylon_stars.orders from public, anon, authenticated;

create function public.skylon_stars_catalog()
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_agg(jsonb_build_object('sc',sc,'stars',stars) order by sc) from skylon_stars.packs
$$;

create function public.skylon_stars_create(p_user uuid,p_sc integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  price integer;
  purchase skylon_stars.orders;
begin
  if not exists(
    select 1 from public.profiles p where p.id=p_user and
      not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))
  ) then return jsonb_build_object('state','profile'); end if;

  select stars into price from skylon_stars.packs where sc=p_sc;
  if not found then return jsonb_build_object('state','pack'); end if;

  perform pg_advisory_xact_lock(hashtextextended('skylon-stars:'||p_user::text,0));
  select * into purchase from skylon_stars.orders
  where owner=p_user and sc=p_sc and stars=price and payer is null and expires_at>now()
  order by created_at desc limit 1;

  if not found then
    if (select count(*) from skylon_stars.orders where owner=p_user and expires_at>now() and paid_at is null)>=12
      then return jsonb_build_object('state','limit'); end if;
    insert into skylon_stars.orders(owner,sc,stars) values(p_user,p_sc,price) returning * into purchase;
  end if;
  return jsonb_build_object('state','ready','id',purchase.id,'sc',purchase.sc,'stars',purchase.stars);
end
$$;

create function public.skylon_stars_history(p_user uuid)
returns jsonb language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',id,'sc',sc,'stars',stars,'created_at',created_at,'paid_at',paid_at,
    'state',case when paid_at is not null then 'paid' when expires_at<=now() then 'expired'
      when checkout_id is not null then 'checkout' else 'pending' end
  ) order by created_at desc),'[]'::jsonb)
  from (select * from skylon_stars.orders where owner=p_user order by created_at desc limit 20) as recent
$$;

create function public.skylon_stars_purchase(
  p_action text,p_order uuid,p_payer bigint,p_stars integer default null,p_currency text default null,p_receipt text default null
)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  purchase skylon_stars.orders;
begin
  if p_payer is null or p_payer<=0 then return jsonb_build_object('state','invalid'); end if;
  select * into purchase from skylon_stars.orders where id=p_order for update;
  if not found or purchase.owner is null then return jsonb_build_object('state','invalid'); end if;

  if p_action='bind' then
    if purchase.payer is not null and purchase.payer<>p_payer then return jsonb_build_object('state','invalid'); end if;
    if purchase.paid_at is not null then return jsonb_build_object('state','paid'); end if;
    if purchase.expires_at<=now() or purchase.checkout_id is not null then return jsonb_build_object('state','expired'); end if;
    update skylon_stars.orders set payer=p_payer where id=p_order and payer is null;
    return jsonb_build_object('state','ready','sc',purchase.sc,'stars',purchase.stars);
  end if;

  if purchase.payer is distinct from p_payer or p_receipt is null or length(p_receipt) not between 1 and 512 then
    return jsonb_build_object('state','invalid');
  end if;
  if p_action='notified' then
    update skylon_stars.orders set notified_at=now()
    where id=p_order and charge_id=p_receipt and notified_at is null;
    return jsonb_build_object('state','ok');
  end if;

  if p_currency is distinct from 'XTR' or p_stars is distinct from purchase.stars then
    return jsonb_build_object('state','invalid');
  end if;

  if p_action='checkout' then
    if purchase.paid_at is not null or purchase.expires_at<=now()
      or (purchase.checkout_id is not null and purchase.checkout_id<>p_receipt)
      or not exists(select 1 from public.profiles p where p.id=purchase.owner and
        not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())))
      then return jsonb_build_object('state','invalid'); end if;
    begin
      update skylon_stars.orders set checkout_id=p_receipt where id=p_order and checkout_id is null;
    exception when unique_violation then
      return jsonb_build_object('state','invalid');
    end;
    return jsonb_build_object('state','ok');
  end if;

  if p_action is distinct from 'credit' or purchase.checkout_id is null then
    return jsonb_build_object('state','invalid');
  end if;

  if purchase.paid_at is not null then
    if purchase.charge_id<>p_receipt then return jsonb_build_object('state','invalid'); end if;
    return jsonb_build_object('state','paid','sc',purchase.sc,'notify',purchase.notified_at is null);
  end if;

  begin
    update skylon_stars.orders set charge_id=p_receipt,paid_at=now() where id=p_order;
  exception when unique_violation then
    return jsonb_build_object('state','invalid');
  end;
  update public.profiles set skycoin=coalesce(skycoin,0)+purchase.sc where id=purchase.owner;
  if not found then raise exception 'stars_profile_missing'; end if;
  return jsonb_build_object('state','paid','sc',purchase.sc,'notify',true);
end
$$;

revoke all on function public.skylon_stars_catalog(),public.skylon_stars_create(uuid,integer),
  public.skylon_stars_history(uuid),public.skylon_stars_purchase(text,uuid,bigint,integer,text,text)
  from public, anon, authenticated;
grant execute on function public.skylon_stars_catalog(),public.skylon_stars_create(uuid,integer),
  public.skylon_stars_history(uuid),public.skylon_stars_purchase(text,uuid,bigint,integer,text,text)
  to service_role;
notify pgrst, 'reload schema';
commit;
