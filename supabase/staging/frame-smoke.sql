begin;
do $$
declare
  viewer uuid := gen_random_uuid();
  other_user uuid := gen_random_uuid();
begin
  insert into auth.users(id,email) values
    (viewer,viewer || '@example.invalid'), (other_user,other_user || '@example.invalid');
  update public.profiles set level=300 where id=viewer;
  update public.profiles set level=301 where id=viewer;
  update public.profiles set level=1 where id=viewer;

  perform set_config('request.jwt.claim.sub',viewer::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',viewer)::text,true);
  set local role authenticated;
  if jsonb_array_length(public.competition_inventory()) <> 19
    or public.competition_sync_frames() <> 0 then
    raise exception 'Automatic grant, idempotency or permanence failed';
  end if;
  perform public.competition_select_frame(20);
  if (public.competition_progression()->>'selected')::integer is distinct from 20 then
    raise exception 'Selected frame not persisted';
  end if;
  begin
    perform public.competition_select_frame(9);
    raise exception 'Frame without a threshold was granted';
  exception when insufficient_privilege then null;
  end;
  reset role;

  perform set_config('request.jwt.claim.sub',other_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',other_user)::text,true);
  set local role authenticated;
  if jsonb_array_length(public.competition_inventory()) <> 0
    or public.competition_progression()->>'selected' is not null then
    raise exception 'Frame ownership leaked across accounts';
  end if;
  reset role;
end;
$$;
rollback;
\echo 'Automatic frame awards and active-frame checks passed.'
