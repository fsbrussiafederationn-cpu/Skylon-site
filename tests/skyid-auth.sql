\set ON_ERROR_STOP on
-- Run against an isolated database with the existing profiles trigger and the SkyID migration applied.
begin;
create function pg_temp.check_skyid(ok boolean,note text) returns void language plpgsql as $$
begin
  if ok is distinct from true then raise exception '%',note; end if;
end
$$;

select pg_temp.check_skyid(not has_function_privilege('anon','public.skylon_skyid_start(text,text,uuid,text,text)','execute'),
  'Anonymous clients can create trusted challenges');
select pg_temp.check_skyid(not has_function_privilege('authenticated','public.skylon_skyid_verify(uuid,text,text,uuid)','execute'),
  'Authenticated clients can obtain private credential metadata');

set role service_role;
select (public.skylon_skyid_start('register','NimbusSkyIdTest',null,repeat('a',64),repeat('b',64))->>'id') as ticket \gset
select pg_temp.check_skyid(public.skylon_skyid_verify(:'ticket',repeat('a',64),repeat('d',64),null)->>'state'='waiting',
  'Registration proceeded before Telegram');
select pg_temp.check_skyid(public.skylon_skyid_bot(:'ticket',401,repeat('d',64))->>'state'='ready','Could not bind challenge');
select pg_temp.check_skyid(public.skylon_skyid_bot(:'ticket',402,repeat('d',64))->>'state'='chat','Second chat replaced the first');
select pg_temp.check_skyid(public.skylon_skyid_verify(:'ticket',repeat('x',64),repeat('d',64),null)->>'state'='expired',
  'A different browser can use the challenge');
select pg_temp.check_skyid(public.skylon_skyid_verify(:'ticket',repeat('a',64),repeat('e',64),null)->>'state'='code','Invalid code accepted');
select public.skylon_skyid_verify(:'ticket',repeat('a',64),repeat('d',64),null) as signup \gset
select pg_temp.check_skyid(:'signup'::jsonb->>'state'='register','Valid code was rejected');
select pg_temp.check_skyid(public.skylon_skyid_verify(:'ticket',repeat('a',64),repeat('d',64),null)->>'state'='expired','Replay accepted');
reset role;

insert into auth.users(id,email,aud,role,raw_app_meta_data,raw_user_meta_data)
values ('e082de3e-80f8-472c-98a4-4a2eaefa647a',:'signup'::jsonb->>'email','authenticated','authenticated',
  '{}'::jsonb,'{}');
update auth.users set raw_app_meta_data=jsonb_build_object('skylon_skyid_enrollment',:'ticket')
where id='e082de3e-80f8-472c-98a4-4a2eaefa647a';
set constraints skylon_skyid_registration immediate;
select pg_temp.check_skyid(exists(select from public.profiles where id='e082de3e-80f8-472c-98a4-4a2eaefa647a'
  and custom_id='NimbusSkyIdTest' and nickname='NimbusSkyIdTest'),'New profile does not use requested SkyID');
select pg_temp.check_skyid(exists(select from skylon_skyid.accounts where owner='e082de3e-80f8-472c-98a4-4a2eaefa647a'
  and telegram_id=401 and password_salt is not null),'Telegram and credential binding not saved');

set role service_role;
select pg_temp.check_skyid(public.skylon_skyid_start('register','nimbusskyidtest',null,repeat('a',64),repeat('b',64))->>'state'='taken',
  'A case variant can steal an existing SkyID');
select (public.skylon_skyid_start('login','nimbusskyidtest',null,repeat('a',64),repeat('b',64))->>'id') as login \gset
select pg_temp.check_skyid(public.skylon_skyid_bot(:'login',402,repeat('d',64))->>'state'='chat','Login code sent to wrong Telegram');
select pg_temp.check_skyid(public.skylon_skyid_bot(:'login',401,repeat('d',64))->>'state'='ready','Login code could not be issued');
reset role;
update skylon_skyid.challenges set expires_at=now()-interval '1 second' where id=:'login';
set role service_role;
select pg_temp.check_skyid(public.skylon_skyid_verify(:'login',repeat('a',64),repeat('d',64),null)->>'state'='expired',
  'Expired code accepted');
reset role;
rollback;
select 'SkyID access controls, code lifecycle, and profile creation passed' as result;
