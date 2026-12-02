begin;

create schema skylon_friend_inbox;
revoke all on schema skylon_friend_inbox from public, anon, authenticated;

create table skylon_friend_inbox.requests (
  sender uuid not null references auth.users(id) on delete cascade,
  recipient uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null default gen_random_uuid(),
  state text not null check (state in ('pending','accepted','rejected')),
  created_at timestamptz not null default now(),
  primary key (sender,recipient),
  check (sender<>recipient)
);
create unique index friend_one_pair on skylon_friend_inbox.requests(least(sender,recipient),greatest(sender,recipient));
create index friend_by_recipient on skylon_friend_inbox.requests(recipient);
alter table skylon_friend_inbox.requests enable row level security;
revoke all on skylon_friend_inbox.requests from public, anon, authenticated;

create function skylon_friend_inbox.legacy_rows()
returns table(sender uuid,recipient uuid,state text) language sql stable set search_path='' as $$
  with payload as (select to_jsonb(public.v113_action('friends','','')) as body),
  raw as (
    select r.item, r.item->>'sender' as from_id, r.item->>'recipient' as to_id
    from payload cross join lateral jsonb_array_elements(case
      when jsonb_typeof(body)='array' then body
      when jsonb_typeof(body->'friends')='array' then body->'friends'
      else '[]'::jsonb end) r(item)
  )
  select a.id,b.id,case
    when lower(coalesce(r.item->>'state',r.item->>'status',r.item->>'accepted','')) in ('accepted','approved','true')
      or coalesce(r.item->>'state',r.item->>'status',r.item->>'accepted') is null
        and exists(select from raw backward where backward.from_id=r.to_id and backward.to_id=r.from_id)
      then 'accepted'
    when lower(coalesce(r.item->>'state',r.item->>'status','')) in ('rejected','declined') then 'rejected'
    else 'pending' end
  from raw r
  join public.profiles a on a.display_id=case when r.from_id ~ '^[0-9]{1,18}$' then r.from_id::bigint end
    or a.id::text=r.from_id
  join public.profiles b on b.display_id=case when r.to_id ~ '^[0-9]{1,18}$' then r.to_id::bigint end
    or b.id::text=r.to_id
  where auth.uid() in (a.id,b.id) and a.id<>b.id
  union all
  select auth.uid(),p.id,'accepted'
  from raw r join public.profiles p on lower(p.username)=lower(coalesce(r.item->>'username',r.item->>'friend_username'))
  where r.from_id is null and r.to_id is null and auth.uid() is not null and auth.uid()<>p.id
    and lower(coalesce(r.item->>'state',r.item->>'status','')) in ('accepted','approved')
$$;

create function skylon_friend_inbox.list_requests() returns jsonb
language sql stable set search_path='' as $$
  with current_rows as (
    select r.sender,r.recipient,r.state,r.request_id::text,r.created_at
    from skylon_friend_inbox.requests r where auth.uid() in (r.sender,r.recipient)
  ), previous_rows as (
    select distinct on (least(l.sender,l.recipient),greatest(l.sender,l.recipient))
      l.sender,l.recipient,l.state,'legacy:'||l.sender||':'||l.recipient as request_id,null::timestamptz as created_at
    from skylon_friend_inbox.legacy_rows() l where not exists(
      select from current_rows n where (n.sender,n.recipient) in ((l.sender,l.recipient),(l.recipient,l.sender))
    )
    order by least(l.sender,l.recipient),greatest(l.sender,l.recipient),(l.state='accepted') desc,(l.recipient=auth.uid()) desc
  ), combined as (
    select * from current_rows union all select * from previous_rows
  )
  select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'request_id',c.request_id,'created_at',c.created_at,
      'username',p.username,'nickname',p.nickname,'avatar_url',p.avatar_url,
      'state',case when c.state='accepted' then 'accepted' when c.recipient=auth.uid() then 'incoming' else 'outgoing' end)
    order by (c.state='pending' and c.recipient=auth.uid()) desc,c.created_at desc nulls last,p.id),'[]'::jsonb)
  from combined c join public.profiles p on p.id=case when c.sender=auth.uid() then c.recipient else c.sender end
  where c.state in ('pending','accepted')
$$;

