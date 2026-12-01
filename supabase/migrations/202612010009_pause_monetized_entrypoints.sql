begin;

-- Retain existing orders and withdrawals for history, reconciliation and refunds.
do $$
declare
  entrypoint record;
begin
  for entrypoint in
    select p.oid::regprocedure as signature
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prokind = 'f'
      and p.proname in ('skylon_create_order', 'v10_request', 'competition_create_order')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', entrypoint.signature);
  end loop;
end
$$;

commit;
