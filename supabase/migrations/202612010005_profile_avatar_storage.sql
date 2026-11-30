begin;
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('skylon-profile-avatars', 'skylon-profile-avatars', true, 262144, array['image/jpeg']);

create policy skylon_profile_avatar_upload on storage.objects
for insert to authenticated with check (
  bucket_id = 'skylon-profile-avatars'
  and split_part(name, '/', 1) = (select auth.uid())::text
  and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$'
);

create function public.skylon_set_profile_avatar(object_name text)
returns void language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null or object_name is null
    or split_part(object_name, '/', 1) <> viewer::text
    or object_name !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$'
    or not exists (
      select 1 from storage.objects
      where bucket_id = 'skylon-profile-avatars' and name = object_name
    ) then
    raise exception 'Avatar object unavailable' using errcode = '42501';
  end if;
  update public.profiles set avatar_url = 'skylon-storage:' || object_name where id = viewer
    and not (coalesce(is_banned, false) and (ban_until is null or ban_until > now()));
  if not found then raise exception 'Profile unavailable' using errcode = '42501'; end if;
end;
$$;
revoke all on function public.skylon_set_profile_avatar(text) from public, anon, service_role;
grant execute on function public.skylon_set_profile_avatar(text) to authenticated;
commit;
