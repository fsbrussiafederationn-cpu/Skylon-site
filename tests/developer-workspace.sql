\set ON_ERROR_STOP on
-- Run in a new PostgreSQL database.
\ir ruler-season.sql
alter table auth.users add column email text, add column email_confirmed_at timestamptz;
update auth.users set email='skylon.verified@gmail.com',email_confirmed_at=now() where id='11111111-1111-4111-8111-111111111111';
update auth.users set email='angelinaskylona@gmail.com',email_confirmed_at=now() where id='22222222-2222-4222-8222-222222222222';
update auth.users set email='outsider@example.test',email_confirmed_at=now() where id='33333333-3333-4333-8333-333333333333';
update public.profiles set is_admin=true where id='22222222-2222-4222-8222-222222222222';
create publication supabase_realtime;
\ir ../supabase/migrations/202612030002_developer_workspace.sql

begin;
select pg_temp.expect(not has_function_privilege('anon','public.skylon_dev_command(text,jsonb)','execute'),'Anonymous has API access');
select pg_temp.expect(not has_schema_privilege('authenticated','skylon_dev','usage'),'Private schema is exposed');
select pg_temp.expect(not has_table_privilege('authenticated','skylon_dev.files','select'),'Clients can read raw attachments');
select pg_temp.expect(exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
  and schemaname='public' and tablename='skylon_dev_signals'),'Realtime table not published');

set local request.jwt.claims='{"role":"authenticated","aal":"aal1"}';
set local request.jwt.claim.sub='11111111-1111-4111-8111-111111111111';
set local role authenticated;
select pg_temp.expect(public.skylon_dev_allowed(),'Confirmed workspace admin was refused');
select (public.skylon_dev_command('save','{"section":"general","body":"**Test** @nebula"}')->>'id')::bigint as msg \gset
select pg_temp.expect(public.skylon_dev_command('pin',jsonb_build_object('id',:msg))->>'ok'='true','Pin failed');
select pg_temp.expect(public.skylon_dev_command('react',jsonb_build_object('id',:msg,'emoji','👍'))->>'ok'='true','Reaction failed');
select (public.skylon_dev_command('upload','{"name":"log.txt","data":"dGVzdA=="}')->>'id') as file \gset
select pg_temp.expect(public.skylon_dev_command('file',jsonb_build_object('id',:'file'))->>'error'='dev_entry_access','Draft can be downloaded');
select pg_temp.expect(public.skylon_dev_command('upload','{"name":"image.png","data":"dGVzdA=="}')->>'error'='dev_file','Fake PNG accepted');
select pg_temp.expect(public.skylon_dev_command('upload','{"name":"report.svg","data":"dGVzdA=="}')->>'error'='dev_file','SVG accepted');
select pg_temp.expect(public.skylon_dev_command('save',jsonb_build_object('id',:msg,'section','general','body','**Test** @nebula',
  'files',jsonb_build_array(:'file')))->>'id'=:'msg','File attach or edit failed');

select (public.skylon_dev_command('save','{"section":"changelog","title":"Initial","body":"Change","status":"published","meta":{"version":"2.9","category":"FIX","area":"Chat"}}')->>'id')::bigint as change \gset
select public.skylon_dev_command('save',jsonb_build_object('id',:change,'section','changelog','title','Edited','body','Change two',
  'status','published','meta','{"version":"2.9","category":"FIX","area":"Chat"}'::jsonb));
select pg_temp.expect(public.skylon_dev_command('detail',jsonb_build_object('id',:change))#>>'{history,0,snapshot,title}'='Initial',
  'Changelog revision missing');
