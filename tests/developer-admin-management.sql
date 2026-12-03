\set ON_ERROR_STOP on
-- Run in a new PostgreSQL test database.
\ir developer-admin-admission.sql

-- Start with ANGELINA confirmed and without existing administrator rights.
update public.profiles set is_admin=false where username='ANGELINA';
delete from skylon_dev.members where user_id='22222222-2222-4222-8222-222222222222';
\ir ../supabase/migrations/202612030004_workspace_admin_management.sql

begin;
select pg_temp.expect((select is_admin and gold=1200 and skycoin=350 from public.profiles where username='ANGELINA'),
  'Initial ANGELINA provision failed or altered balances');
select pg_temp.expect((select role='Administrator' from skylon_dev.members where user_id='22222222-2222-4222-8222-222222222222'),
  'Initial provision did not enroll ANGELINA');
select pg_temp.expect((select count(*)=1 from skylon_dev.admin_grants where username='ANGELINA'),'Initial grant was not logged');
select pg_temp.expect(not has_function_privilege('anon','public.skylon_dev_admin_manage(text,text,uuid)','execute'),'Anonymous can use the grant endpoint');
select pg_temp.expect(not has_schema_privilege('authenticated','skylon_dev','usage'),'Internal granting helper is exposed');

set local request.jwt.claims='{"role":"authenticated","aal":"aal1"}';
set local request.jwt.claim.sub='22222222-2222-4222-8222-222222222222';
set local role authenticated;
select pg_temp.expect(public.skylon_dev_allowed(),'New full admin did not gain workspace access');
do $$ begin
  perform public.skylon_dev_admin_manage('grant','scout','33333333-3333-4333-8333-333333333333');
  raise exception 'An administrator without the Owner role could appoint an admin';
exception when insufficient_privilege then
  if sqlerrm<>'admin_owner_required' then raise; end if;
end $$;

set local request.jwt.claim.sub='11111111-1111-4111-8111-111111111111';
select pg_temp.expect(public.skylon_dev_admin_manage('lookup',' @SCOUT ')->>'id'='33333333-3333-4333-8333-333333333333','Owner lookup failed');
select pg_temp.expect(public.skylon_dev_admin_manage('grant','scout','22222222-2222-4222-8222-222222222222')->>'error'='admin_target_changed',
  'Selecting another user ID bypassed the lookup');
select pg_temp.expect(public.skylon_dev_admin_manage('grant','scout','33333333-3333-4333-8333-333333333333')->>'status'='granted',
  'Authorized grant failed');
select pg_temp.expect(public.skylon_dev_admin_manage('grant','scout','33333333-3333-4333-8333-333333333333')->>'status'='already_admin',
  'Repeated grant was not idempotent');
select pg_temp.expect(jsonb_array_length(public.skylon_dev_admin_manage('history')->'grants')=2,'Grant history was not written exactly once');
reset role;

update public.profiles set is_admin=false where id=auth.uid();
set local role authenticated;
do $$ begin
  perform public.skylon_dev_admin_manage('lookup','scout');
  raise exception 'Revoked Owner could query administrators';
exception when insufficient_privilege then
  if sqlerrm<>'admin_owner_required' then raise; end if;
end $$;
rollback;
select 'Developer Workspace Owner-only administrator management passed' as result;
