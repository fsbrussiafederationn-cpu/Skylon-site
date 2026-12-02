begin;

create function public.skylon_require_mfa() returns void
language plpgsql stable security definer set search_path='' as $$
begin
  if auth.uid() is not null and auth.jwt()->>'role'='authenticated'
     and auth.jwt()->>'aal' is distinct from 'aal2'
     and exists(select from auth.mfa_factors where user_id=auth.uid() and status='verified')
  then
    raise exception 'mfa_required' using errcode='42501';
  end if;
end
$$;
revoke all on function public.skylon_require_mfa() from public;
grant execute on function public.skylon_require_mfa() to anon, authenticated, service_role;

-- Preserve any existing project-level request hook. Supabase Auth endpoints are separate from PostgREST.
do $$
begin
  if exists (
    select from pg_db_role_setting s cross join lateral unnest(s.setconfig) cfg
    where s.setrole in (0,'authenticator'::regrole) and s.setdatabase in (0,(select oid from pg_database where datname=current_database()))
      and cfg like 'pgrst.db_pre_request=%' and cfg <> 'pgrst.db_pre_request=public.skylon_require_mfa'
  ) then raise exception 'A PostgREST pre-request hook is configured. Call public.skylon_require_mfa() inside that hook.'; end if;
end
$$;
alter role authenticator set pgrst.db_pre_request = 'public.skylon_require_mfa';
notify pgrst, 'reload schema';
notify pgrst, 'reload config';
commit;
