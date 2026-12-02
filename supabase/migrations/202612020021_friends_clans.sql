begin;

create schema skylon_clan_web;
revoke all on schema skylon_clan_web from public, anon, authenticated;

create table skylon_clan_web.roles (
  clan bigint not null,
  member uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('co-leader','elder','member')),
  primary key (clan, member)
);
create table skylon_clan_web.banners (
  clan bigint primary key,
  object_name text not null,
  kind text not null check (kind in ('image','video'))
);
alter table skylon_clan_web.roles enable row level security;
alter table skylon_clan_web.banners enable row level security;
revoke all on skylon_clan_web.roles, skylon_clan_web.banners from public, anon, authenticated;

create function public.skylon_friends_web(p_action text, p_username text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare viewer uuid := auth.uid();
  handle text := lower(ltrim(btrim(coalesce(p_username,'')),'@'));
  person public.profiles;
begin
  if viewer is null then raise exception 'social_forbidden' using errcode='42501'; end if;
  if p_action='list' then return to_jsonb(public.v113_action('friends','','')); end if;
  if p_action is null or p_action not in ('find','send','accept') or handle !~ '^[a-z0-9_]{5,32}$'
    then raise exception 'social_username' using errcode='22023'; end if;
  select * into person from public.profiles p where lower(p.username)=handle
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()));
  if person.id is null then raise exception 'social_missing' using errcode='22023'; end if;
  if person.id=viewer then raise exception 'social_self' using errcode='22023'; end if;
  if p_action='find' then
    return jsonb_build_object('username',person.username,'nickname',person.nickname);
  end if;
  return to_jsonb(public.v113_action(case p_action when 'send' then 'friend' else 'accept' end,
    person.display_id::text,''));
end
$$;
revoke all on function public.skylon_friends_web(text,text) from public, anon, authenticated;
grant execute on function public.skylon_friends_web(text,text) to authenticated;

create function skylon_clan_web.members(p_clan bigint,p_detail jsonb,p_legacy jsonb)
returns jsonb language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(m.value || jsonb_build_object('id',p.id,
    'nickname',coalesce(m.value->>'nickname',m.value->>'name',p.nickname),
    'username',coalesce(m.value->>'username',p.username),
    'avatar_url',coalesce(m.value->>'avatar_url',p.avatar_url)) order by m.position),'[]')
  from jsonb_array_elements(case
    when jsonb_typeof(p_detail->'members')='array' and p_detail->'members'<>'[]'::jsonb then p_detail->'members'
    when p_legacy->>'id'=p_clan::text and jsonb_typeof(p_legacy->'members')='array' then p_legacy->'members'
    else '[]'::jsonb end) with ordinality as m(value,position)
  join public.profiles p on
    p.id=case when m.value->>'id' ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      then (m.value->>'id')::uuid end
    or p.display_id=case when m.value->>'id' ~ '^[0-9]{1,18}$' then (m.value->>'id')::bigint end
$$;
revoke all on function skylon_clan_web.members(bigint,jsonb,jsonb) from public, anon, authenticated;

create function skylon_clan_web.member_role(p_clan bigint,p_detail jsonb,p_legacy jsonb,p_member uuid)
returns text language plpgsql stable set search_path='' as $$
declare member_row jsonb;
  native_role text;
  assigned text;
  legacy_key text;
begin
  select p.display_id::text into legacy_key from public.profiles p where p.id=p_member;
  select value into member_row from jsonb_array_elements(p_detail->'members') where value->>'id'=p_member::text;
  if member_row is null then return null; end if;
  select value->>'role' into native_role from jsonb_array_elements(
    case when p_legacy->>'id'=p_clan::text and jsonb_typeof(p_legacy->'members')='array'
      then p_legacy->'members' else '[]'::jsonb end)
    where value->>'id' in (p_member::text,legacy_key) limit 1;
  native_role := lower(coalesce(native_role,member_row->>'role',''));
  if native_role in ('leader','owner') or
       (p_member=auth.uid() and p_detail->>'own'='true') or
       p_member::text in (p_detail->>'owner_id',p_detail->>'leader_id',p_detail->>'owner',p_detail->>'leader') or
       legacy_key in (p_detail->>'owner_id',p_detail->>'leader_id',p_detail->>'owner',p_detail->>'leader')
    then return 'leader'; end if;
  select r.role into assigned from skylon_clan_web.roles r where r.clan=p_clan and r.member=p_member;
  return coalesce(assigned, case when native_role in ('co-leader','coleader','co_leader') then 'co-leader'
    when native_role='elder' then 'elder' else 'member' end);
