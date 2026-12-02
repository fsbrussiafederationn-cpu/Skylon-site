begin;

create schema skylon_crystal_drop;
revoke all on schema skylon_crystal_drop from public, anon, authenticated;

create table skylon_crystal_drop.rounds (
  owner uuid not null references auth.users(id) on delete cascade,
  operation uuid not null,
  stake integer not null check (stake in (10, 20, 50, 100, 200)),
  drops jsonb not null check (jsonb_array_length(drops)=4),
  halves integer not null check (halves between 0 and 28),
  payout integer generated always as (stake*halves/2) stored,
  played_at timestamptz not null default clock_timestamp(),
  primary key (owner, operation)
);
create index crystal_drop_recent on skylon_crystal_drop.rounds(owner,played_at desc);
alter table skylon_crystal_drop.rounds enable row level security;
revoke all on skylon_crystal_drop.rounds from public, anon, authenticated;

create function skylon_crystal_drop.view_round(p_round skylon_crystal_drop.rounds) returns jsonb
language sql stable set search_path='' as $$
  select case when p_round.operation is not null then
    jsonb_build_object('operation',p_round.operation,'stake',p_round.stake,'drops',p_round.drops,
      'halves',p_round.halves,'payout',p_round.payout) end
$$;
revoke all on function skylon_crystal_drop.view_round(skylon_crystal_drop.rounds) from public, anon, authenticated;

create function public.skylon_crystal_drop_state() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare viewer uuid := auth.uid();
  wallet bigint;
  previous skylon_crystal_drop.rounds;
begin
  if viewer is null then raise exception 'drop_forbidden' using errcode='42501'; end if;
  select gold into wallet from public.profiles where id=viewer
    and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()));
  if not found or wallet is null then raise exception 'drop_forbidden' using errcode='42501'; end if;
  select * into previous from skylon_crystal_drop.rounds where owner=viewer order by played_at desc limit 1;
  return jsonb_build_object('enabled', public.get_maintenance() is false, 'balance', wallet::text,
    'round',skylon_crystal_drop.view_round(previous));
end
$$;

create function public.skylon_play_crystal_drop(p_stake integer,p_operation uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare viewer uuid := auth.uid();
  wallet bigint;
  previous skylon_crystal_drop.rounds;
  shaft integer;
  roll integer;
  kind text;
  halves integer := 0;
  drops jsonb := '[]'::jsonb;
begin
  if viewer is null then raise exception 'drop_forbidden' using errcode='42501'; end if;
  if p_operation is null or p_stake is null or p_stake not in (10,20,50,100,200)
    then raise exception 'drop_invalid' using errcode='22023'; end if;

  select gold into wallet from public.profiles where id=viewer
    and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now())) for update;
  if not found or wallet is null then raise exception 'drop_forbidden' using errcode='42501'; end if;
  select * into previous from skylon_crystal_drop.rounds where owner=viewer and operation=p_operation;
  if found then
    if previous.stake<>p_stake then raise exception 'drop_operation_used' using errcode='22023'; end if;
    return jsonb_build_object('balance',wallet::text,'round',skylon_crystal_drop.view_round(previous));
  end if;
  if public.get_maintenance() is distinct from false then raise exception 'drop_closed' using errcode='55000'; end if;
  if wallet<p_stake then raise exception 'drop_balance' using errcode='22023'; end if;
  if exists(select from skylon_crystal_drop.rounds
    where owner=viewer and played_at>clock_timestamp()-interval '1 second')
    then raise exception 'drop_wait' using errcode='22023'; end if;

  for i in 1..4 loop
    shaft := skylon_web_cases.draw_below(4);
    roll := skylon_web_cases.draw_below(100);
    case
      when roll<70 then kind:='void';
      when roll<93 then kind:='quartz'; halves:=halves+1;
      when roll<99 then kind:='amber'; halves:=halves+3;
      else kind:='nova'; halves:=halves+7;
    end case;
    drops := drops || jsonb_build_array(jsonb_build_object('shaft',shaft,'kind',kind));
  end loop;

  update public.profiles set gold=wallet-p_stake+p_stake*halves/2 where id=viewer
    returning gold into wallet;
  insert into skylon_crystal_drop.rounds(owner,operation,stake,drops,halves)
    values(viewer,p_operation,p_stake,drops,halves) returning * into previous;
  return jsonb_build_object('balance',wallet::text,'round',skylon_crystal_drop.view_round(previous));
end
$$;

revoke all on function public.skylon_crystal_drop_state(),public.skylon_play_crystal_drop(integer,uuid) from public, anon, authenticated;
grant execute on function public.skylon_crystal_drop_state(),public.skylon_play_crystal_drop(integer,uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
