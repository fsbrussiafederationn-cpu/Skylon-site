begin;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create schema skylon_web_bank;
revoke all on schema skylon_web_bank from public, anon, authenticated;

create table skylon_web_bank.access (
  owner uuid primary key references auth.users(id) on delete cascade,
  password_hash text not null,
  failures integer not null default 0,
  locked_until timestamptz,
  token_hash bytea,
  expires_at timestamptz
);
create table skylon_web_bank.loans (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  amount bigint not null check (amount between 1 and 9007199254740991),
  purpose text not null check (length(purpose) between 5 and 500),
  email text not null,
  agreed_at timestamptz not null default now(),
  state text not null default 'pending' check (state in ('pending','active','rejected','paid')),
  reviewer uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  paid_at timestamptz,
  unique (owner, request_id)
);
create unique index bank_one_open_loan on skylon_web_bank.loans(owner) where state in ('pending','active');
create table skylon_web_bank.cards (
  owner uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('black','platinum','premium','elite','diamond','game')),
  number text not null unique check (number ~ '^[0-9]{12}$'),
  blocked_by_loan uuid references skylon_web_bank.loans(id) on delete set null,
  primary key (owner, kind)
);
create table skylon_web_bank.transfers (
  owner uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  recipient uuid references auth.users(id) on delete set null,
  recipient_handle text not null,
  amount bigint not null check (amount > 0),
  card_kind text not null,
  created_at timestamptz not null default now(),
  primary key (owner, request_id)
);
alter table skylon_web_bank.access enable row level security;
alter table skylon_web_bank.cards enable row level security;
alter table skylon_web_bank.loans enable row level security;
alter table skylon_web_bank.transfers enable row level security;
revoke all on all tables in schema skylon_web_bank from public, anon, authenticated;

create function skylon_web_bank.card_number() returns text
language sql volatile set search_path = pg_catalog, extensions, public as $$
  select lpad(((('x'||encode(gen_random_bytes(6),'hex'))::bit(48)::bigint) % 1000000000000)::text,12,'0')
$$;

create function skylon_web_bank.sync_cards(p_owner uuid) returns text[]
language plpgsql set search_path = '' as $$
declare
  owned text[];
  card_kind text;
  attempts integer;
begin
  -- The established purchase RPC determines ownership, including pre-existing cards.
  select coalesce(array_agg(value),array[]::text[]) into owned
    from jsonb_array_elements_text(to_jsonb(public.skylon_bank_v2('list',null))) t(value)
    where value in ('black','platinum','premium','elite','diamond','game');
  foreach card_kind in array owned loop
    for attempts in 1..8 loop
      begin
        insert into skylon_web_bank.cards(owner,kind,number)
        values (p_owner,card_kind,skylon_web_bank.card_number())
        on conflict (owner,kind) do nothing;
        exit;
      exception when unique_violation then
        if attempts=8 then raise; end if;
      end;
    end loop;
  end loop;
  return owned;
end
$$;

create function skylon_web_bank.dashboard(p_owner uuid, p_owned text[]) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'balance',(select skycoin::text from public.profiles where id=p_owner),
    'cards',coalesce((
      select jsonb_agg(jsonb_build_object('kind',c.kind,'number',c.number,'blocked',coalesce(l.state='active',false)) order by c.kind)
      from skylon_web_bank.cards c left join skylon_web_bank.loans l on l.id=c.blocked_by_loan
      where c.owner=p_owner and c.kind=any(p_owned)),'[]'::jsonb),
    'loans',coalesce((
      select jsonb_agg(to_jsonb(l) - 'owner' - 'reviewer' - 'email' - 'request_id' order by l.agreed_at desc)
      from (select * from skylon_web_bank.loans where owner=p_owner order by agreed_at desc limit 25) l),'[]'::jsonb)
  )
$$;