end
$$;
revoke all on function skylon_clan_web.member_role(bigint,jsonb,jsonb,uuid) from public, anon, authenticated;

create function public.skylon_clan_banner_leader(p_path text) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare detail jsonb;
begin
  if auth.uid() is null or p_path is null or p_path !~ '^[0-9]{1,16}$' then return false; end if;
  detail := to_jsonb(public.skylon_next('clan',jsonb_build_object('id',p_path::bigint)));
  return coalesce(detail->>'own'='true',false);
end
$$;
revoke all on function public.skylon_clan_banner_leader(text) from public, anon, authenticated;
grant execute on function public.skylon_clan_banner_leader(text) to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('skylon-clan-banners','skylon-clan-banners',true,20971520,
       array['image/jpeg','image/png','image/webp','video/mp4','video/webm'])
on conflict (id) do nothing;
create policy skylon_clan_banner_upload on storage.objects for insert to authenticated
with check (bucket_id='skylon-clan-banners' and name ~ '^[0-9]{1,16}/[0-9a-f-]{36}\.(jpg|png|webp|mp4|webm)$'
  and public.skylon_clan_banner_leader((storage.foldername(name))[1]));
create policy skylon_clan_banner_remove on storage.objects for delete to authenticated
using (bucket_id='skylon-clan-banners' and public.skylon_clan_banner_leader((storage.foldername(name))[1]));
create policy skylon_clan_banner_read on storage.objects for select to authenticated
using (bucket_id='skylon-clan-banners' and public.skylon_clan_banner_leader((storage.foldername(name))[1]));

