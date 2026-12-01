begin;
create table public.skylon_gold_adjustments (
  operation_id uuid primary key,
  actor_id uuid not null,
  target_id uuid not null,
  delta bigint not null,
  balance_after bigint not null check (balance_after >= 0),
  created_at timestamptz not null default clock_timestamp()
);
alter table public.skylon_gold_adjustments enable row level security;
revoke all on public.skylon_gold_adjustments from public, anon, authenticated;
create function public.skylon_admin_adjust_gold(target uuid, amount bigint, operation uuid)
returns bigint language plpgsql security definer set search_path = '' as $$
declare result bigint; prior public.skylon_gold_adjustments;
begin
  if auth.uid() is null or not coalesce(public.is_admin(),false) then
    raise exception 'Access denied' using errcode='42501';
  end if;
  if target is null or operation is null or amount is null or amount = 0 or amount not between -1000000000 and 1000000000 then
    raise exception 'Invalid adjustment' using errcode='22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(operation::text,0));
  select * into prior from public.skylon_gold_adjustments where operation_id=operation;
  if found then
    if prior.actor_id <> auth.uid() or prior.target_id <> target or prior.delta <> amount then
      raise exception 'Operation conflict' using errcode='22023';
    end if;
    return prior.balance_after;
  end if;
  update public.profiles set gold=coalesce(gold,0)+amount
    where id=target and coalesce(gold,0)+amount >= 0 returning gold into result;
  if not found then raise exception 'Profile unavailable or insufficient balance' using errcode='22023'; end if;
  insert into public.skylon_gold_adjustments(operation_id,actor_id,target_id,delta,balance_after)
    values(operation,auth.uid(),target,amount,result);
  return result;
end;
$$;
revoke all on function public.skylon_admin_adjust_gold(uuid,bigint,uuid) from public,anon,authenticated;
grant execute on function public.skylon_admin_adjust_gold(uuid,bigint,uuid) to authenticated;
commit;
