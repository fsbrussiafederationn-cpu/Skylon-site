begin;

create schema skylon_ruler;
revoke all on schema skylon_ruler from public, anon, authenticated;

create table skylon_ruler.season (
  code text primary key check(code='winter-orbit'),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null default now()+interval '45 days',
  check(ends_at>starts_at)
);
insert into skylon_ruler.season(code) values ('winter-orbit');

create table skylon_ruler.players (
  owner uuid primary key references public.profiles(id) on delete cascade,
  balance bigint not null default 0 check(balance>=0),
  pass_plus boolean not null default false,
  pass_xp integer not null default 0 check(pass_xp>=0)
);
create table skylon_ruler.tasks (
  owner uuid not null references skylon_ruler.players(owner) on delete cascade,
  task text not null check(task in ('visit','daily','friend')),
  day date not null,
  primary key(owner,task,day)
);

create table skylon_ruler.tiers (
  rarity text primary key,
  weight integer not null check(weight between 1 and 10000)
);
insert into skylon_ruler.tiers values ('rare',6500),('epic',2500),('legendary',800),('arcane',200);
create table skylon_ruler.items (
  code text primary key,
  rarity text not null references skylon_ruler.tiers
);
insert into skylon_ruler.items values
  ('m110-flow','epic'),('p350-blizzard','legendary'),('mp7-blizzard','arcane'),
  ('awm-polar-night','rare'),('m16-iron-will','legendary'),('mp5-northern-fury','rare'),
  ('p90-iron-will','epic'),('akr12-flow','rare'),('m9-frozen','arcane'),('charm-year-of-ox','arcane');

create table skylon_ruler.rounds (
  owner uuid not null references skylon_ruler.players(owner) on delete cascade,
  operation uuid not null,
  spins integer not null check(spins in (1,10)),
  created_at timestamptz not null default now(),
  primary key(owner,operation)
);
create table skylon_ruler.drops (
  owner uuid not null,
  operation uuid not null,
  position integer not null check(position between 1 and 10),
  item text not null references skylon_ruler.items(code),
  primary key(owner,operation,position),
  foreign key(owner,operation) references skylon_ruler.rounds on delete cascade
);

create table skylon_ruler.packs (
  rc integer primary key check(rc>=0),
  stars integer not null check(stars>0)
);
-- rc=0 is the one-time Battle Pass+ entitlement.
insert into skylon_ruler.packs values (0,99),(500,99),(1000,198),(2500,495),(5000,990);
create table skylon_ruler.orders (
  id uuid primary key default gen_random_uuid(),
  owner uuid references public.profiles(id) on delete set null,
  rc integer not null references skylon_ruler.packs,
  stars integer not null check(stars>0),
  expires_at timestamptz not null default now()+interval '45 minutes',
  created_at timestamptz not null default now(),
  payer bigint,
  checkout_id text unique,
  charge_id text unique,
  state text not null default 'pending' check(state in ('pending','paid','refund_pending','refunded')),
  notified_at timestamptz,
  check((charge_id is null)=(state='pending'))
);
create index ruler_order_owner on skylon_ruler.orders(owner,rc,created_at desc);

insert into skylon_achievements.catalog(id,title,description,image,rarity,condition_kind,target)
values
 ('winter_orbit_bronze','Зимняя орбита · Бронза','Бесплатная медаль за 2-й уровень сезона.','/web/achievements/winter-orbit-bronze.webp','common','manual',1),
 ('winter_orbit_silver','Зимняя орбита · Серебро','Бесплатная медаль за 5-й уровень сезона.','/web/achievements/winter-orbit-silver.webp','uncommon','manual',1),
 ('winter_orbit_silver_elite','Зимняя орбита · Элитное серебро','Медаль Battle Pass+ за 3-й уровень сезона.','/web/achievements/winter-orbit-silver-elite.webp','epic','manual',1),
 ('winter_orbit_gold','Зимняя орбита · Золото','Медаль Battle Pass+ за 4-й уровень сезона.','/web/achievements/winter-orbit-gold.webp','legendary','manual',1),
 ('winter_orbit_gold_elite','Зимняя орбита · Элитное золото','Медаль Battle Pass+ за 6-й уровень сезона.','/web/achievements/winter-orbit-gold-elite.webp','mythic','manual',1),
 ('winter_orbit_diamond','Зимняя орбита · Бриллиант','Медаль Battle Pass+ за 8-й уровень сезона.','/web/achievements/winter-orbit-diamond.webp','immortal','manual',1);

