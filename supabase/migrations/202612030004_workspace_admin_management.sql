begin;

create table skylon_dev.admin_grants (
  id bigint generated always as identity primary key,
  actor uuid references auth.users(id) on delete set null,
  recipient uuid references auth.users(id) on delete set null,
  username text not null,
  granted_at timestamptz not null default now()
);
alter table skylon_dev.admin_grants enable row level security;
revoke all on skylon_dev.admin_grants from public,anon,authenticated;

create function skylon_dev.admin_candidate(p_username text) returns jsonb
language plpgsql stable set search_path='' as $$
declare
  handle text:=lower(ltrim(btrim(coalesce(p_username,'')),'@'));
  matches uuid[];
  account public.profiles;
begin
  if handle !~ '^[a-z0-9_]{5,32}$' then return jsonb_build_object('error','admin_username'); end if;
  select array(select p.id from public.profiles p where lower(btrim(p.username))=handle limit 2) into matches;
  if cardinality(matches)=0 then return jsonb_build_object('error','admin_not_found'); end if;
  if cardinality(matches)>1 then return jsonb_build_object('error','admin_ambiguous'); end if;
  select p.* into strict account from public.profiles p where p.id=matches[1];
  if coalesce(account.is_banned,false) and (account.ban_until is null or account.ban_until>now()) then
    return jsonb_build_object('error','admin_blocked');
  end if;
  if not exists(select from auth.users u where u.id=account.id and u.email_confirmed_at is not null) then
    return jsonb_build_object('error','admin_unconfirmed');
  end if;
  return jsonb_build_object(
    'id',account.id,'username',account.username,'name',account.nickname,
    'display_id',coalesce(nullif(account.custom_id,''),account.display_id::text),
    'platform_admin',account.is_admin is true,
    'workspace_member',exists(select from skylon_dev.members m where m.user_id=account.id)
  );
end
$$;

-- Internal helper. Only the authenticated Owner wrapper or a database operator can invoke it.
create function skylon_dev.grant_admin(p_actor uuid,p_username text,p_target uuid) returns jsonb
language plpgsql set search_path='' as $$
declare candidate jsonb;
begin
  if p_target is null then return jsonb_build_object('error','admin_target_changed'); end if;
  perform 1 from public.profiles p join skylon_dev.members m on m.user_id=p.id
    where p.id=p_actor and m.role='Owner' for share of p,m;
  if not found or not skylon_dev.eligible(p_actor) then return jsonb_build_object('error','admin_owner_required'); end if;

  if p_actor=p_target then
    candidate:=skylon_dev.admin_candidate(p_username);
    if candidate->>'id'=p_actor::text then return jsonb_build_object('status','already_admin','profile',candidate); end if;
    return jsonb_build_object('error','admin_target_changed');
  end if;

  perform 1 from public.profiles p where p.id=p_target for no key update;
  if not found then return jsonb_build_object('error','admin_target_changed'); end if;
  candidate:=skylon_dev.admin_candidate(p_username);
  if candidate ? 'error' then return candidate; end if;
  if (candidate->>'id')::uuid is distinct from p_target then
    return jsonb_build_object('error','admin_target_changed');
  end if;
  if candidate->>'platform_admin'='true' and candidate->>'workspace_member'='true' then
    return jsonb_build_object('status','already_admin','profile',candidate);
  end if;

  update public.profiles set is_admin=true where id=p_target and is_admin is distinct from true;
  insert into skylon_dev.members(user_id,role) values(p_target,'Administrator') on conflict (user_id) do nothing;
  insert into skylon_dev.admin_grants(actor,recipient,username) values(p_actor,p_target,candidate->>'username');
  perform skylon_dev.emit(p_actor,'security','admin_granted',null);
  return jsonb_build_object('status','granted','profile',skylon_dev.admin_candidate(p_username));
end
$$;

create function public.skylon_dev_admin_manage(
  p_action text, p_username text default null, p_target uuid default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare viewer uuid:=auth.uid();
begin
  if not public.skylon_dev_allowed() or not exists(
    select from skylon_dev.members m where m.user_id=viewer and m.role='Owner'
  ) then raise exception 'admin_owner_required' using errcode='42501'; end if;

  if not skylon_dev.limit_request(viewer,'admin_manage',24) then return jsonb_build_object('error','dev_rate'); end if;
  case p_action
    when 'lookup' then return skylon_dev.admin_candidate(p_username);
    when 'grant' then return skylon_dev.grant_admin(viewer,p_username,p_target);
    when 'history' then
      return jsonb_build_object('grants',coalesce((
        select jsonb_agg(jsonb_build_object(
          'username',g.username,'granted_at',g.granted_at,'actor',skylon_dev.person(g.actor)
        ) order by g.id desc)
        from (select * from skylon_dev.admin_grants order by id desc limit 12) g
      ),'[]'::jsonb));
    else return jsonb_build_object('error','dev_invalid');
  end case;
end
$$;

revoke all on function skylon_dev.admin_candidate(text),skylon_dev.grant_admin(uuid,text,uuid)
  from public,anon,authenticated;
revoke all on function public.skylon_dev_admin_manage(text,text,uuid) from public,anon,authenticated;
grant execute on function public.skylon_dev_admin_manage(text,text,uuid) to authenticated;
notify pgrst,'reload schema';
commit;

-- Explicitly authorized initial grant. Resolve handles to Auth IDs using the same checks as the UI.
with owner_account as (select skylon_dev.admin_candidate('SKYLON') as candidate),
     requested_account as (select skylon_dev.admin_candidate('ANGELINA') as candidate)
select '@ANGELINA' as account,
  case when requested_account.candidate ? 'error' then requested_account.candidate
       else skylon_dev.grant_admin(
         (owner_account.candidate->>'id')::uuid,
         'ANGELINA',
         (requested_account.candidate->>'id')::uuid
       )
  end as result
from owner_account cross join requested_account;
