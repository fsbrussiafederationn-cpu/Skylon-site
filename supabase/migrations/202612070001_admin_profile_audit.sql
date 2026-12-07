begin;
create function public.skylon_admin_profile_edit(p_user uuid,p_action text,p_value jsonb default 'null'::jsonb)
returns void language plpgsql security definer set search_path='' as $$
declare
  actor uuid := auth.uid();
  target public.profiles;
  actor_name text;
  val text := p_value #>> '{}';
  note text;
  amount bigint;
  balance bigint;
  days integer;
  reason text;
begin
  if actor is null or public.is_admin() is distinct from true
     or skylon_legal.has_access() is distinct from true then
    raise exception 'admin_profile_forbidden' using errcode='42501';
  end if;
  perform public.skylon_require_mfa();
  if p_user is null or p_action is null or pg_column_size(p_value)>8192 then
    raise exception 'admin_profile_invalid' using errcode='22023';
  end if;
  select * into target from public.profiles where id=p_user for update;
  if not found then raise exception 'admin_profile_not_found' using errcode='22023'; end if;
  select nickname into actor_name from public.profiles where id=actor;
  actor_name := coalesce(actor_name,'Admin');

  case p_action
  when 'nick' then
    if jsonb_typeof(p_value) is distinct from 'string' or char_length(btrim(val)) not between 1 and 120 then
      raise exception 'admin_profile_invalid' using errcode='22023'; end if;
    update public.profiles set nickname=btrim(val) where id=p_user;
    note := format('%s → %s',target.nickname,btrim(val));
  when 'color' then
    if coalesce(val,'') !~ '^#[0-9a-fA-F]{6}$' then raise exception 'admin_profile_invalid' using errcode='22023'; end if;
    update public.profiles set name_color=val where id=p_user;
    note := val;
  when 'banner' then
    if jsonb_typeof(p_value) is distinct from 'string' or char_length(val)>2048
       or (val<>'' and val !~* '^https://[^[:space:][:cntrl:]]+$') then
      raise exception 'admin_profile_invalid' using errcode='22023'; end if;
    update public.profiles set banner_url=val where id=p_user;
    note := case when val='' then 'Удалён' else 'Обновлён' end;
  when 'medal' then
    if coalesce(val,'') !~ '^[0-5]$' then raise exception 'admin_profile_invalid' using errcode='22023'; end if;
    update public.profiles set prestige=val::integer where id=p_user;
    note := val;
  when 'id' then
    if coalesce(val,'') !~ '^[A-Za-z0-9]{1,32}$' then raise exception 'admin_profile_invalid' using errcode='22023'; end if;
    perform public.skylon_set_custom_id(p_user,val);
    if not exists(select 1 from public.profiles where id=p_user and lower(custom_id)=lower(val)) then
      raise exception 'admin_profile_id_not_saved' using errcode='22023'; end if;
    note := format('Новый ID: %s',val);
  when 'gold' then
    if jsonb_typeof(p_value) is distinct from 'number' or coalesce(val,'') !~ '^-?[0-9]{1,15}$' or val='0' then
      raise exception 'admin_profile_invalid' using errcode='22023'; end if;
    amount := val::bigint;
    update public.profiles set gold=greatest(0,coalesce(gold,0)+amount) where id=p_user returning gold into balance;
    note := format('%s → %s G',coalesce(target.gold,0),balance);
  when 'verify', 'premium' then
    if jsonb_typeof(p_value) is distinct from 'boolean' then raise exception 'admin_profile_invalid' using errcode='22023'; end if;
    if p_action='verify' then update public.profiles set is_verified=val::boolean where id=p_user;
    else update public.profiles set is_premium=val::boolean where id=p_user; end if;
    note := case when val::boolean then 'Выдано' else 'Снято' end;
  when 'ban' then
    reason := p_value->>'reason';
    if coalesce(reason,'') not in ('1001','4001') or coalesce(p_value->>'days','') not in ('1','7','30','9999') then
      raise exception 'admin_profile_invalid' using errcode='22023'; end if;
    days := (p_value->>'days')::integer;
    update public.profiles set is_banned=true,ban_reason=reason,banned_by=actor_name,
      ban_until=case when days=9999 then timestamptz '2099-12-31 00:00:00+00' else now()+make_interval(days=>days) end where id=p_user;
    note := format('Код %s · %s',reason,case when days=9999 then 'навсегда' else days::text||' дн.' end);
  when 'unban' then
    update public.profiles set is_banned=false,ban_reason=null,ban_until=null,banned_by=null where id=p_user;
    note := 'Разбанен';
  else
    raise exception 'admin_profile_invalid' using errcode='22023';
  end case;

  insert into public.admin_logs(admin_id,admin_nickname,target_user_id,target_nickname,action_type,details)
    values(actor,actor_name,p_user,coalesce(target.nickname,'Без ника'),p_action,note);
end;
$$;
revoke all on function public.skylon_admin_profile_edit(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.skylon_admin_profile_edit(uuid,text,jsonb) to authenticated;
-- Older clients can still submit direct writes allowed by RLS. Audit those
-- atomically too; the definer RPC above writes its own operation-specific entry.
create function public.skylon_audit_direct_profile_edit()
returns trigger language plpgsql security definer set search_path='' as $$
declare
  actor uuid := auth.uid();
begin
  if actor is null or public.is_admin() is distinct from true then return new; end if;
  insert into public.admin_logs(admin_id,admin_nickname,target_user_id,target_nickname,action_type,details)
    values(actor,coalesce((select nickname from public.profiles where id=actor),'Admin'),
      new.id,coalesce(old.nickname,'Без ника'),'profile_edit','Изменение профиля через прежний интерфейс');
  return new;
end;
$$;
revoke all on function public.skylon_audit_direct_profile_edit() from public,anon,authenticated;
create trigger skylon_audit_direct_profile_edit
after update of nickname,name_color,banner_url,prestige,custom_id,gold,is_verified,is_premium,is_banned,ban_reason,ban_until,banned_by
on public.profiles for each row
when (current_user = 'authenticated' and
  row(old.nickname,old.name_color,old.banner_url,old.prestige,old.custom_id,old.gold,old.is_verified,old.is_premium,old.is_banned,old.ban_reason,old.ban_until,old.banned_by)
  is distinct from
  row(new.nickname,new.name_color,new.banner_url,new.prestige,new.custom_id,new.gold,new.is_verified,new.is_premium,new.is_banned,new.ban_reason,new.ban_until,new.banned_by))
execute function public.skylon_audit_direct_profile_edit();

notify pgrst, 'reload schema';
commit;
