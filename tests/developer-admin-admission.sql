\set ON_ERROR_STOP on
-- Run in a new PostgreSQL test database.
\ir developer-workspace.sql

-- Model accounts using verified Auth addresses different from the first migration's seed.
update public.profiles set username='SKYLON' where id='11111111-1111-4111-8111-111111111111';
update public.profiles set username='ANGELINA' where id='22222222-2222-4222-8222-222222222222';
update auth.users set email=split_part(email,'@',1)||'@test.invalid' where email is not null;
delete from skylon_dev.members;

-- If two profiles match a handle, neither may be enrolled.
update public.profiles set username='angelina' where id='33333333-3333-4333-8333-333333333333';
\ir ../supabase/migrations/202612030003_developer_workspace_admins.sql
select pg_temp.expect((select count(*)=1 and min(role)='Owner' from skylon_dev.members),'Duplicate handle was enrolled');

-- Confirmation and platform role are independent checks.
update public.profiles set username='scout' where id='33333333-3333-4333-8333-333333333333';
update auth.users set email_confirmed_at=null where id='22222222-2222-4222-8222-222222222222';
\ir ../supabase/migrations/202612030003_developer_workspace_admins.sql
select pg_temp.expect((select count(*)=1 from skylon_dev.members),'Unconfirmed auth account enrolled');
update auth.users set email_confirmed_at=now() where id='22222222-2222-4222-8222-222222222222';
update public.profiles set is_admin=false where id='22222222-2222-4222-8222-222222222222';
\ir ../supabase/migrations/202612030003_developer_workspace_admins.sql
select pg_temp.expect((select count(*)=1 from skylon_dev.members),'Nonadmin enrolled');
select pg_temp.expect((select not is_admin from public.profiles where id='22222222-2222-4222-8222-222222222222'),'Platform admin grant was changed');

-- A confirmed existing platform administrator can be admitted, even after changing email.
update public.profiles set is_admin=true where id='22222222-2222-4222-8222-222222222222';
\ir ../supabase/migrations/202612030003_developer_workspace_admins.sql
select pg_temp.expect((select count(*)=2 from skylon_dev.members),'Two existing admins were not enrolled');
\ir ../supabase/migrations/202612030003_developer_workspace_admins.sql
select pg_temp.expect((select count(*)=2 from skylon_dev.members),'Repeated admission changed membership');

begin;
set local request.jwt.claims='{"role":"authenticated","aal":"aal1"}';
set local request.jwt.claim.sub='22222222-2222-4222-8222-222222222222';
set local role authenticated;
select pg_temp.expect(public.skylon_dev_allowed(),'New member cannot see the workspace');
rollback;
select 'Developer Workspace administrator admission passed' as result;