create function public.skylon_clan_details(p_action text,p_clan bigint,
  p_member uuid default null,p_value text default null,p_object text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare viewer uuid := auth.uid();
  detail jsonb;
  legacy jsonb;
  actor_role text;
  target_role text;
  roster jsonb;
  banner jsonb;
  previous_banner text;
  legacy_result jsonb;
  extension text;
begin
  if viewer is null then raise exception 'social_forbidden' using errcode='42501'; end if;
  if p_action is null or p_action not in ('view','role','avatar','banner','join','leave') or p_clan is null or p_clan<=0
    then raise exception 'clan_input' using errcode='22023'; end if;
  if p_action<>'view' then perform pg_advisory_xact_lock(hashtextextended('skylon-clan:'||p_clan,0)); end if;
  detail := to_jsonb(public.skylon_next('clan',jsonb_build_object('id',p_clan)));
  if detail is null or jsonb_typeof(detail)<>'object' then raise exception 'clan_missing' using errcode='22023'; end if;
  legacy := to_jsonb(public.v113_action('my_clan','',''));
  detail := detail || jsonb_build_object('members',skylon_clan_web.members(p_clan,detail,legacy));
  actor_role := skylon_clan_web.member_role(p_clan,detail,legacy,viewer);
  if p_action='role' then
    target_role := skylon_clan_web.member_role(p_clan,detail,legacy,p_member);
    if p_member=viewer or target_role is null or target_role='leader' or
      p_value is null or p_value not in ('co-leader','elder','member') or
      not coalesce(actor_role='leader' or (actor_role='co-leader' and target_role<>'co-leader' and p_value<>'co-leader'),false)
      then raise exception 'clan_role' using errcode='42501'; end if;
    insert into skylon_clan_web.roles(clan,member,role) values(p_clan,p_member,p_value)
      on conflict (clan,member) do update set role=excluded.role;
  elsif p_action='avatar' then
    if detail->>'own' is distinct from 'true' then raise exception 'clan_leader' using errcode='42501'; end if;
    if p_value is null or length(p_value)>170000 or p_value !~ '^data:image/jpeg;base64,[A-Za-z0-9+/=]+$'
      then raise exception 'clan_media' using errcode='22023'; end if;
    perform public.skylon_next('clan_avatar',jsonb_build_object('image',p_value));
    detail := to_jsonb(public.skylon_next('clan',jsonb_build_object('id',p_clan)));
    detail := detail || jsonb_build_object('members',skylon_clan_web.members(p_clan,detail,legacy));
  elsif p_action='banner' then
    if detail->>'own' is distinct from 'true' then raise exception 'clan_leader' using errcode='42501'; end if;
    if p_object is null or p_object !~ ('^'||p_clan||'/[0-9a-f-]{36}\.(jpg|png|webp|mp4|webm)$')
      or not exists(select from storage.objects where bucket_id='skylon-clan-banners' and name=p_object)
      then raise exception 'clan_media' using errcode='22023'; end if;
    extension := split_part(p_object,'.',2);
    select object_name into previous_banner from skylon_clan_web.banners where clan=p_clan;
    insert into skylon_clan_web.banners(clan,object_name,kind)
      values(p_clan,p_object,case when extension in ('mp4','webm') then 'video' else 'image' end)
      on conflict (clan) do update set object_name=excluded.object_name,kind=excluded.kind;
  elsif p_action='join' then
    if legacy->>'id' ~ '^[1-9][0-9]*$' then raise exception 'clan_already_member' using errcode='22023'; end if;
    perform public.v113_action('join_clan',p_clan::text,'');
    detail := to_jsonb(public.skylon_next('clan',jsonb_build_object('id',p_clan)));
    legacy := to_jsonb(public.v113_action('my_clan','',''));
    if legacy->>'id' is distinct from p_clan::text then raise exception 'clan_join_failed' using errcode='22023'; end if;
    insert into skylon_clan_web.roles(clan,member,role) values(p_clan,viewer,'member')
      on conflict (clan,member) do update set role=excluded.role;
    detail := detail || jsonb_build_object('members',skylon_clan_web.members(p_clan,detail,legacy));
  elsif p_action='leave' then
    if (legacy->>'id') is distinct from p_clan::text then raise exception 'clan_input' using errcode='22023'; end if;
    legacy_result := to_jsonb(public.v113_action('leave_clan','',''));
    legacy := to_jsonb(public.v113_action('my_clan','',''));
    if legacy_result->>'ok'='false' or legacy->>'id'=p_clan::text
      then raise exception 'clan_leave_failed' using errcode='22023'; end if;
    delete from skylon_clan_web.roles where clan=p_clan and member=viewer;
    return jsonb_build_object('left',true);
  end if;
  select coalesce(jsonb_agg(m.value || jsonb_build_object(
    'role',coalesce(skylon_clan_web.member_role(p_clan,detail,legacy,(m.value->>'id')::uuid),'member'))),'[]'::jsonb)
    into roster from jsonb_array_elements(
      case when jsonb_typeof(detail->'members')='array' then detail->'members' else '[]'::jsonb end) m
      where (m.value->>'id') ~ '^[0-9a-fA-F-]{36}$';
  select jsonb_build_object('path',object_name,'kind',kind) into banner from skylon_clan_web.banners where clan=p_clan;
  return detail || jsonb_build_object('id',p_clan,'members',roster,'joined',
    coalesce(legacy->>'id'=p_clan::text,false),'has_clan',coalesce(legacy->>'id' ~ '^[1-9][0-9]*$',false),'banner',banner,
    'previous_banner',previous_banner,'viewer_role',skylon_clan_web.member_role(p_clan,detail,legacy,viewer));
end
$$;
revoke all on function public.skylon_clan_details(text,bigint,uuid,text,text) from public, anon, authenticated;
grant execute on function public.skylon_clan_details(text,bigint,uuid,text,text) to authenticated;
notify pgrst, 'reload schema';
commit;
