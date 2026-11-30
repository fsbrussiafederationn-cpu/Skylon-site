begin;
create schema if not exists skylon_evolution;
revoke all on schema skylon_evolution from public, anon, authenticated;

create table skylon_evolution.developers (
  account text primary key check (account in ('ANGELINA', 'SKYLON')),
  user_id uuid not null unique references auth.users(id) on delete cascade
);
create table skylon_evolution.admin_audit (
  id bigint generated always as identity primary key,
  actor uuid not null,
  target uuid not null,
  action text not null,
  before_state jsonb not null,
  after_state jsonb not null,
  created_at timestamptz not null default now()
);
alter table skylon_evolution.developers enable row level security;
alter table skylon_evolution.admin_audit enable row level security;
revoke all on all tables in schema skylon_evolution from public, anon, authenticated;

create function public.evolution_is_developer() returns boolean
language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from skylon_evolution.developers d where d.user_id = auth.uid()
  )
$$;

create function public.evolution_dashboard() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.evolution_is_developer() then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'registered', (select count(*) from auth.users),
    'active_7d', (select count(*) from auth.users where last_sign_in_at >= now() - interval '7 days'),
    'verified', (select count(*) from public.profiles where is_verified),
    'premium', (select count(*) from public.profiles where is_premium),
    'signups', (select jsonb_agg(jsonb_build_object('day', days.day, 'total',
      (select count(*) from auth.users u where u.created_at >= days.day and u.created_at < days.day + interval '1 day'))
      order by days.day)
      from generate_series(current_date - 6, current_date, interval '1 day') as days(day)),
    'payments', (select count(*) from public.skylon_payments),
    'withdrawals', (select count(*) from public.v10_withdrawals)
  );
end
$$;

create function public.evolution_find_users(query text default '') returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.evolution_is_developer() then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(to_jsonb(u)) from (
    select id, nickname, username, display_id, gold, skycoin, is_verified, is_premium, is_banned
    from public.profiles
    where strpos(lower(coalesce(nickname, '')), lower(left(trim(coalesce(query, '')), 80))) > 0
       or strpos(lower(coalesce(username, '')), lower(ltrim(left(trim(coalesce(query, '')), 80), '@'))) > 0
       or id::text = trim(query) or display_id::text = trim(query)
    order by display_id nulls last, id limit 40
  ) u), '[]'::jsonb);
end
$$;

create function public.evolution_set_profile_flag(target_id uuid, operation text, enabled boolean) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  prior jsonb;
  updated jsonb;
begin
  if not public.evolution_is_developer() then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  if target_id is null or enabled is null or operation is null or operation not in ('verification', 'premium', 'ban') then
    raise exception 'Invalid operation' using errcode = '22023';
  end if;
  if exists (select 1 from skylon_evolution.developers where user_id = target_id) then
    raise exception 'Developer accounts cannot be modified here' using errcode = '42501';
  end if;
  select jsonb_build_object('verified', is_verified, 'premium', is_premium, 'banned', is_banned)
    into strict prior from public.profiles where id = target_id for update;
  update public.profiles
    set is_verified = case when operation = 'verification' then enabled else is_verified end,
        is_premium = case when operation = 'premium' then enabled else is_premium end,
        is_banned = case when operation = 'ban' then enabled else is_banned end,
        ban_reason = case when operation = 'ban' then case when enabled then '4001' else null end else ban_reason end,
        ban_until = case when operation = 'ban' then null else ban_until end,
        banned_by = case when operation = 'ban' then case when enabled then 'Developer Center' else null end else banned_by end
    where id = target_id
    returning jsonb_build_object('verified', is_verified, 'premium', is_premium, 'banned', is_banned) into updated;
  if prior is distinct from updated then
    insert into skylon_evolution.admin_audit(actor, target, action, before_state, after_state)
      values (auth.uid(), target_id, operation, prior, updated);
  end if;
end
$$;

create function public.evolution_admin_audit() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.evolution_is_developer() then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(to_jsonb(a) order by a.id desc) from
    (select * from skylon_evolution.admin_audit order by id desc limit 40) a), '[]'::jsonb);
end
$$;

create function public.evolution_finance_overview() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.evolution_is_developer() then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'payments', (select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at desc), '[]'::jsonb)
      from (select id, sc_amount, amount_kopecks, status, created_at
        from public.skylon_payments order by created_at desc limit 30) p),
    'withdrawals', (select coalesce(jsonb_agg(to_jsonb(w) order by w.created_at desc), '[]'::jsonb)
      from (select id, amount, status, created_at
        from public.v10_withdrawals order by created_at desc limit 30) w)
  );
end
$$;

revoke all on function public.evolution_is_developer(), public.evolution_dashboard(),
  public.evolution_find_users(text), public.evolution_set_profile_flag(uuid, text, boolean),
  public.evolution_admin_audit(), public.evolution_finance_overview() from public, anon, authenticated;
grant execute on function public.evolution_is_developer(), public.evolution_dashboard(),
  public.evolution_find_users(text), public.evolution_set_profile_flag(uuid, text, boolean),
  public.evolution_admin_audit(), public.evolution_finance_overview() to authenticated;
commit;
