begin;

create schema skylon_match_review;
revoke all on schema skylon_match_review from public, anon, authenticated;

create table skylon_match_review.pilot (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false,
  capacity integer not null default 5 check (capacity > 0),
  price integer not null default 1000 check (price > 0)
);
insert into skylon_match_review.pilot default values;

create table skylon_match_review.orders (
  id uuid primary key default gen_random_uuid(),
  owner uuid references auth.users(id) on delete set null,
  operation uuid not null,
  links text[] not null,
  focus text not null,
  price integer not null check (price > 0),
  state text not null default 'queued' check (state in ('queued','reviewing','done','refunded')),
  feedback text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (owner, operation)
);
create unique index match_review_one_in_progress on skylon_match_review.orders(owner)
  where state in ('queued','reviewing');

alter table skylon_match_review.pilot enable row level security;
alter table skylon_match_review.orders enable row level security;
revoke all on skylon_match_review.pilot, skylon_match_review.orders from public, anon, authenticated;

create function skylon_match_review.viewer() returns uuid
language plpgsql stable set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null or not exists (
    select from public.profiles p where p.id=viewer and
      not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))
  ) then raise exception 'review_forbidden' using errcode='42501'; end if;
  return viewer;
end
$$;

create function skylon_match_review.status() returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('enabled', enabled,
    'accepting', enabled and public.get_maintenance() is false,
    'price',price,'capacity',capacity,'remaining',greatest(0,capacity-(
      select count(*) from skylon_match_review.orders where state<>'refunded'
    )))
  from skylon_match_review.pilot
$$;

create function public.skylon_match_reviews() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare viewer uuid := skylon_match_review.viewer();
begin
  return skylon_match_review.status() || jsonb_build_object(
    'balance',(select skycoin from public.profiles where id=viewer),
    'orders',(select coalesce(jsonb_agg(to_jsonb(o)-'owner'-'operation' order by o.created_at desc),'[]'::jsonb)
      from skylon_match_review.orders o where owner=viewer)
  );
end
$$;

create function public.skylon_order_match_review(p_operation uuid,p_links text[],p_focus text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  viewer uuid := skylon_match_review.viewer();
  focus_text text := btrim(coalesce(p_focus,''));
  receipt skylon_match_review.orders;
  pilot skylon_match_review.pilot;
  balance_after bigint;
begin
  if p_operation is null or coalesce(cardinality(p_links),0) not between 2 and 3
    or array_ndims(p_links) is distinct from 1 or length(focus_text)>700
    or exists (select from unnest(p_links) as clip(url)
      where url is null or length(url)>500 or url !~* '^https://((www[.]|m[.])?youtube[.]com|youtu[.]be|(www[.])?vkvideo[.]ru|(www[.]|m[.])?vk[.]com|(www[.])?rutube[.]ru|drive[.]google[.]com)/[^[:space:]\\]+$')
    or (select count(distinct url) from unnest(p_links) as clip(url))<>cardinality(p_links)
    then raise exception 'review_input' using errcode='22023'; end if;

  select * into pilot from skylon_match_review.pilot for update;
  select * into receipt from skylon_match_review.orders where owner=viewer and operation=p_operation;
  if found then
    if receipt.links is distinct from p_links or receipt.focus is distinct from focus_text
      then raise exception 'review_operation_used' using errcode='22023'; end if;
    return jsonb_build_object('id',receipt.id);
  end if;
  if not pilot.enabled or public.get_maintenance() is distinct from false
    then raise exception 'review_closed' using errcode='55000'; end if;
  if exists (select from skylon_match_review.orders where owner=viewer and state in ('queued','reviewing'))
    then raise exception 'review_active' using errcode='55000'; end if;
  if (select count(*) from skylon_match_review.orders where state<>'refunded')>=pilot.capacity
    then raise exception 'review_full' using errcode='55000'; end if;

  update public.profiles set skycoin=skycoin-pilot.price where id=viewer and skycoin>=pilot.price
    and not (coalesce(is_banned,false) and (ban_until is null or ban_until>now()))
    returning skycoin into balance_after;
  if not found then raise exception 'review_balance' using errcode='22023'; end if;

  insert into skylon_match_review.orders(owner,operation,links,focus,price)
    values (viewer,p_operation,p_links,focus_text,pilot.price) returning * into receipt;
  return jsonb_build_object('id',receipt.id,'balance',balance_after);
end
$$;

create function public.skylon_admin_match_reviews(
  p_action text default 'list',p_order uuid default null,p_feedback text default null,
  p_enabled boolean default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  receipt skylon_match_review.orders;
  note text := btrim(coalesce(p_feedback,''));
begin
  perform skylon_match_review.viewer();
  if public.is_admin() is distinct from true
    then raise exception 'review_forbidden' using errcode='42501'; end if;

  if p_action='sales' and p_enabled is not null then
    update skylon_match_review.pilot set enabled=p_enabled;
  elsif p_action in ('start','complete','refund') then
    perform from skylon_match_review.pilot for update;
    select * into receipt from skylon_match_review.orders where id=p_order for update;
    if not found or length(note)>4000
      then raise exception 'review_input' using errcode='22023'; end if;
    if (p_action='start' and receipt.state='reviewing')
      or (p_action='complete' and receipt.state='done' and receipt.feedback=note)
      or (p_action='refund' and receipt.state='refunded') then
      null;
    elsif receipt.state not in ('queued','reviewing') then
      raise exception 'review_state' using errcode='55000';
    elsif p_action='start' then
      update skylon_match_review.orders set state='reviewing',updated_at=now() where id=receipt.id;
    elsif p_action='complete' and note<>'' then
      update skylon_match_review.orders set state='done',feedback=note,updated_at=now() where id=receipt.id;
    elsif p_action='refund' then
      update public.profiles set skycoin=coalesce(skycoin,0)+receipt.price where id=receipt.owner;
      if not found then raise exception 'review_profile_missing' using errcode='55000'; end if;
      update skylon_match_review.orders set state='refunded',feedback=nullif(note,''),updated_at=now() where id=receipt.id;
    else raise exception 'review_input' using errcode='22023';
    end if;
  elsif p_action is distinct from 'list' then
    raise exception 'review_input' using errcode='22023';
  end if;

  return skylon_match_review.status() || jsonb_build_object('orders',(
    select coalesce(jsonb_agg(to_jsonb(recent)-'operation'-'owner' order by is_active desc, created_at desc),'[]'::jsonb)
    from (
      select o.*,o.state in ('queued','reviewing') as is_active,p.nickname,p.username
      from skylon_match_review.orders o left join public.profiles p on p.id=o.owner
      order by is_active desc,o.created_at desc limit 50
    ) as recent
  ));
end
$$;

revoke all on function public.skylon_match_reviews(),public.skylon_order_match_review(uuid,text[],text),
  public.skylon_admin_match_reviews(text,uuid,text,boolean) from public, anon, authenticated;
grant execute on function public.skylon_match_reviews(),public.skylon_order_match_review(uuid,text[],text),
  public.skylon_admin_match_reviews(text,uuid,text,boolean) to authenticated;
notify pgrst, 'reload schema';

commit;
