\set ON_ERROR_STOP on
-- Run in a new PostgreSQL test database.
\ir ruler-season.sql
\ir ../supabase/migrations/202612020030_admin_rulercoin.sql

begin;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);
select set_config('request.jwt.claims','{"role":"authenticated","aal":"aal1"}',true);
set role authenticated;
do $$ begin
  perform public.skylon_admin_credit_rulercoin(auth.uid(),500,'Test credit',gen_random_uuid());
  raise exception 'Ordinary account was able to credit RC';
exception when insufficient_privilege then
  if sqlerrm<>'ruler_credit_forbidden' then raise; end if;
end $$;
reset role;

insert into auth.mfa_factors values('11111111-1111-4111-8111-111111111111','verified');
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
set role authenticated;
do $$ begin
  perform public.skylon_admin_credit_rulercoin('22222222-2222-4222-8222-222222222222',500,'Test credit',gen_random_uuid());
  raise exception 'Password-only session was able to credit RC';
exception when insufficient_privilege then
  if sqlerrm<>'mfa_required' then raise; end if;
end $$;
select set_config('request.jwt.claims','{"role":"authenticated","aal":"aal2"}',true);
select public.skylon_admin_credit_rulercoin('22222222-2222-4222-8222-222222222222',125,'Компенсация',
  '55555555-5555-4555-8555-555555555555') as credit \gset
select pg_temp.expect(:'credit'::jsonb='{"amount":125,"balance":125}'::jsonb,'Wrong manual credit');
select pg_temp.expect(public.skylon_admin_credit_rulercoin('22222222-2222-4222-8222-222222222222',125,'Компенсация',
  '55555555-5555-4555-8555-555555555555')=:'credit'::jsonb,'Retry changed the result');
reset role;

set role service_role;
select (public.skylon_ruler_create('22222222-2222-4222-8222-222222222222',500)->>'id') as invoice \gset
select pg_temp.expect(public.skylon_ruler_purchase('bind',:'invoice',42)->>'state'='ready','Could not bind test invoice');
select pg_temp.expect(public.skylon_ruler_purchase('checkout',:'invoice',42,99,'XTR','test-checkout')->>'state'='ok','Could not approve checkout');
reset role;
select set_config('test.invoice',:'invoice',true);

set role authenticated;
do $$ begin
  perform public.skylon_admin_credit_rulercoin('22222222-2222-4222-8222-222222222222',200,'Bad amount',gen_random_uuid(),current_setting('test.invoice')::uuid);
  raise exception 'Wrong amount accepted for the invoice';
exception when invalid_parameter_value then
  if sqlerrm<>'ruler_credit_order' then raise; end if;
end $$;
select pg_temp.expect((public.skylon_admin_credit_rulercoin('22222222-2222-4222-8222-222222222222',500,'Сбой Telegram',
  '66666666-6666-4666-8666-666666666666',:'invoice')->>'balance')::integer=625,'Linked credit failed');
do $$ begin
  perform public.skylon_admin_credit_rulercoin('22222222-2222-4222-8222-222222222222',500,'Same invoice',gen_random_uuid(),current_setting('test.invoice')::uuid);
  raise exception 'The same invoice accepted a second manual credit';
exception when invalid_parameter_value then
  if sqlerrm<>'ruler_credit_handled' then raise; end if;
end $$;
reset role;

set role service_role;
select pg_temp.expect(public.skylon_ruler_purchase('credit',:'invoice',42,99,'XTR','late-receipt')->>'state'='paid','Late payment receipt was lost');
select pg_temp.expect(public.skylon_ruler_purchase('credit',:'invoice',42,99,'XTR','late-receipt')->>'state'='paid','Late receipt retry failed');
reset role;

select pg_temp.expect((select balance=625 and not pass_plus and pass_xp=0 from skylon_ruler.players
  where owner='22222222-2222-4222-8222-222222222222'),'Wrong balance or season state after late payment');
select pg_temp.expect((select count(*)=2 from public.admin_logs where action_type='rc_credit'
  and admin_id='11111111-1111-4111-8111-111111111111' and target_user_id='22222222-2222-4222-8222-222222222222'),
  'Audit is missing, duplicated, or attributed incorrectly');
select pg_temp.expect(exists(select from public.admin_logs where action_type='rc_credit' and details like '%Сбой Telegram%' and details like '%'||:'invoice'||'%'),
  'Audit did not retain the reason and linked invoice');
rollback;
select 'Admin Rulercoin permission, MFA, audit, idempotency and late Telegram receipt checks passed' as result;
