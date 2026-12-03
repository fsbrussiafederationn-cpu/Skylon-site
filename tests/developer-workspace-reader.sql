\set ON_ERROR_STOP on
-- Run in a new PostgreSQL test database.
\ir developer-owner-replies.sql
\ir ../supabase/migrations/202612030009_developer_workspace_reader.sql
\ir ../supabase/migrations/202612030009_developer_workspace_reader.sql

begin;
select pg_temp.expect(not has_function_privilege('anon','public.skylon_dev_workspace_read(text,jsonb)','execute')
  and not has_table_privilege('authenticated','skylon_dev.owner_reply_access','update'),
  'Anonymous access or client-side self-grant is possible');
select pg_temp.expect((select role='Developer' from skylon_dev.members
  where user_id='62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1'),'Bublik is missing from task assignees');

insert into skylon_dev.entries (section,author,title,body)
select section,'11111111-1111-4111-8111-111111111111',section,'Workspace fixture'
from unnest(array['general','changelog','tasks','bugs','security','releases','builds','ideas','docs']) as section;

set local request.jwt.claims='{"role":"authenticated","aal":"aal1"}';
set local request.jwt.claim.sub='11111111-1111-4111-8111-111111111111';
set local role authenticated;
select (public.skylon_dev_command('save','{"section":"tasks","title":"Assigned fixture","body":"Review","status":"planned","meta":{"assignee":"62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1","priority":"High"}}')->>'id')::bigint as assigned_id \gset
select public.skylon_dev_command('save','{"section":"tasks","title":"Completed fixture","body":"Done","status":"done","meta":{"assignee":"62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1","priority":"Low"}}');
select public.skylon_dev_command('save',jsonb_build_object('section','tasks','parent',:assigned_id,'body','Task comment'));
reset role;

insert into skylon_dev.files(owner,entry_id,name,mime,slot,content)
values ('11111111-1111-4111-8111-111111111111',:assigned_id,'brief.txt','text/plain','file',convert_to('Test brief','UTF8'))
returning id as attachment_id \gset
insert into skylon_dev.files(owner,name,mime,slot,content)
values ('11111111-1111-4111-8111-111111111111','draft.txt','text/plain','file',convert_to('Draft','UTF8'))
returning id as draft_id \gset

set local request.jwt.claim.sub='22222222-2222-4222-8222-222222222222';
set local role authenticated;
select pg_temp.expect(public.skylon_dev_allowed(),'Normal workspace permission changed');
do $$ begin
  perform public.skylon_dev_workspace_read('list','{"section":"tasks"}');
  raise exception 'An unassigned administrator used the delegated API';
exception when insufficient_privilege then
  if sqlerrm<>'dev_owner_reply_forbidden' then raise; end if;
end $$;

set local request.jwt.claim.sub='62138e1b-bc15-4d5d-bedd-d8a4e4d3c9d1';
select pg_temp.expect(not public.is_admin() and not public.skylon_dev_allowed(),
  'Read delegation granted platform or workspace write privileges');
select pg_temp.expect(bool_and(jsonb_array_length(public.skylon_dev_workspace_read('list',
  jsonb_build_object('section',section))->'entries')>0),'Some workspace sections cannot be opened')
from unnest(array['general','changelog','tasks','bugs','security','releases','builds','ideas','docs']) as section;
select pg_temp.expect(public.skylon_dev_workspace_read('list','{"section":"profiles"}')->>'error'='dev_invalid',
  'An outside section can be accessed');
select pg_temp.expect(public.skylon_dev_workspace_read('save','{"section":"general","body":"No"}')->>'error'='dev_invalid',
  'A delegated reader can write');
select pg_temp.expect(jsonb_array_length(public.skylon_dev_workspace_read('assigned')->'entries')=1
  and public.skylon_dev_workspace_read('assigned')#>>'{entries,0,id}'=:'assigned_id',
  'Active assignments are missing or include completed/unassigned tasks');
select pg_temp.expect(public.skylon_dev_workspace_read('detail',jsonb_build_object('id',:assigned_id))
  #>>'{comments,0,body}'='Task comment','Task comments are inaccessible');
select pg_temp.expect(public.skylon_dev_workspace_read('file',jsonb_build_object('id',:'attachment_id'))
  ->>'content'=encode(convert_to('Test brief','UTF8'),'base64'),'Visible attachment is inaccessible');
select pg_temp.expect(public.skylon_dev_workspace_read('file',jsonb_build_object('id',:'draft_id'))
  ->>'error'='dev_entry_access','A draft attachment is exposed');

reset role;
insert into auth.mfa_factors values(auth.uid(),'verified');
set local role authenticated;
do $$ begin
  perform public.skylon_dev_workspace_read('assigned');
  raise exception 'A password-only session read assigned tasks with MFA enabled';
exception when insufficient_privilege then
  if sqlerrm<>'mfa_required' then raise; end if;
end $$;
reset role;

update skylon_dev.owner_reply_access set workspace_read=false where responder_id=auth.uid();
set local request.jwt.claims='{"role":"authenticated","aal":"aal2"}';
set local role authenticated;
do $$ begin
  perform public.skylon_dev_workspace_read('assigned');
  raise exception 'Revoked session still has read access';
exception when insufficient_privilege then
  if sqlerrm<>'dev_workspace_read_forbidden' then raise; end if;
end $$;
select pg_temp.expect(public.skylon_dev_owner_prompts() ? 'messages',
  'Revoking delegated read privileges disabled separate chat replies');
rollback;
select 'Delegated workspace reader checks passed' as result;
