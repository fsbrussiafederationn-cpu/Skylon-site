begin;
set local lock_timeout = '5s';

create table if not exists skylon_dev.owner_reply_access (
  responder_id uuid primary key references auth.users(id) on delete cascade,
  owner_id uuid not null references auth.users(id) on delete cascade,
  granted_at timestamptz not null default now(),
  check (responder_id <> owner_id)
);
alter table skylon_dev.owner_reply_access enable row level security;
revoke all on skylon_dev.owner_reply_access from public, anon, authenticated;

create or replace function skylon_dev.require_owner_reply_access(p_responder uuid)
returns skylon_dev.owner_reply_access
language plpgsql set search_path = '' as $$
declare
  allowed skylon_dev.owner_reply_access;
begin
  if auth.jwt()->>'role' is distinct from 'authenticated' then
    raise exception 'dev_owner_reply_forbidden' using errcode = '42501';
  end if;
  perform public.skylon_require_mfa();
  select g.* into allowed
  from skylon_dev.owner_reply_access g
  join auth.users u on u.id=g.responder_id
  join public.profiles p on p.id=g.responder_id
  join skylon_dev.members m on m.user_id=g.owner_id and m.role='Owner'
  join auth.users owner_auth on owner_auth.id=g.owner_id
  join public.profiles owner_profile on owner_profile.id=g.owner_id
  where g.responder_id=p_responder
    and u.email_confirmed_at is not null and p.is_admin is true
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))
    and owner_auth.email_confirmed_at is not null and owner_profile.is_admin is true
    and not (coalesce(owner_profile.is_banned,false)
      and (owner_profile.ban_until is null or owner_profile.ban_until>now()))
  for share of g,u,p,m,owner_auth,owner_profile;
  if not found then
    raise exception 'dev_owner_reply_forbidden' using errcode = '42501';
  end if;
  return allowed;
end
$$;

create or replace function skylon_dev.owner_reply_target(
  p_entry skylon_dev.entries, p_access skylon_dev.owner_reply_access
) returns boolean
language sql stable set search_path = '' as $$
  select (p_entry).section='general' and not (p_entry).deleted
    and (p_entry).author=(p_access).owner_id and (p_entry).updated_at >= (p_access).granted_at
    and (
      (p_entry).body ~* '(^|[^a-z0-9_])@SKYLON_CHANGELOG([^a-z0-9_]|$)'
      or exists (
        select 1 from skylon_dev.entries q
        where q.id=(p_entry).parent and q.section='general'
          and q.author=(p_access).responder_id and not q.deleted
      )
    );
$$;

revoke all on function skylon_dev.require_owner_reply_access(uuid) from public, anon, authenticated;
revoke all on function skylon_dev.owner_reply_target(skylon_dev.entries,skylon_dev.owner_reply_access)
  from public, anon, authenticated;

create or replace function public.skylon_dev_owner_prompts()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  access_row skylon_dev.owner_reply_access := skylon_dev.require_owner_reply_access(auth.uid());
begin
  if not skylon_dev.limit_request(access_row.responder_id,'owner_reply_read',40) then
    return jsonb_build_object('error','dev_rate');
  end if;
  return (
    select jsonb_build_object('messages',coalesce(jsonb_agg(to_jsonb(pending) order by pending.id desc),'[]'::jsonb))
    from (
      select e.id,e.body,e.created_at,e.updated_at
      from skylon_dev.entries e
      where e.section='general' and not e.deleted and e.author=access_row.owner_id
        and e.updated_at>=access_row.granted_at and skylon_dev.owner_reply_target(e,access_row)
        and not exists (
          select 1 from skylon_dev.entries r
          where r.parent=e.id and r.section='general' and r.author=access_row.responder_id
        )
      order by e.id desc
      limit 20
    ) pending
  );
end
$$;

create or replace function public.skylon_dev_reply_to_owner(
  p_parent bigint, p_updated_at timestamptz, p_body text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  access_row skylon_dev.owner_reply_access := skylon_dev.require_owner_reply_access(auth.uid());
  body text := btrim(p_body);
  reply_id bigint;
begin
  if not skylon_dev.limit_request(access_row.responder_id,'owner_reply_write',12) then
    return jsonb_build_object('error','dev_rate');
  end if;
  if p_parent is null or p_parent<=0 or p_updated_at is null or body is null or length(body) not between 1 and 12000 then
    return jsonb_build_object('error','dev_owner_reply_invalid');
  end if;

  perform 1 from skylon_dev.entries e where e.id=p_parent
    and e.updated_at=p_updated_at and skylon_dev.owner_reply_target(e,access_row)
    for share;
  if not found then
    return jsonb_build_object('error','dev_owner_reply_unavailable');
  end if;

  perform pg_advisory_xact_lock(hashtextextended('skylon-owner-reply:'||access_row.responder_id::text||':'||p_parent::text,0));
  select e.id into reply_id from skylon_dev.entries e
  where e.parent=p_parent and e.section='general' and e.author=access_row.responder_id
  order by e.id limit 1;
  if reply_id is not null then
    return jsonb_build_object('id',reply_id,'replayed',true);
  end if;

  reply_id := skylon_dev.save_entry(access_row.responder_id,
    jsonb_build_object('section','general','parent',p_parent,'body',body));
  return jsonb_build_object('id',reply_id,'replayed',false);
end
$$;

revoke all on function public.skylon_dev_owner_prompts() from public, anon, authenticated;
revoke all on function public.skylon_dev_reply_to_owner(bigint,timestamptz,text) from public, anon, authenticated;
grant execute on function public.skylon_dev_owner_prompts() to authenticated;
grant execute on function public.skylon_dev_reply_to_owner(bigint,timestamptz,text) to authenticated;

do $$
declare
  responder uuid := '62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1';
  workspace_owner uuid;
begin
  perform 1 from public.profiles p join auth.users u on u.id=p.id
  where p.id=responder and lower(p.username)='skylon_changelog' and p.is_admin is true
    and u.email_confirmed_at is not null
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()));
  if not found then raise exception 'dev_bublik_account_missing'; end if;

  select m.user_id into strict workspace_owner
  from skylon_dev.members m join public.profiles p on p.id=m.user_id
  where m.role='Owner' and lower(p.username)='skylon' and skylon_dev.eligible(m.user_id);

  insert into skylon_dev.owner_reply_access(responder_id,owner_id)
  values(responder,workspace_owner) on conflict (responder_id) do nothing;
  if not exists(select 1 from skylon_dev.owner_reply_access g
    where g.responder_id=responder and g.owner_id=workspace_owner) then
    raise exception 'dev_owner_reply_grant_conflict';
  end if;
end
$$;

notify pgrst, 'reload schema';
commit;
select 'bublik_owner_replies_ready' as status;
