begin;
do $$
declare
  viewer uuid := gen_random_uuid();
  manager uuid := gen_random_uuid();
  choices jsonb;
begin
  insert into auth.users(id,email) values
    (viewer,viewer||'@example.invalid'),(manager,manager||'@example.invalid');
  update public.profiles set gold=42, level=20, xp=8 where id=viewer;
  insert into skylon_competition.inventory(owner_id,category,title,rarity,source,reference)
    values (viewer,'gifts','Existing gift','test','test','existing-gift'),
           (viewer,'medals','Existing medal','test','test','existing-medal');
  update public.profiles set is_admin=true where id=manager;
  perform set_config('request.jwt.claim.sub',viewer::text,true);
  perform set_config('request.path','/rpc/competition_collection',true);
  set local role authenticated;
  begin
    perform public.skylon_legal_pre_request();
    raise exception 'Unauthorised REST access granted';
  exception when insufficient_privilege then null;
  end;
  if exists (select from public.profiles where id=viewer) then raise exception 'Profile RLS bypass'; end if;
  begin
    perform public.legal_admin_publish('offer','forged','forged',now(),true);
    raise exception 'Publication access bypass';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.path','/rpc/legal_status',true);
  perform public.skylon_legal_pre_request();
  if public.legal_status()->>'allowed' <> 'false' then raise exception 'Unaccepted legal status incorrect'; end if;
  select jsonb_agg(jsonb_build_object('id',d->>'id','checksum',d->>'checksum')) into choices
    from jsonb_array_elements(public.legal_status()->'documents') d where d->>'kind'<>'consent';
  begin
    perform public.legal_accept(jsonb_build_array(jsonb_build_object('id',choices->0->>'id','checksum','forged')));
    raise exception 'Forged checksum accepted';
  exception when invalid_parameter_value then null;
  end;
  if not public.legal_accept(choices) or not public.legal_accept(choices) then
    raise exception 'Offer and privacy should be sufficient and repeatable';
  end if;
  select jsonb_agg(jsonb_build_object('id',d->>'id','checksum',d->>'checksum')) into choices
    from jsonb_array_elements(public.legal_status()->'documents') d where d->>'kind'='consent';
  perform public.legal_accept(choices);
  perform public.legal_revoke_consent();
  if public.legal_status()->>'allowed' <> 'true' then raise exception 'Optional withdrawal locked account'; end if;
  if (select count(*) from jsonb_array_elements(public.competition_inventory()) as item
      where item->>'source'='test') <> 2 then
    raise exception 'Existing inventory was not preserved';
  end if;
  perform public.legal_request_deletion();
  perform public.legal_request_deletion();
  reset role;
  if (select count(*) from public.legal_acceptances where user_id=viewer) <> 3
    or (select count(*) from public.legal_deletion_requests where user_id=viewer) <> 1 then
    raise exception 'Repeat operation created duplicate records';
  end if;
  if not exists(select from public.profiles where id=viewer and gold=42 and level=20 and xp=8) then
    raise exception 'Profile values changed';
  end if;

  perform set_config('request.jwt.claim.sub',manager::text,true);
  set local role authenticated;
  perform public.legal_admin_publish('offer','test-minor','Test nonmaterial replacement',now()+interval '12 hours',false);
  perform public.legal_admin_publish('offer','test-future','Test replacement',now()+interval '1 day',true);
  if public.legal_admin_history()->'documents' is null then raise exception 'Missing admin history'; end if;
  reset role;
  update public.legal_documents set effective_at=now()-interval '2 seconds' where version='test-minor';
  perform set_config('request.jwt.claim.sub',viewer::text,true);
  set local role authenticated;
  if public.legal_status()->>'allowed' <> 'true' then raise exception 'Minor revision triggered reacceptance'; end if;
  reset role;
  update public.legal_documents set effective_at=now()-interval '1 second' where version='test-future';
  perform set_config('request.jwt.claim.sub',viewer::text,true);
  set local role authenticated;
  if public.legal_status()->>'allowed' <> 'false' then raise exception 'Mandatory revision did not block access'; end if;
  reset role;
  if (select count(*) from public.legal_acceptances where user_id=viewer) <> 3 then
    raise exception 'Publishing erased acceptance history';
  end if;
end;
$$;
rollback;
