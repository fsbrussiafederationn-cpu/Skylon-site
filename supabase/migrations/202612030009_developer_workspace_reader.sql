begin;
set local lock_timeout = '5s';

alter table skylon_dev.owner_reply_access
  add column if not exists workspace_read boolean not null default false;

create or replace function public.skylon_dev_workspace_read(p_action text, p_data jsonb default '{}')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  access_row skylon_dev.owner_reply_access := skylon_dev.require_owner_reply_access(auth.uid());
  section_code text := p_data->>'section';
  entry_row skylon_dev.entries;
  file_row skylon_dev.files;
begin
  if not access_row.workspace_read then
    raise exception 'dev_workspace_read_forbidden' using errcode = '42501';
  end if;
  if not skylon_dev.limit_request(access_row.responder_id,
    case when p_action='file' then 'workspace_delegate_file' else 'workspace_delegate_read' end,
    case when p_action='file' then 30 else 100 end) then
    return jsonb_build_object('error','dev_rate');
  end if;

  begin
    if jsonb_typeof(p_data) is distinct from 'object' or octet_length(p_data::text)>4000 then
      return jsonb_build_object('error','dev_invalid');
    end if;
    case p_action
      when 'list' then
        if section_code is null or section_code not in (
          'general','changelog','tasks','bugs','security','releases','builds','ideas','docs'
        ) then return jsonb_build_object('error','dev_invalid'); end if;
        return skylon_dev.list_entries(section_code,p_data);

      when 'assigned' then
        return (
          select jsonb_build_object('entries',coalesce(
            jsonb_agg(skylon_dev.entry(t) order by t.id desc),'[]'::jsonb))
          from (
            select e.* from skylon_dev.entries e
            where e.section='tasks' and not e.deleted and e.parent is null
              and e.status<>'done' and e.meta->>'assignee'=access_row.responder_id::text
              and e.id < coalesce((p_data->>'before')::bigint,9223372036854775807)
            order by e.id desc limit 50
          ) t
        );

      when 'detail' then
        select * into entry_row from skylon_dev.entries e
        where e.id=(p_data->>'id')::bigint and not e.deleted;
        if not found then return jsonb_build_object('error','dev_entry_access'); end if;
        return jsonb_build_object(
          'entry',skylon_dev.entry(entry_row),
          'comments',coalesce((
            select jsonb_agg(skylon_dev.entry(c) order by c.id)
            from (
              select e.* from skylon_dev.entries e
              where e.parent=entry_row.id and not e.deleted order by e.id desc limit 75
            ) c
          ),'[]'::jsonb),
          'history',coalesce((
            select jsonb_agg((to_jsonb(v)-'entry_id'-'editor') ||
              jsonb_build_object('editor',skylon_dev.person(v.editor)) order by v.revision desc)
            from (
              select r.* from skylon_dev.revisions r
              where r.entry_id=entry_row.id order by r.revision desc limit 50
            ) v
          ),'[]'::jsonb)
        );

      when 'file' then
        select f.* into file_row from skylon_dev.files f
        join skylon_dev.entries e on e.id=f.entry_id and not e.deleted
        where f.id=(p_data->>'id')::uuid;
        if not found then return jsonb_build_object('error','dev_entry_access'); end if;
        select e.section into section_code from skylon_dev.entries e where e.id=file_row.entry_id;
        perform skylon_dev.emit(access_row.responder_id,section_code,'file_read',file_row.entry_id);
        return jsonb_build_object('name',file_row.name,'mime',file_row.mime,'content',encode(file_row.content,'base64'));

      else return jsonb_build_object('error','dev_invalid');
    end case;
  exception when invalid_text_representation or numeric_value_out_of_range
    or invalid_datetime_format or datetime_field_overflow then
    return jsonb_build_object('error','dev_invalid');
  end;
end
$$;

revoke all on function public.skylon_dev_workspace_read(text,jsonb) from public, anon, authenticated;
grant execute on function public.skylon_dev_workspace_read(text,jsonb) to authenticated;

do $$
begin
  update skylon_dev.owner_reply_access g set workspace_read=true
  from public.profiles responder,public.profiles owner_profile,skylon_dev.members owner_member
  where g.responder_id='62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1'
    and responder.id=g.responder_id and lower(responder.username)='skylon_changelog'
    and responder.is_admin is true
    and not (coalesce(responder.is_banned,false) and (responder.ban_until is null or responder.ban_until>now()))
    and exists(select from auth.users u where u.id=g.responder_id and u.email_confirmed_at is not null)
    and owner_profile.id=g.owner_id and lower(owner_profile.username)='skylon'
    and owner_member.user_id=g.owner_id and owner_member.role='Owner'
    and skylon_dev.eligible(g.owner_id);
  if not found then raise exception 'dev_bublik_workspace_grant_missing'; end if;

  insert into skylon_dev.members(user_id,role)
  values('62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1','Developer')
  on conflict (user_id) do nothing;
end
$$;

notify pgrst,'reload schema';
commit;
select 'bublik_workspace_read_ready' as status;