create function public.skylon_web_bank(p_action text, p_token text default null, p_values jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = pg_catalog, extensions, public
as $$
declare
  viewer uuid := auth.uid();
  entry skylon_web_bank.access;
  card skylon_web_bank.cards;
  loan skylon_web_bank.loans;
  transfer skylon_web_bank.transfers;
  secret text := p_values->>'password';
  token text;
  owned text[];
  requested_kind text := p_values->>'kind';
  handle text := lower(ltrim(btrim(coalesce(p_values->>'username','')),'@'));
  amount bigint;
  operation uuid;
  target uuid;
  mail text;
  purpose text := btrim(p_values->>'purpose');
  tries integer;
begin
  if viewer is null or not exists(select 1 from public.profiles p where p.id=viewer
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())))
  then raise exception 'bank_forbidden' using errcode='42501'; end if;

  if p_action='status' then
    return jsonb_build_object('configured',exists(select 1 from skylon_web_bank.access where owner=viewer));
  end if;
  -- Serializes authentication attempts and retries for the same account.
  perform pg_advisory_xact_lock(hashtextextended('skylon-web-bank:'||viewer,0));
  select * into entry from skylon_web_bank.access where owner=viewer for update;

  if p_action in ('setup','unlock') then
    if entry.locked_until>now() then return '{"error":"bank_rate_limited"}'; end if;
    if secret is null or octet_length(secret)>72 then return '{"error":"bank_password_length"}'; end if;
    if p_action='setup' then
      if entry.owner is not null then return '{"error":"bank_already_configured"}'; end if;
      if length(secret)<10 then return '{"error":"bank_password_length"}'; end if;
      insert into skylon_web_bank.access(owner,password_hash)
        values(viewer,crypt(secret,gen_salt('bf',11)));
    else
      if entry.owner is null then return '{"error":"bank_setup_required"}'; end if;
      if crypt(secret,entry.password_hash) is distinct from entry.password_hash then
        update skylon_web_bank.access
          set failures=case when failures>=4 then 0 else failures+1 end,
            locked_until=case when failures>=4 then now()+interval '15 minutes' end
          where owner=viewer;
        return '{"error":"bank_invalid_password"}';
      end if;
    end if;
    token := encode(gen_random_bytes(32),'hex');
    update skylon_web_bank.access set token_hash=digest(token,'sha256'),expires_at=now()+interval '15 minutes',
      failures=0,locked_until=null where owner=viewer;
    return jsonb_build_object('token',token);
  end if;

  if p_token is null or length(p_token)<>64 or entry.expires_at is null or entry.expires_at<=now()
    or entry.token_hash is distinct from digest(p_token,'sha256')
  then return '{"error":"bank_locked"}'; end if;
  if p_action='lock' then
    update skylon_web_bank.access set token_hash=null,expires_at=null where owner=viewer;
    return '{}';
  end if;

  owned := skylon_web_bank.sync_cards(viewer);
  if p_action='dashboard' then return skylon_web_bank.dashboard(viewer,owned); end if;
  if p_action in ('transfer','apply','repay') and public.get_maintenance() is distinct from false then
    return '{"error":"bank_maintenance"}';
  end if;
  if p_action in ('transfer','apply') then
    if coalesce(p_values->>'amount','') !~ '^[1-9][0-9]{0,15}$' then return '{"error":"bank_amount"}'; end if;
    amount := (p_values->>'amount')::bigint;
    if amount>9007199254740991 then return '{"error":"bank_amount"}'; end if;
    operation := (p_values->>'operation')::uuid;
    if operation is null then return '{"error":"bank_invalid_request"}'; end if;
  end if;

  if p_action='transfer' then
    select * into transfer from skylon_web_bank.transfers where owner=viewer and request_id=operation;
    if found then
      if transfer.card_kind is distinct from requested_kind or transfer.amount<>amount or transfer.recipient_handle<>handle
        then return '{"error":"bank_request_used"}'; end if;
      return skylon_web_bank.dashboard(viewer,owned);
    end if;
  end if;

  if p_action in ('transfer','renumber') then
    select * into card from skylon_web_bank.cards c where c.owner=viewer and c.kind=requested_kind and c.kind=any(owned) for update;
    if not found then return '{"error":"bank_card_required"}'; end if;
    if exists(select 1 from skylon_web_bank.loans l where l.id=card.blocked_by_loan and l.state='active')
      then return '{"error":"bank_card_blocked"}'; end if;
  end if;

  case p_action
  when 'transfer' then
    if handle !~ '^[a-z0-9_]{5,32}$' then return '{"error":"bank_recipient"}'; end if;
    select p.id into target from public.profiles p where lower(p.username)=handle;
    if target is null or target=viewer then return '{"error":"bank_recipient"}'; end if;
    -- The same profile locking order for both transfer directions.
    perform 1 from public.profiles where id in (viewer,target) order by id for update;
    if not exists(select 1 from public.profiles p where p.id=target and lower(p.username)=handle
      and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now())))
      then return '{"error":"bank_recipient"}'; end if;
    update public.profiles set skycoin=skycoin-amount where id=viewer and skycoin>=amount
      and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()));
    if not found then return '{"error":"bank_balance"}'; end if;
    update public.profiles set skycoin=skycoin+amount where id=target;
    insert into skylon_web_bank.transfers(owner,request_id,recipient,recipient_handle,amount,card_kind)
      values(viewer,operation,target,handle,amount,requested_kind);
  when 'renumber' then
    if coalesce(p_values->>'previous','') !~ '^[0-9]{12}$' then return '{"error":"bank_invalid_request"}'; end if;
    if card.number is distinct from p_values->>'previous' then return skylon_web_bank.dashboard(viewer,owned); end if;
    for tries in 1..8 loop
      begin
        update skylon_web_bank.cards set number=skylon_web_bank.card_number() where owner=viewer and cards.kind=card.kind
          and number=card.number;
        exit when (select number from skylon_web_bank.cards where owner=viewer and cards.kind=card.kind)<>card.number;
      exception when unique_violation then
        if tries=8 then raise; end if;
      end;
    end loop;
    if (select number from skylon_web_bank.cards where owner=viewer and cards.kind=card.kind)=card.number then
      return '{"error":"bank_retry"}';
    end if;
  when 'apply' then
    select * into loan from skylon_web_bank.loans where owner=viewer and request_id=operation;
    if found then
      if loan.amount<>amount or loan.purpose is distinct from purpose or lower(loan.email) is distinct from lower(btrim(p_values->>'email'))
        then return '{"error":"bank_request_used"}'; end if;
      return skylon_web_bank.dashboard(viewer,owned);
    end if;
    if exists(select 1 from skylon_web_bank.loans where owner=viewer and state in ('pending','active'))
      then return '{"error":"bank_open_loan"}'; end if;
    select u.email into mail from auth.users u where u.id=viewer and u.email_confirmed_at is not null;
    if mail is null or lower(mail) is distinct from lower(btrim(p_values->>'email')) then return '{"error":"bank_email"}'; end if;
    if purpose is null or length(purpose) not between 5 and 500 or p_values->'agreed' is distinct from 'true'::jsonb
      then return '{"error":"bank_application"}'; end if;
    insert into skylon_web_bank.loans(owner,request_id,amount,purpose,email) values(viewer,operation,amount,purpose,mail);
  when 'repay' then
    select * into loan from skylon_web_bank.loans
      where id=(p_values->>'loan')::uuid and owner=viewer for update;
    if not found or loan.state not in ('active','paid') then return '{"error":"bank_loan_state"}'; end if;
    if loan.state='active' then
      update public.profiles set skycoin=skycoin-loan.amount where id=viewer and skycoin>=loan.amount
        and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()));
      if not found then return '{"error":"bank_balance"}'; end if;
      update skylon_web_bank.loans set state='paid',paid_at=now() where id=loan.id;
    end if;
  else
    return '{"error":"bank_invalid_request"}';
  end case;
  return skylon_web_bank.dashboard(viewer,owned);
