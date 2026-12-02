begin;

create schema skylon_mines;
revoke all on schema skylon_mines from public, anon, authenticated;

create table skylon_mines.rounds (
  owner uuid not null references auth.users(id) on delete cascade,
  id uuid not null,
  stake integer not null check (stake between 10 and 1000),
  bomb_count integer not null check (bomb_count between 1 and 8),
  bombs integer[] not null,
  opened integer[] not null default '{}',
  hit integer,
  status text not null default 'active' check (status in ('active','busted','paid')),
  payout integer not null default 0,
  started_at timestamptz not null default clock_timestamp(),
  primary key (owner,id)
);
create unique index mines_one_active on skylon_mines.rounds(owner) where status='active';
create index mines_recent on skylon_mines.rounds(owner,started_at desc);
alter table skylon_mines.rounds enable row level security;
revoke all on skylon_mines.rounds from public, anon, authenticated;

create function skylon_mines.rate(p_bombs integer,p_opened integer) returns integer
language plpgsql immutable strict set search_path='' as $$
declare rate numeric := 97.9;
begin
  if p_opened=0 then return 100; end if;
  for i in 0..p_opened-1 loop
    rate := rate*(9-i)/(9-p_bombs-i);
  end loop;
  return round(rate)::integer;
end
$$;

create function skylon_mines.round_view(p_row skylon_mines.rounds) returns jsonb
language sql stable set search_path='' as $$
  select case when p_row.id is not null then
    jsonb_build_object('id',p_row.id,'stake',p_row.stake,'bomb_count',p_row.bomb_count,
      'opened',p_row.opened,'hit',p_row.hit,'status',p_row.status,'payout',p_row.payout,
      'rate',skylon_mines.rate(p_row.bomb_count,cardinality(p_row.opened)),
      'bombs',case when p_row.status<>'active' then p_row.bombs end)
  end
$$;
revoke all on function skylon_mines.rate(integer,integer),skylon_mines.round_view(skylon_mines.rounds) from public, anon, authenticated;

create function public.skylon_play_mines(p_action text,p_round uuid default null,p_stake integer default null,
  p_bombs integer default null,p_cell integer default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare viewer uuid := auth.uid();
  wallet bigint;
  game skylon_mines.rounds;
  remaining integer[] := array[0,1,2,3,4,5,6,7,8];
  hidden_bombs integer[] := '{}';
  cell integer;
  enabled boolean;
  can_settle boolean := false;
begin
  if viewer is null then raise exception 'mines_forbidden' using errcode='42501'; end if;
  if p_action is null or p_action not in ('state','start','pick','cash')
    then raise exception 'mines_input' using errcode='22023'; end if;

  if p_action='state' then
    select gold into wallet from public.profiles where id=viewer
      and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()));
  else
    select gold into wallet from public.profiles where id=viewer
      and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now())) for update;
  end if;
  if not found or wallet is null then raise exception 'mines_forbidden' using errcode='42501'; end if;
  enabled := public.get_maintenance() is false;

  if p_action='state' then
    select * into game from skylon_mines.rounds where owner=viewer
      order by (status='active') desc,started_at desc limit 1;
  else
    if p_round is null then raise exception 'mines_input' using errcode='22023'; end if;
    select * into game from skylon_mines.rounds where owner=viewer and id=p_round;
    if p_action='start' then
      if p_stake is null or p_stake not between 10 and 1000 or p_bombs is null or p_bombs not between 1 and 8
        then raise exception 'mines_input' using errcode='22023'; end if;
      if game.id is not null then
        if game.stake<>p_stake or game.bomb_count<>p_bombs
          then raise exception 'mines_replay' using errcode='22023'; end if;
      else
        if not enabled then raise exception 'mines_closed' using errcode='55000'; end if;
        if exists(select from skylon_mines.rounds where owner=viewer and status='active')
          then raise exception 'mines_active' using errcode='22023'; end if;
        if wallet<p_stake then raise exception 'mines_balance' using errcode='22023'; end if;
        for i in 1..p_bombs loop
          cell := remaining[skylon_web_cases.draw_below(cardinality(remaining))+1];
          hidden_bombs := array_append(hidden_bombs,cell);
          remaining := array_remove(remaining,cell);
        end loop;
        update public.profiles set gold=wallet-p_stake where id=viewer returning gold into wallet;
        insert into skylon_mines.rounds(owner,id,stake,bomb_count,bombs)
          values(viewer,p_round,p_stake,p_bombs,hidden_bombs) returning * into game;
      end if;
    elsif game.id is null then
      raise exception 'mines_round' using errcode='22023';
    elsif game.status='active' then
      if p_action='pick' then
        if p_cell is null or p_cell not between 0 and 8
          then raise exception 'mines_input' using errcode='22023'; end if;
        if p_cell=any(game.bombs) then
          update skylon_mines.rounds set status='busted',hit=p_cell where owner=viewer and id=p_round returning * into game;
        elsif not p_cell=any(game.opened) then
          update skylon_mines.rounds set opened=array_append(opened,p_cell)
            where owner=viewer and id=p_round returning * into game;
          can_settle := cardinality(game.opened)=9-game.bomb_count;
        end if;
      elsif cardinality(game.opened)>0 then
        can_settle := true;
      else
        raise exception 'mines_empty' using errcode='22023';
      end if;
      if can_settle then
        update skylon_mines.rounds
          set status='paid',payout=stake*skylon_mines.rate(bomb_count,cardinality(opened))/100
          where owner=viewer and id=p_round returning * into game;
        update public.profiles set gold=wallet+game.payout where id=viewer returning gold into wallet;
      end if;
    end if;
  end if;
  return jsonb_build_object('enabled',enabled,'balance',wallet::text,'round',skylon_mines.round_view(game));
end
$$;

revoke all on function public.skylon_play_mines(text,uuid,integer,integer,integer) from public, anon, authenticated;
grant execute on function public.skylon_play_mines(text,uuid,integer,integer,integer) to authenticated;
notify pgrst, 'reload schema';
commit;
