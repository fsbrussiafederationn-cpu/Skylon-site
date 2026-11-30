begin;
create schema skylon_competition;
revoke all on schema skylon_competition from public, anon, authenticated, service_role;
create table skylon_competition.tiers (
  tier integer primary key check (tier between 1 and 5),
  medal text not null,
  skin text not null,
  amount_kopecks integer not null check (amount_kopecks > 0),
  medal_image text,
  skin_image text
);
insert into skylon_competition.tiers(tier,medal,skin,amount_kopecks) values
  (1,'Bronze','Five-Seven Competitive',5000),
  (2,'Silver','TEC-9 Restored',10000),
  (3,'Gold','AKR Storm',50000),
  (4,'Elite Gold','M4 Storm',89900),
  (5,'Diamond','Butterfly Storm',199900);

create table skylon_competition.orders (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id),
  tier integer not null references skylon_competition.tiers(tier),
  amount_kopecks integer not null check (amount_kopecks > 0),
  payment_reference text unique,
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  unique (owner_id,tier),
  check ((paid_at is null) = (payment_reference is null))
);
create table skylon_competition.inventory (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id),
  category text not null check (category in ('medals','skins','fragments','gifts','frames')),
  title text not null,
  image_url text,
  rarity text not null,
  obtained_at timestamptz not null default now(),
  source text not null,
  reference text not null,
  unique (owner_id, category, source, reference)
);
alter table skylon_competition.tiers enable row level security;
alter table skylon_competition.orders enable row level security;
alter table skylon_competition.inventory enable row level security;
revoke all on all tables in schema skylon_competition from public, anon, authenticated, service_role;

create function public.competition_collection() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'Access denied' using errcode = '42501'; end if;
  return (select jsonb_agg(to_jsonb(t) || jsonb_build_object(
    'owned', exists(select 1 from skylon_competition.orders o
      where o.owner_id=viewer and o.tier=t.tier and o.paid_at is not null),
    'unlocked', (select count(*) from skylon_competition.orders o
      where o.owner_id=viewer and o.tier<t.tier and o.paid_at is not null) = t.tier-1
  ) order by t.tier) from skylon_competition.tiers t);
end
$$;

create function public.competition_inventory() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'Access denied' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(to_jsonb(i) - 'owner_id' - 'reference' order by i.obtained_at desc, i.id)
    from skylon_competition.inventory i where i.owner_id=viewer), '[]'::jsonb);
end
$$;

-- A trusted checkout adapter supplies an authenticated user ID. Clients have no EXECUTE privilege.
create function public.competition_create_order(buyer uuid, requested_tier integer) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare product skylon_competition.tiers; ticket skylon_competition.orders;
begin
  if buyer is null then raise exception 'Buyer required' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-competition:' || buyer,0));
  select * into strict product from skylon_competition.tiers where tier=requested_tier;
  if (select count(*) from skylon_competition.orders where owner_id=buyer and tier<requested_tier and paid_at is not null)
    <> requested_tier-1 then
    raise exception 'Previous levels must be paid first' using errcode = '22023';
  end if;
  insert into skylon_competition.orders(owner_id,tier,amount_kopecks)
    values (buyer,requested_tier,product.amount_kopecks) on conflict (owner_id,tier) do nothing;
  select * into strict ticket from skylon_competition.orders where owner_id=buyer and tier=requested_tier;
  if ticket.paid_at is not null then raise exception 'Level already purchased' using errcode = '22023'; end if;
  return jsonb_build_object('id',ticket.id,'amount_kopecks',ticket.amount_kopecks,'currency','RUB');
end
$$;

-- Called by the payment adapter after verifying a provider event, never from a browser success URL.
create function public.competition_confirm_payment(order_id uuid, provider_reference text, paid_amount integer,
    paid_currency text) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare ticket skylon_competition.orders; product skylon_competition.tiers;
begin
  if provider_reference is null or length(trim(provider_reference)) < 1 or length(provider_reference)>180
    or paid_currency is distinct from 'RUB' then raise exception 'Invalid payment' using errcode = '22023'; end if;
  select * into strict ticket from skylon_competition.orders where id=order_id;
  perform pg_advisory_xact_lock(hashtextextended('skylon-competition:' || ticket.owner_id,0));
  select * into strict ticket from skylon_competition.orders where id=order_id for update;
  if ticket.amount_kopecks is distinct from paid_amount then raise exception 'Amount mismatch' using errcode = '22023'; end if;
  if ticket.paid_at is not null then
    if ticket.payment_reference <> provider_reference then raise exception 'Order already paid' using errcode = '22023'; end if;
    return ticket.id;
  end if;
  if (select count(*) from skylon_competition.orders where owner_id=ticket.owner_id and tier<ticket.tier and paid_at is not null)
    <> ticket.tier-1 then raise exception 'Previous levels must be paid first' using errcode = '22023'; end if;
  select * into strict product from skylon_competition.tiers where tier=ticket.tier;
  update skylon_competition.orders set paid_at=now(), payment_reference=provider_reference where id=ticket.id;
  insert into skylon_competition.inventory(owner_id,category,title,image_url,rarity,source,reference)
    values (ticket.owner_id,'medals',product.medal,product.medal_image,lower(product.medal),'competition',ticket.id::text),
           (ticket.owner_id,'skins',product.skin,product.skin_image,lower(product.medal),'competition',ticket.id::text);
  return ticket.id;
end
$$;

create function public.competition_checkout_history() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'Access denied' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id',o.id,'tier',o.tier,'medal',t.medal,
    'amount_kopecks',o.amount_kopecks,'paid_at',o.paid_at) order by o.paid_at desc)
    from skylon_competition.orders o join skylon_competition.tiers t using(tier)
    where o.owner_id=viewer and o.paid_at is not null), '[]'::jsonb);
end
$$;

revoke all on function public.competition_collection(), public.competition_inventory(),
  public.competition_checkout_history(), public.competition_create_order(uuid,integer),
  public.competition_confirm_payment(uuid,text,integer,text) from public, anon, authenticated, service_role;
grant execute on function public.competition_collection(), public.competition_inventory(),
  public.competition_checkout_history() to authenticated;
grant execute on function public.competition_create_order(uuid,integer),
  public.competition_confirm_payment(uuid,text,integer,text) to service_role;
commit;
