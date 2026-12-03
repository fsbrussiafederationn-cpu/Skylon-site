begin;

-- Keep the draw at 100,000 slots. Move the released weight to Common.
lock table skylon_web_cases.gift_box_tiers in share row exclusive mode;
do $$
declare nameless_weight integer;
begin
  select weight into strict nameless_weight from skylon_web_cases.gift_box_tiers where rarity='nameless';
  if (select sum(weight) from skylon_web_cases.gift_box_tiers)<>100000 then
    raise exception 'Unexpected Gift Box rarity total';
  end if;
  update skylon_web_cases.gift_box_tiers
    set weight=weight+nameless_weight-200 where rarity='common';
  if not found then raise exception 'Gift Box Common rarity is missing'; end if;
  update skylon_web_cases.gift_box_tiers set weight=200 where rarity='nameless';
end
$$;

create table if not exists skylon_ruler.gold_exchanges (
  owner uuid not null references public.profiles(id) on delete cascade,
  operation uuid not null,
  created_at timestamptz not null default now(),
  gold_spent integer not null check (gold_spent>0),
  rc_received integer not null check (rc_received>0),
  primary key (owner,operation)
);
alter table skylon_ruler.gold_exchanges enable row level security;
revoke all on skylon_ruler.gold_exchanges from public,anon,authenticated;

create or replace function public.skylon_ruler_exchange_gold(p_operation uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  viewer uuid:=auth.uid();
  price constant integer:=1000;
  credit_amount constant integer:=500;
  received integer;
  rc_balance bigint;
begin
  perform public.skylon_require_mfa();
  if p_operation is null then raise exception 'ruler_invalid' using errcode='22023'; end if;

  -- Serialize with other wallet operations before touching the RC balance.
  perform 1 from public.profiles p where p.id=viewer
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))
    for no key update;
  if not found then raise exception 'ruler_forbidden' using errcode='42501'; end if;

  select rc_received into received from skylon_ruler.gold_exchanges
    where owner=viewer and operation=p_operation;
  if not found then
    if public.get_maintenance() is distinct from false then
      raise exception 'ruler_closed' using errcode='55000';
    end if;
    update public.profiles set gold=gold-price
      where id=viewer and gold>=price and gold::text not in ('NaN','Infinity','-Infinity');
    if not found then raise exception 'ruler_gold_balance' using errcode='22023'; end if;

    insert into skylon_ruler.players as wallet(owner,balance) values(viewer,credit_amount)
      on conflict(owner) do update set balance=wallet.balance+excluded.balance;
    insert into skylon_ruler.gold_exchanges(owner,operation,gold_spent,rc_received)
      values(viewer,p_operation,price,credit_amount);
    received:=credit_amount;
  end if;
  select balance into strict rc_balance from skylon_ruler.players where owner=viewer;
  return jsonb_build_object('credited',received,'balance',rc_balance);
end
$$;
revoke all on function public.skylon_ruler_exchange_gold(uuid) from public,anon,authenticated;
grant execute on function public.skylon_ruler_exchange_gold(uuid) to authenticated;

-- Advertise the exchange only once the database supports it.
create or replace function public.skylon_ruler_state(p_visit boolean default false) returns jsonb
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
    'gold_pack',jsonb_build_object('gold',1000,'rc',500),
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

notify pgrst, 'reload schema';
commit;
