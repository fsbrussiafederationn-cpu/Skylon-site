\set ON_ERROR_STOP on
-- Run in a new PostgreSQL test database.
\ir developer-admin-management.sql

insert into skylon_dev.entries(section,author,title,body)
values('general','22222222-2222-4222-8222-222222222222','','Existing team message');

\ir ../supabase/migrations/202612030005_workspace_starter_content.sql

select pg_temp.expect((select count(*)=91 from skylon_dev.entries),'Expected 90 starter records alongside the existing message');
select pg_temp.expect((select count(*)=9 and bool_and(value->>'entries'='10')
  from skylon_dev.content_imports cross join lateral jsonb_each(section_counts)),'Every section needs 10 records');
select pg_temp.expect((select count(*)=10 from skylon_dev.files),'Documentation attachments were not created');
select pg_temp.expect((select count(*)=6 from skylon_dev.entries where section='releases' and status='published' and meta->>'environment'='Production'),
  'Production releases were counted incorrectly');
select pg_temp.expect((select count(*)=4 from skylon_dev.entries where section='releases' and status='draft' and meta->>'environment'='Preview'),
  'Preview candidates were marked as published');
select pg_temp.expect((select count(*)=10 from skylon_dev.entries bug
  join skylon_dev.entries change on change.id=(bug.meta->>'changelog')::bigint
  where bug.section='bugs' and bug.status='fixed' and change.section='changelog' and change.status='published'),
  'Fixed reports need published Changelog links');

begin;
set local request.jwt.claims='{"role":"authenticated","aal":"aal1"}';
set local request.jwt.claim.sub='22222222-2222-4222-8222-222222222222';
set local role authenticated;
select pg_temp.expect((public.skylon_dev_command('home')#>>'{release,meta,version}')='web-8ae62b6','Current production release changed unexpectedly');
select pg_temp.expect(jsonb_array_length(public.skylon_dev_command('list','{"section":"general"}')->'pinned')=2,'Pinned starter messages were not delivered');
select public.skylon_dev_command('list','{"section":"docs","q":"Быстрый старт"}')#>>'{entries,0,files,0,id}' as attachment \gset
select pg_temp.expect((public.skylon_dev_command('file',jsonb_build_object('id',:'attachment'))->>'name')='workspace-quick-start.md',
  'The attachment cannot be retrieved by the authorized teammate');
rollback;

update skylon_dev.entries set title='Edited by the team' where section='docs' and title='Быстрый старт Developer Environment';
\ir ../supabase/migrations/202612030005_workspace_starter_content.sql
select pg_temp.expect((select count(*)=91 from skylon_dev.entries),'Import created duplicates');
select pg_temp.expect(exists(select from skylon_dev.entries where title='Edited by the team'),'Import overwrote edits');
select pg_temp.expect(exists(select from skylon_dev.entries where body='Existing team message'),'Import overwrote existing messages');
select 'Starter content, authentic environment labels, existing data and attachments passed' as result;
