begin;
do $$
begin
  if exists (
    select 1 from pg_db_role_setting r cross join lateral unnest(r.setconfig) as setting
    where r.setrole=(select oid from pg_roles where rolname='authenticator')
      and setting like 'pgrst.db_pre_request=%'
      and setting <> 'pgrst.db_pre_request=public.skylon_legal_pre_request'
  ) then
    raise exception 'Existing PostgREST hook must be composed before activation';
  end if;
end;
$$;
alter role authenticator set pgrst.db_pre_request = 'public.skylon_legal_pre_request';
notify pgrst, 'reload config';
-- Direct Storage and Realtime paths do not all pass through PostgREST.
create policy legal_storage_access on storage.objects as restrictive for all to anon,authenticated
using ((select skylon_legal.has_access())) with check ((select skylon_legal.has_access()));

do $$
declare relation record;
begin
  for relation in select schemaname,tablename from pg_catalog.pg_tables
    where schemaname='public' and rowsecurity and tablename not like 'legal\_%' escape '\'
  loop
    execute format('create policy legal_current_documents on %I.%I as restrictive for all to anon,authenticated using ((select skylon_legal.has_access())) with check ((select skylon_legal.has_access()))',
      relation.schemaname,relation.tablename);
  end loop;
end;
$$;
commit;
