\set ON_ERROR_STOP on
-- Run in a new PostgreSQL test database.
\ir developer-workspace.sql

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() in ('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222')
$$;
insert into auth.users(id,email,email_confirmed_at)
values ('62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1','bublik@example.test',now());
insert into public.profiles(id,nickname,username,is_admin)
values ('62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1','Bublik','SKYLON_CHANGELOG',true);
insert into skylon_dev.entries(section,author,title,body,updated_at)
values ('general','11111111-1111-4111-8111-111111111111','','@SKYLON_CHANGELOG old',now()-interval '1 hour');

\ir ../supabase/migrations/202612030008_developer_owner_replies.sql
\ir ../supabase/migrations/202612030008_developer_owner_replies.sql

begin;
select pg_temp.expect((select count(*)=1 from skylon_dev.owner_reply_access),'Provisioning is not idempotent');
select pg_temp.expect(not has_function_privilege('anon','public.skylon_dev_owner_prompts()','execute')
  and not has_table_privilege('authenticated','skylon_dev.owner_reply_access','insert')
  and not has_function_privilege('authenticated','skylon_dev.require_owner_reply_access(uuid)','execute'),
  'Clients can reach private grants or anonymous prompts');

set local request.jwt.claims='{"role":"authenticated","aal":"aal1"}';
set local request.jwt.claim.sub='11111111-1111-4111-8111-111111111111';
set local role authenticated;
select pg_temp.expect(public.skylon_dev_allowed(),'Owner workspace access changed');
select public.skylon_dev_command('save','{"section":"general","body":"Private owner discussion"}');
select public.skylon_dev_command('save','{"section":"general","body":"@SKYLON_CHANGELOG_suffix not a mention"}');
select public.skylon_dev_command('save','{"section":"changelog","title":"Private","body":"@SKYLON_CHANGELOG private changelog","status":"published","meta":{"version":"2.10","category":"FIX","area":"Chat"}}');
select (public.skylon_dev_command('save','{"section":"general","body":"@skylon_changelog Test question?"}')->>'id')::bigint as owner_prompt \gset
do $$ begin
  perform public.skylon_dev_owner_prompts();
  raise exception 'Unassigned account used the dedicated API';
exception when insufficient_privilege then
  if sqlerrm<>'dev_owner_reply_forbidden' then raise; end if;
end $$;

set local request.jwt.claim.sub='22222222-2222-4222-8222-222222222222';
select public.skylon_dev_command('save','{"section":"general","body":"@SKYLON_CHANGELOG Other author"}');
reset role;

set local request.jwt.claim.sub='62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1';
set local role authenticated;
select pg_temp.expect(not public.is_admin() and not public.skylon_dev_allowed(),
  'Owner replies opened the main workspace or admin routes');
select pg_temp.expect(jsonb_array_length(public.skylon_dev_owner_prompts()->'messages')=1
  and public.skylon_dev_owner_prompts()#>>'{messages,0,id}'=:'owner_prompt'
  and public.skylon_dev_owner_prompts()#>>'{messages,0,body}'='@skylon_changelog Test question?',
  'An unrelated author, old message, different section or non-mention was exposed');
select pg_temp.expect(public.skylon_dev_reply_to_owner(:owner_prompt,now()-interval '1 second','Stale')->>'error'='dev_owner_reply_unavailable',
  'An outdated snapshot is accepted');
select pg_temp.expect(public.skylon_dev_reply_to_owner(999999,now(),'Unknown target')->>'error'='dev_owner_reply_unavailable',
  'An arbitrary parent is accepted');
select ((public.skylon_dev_owner_prompts()#>>'{messages,0,updated_at}')) as parent_updated \gset
select (public.skylon_dev_reply_to_owner(:owner_prompt,:'parent_updated','Bublik test reply') ->>'id') as reply_id \gset
select pg_temp.expect(public.skylon_dev_reply_to_owner(:owner_prompt,:'parent_updated','Repeat') ->>'id'=:'reply_id',
  'Retry inserted a second reply');
select pg_temp.expect(public.skylon_dev_owner_prompts()->'messages'='[]'::jsonb,
  'Answered messages still appear as pending');
reset role;
select pg_temp.expect((select count(*)=1 and bool_and(section='general' and body='Bublik test reply'
  and author='62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1') from skylon_dev.entries where parent=:owner_prompt),
  'Reply is missing or attributed to the wrong account');

set local request.jwt.claim.sub='11111111-1111-4111-8111-111111111111';
set local role authenticated;
select pg_temp.expect(public.skylon_dev_command('detail',jsonb_build_object('id',:reply_id))
  #>>'{entry,author,name}'='Bublik','The owner cannot see the attributed reply');
select (public.skylon_dev_command('save',jsonb_build_object('section','general','parent',:reply_id,'body','Follow-up'))->>'id')::bigint as follow_up \gset
reset role;

set local request.jwt.claim.sub='62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1';
set local role authenticated;
select pg_temp.expect(public.skylon_dev_owner_prompts()#>>'{messages,0,id}'=:'follow_up',
  'An owner reply to Bublik is missing');
reset role;
insert into auth.mfa_factors values(auth.uid(),'verified');
set local role authenticated;
do $$ begin
  perform public.skylon_dev_owner_prompts();
  raise exception 'Password-only session read owner prompts after enabling MFA';
exception when insufficient_privilege then
  if sqlerrm<>'mfa_required' then raise; end if;
end $$;
reset role;

delete from skylon_dev.owner_reply_access where responder_id=auth.uid();
set local request.jwt.claims='{"role":"authenticated","aal":"aal2"}';
set local role authenticated;
do $$ begin
  perform public.skylon_dev_owner_prompts();
  raise exception 'Revoked account reads new prompts';
exception when insufficient_privilege then
  if sqlerrm<>'dev_owner_reply_forbidden' then raise; end if;
end $$;
rollback;
select 'Scoped owner reply tests passed' as result;