create table skylon_ruler.rewards (
  level integer not null check(level between 2 and 8),
  plus boolean not null,
  achievement text not null unique references skylon_achievements.catalog(id),
  primary key(level,plus)
);
insert into skylon_ruler.rewards values
 (2,false,'winter_orbit_bronze'),(3,true,'winter_orbit_silver_elite'),(4,true,'winter_orbit_gold'),
 (5,false,'winter_orbit_silver'),(6,true,'winter_orbit_gold_elite'),(8,true,'winter_orbit_diamond');

do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname='skylon_ruler' loop
    execute format('alter table skylon_ruler.%I enable row level security',t);
  end loop;
end
$$;
revoke all on all tables in schema skylon_ruler from public,anon,authenticated;

create function skylon_ruler.active() returns boolean
language sql stable set search_path='' as $$
  select exists(select from skylon_ruler.season where now()>=starts_at and now()<ends_at)
$$;

create function skylon_ruler.award(p_owner uuid) returns void
language sql set search_path='' as $$
  insert into skylon_achievements.unlocks(user_id,achievement_id,reward_xp,reputation,source)
  select p_owner,r.achievement,0,skylon_achievements.reputation_for(c.rarity),'automatic'
  from skylon_ruler.rewards r join skylon_achievements.catalog c on c.id=r.achievement
  join skylon_ruler.players p on p.owner=p_owner
  where c.active and r.level<=1+p.pass_xp/100 and (not r.plus or p.pass_plus)
  on conflict do nothing
$$;

create function public.skylon_ruler_state(p_visit boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  viewer uuid:=auth.uid();
  today date:=(now() at time zone 'Europe/Moscow')::date;
  bonus timestamptz;
  start_date timestamptz;
  friend_done boolean;
  earned integer;
begin
  perform public.skylon_require_mfa();
  select p.last_bonus into bonus from public.profiles p where p.id=viewer
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()));
  if not found then raise exception 'ruler_forbidden' using errcode='42501'; end if;
  select starts_at into strict start_date from skylon_ruler.season;

  if p_visit and skylon_ruler.active() then
    insert into skylon_ruler.players(owner) values(viewer) on conflict do nothing;
    friend_done := skylon_achievements.friend_count(viewer)>0;
    with new_tasks as (
      insert into skylon_ruler.tasks(owner,task,day)
      select viewer,t.task,t.day from (values
        ('visit',today,true),
        ('daily',today,bonus>=start_date and (bonus at time zone 'Europe/Moscow')::date=today),
        ('friend','-infinity'::date,friend_done)
      ) t(task,day,complete) where t.complete
      on conflict do nothing returning task
    ) select coalesce(sum(case when task='friend' then 100 else 25 end),0) into earned from new_tasks;
    if earned>0 then
      update skylon_ruler.players set pass_xp=pass_xp+earned where owner=viewer;
      perform skylon_ruler.award(viewer);
    end if;
  end if;

  return jsonb_build_object(
    'balance',coalesce((select balance from skylon_ruler.players where owner=viewer),0),
    'xp',coalesce((select pass_xp from skylon_ruler.players where owner=viewer),0),
    'plus',coalesce((select pass_plus from skylon_ruler.players where owner=viewer),false),
    'season', (select to_jsonb(s) from skylon_ruler.season s),
    'season_open',skylon_ruler.active(),
    'spin_price',500,
    'enabled',public.get_maintenance() is false,
    'tasks',coalesce((select jsonb_agg(t.task) from skylon_ruler.tasks t where owner=viewer and day in(today,'-infinity'::date)),'[]'::jsonb),
    'rewards',(select jsonb_agg(to_jsonb(r)||jsonb_build_object('earned',u.achievement_id is not null) order by r.level)
      from skylon_ruler.rewards r left join skylon_achievements.unlocks u on u.user_id=viewer and u.achievement_id=r.achievement),
    'tiers',(select jsonb_object_agg(t.rarity,t.weight) from skylon_ruler.tiers t),
    'items',(select jsonb_object_agg(i.code,i.rarity) from skylon_ruler.items i),
    'inventory',(select coalesce(jsonb_object_agg(i.item,i.quantity),'{}'::jsonb)
      from (select d.item,count(*) quantity from skylon_ruler.drops d where d.owner=viewer group by d.item) i),
    'orders',(select coalesce(jsonb_object_agg(o.id,o.state),'{}'::jsonb) from (
      select id,state from skylon_ruler.orders where owner=viewer order by created_at desc limit 20
    ) o),
    'packs',(select jsonb_agg(to_jsonb(p) order by p.rc) from skylon_ruler.packs p)
  );
