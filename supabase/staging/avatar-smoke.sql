begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  object_path text := owner_id || '/' || gen_random_uuid() || '.jpg';
begin
  insert into auth.users(id,email) values
    (owner_id,owner_id || '@example.invalid'), (other_id,other_id || '@example.invalid');
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',owner_id)::text,true);
  set local role authenticated;
  begin
    insert into storage.objects(bucket_id,name)
    values ('skylon-profile-avatars', other_id || '/' || gen_random_uuid() || '.jpg');
    raise exception 'Cross-account upload accepted';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.skylon_set_profile_avatar(object_path);
    raise exception 'Missing object accepted';
  exception when insufficient_privilege then null;
  end;
  insert into storage.objects(bucket_id,name) values ('skylon-profile-avatars',object_path);
  perform public.skylon_set_profile_avatar(object_path);
  if (select avatar_url from public.profiles where id=owner_id)
    is distinct from 'skylon-storage:' || object_path then
    raise exception 'Profile avatar pointer missing';
  end if;
  reset role;
  perform set_config('request.jwt.claim.sub',other_id::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',other_id)::text,true);
  set local role authenticated;
  begin
    perform public.skylon_set_profile_avatar(object_path);
    raise exception 'Another user could set the avatar pointer';
  exception when insufficient_privilege then null;
  end;
  reset role;
end;
$$;
rollback;
