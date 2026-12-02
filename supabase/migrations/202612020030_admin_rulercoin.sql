begin;

create table skylon_ruler.admin_credits (
  operation uuid primary key,
  admin_id uuid not null,
  player_id uuid not null,
  amount integer not null check (amount>0),
  reason text not null check (char_length(btrim(reason)) between 3 and 300),
  order_id uuid unique references skylon_ruler.orders(id),
  balance_after bigint not null check (balance_after>=0)
);
alter table skylon_ruler.admin_credits enable row level security;
revoke all on skylon_ruler.admin_credits from public, anon, authenticated;

create function public.skylon_admin_credit_rulercoin(
  p_user uuid,p_amount integer,p_reason text,p_operation uuid,p_order uuid default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  actor uuid := auth.uid();
  note text := btrim(p_reason);
  previous skylon_ruler.admin_credits;
  purchase skylon_ruler.orders;
  target_name text;
  new_balance bigint;
begin
  perform public.skylon_require_mfa();
  if actor is null or public.is_admin() is distinct from true then
    raise exception 'ruler_credit_forbidden' using errcode='42501';
  end if;
  if p_user is null or p_operation is null or p_amount is null or p_amount<1
    or note is null or char_length(note) not between 3 and 300 then
    raise exception 'ruler_credit_invalid' using errcode='22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('skylon-admin-ruler-credit:'||p_operation,0));
  select * into previous from skylon_ruler.admin_credits where operation=p_operation;
  if found then
    if previous.admin_id<>actor or previous.player_id<>p_user or previous.amount<>p_amount
      or previous.reason<>note or previous.order_id is distinct from p_order then
      raise exception 'ruler_credit_conflict' using errcode='22023';
    end if;
    return jsonb_build_object('amount',previous.amount,'balance',previous.balance_after);
  end if;

  if p_order is not null then
    -- Acquire the order before the profile, in the same order as the Telegram webhook.
    select * into purchase from skylon_ruler.orders where id=p_order for update;
    if not found or purchase.owner is distinct from p_user or purchase.rc<>p_amount then
      raise exception 'ruler_credit_order' using errcode='22023';
    end if;
    if purchase.state<>'pending' or exists(select from skylon_ruler.admin_credits where order_id=p_order) then
      raise exception 'ruler_credit_handled' using errcode='22023';
    end if;
  end if;

  select nickname into target_name from public.profiles where id=p_user for no key update;
  if not found then raise exception 'ruler_credit_profile' using errcode='22023'; end if;

  insert into skylon_ruler.players as wallet(owner,balance) values(p_user,p_amount)
    on conflict(owner) do update set balance=wallet.balance+excluded.balance
    returning balance into new_balance;
  insert into skylon_ruler.admin_credits(operation,admin_id,player_id,amount,reason,order_id,balance_after)
    values(p_operation,actor,p_user,p_amount,note,p_order,new_balance);
  if p_order is not null then
    -- Close a manually fulfilled invoice to new checkouts. A confirmed payment can still be recorded.
    update skylon_ruler.orders set expires_at=least(expires_at,now()) where id=p_order;
  end if;
  insert into public.admin_logs(admin_id,admin_nickname,target_user_id,target_nickname,action_type,details)
    values(actor,coalesce((select nickname from public.profiles where id=actor),'Admin'),
      p_user,coalesce(target_name,'Без ника'),'rc_credit',
      format('+%s RC · %s%s',p_amount,note,case when p_order is null then '' else ' · Заказ '||p_order end));
  return jsonb_build_object('amount',p_amount,'balance',new_balance);
end
$$;
revoke all on function public.skylon_admin_credit_rulercoin(uuid,integer,text,uuid,uuid) from public,anon,authenticated;
grant execute on function public.skylon_admin_credit_rulercoin(uuid,integer,text,uuid,uuid) to authenticated;

-- A delayed Telegram confirmation records its receipt without crediting a fulfilled order twice.
create or replace function public.skylon_ruler_purchase(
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
    elsif not exists(select from skylon_ruler.admin_credits where order_id=p_order) then
      insert into skylon_ruler.players(owner,balance,pass_plus) values(purchase.owner,purchase.rc,purchase.rc=0)
      on conflict(owner) do update set balance=players.balance+excluded.balance,pass_plus=players.pass_plus or excluded.pass_plus;
      if purchase.rc=0 then perform skylon_ruler.award(purchase.owner); end if;
    end if;
  end if;
  return jsonb_build_object('state',purchase.state,'rc',purchase.rc,'stars',purchase.stars,'notify',purchase.notified_at is null);
end
$$;

notify pgrst, 'reload schema';
commit;
