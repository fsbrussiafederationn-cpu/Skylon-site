-- Run against an isolated database configured with the legal center migrations.
begin;

do $$
declare
  viewer uuid := gen_random_uuid();
  other_viewer uuid := gen_random_uuid();
  old_session uuid := gen_random_uuid();
  new_session uuid := gen_random_uuid();
  old_claims text;
  required_documents jsonb;
  consent_document jsonb;
  state jsonb;
begin
  insert into auth.users(id,email) values
    (viewer,viewer||'@example.invalid'),(other_viewer,other_viewer||'@example.invalid');
  insert into auth.sessions(id,user_id,created_at)
  values(old_session,viewer,clock_timestamp()-interval '1 minute');
  old_claims := jsonb_build_object('sub',viewer,'session_id',old_session)::text;
  perform set_config('request.jwt.claims',old_claims,true);
  perform set_config('request.jwt.claim.sub',viewer::text,true);
  select jsonb_agg(jsonb_build_object('id',d->>'id','checksum',d->>'checksum')) into required_documents
  from jsonb_array_elements(public.legal_status()->'documents') d where d->>'kind' in ('offer','privacy');
  select jsonb_agg(jsonb_build_object('id',d->>'id','checksum',d->>'checksum')) into consent_document
  from jsonb_array_elements(public.legal_status()->'documents') d where d->>'kind'='consent';

  set local role authenticated;
  if public.legal_accept(required_documents) is not true then
    raise exception 'Initial consent should remain optional';
  end if;
  perform public.legal_accept(consent_document);
  if public.legal_status()->>'can_revoke_consent' <> 'true' then
    raise exception 'An active consent must be revocable';
  end if;

  perform public.legal_revoke_consent();
  perform public.legal_revoke_consent();
  state := public.legal_status();
  if state->>'allowed' <> 'false' or state->>'consent_required' <> 'true'
      or state->>'sign_in_required' <> 'true' or state->>'can_revoke_consent' <> 'false' then
    raise exception 'Incorrect gate for a withdrawn consent';
  end if;
  begin
    perform public.legal_accept(consent_document);
    raise exception 'The prior session must sign in again';
  exception when insufficient_privilege then null;
  end;
  reset role;

  insert into auth.sessions(id,user_id,created_at) values(new_session,viewer,clock_timestamp());
  perform set_config('request.jwt.claims',jsonb_build_object('sub',viewer,'session_id',new_session)::text,true);
  set local role authenticated;
  state := public.legal_status();
  if state->>'sign_in_required' <> 'false' or state->>'consent_required' <> 'true'
      or public.legal_accept('[]'::jsonb) is not false then
    raise exception 'A fresh login must request explicit consent';
  end if;
  if public.legal_accept(consent_document) is not true then
    raise exception 'Explicit consent in the fresh session did not restore access';
  end if;

  perform set_config('request.jwt.claims',old_claims,true);
  if public.legal_status()->>'allowed' <> 'false' then
    raise exception 'A prior session remained active after reconfirmation';
  end if;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',other_viewer)::text,true);
  perform set_config('request.jwt.claim.sub',other_viewer::text,true);
  if public.legal_status()->>'consent_required' <> 'false'
      or public.legal_accept(required_documents) is not true then
    raise exception 'Withdrawal affected another account';
  end if;
  reset role;
end
$$;

rollback;