create function public.skylon_friend_requests(p_action text,p_user uuid default null,p_request text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare viewer uuid := auth.uid();
  saved skylon_friend_inbox.requests;
  archived record;
  person public.profiles;
  result jsonb;
  next_state text;
begin
  if viewer is null then raise exception 'social_forbidden' using errcode='42501'; end if;
  if p_action='inbox' then return skylon_friend_inbox.list_requests(); end if;
  if p_action is null or p_action not in ('send','accept','reject') or p_user is null
    then raise exception 'social_missing' using errcode='22023'; end if;
  if viewer=p_user then raise exception 'social_self' using errcode='22023'; end if;
  select * into person from public.profiles p where p.id=p_user
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()));
  if person.id is null then raise exception 'social_missing' using errcode='22023'; end if;

  perform pg_advisory_xact_lock(hashtextextended('skylon-friends:'||least(viewer,p_user)||':'||greatest(viewer,p_user),0));
  select * into saved from skylon_friend_inbox.requests r
    where (r.sender,r.recipient) in ((viewer,p_user),(p_user,viewer));
  select * into archived from skylon_friend_inbox.legacy_rows() l
    where (l.sender,l.recipient) in ((viewer,p_user),(p_user,viewer))
    order by (l.state='accepted') desc,(l.recipient=viewer) desc limit 1;

  if p_action='send' then
    if coalesce(saved.state,archived.state)='accepted' then raise exception 'social_friend' using errcode='22023'; end if;
    if coalesce(saved.state,archived.state)='pending' then
      if coalesce(saved.recipient,archived.recipient)=viewer then raise exception 'social_incoming' using errcode='22023'; end if;
      return jsonb_build_object('ok',true);
    end if;
    if archived.sender is null then
      result := to_jsonb(public.v113_action('friend',person.display_id::text,''));
      if result='false'::jsonb or result->>'ok'='false'
        then raise exception '%',coalesce(result->>'error',result->>'message','social_send_failed') using errcode='22023'; end if;
    end if;
    delete from skylon_friend_inbox.requests where (sender,recipient) in ((viewer,p_user),(p_user,viewer));
    insert into skylon_friend_inbox.requests(sender,recipient,state) values(viewer,p_user,'pending');
  else
    next_state := case p_action when 'accept' then 'accepted' else 'rejected' end;
    if saved.sender=p_user and saved.recipient=viewer and saved.state=next_state then
      return jsonb_build_object('ok',true);
    end if;
    if p_request is not null and p_request is distinct from
      coalesce(saved.request_id::text,'legacy:'||archived.sender||':'||archived.recipient)
      then raise exception 'social_request_gone' using errcode='22023'; end if;
    if coalesce(saved.state,archived.state) is distinct from 'pending'
      or coalesce(saved.recipient,archived.recipient) is distinct from viewer
      then raise exception 'social_request_gone' using errcode='22023'; end if;
    if p_action='accept' and archived.sender=p_user and archived.recipient=viewer and archived.state='pending' then
      result := to_jsonb(public.v113_action('accept',person.display_id::text,''));
      if result='false'::jsonb or result->>'ok'='false'
        then raise exception '%',coalesce(result->>'error',result->>'message','social_request_gone') using errcode='22023'; end if;
    end if;
    insert into skylon_friend_inbox.requests(sender,recipient,state) values(p_user,viewer,next_state)
      on conflict (sender,recipient) do update set state=excluded.state;
  end if;
  return jsonb_build_object('ok',true);
end
$$;

create or replace function public.skylon_friends_web(p_action text,p_username text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare viewer uuid := auth.uid();
  handle text := lower(ltrim(btrim(coalesce(p_username,'')),'@'));
  person public.profiles;
begin
  if viewer is null then raise exception 'social_forbidden' using errcode='42501'; end if;
  if p_action='list' then return skylon_friend_inbox.list_requests(); end if;
  if p_action is null or p_action not in ('find','send','accept') or handle !~ '^[a-z0-9_]{5,32}$'
    then raise exception 'social_username' using errcode='22023'; end if;
  select * into person from public.profiles p where lower(p.username)=handle
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()));
  if person.id is null then raise exception 'social_missing' using errcode='22023'; end if;
  if person.id=viewer then raise exception 'social_self' using errcode='22023'; end if;
  if p_action='find' then
    return jsonb_build_object('id',person.id,'username',person.username,'nickname',person.nickname,'avatar_url',person.avatar_url);
  end if;
  return public.skylon_friend_requests(p_action,person.id);
end
$$;

revoke all on function skylon_friend_inbox.legacy_rows(),skylon_friend_inbox.list_requests(),
  public.skylon_friends_web(text,text),public.skylon_friend_requests(text,uuid,text) from public, anon, authenticated;
grant execute on function public.skylon_friends_web(text,text),public.skylon_friend_requests(text,uuid,text) to authenticated;
notify pgrst, 'reload schema';
commit;