select pg_temp.expect(public.skylon_dev_command('list','{"section":"changelog","version":"2.9","category":"FIX","q":"Edited"}')#>>'{entries,0,title}'='Edited','Combined filters failed');

select (public.skylon_dev_command('save','{"section":"tasks","title":"Ship","body":"Test the flow","status":"planned","meta":{"priority":"High","checklist":[{"text":"Review","done":false}]}}')->>'id')::bigint as task \gset
select pg_temp.expect(public.skylon_dev_command('move',jsonb_build_object('id',:task,'status','testing'))->>'ok'='true','Kanban move failed');
select pg_temp.expect(public.skylon_dev_command('check',jsonb_build_object('id',:task,'index',0,'done',true))->>'ok'='true','Checklist update failed');
select pg_temp.expect(public.skylon_dev_command('detail',jsonb_build_object('id',:task))#>>'{entry,meta,checklist,0,done}'='true','Checklist failed to persist');
select pg_temp.expect(public.skylon_dev_command('save','{"section":"bugs","title":"Bug","body":"Broken","status":"fixed","meta":{"severity":"Critical","reproduce":"Steps","expected":"A","actual":"B","device":"Browser"}}')->>'error'='dev_change_required',
  'Resolved bug accepted without a link');
select (public.skylon_dev_command('save',jsonb_build_object('section','bugs','title','Bug','body','Broken','status','fixed','meta',
  jsonb_build_object('severity','Critical','reproduce','Steps','expected','A','actual','B','device','Browser','changelog',:change::text)))->>'id')::bigint as bug \gset
select pg_temp.expect(public.skylon_dev_command('delete',jsonb_build_object('id',:change))->>'error'='dev_linked','Linked changelog could be removed');

set local request.jwt.claim.sub='22222222-2222-4222-8222-222222222222';
select pg_temp.expect(public.skylon_dev_command('home','{"since":0,"active":true}') @> '{"notices":[{"kind":"post","mention":true}]}','Mention hidden');
select pg_temp.expect(public.skylon_dev_command('file',jsonb_build_object('id',:'file'))->>'content'='dGVzdA==','Confirmed teammate could not download');
select pg_temp.expect(public.skylon_dev_command('delete',jsonb_build_object('id',:msg))->>'error'='dev_entry_access','Another admin can delete owned message');
select pg_temp.expect(public.skylon_dev_command('save',jsonb_build_object('id',:msg,'section','general','body','replacement'))->>'error'='dev_entry_access','Another admin can edit owned message');
select pg_temp.expect(public.skylon_dev_command('save',jsonb_build_object('section','general','parent',:change,'body','Wrong section'))->>'error'='dev_parent','Cross-section reply accepted');
select pg_temp.expect(public.skylon_dev_command('react',jsonb_build_object('id',:msg,'emoji','👍'))->>'ok'='true','Peer reaction failed');
select pg_temp.expect(public.skylon_dev_command('detail',jsonb_build_object('id',:msg))#>>'{entry,reactions,0,count}'='2','One reaction replaced another user');
select pg_temp.expect(public.skylon_dev_command('react',jsonb_build_object('id',:msg,'emoji','👍'))->>'ok'='true','Reaction removal failed');
select pg_temp.expect(public.skylon_dev_command('detail',jsonb_build_object('id',:msg))#>>'{entry,reactions,0,count}'='1','Peer reaction removed both users');
select pg_temp.expect(public.skylon_dev_command('role','{"user":"22222222-2222-4222-8222-222222222222","role":"Developer"}')->>'error'='dev_entry_access','Member changed their own role');
select pg_temp.expect(public.skylon_dev_command('save',jsonb_build_object('section','tasks','parent',:task,'body','Review complete'))->>'id' is not null,'Task comment failed');
select pg_temp.expect(jsonb_array_length(public.skylon_dev_command('detail',jsonb_build_object('id',:task))->'comments')=1,'Task comment absent');
select public.skylon_dev_command('seen',jsonb_build_object('section','general','through',public.skylon_dev_command('list','{"section":"general"}')->'through'));
select pg_temp.expect(public.skylon_dev_command('home')->'unread'->>'general' is null,'Read marker not saved');
select pg_temp.expect((select count(*)>0 from public.skylon_dev_signals),'Admin cannot receive Realtime signals');
reset role;

update public.profiles set is_admin=false where id=auth.uid();
set local role authenticated;
select pg_temp.expect(not public.skylon_dev_allowed(),'Revocation ignored for an unchanged JWT');
select pg_temp.expect((select count(*)=0 from public.skylon_dev_signals),'Revoked session can still receive Realtime signals');
do $$ begin
  perform public.skylon_dev_command('home');
  raise exception 'Revoked session retrieved private data';
exception when insufficient_privilege then
  if sqlerrm<>'dev_forbidden' then raise; end if;
end $$;
reset role;

set local request.jwt.claim.sub='33333333-3333-4333-8333-333333333333';
update public.profiles set is_admin=true where id=auth.uid();
set local role authenticated;
select pg_temp.expect(not public.skylon_dev_allowed(),'Missing workspace admission did not fail closed');
select pg_temp.expect((select count(*)=0 from public.skylon_dev_signals),'Outsider can read signals');
reset role;

set local request.jwt.claim.sub='11111111-1111-4111-8111-111111111111';
insert into auth.mfa_factors values(auth.uid(),'verified');
set local role authenticated;
select pg_temp.expect(not public.skylon_dev_allowed(),'Password-only JWT passed an enrolled account');
set local request.jwt.claims='{"role":"authenticated","aal":"aal2"}';
select pg_temp.expect(public.skylon_dev_allowed(),'AAL2 JWT denied');
do $$
declare answer jsonb;
begin
  for i in 1..50 loop
    answer:=public.skylon_dev_command('save','{"section":"wrong","body":"Invalid"}');
  end loop;
  if answer->>'error'<>'dev_rate' then raise exception 'Rate limit did not count rejected writes: %',answer; end if;
end
$$;
rollback;
select 'Developer Workspace SQL access, retention, attachments, Kanban, history and permissions passed' as result;