end
$$;

-- Draw in two independent steps. Rejection sampling gives every slot exactly the same probability.
create function skylon_ruler.uniform(p_size integer) returns integer
language plpgsql volatile set search_path=pg_catalog,extensions as $$
declare entropy bigint;
begin
  loop
    entropy:=('x'||encode(gen_random_bytes(4),'hex'))::bit(32)::bigint;
    exit when entropy<4294967296-(4294967296%p_size);
  end loop;
  return (entropy%p_size)::integer;
end
$$;

create function public.skylon_ruler_spin(p_operation uuid,p_count integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  viewer uuid:=auth.uid();
  previous integer;
  draw integer;
  rarity_code text;
  candidates text[];
  outcomes jsonb;
begin
  perform public.skylon_require_mfa();
  if viewer is null or not exists(select from public.profiles p where p.id=viewer
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())) for no key update)
  then raise exception 'ruler_forbidden' using errcode='42501'; end if;
  if p_operation is null or p_count is null or p_count not in (1,10) then
    raise exception 'ruler_invalid' using errcode='22023';
  end if;
  select spins into previous from skylon_ruler.rounds where owner=viewer and operation=p_operation;
  if found then
    if previous<>p_count then raise exception 'ruler_invalid' using errcode='22023'; end if;
  else
    if public.get_maintenance() is distinct from false then raise exception 'ruler_closed' using errcode='55000'; end if;
    lock table skylon_ruler.tiers,skylon_ruler.items in share mode;
    if (select coalesce(sum(weight),0) from skylon_ruler.tiers)<>10000
      or exists(select from skylon_ruler.tiers t where not exists(select from skylon_ruler.items i where i.rarity=t.rarity))
    then raise exception 'ruler_catalog' using errcode='55000'; end if;
    update skylon_ruler.players set balance=balance-500*p_count where owner=viewer and balance>=500*p_count;
    if not found then raise exception 'ruler_balance' using errcode='22023'; end if;
    insert into skylon_ruler.rounds(owner,operation,spins) values(viewer,p_operation,p_count);
    for i in 1..p_count loop
      draw:=skylon_ruler.uniform(10000);
      select stops.rarity into strict rarity_code
      from (select rarity,sum(weight) over(order by rarity) as ceiling from skylon_ruler.tiers) stops
      where stops.ceiling>draw order by stops.ceiling limit 1;
      select array_agg(code order by code) into candidates from skylon_ruler.items where rarity=rarity_code;
      insert into skylon_ruler.drops(owner,operation,position,item)
        values(viewer,p_operation,i,candidates[1+skylon_ruler.uniform(cardinality(candidates))]);
    end loop;
  end if;
  select jsonb_agg(item order by position) into outcomes from skylon_ruler.drops where owner=viewer and operation=p_operation;
  return jsonb_build_object('items',outcomes,'balance',(select p.balance from skylon_ruler.players p where p.owner=viewer));
end
$$;

create function public.skylon_ruler_create(p_user uuid,p_rc integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  price integer;
  purchase skylon_ruler.orders;
begin
  if public.get_maintenance() is distinct from false then return jsonb_build_object('state','closed'); end if;
  if not exists(select from public.profiles p where p.id=p_user
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))) then
    return jsonb_build_object('state','profile');
  end if;
  select stars into price from skylon_ruler.packs where rc=p_rc;
  if not found then return jsonb_build_object('state','pack'); end if;
  if p_rc=0 and not skylon_ruler.active() then return jsonb_build_object('state','closed'); end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-ruler-order:'||p_user::text,0));
  if p_rc=0 and exists(select from skylon_ruler.players where owner=p_user and pass_plus) then
    return jsonb_build_object('state','owned');
  end if;
  select * into purchase from skylon_ruler.orders
    where owner=p_user and rc=p_rc and stars=price and state='pending' and expires_at>now() and checkout_id is null
    order by created_at desc limit 1;
  if not found then
    if p_rc=0 and exists(select from skylon_ruler.orders where owner=p_user and rc=0
      and state='pending' and expires_at>now() and checkout_id is not null) then
      return jsonb_build_object('state','pending');
    end if;
    if (select count(*) from skylon_ruler.orders where owner=p_user and state='pending' and expires_at>now())>=12 then
      return jsonb_build_object('state','limit');
    end if;
    insert into skylon_ruler.orders(owner,rc,stars) values(p_user,p_rc,price) returning * into purchase;
  end if;
  return jsonb_build_object('state','ready','id',purchase.id,'rc',purchase.rc,'stars',purchase.stars);
