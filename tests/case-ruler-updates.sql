\set ON_ERROR_STOP on
-- Run in an empty PostgreSQL test database.
\ir ruler-season.sql
\ir ../supabase/migrations/202612010012_web_case_opening.sql
\ir ../supabase/migrations/202612010013_skin_market.sql
\ir ../supabase/migrations/202612020018_gift_box_competition_admin.sql
\ir ../supabase/migrations/202612030001_case_ruler_updates.sql
\ir ../supabase/migrations/202612030001_case_ruler_updates.sql

begin;
select pg_temp.expect(not has_function_privilege('anon','public.skylon_ruler_exchange_gold(uuid)','execute'),
  'Anonymous caller can exchange gold');
select pg_temp.expect(not has_table_privilege('authenticated','skylon_ruler.gold_exchanges','insert'),
  'Clients can write the gold exchange ledger');
select pg_temp.expect((select sum(weight)=100000 from skylon_web_cases.gift_box_tiers),'Gift Box weights changed total');

select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);
select set_config('request.jwt.claims','{"role":"authenticated","aal":"aal1"}',true);
insert into auth.mfa_factors values(auth.uid(),'verified');
set local role authenticated;
select pg_temp.expect((select config->'rarities'
  from jsonb_array_elements(public.skylon_web_cases()->'catalog') config where config->>'code'='gift-box')
  = '{"common":40800,"uncommon":30000,"rare":20000,"arcane":9000,"nameless":200}'::jsonb,
  'Gift Box catalog does not show the new server weights');
do $$ begin
  perform public.skylon_ruler_exchange_gold('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
  raise exception 'Password-only session passed MFA';
exception when insufficient_privilege then
  if sqlerrm<>'mfa_required' then raise; end if;
end $$;
select set_config('request.jwt.claims','{"role":"authenticated","aal":"aal2"}',true);
select pg_temp.expect(public.skylon_ruler_state(false)->'gold_pack'='{"gold":1000,"rc":500}'::jsonb,'Incorrect gold offer');
select pg_temp.expect(public.skylon_ruler_exchange_gold('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')
  = '{"credited":500,"balance":500}'::jsonb, 'Gold exchange did not credit 500 RC');
select pg_temp.expect((select gold=200 and skycoin=350 from public.profiles where id=auth.uid()),'Incorrect wallet debit');
select public.skylon_ruler_spin('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',1);
select pg_temp.expect(public.skylon_ruler_exchange_gold('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')
  = '{"credited":500,"balance":0}'::jsonb,'Retry must succeed without charging or crediting again');
do $$ begin
  perform public.skylon_ruler_exchange_gold('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
  raise exception 'Unfunded exchange was accepted';
exception when invalid_parameter_value then
  if sqlerrm<>'ruler_gold_balance' then raise; end if;
end $$;
select pg_temp.expect((select gold=200 from public.profiles where id=auth.uid()),'G changed after retry or rejection');
reset role;
select pg_temp.expect((select count(*)=1 and sum(gold_spent)=1000 and sum(rc_received)=500 from skylon_ruler.gold_exchanges),
  'Ledger changes do not match one exchange');

select set_config('request.jwt.claim.sub','44444444-4444-4444-8444-444444444444',true);
set local role authenticated;
do $$ begin
  perform public.skylon_ruler_exchange_gold('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
  raise exception 'Banned account could exchange gold';
exception when insufficient_privilege then
  if sqlerrm<>'ruler_forbidden' then raise; end if;
end $$;
rollback;
select 'Gift Box and G to RC SQL checks passed' as result;