end
$$;

create function public.skylon_web_bank_admin(p_action text, p_loan uuid default null, p_kind text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare viewer uuid := auth.uid(); loan skylon_web_bank.loans;
begin
  if viewer is null or public.is_admin() is distinct from true then
    raise exception 'bank_forbidden' using errcode='42501';
  end if;
  if p_action='list' then
    return coalesce((
      select jsonb_agg(to_jsonb(q) order by q.priority,q.agreed_at desc)
      from (
        select l.id,l.amount,l.purpose,l.email,l.state,l.agreed_at,p.username,
          case l.state when 'pending' then 0 when 'active' then 1 else 2 end as priority,
          coalesce((
            select jsonb_agg(jsonb_build_object('kind',c.kind,'blocked',c.blocked_by_loan is not distinct from l.id))
            from skylon_web_bank.cards c where c.owner=l.owner
          ),'[]'::jsonb) as cards
        from skylon_web_bank.loans l join public.profiles p on p.id=l.owner
        order by priority,l.agreed_at desc limit 100
      ) q
    ),'[]'::jsonb);
  end if;
  select * into loan from skylon_web_bank.loans where id=p_loan;
  if not found or loan.owner=viewer then return '{"error":"bank_loan_state"}'; end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-web-bank:'||loan.owner,0));
  select * into loan from skylon_web_bank.loans where id=p_loan for update;
  if not found then return '{"error":"bank_loan_state"}'; end if;

  if p_action='approve' and loan.state='pending' then
    if public.get_maintenance() is distinct from false then return '{"error":"bank_maintenance"}'; end if;
    update public.profiles set skycoin=skycoin+loan.amount where id=loan.owner
      and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()));
    if not found then return '{"error":"bank_recipient"}'; end if;
    update skylon_web_bank.loans set state='active',reviewer=viewer,reviewed_at=now() where id=loan.id;
  elsif p_action='reject' and loan.state='pending' then
    update skylon_web_bank.loans set state='rejected',reviewer=viewer,reviewed_at=now() where id=loan.id;
  elsif p_action in ('block','unblock') and loan.state='active' then
    update skylon_web_bank.cards set blocked_by_loan=case when p_action='block' then loan.id end
      where owner=loan.owner and kind=p_kind;
    if not found then return '{"error":"bank_card_required"}'; end if;
  else
    return '{"error":"bank_loan_state"}';
  end if;
  return '{}';
end
$$;

revoke all on all functions in schema skylon_web_bank from public, anon, authenticated;
revoke all on function public.skylon_web_bank(text,text,jsonb), public.skylon_web_bank_admin(text,uuid,text) from public, anon, authenticated;
grant execute on function public.skylon_web_bank(text,text,jsonb), public.skylon_web_bank_admin(text,uuid,text) to authenticated;
notify pgrst, 'reload schema';
commit;