end
$$;

create function public.skylon_ruler_purchase(
  p_action text,p_order uuid,p_payer bigint,p_stars integer default null,p_currency text default null,p_receipt text default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare purchase skylon_ruler.orders;
begin
  if p_payer is null or p_payer<=0 then return jsonb_build_object('state','invalid'); end if;
  select * into purchase from skylon_ruler.orders where id=p_order for update;
  if not found or (purchase.payer is not null and purchase.payer<>p_payer) then return jsonb_build_object('state','invalid'); end if;

  if p_action='bind' then
    if purchase.state<>'pending' then return jsonb_build_object('state',purchase.state); end if;
    if purchase.owner is null or purchase.expires_at<=now() or purchase.checkout_id is not null then
      return jsonb_build_object('state','expired');
    end if;
    update skylon_ruler.orders set payer=p_payer where id=p_order and payer is null;
    return jsonb_build_object('state','ready','rc',purchase.rc,'stars',purchase.stars);
  end if;
  if purchase.payer is distinct from p_payer or p_receipt is null or length(p_receipt) not between 1 and 512 then
    return jsonb_build_object('state','invalid');
  end if;
  if p_action='notified' then
    update skylon_ruler.orders set notified_at=now() where id=p_order and charge_id=p_receipt and notified_at is null;
    return jsonb_build_object('state','ok');
  end if;
  if p_action='refunded' then
    update skylon_ruler.orders set state='refunded' where id=p_order and state='refund_pending' and charge_id=p_receipt;
    return jsonb_build_object('state','ok');
  end if;
  if p_currency is distinct from 'XTR' or p_stars is distinct from purchase.stars then return jsonb_build_object('state','invalid'); end if;

  if p_action='checkout' then
    if purchase.expires_at<=now() or purchase.state<>'pending'
      or (purchase.checkout_id is not null and purchase.checkout_id<>p_receipt)
      or public.get_maintenance() is distinct from false
      or not exists(select from public.profiles p where p.id=purchase.owner
        and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())))
      or (purchase.rc=0 and (not skylon_ruler.active() or exists(
        select from skylon_ruler.players where owner=purchase.owner and pass_plus)))
    then return jsonb_build_object('state','invalid'); end if;
    begin
      update skylon_ruler.orders set checkout_id=p_receipt where id=p_order and checkout_id is null;
    exception when unique_violation then return jsonb_build_object('state','invalid');
    end;
    return jsonb_build_object('state','ok');
  end if;

  if p_action is distinct from 'credit' or purchase.checkout_id is null then return jsonb_build_object('state','invalid'); end if;
  if purchase.state<>'pending' then
    if purchase.charge_id<>p_receipt then return jsonb_build_object('state','invalid'); end if;
  else
    -- Keep charge registration, wallet update and pass awards in the same transaction.
    begin
      update skylon_ruler.orders set charge_id=p_receipt,state='paid' where id=p_order returning * into purchase;
    exception when unique_violation then return jsonb_build_object('state','invalid');
    end;
    perform 1 from public.profiles where id=purchase.owner for no key update;
    if not found or (purchase.rc=0 and exists(select from skylon_ruler.players where owner=purchase.owner and pass_plus)) then
      update skylon_ruler.orders set state='refund_pending' where id=p_order returning * into purchase;
    else
      insert into skylon_ruler.players(owner,balance,pass_plus) values(purchase.owner,purchase.rc,purchase.rc=0)
      on conflict(owner) do update set balance=players.balance+excluded.balance,pass_plus=players.pass_plus or excluded.pass_plus;
      if purchase.rc=0 then perform skylon_ruler.award(purchase.owner); end if;
    end if;
  end if;
  return jsonb_build_object('state',purchase.state,'rc',purchase.rc,'stars',purchase.stars,'notify',purchase.notified_at is null);
end
$$;

revoke all on function public.skylon_ruler_state(boolean),public.skylon_ruler_spin(uuid,integer),
  public.skylon_ruler_create(uuid,integer),public.skylon_ruler_purchase(text,uuid,bigint,integer,text,text) from public,anon,authenticated;
grant execute on function public.skylon_ruler_state(boolean),public.skylon_ruler_spin(uuid,integer) to authenticated;
grant execute on function public.skylon_ruler_create(uuid,integer),public.skylon_ruler_purchase(text,uuid,bigint,integer,text,text) to service_role;
notify pgrst, 'reload schema';
commit;
