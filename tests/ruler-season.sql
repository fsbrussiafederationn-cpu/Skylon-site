\set ON_ERROR_STOP on
-- Run in an empty PostgreSQL test database. Reuse the pre-season accounts and achievement fixtures.
\ir team-rgg-medal.sql

do $$ begin create role service_role; exception when duplicate_object then null; end $$;
do $$ begin create role authenticator; exception when duplicate_object then null; end $$;
create table auth.mfa_factors(user_id uuid not null,status text not null);
create function auth.jwt() returns jsonb language sql stable as $$
  select nullif(current_setting('request.jwt.claims',true),'')::jsonb
$$;
create schema extensions;
create extension pgcrypto schema extensions;
\ir ../supabase/migrations/202612020028_account_mfa.sql
\ir ../supabase/migrations/202612020029_ruler_season.sql

begin;
select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);
select set_config('request.jwt.claims','{"role":"authenticated","aal":"aal1"}',true);
set role authenticated;
select pg_temp.expect((public.skylon_ruler_state(false)->>'balance')::int=0,'Old account was charged');
select pg_temp.expect((public.skylon_ruler_state(false)->>'xp')::int=0,'Reading state awarded points');
select pg_temp.expect((public.skylon_ruler_state(true)->>'xp')::int=125,'Visit and server-verified friend did not count');
select pg_temp.expect((public.skylon_ruler_state(true)->>'xp')::int=125,'Repeated visit granted points twice');
select pg_temp.expect(public.skylon_ruler_state(false)->'tiers'='{"rare":6500,"epic":2500,"legendary":800,"arcane":200}'::jsonb,'Wrong rarity odds');
select pg_temp.expect((select count(*)=10 from jsonb_object_keys(public.skylon_ruler_state(false)->'items')), 'Catalog size');
do $$ begin
  perform public.skylon_ruler_spin(gen_random_uuid(),1);
  raise exception 'Unfunded spin was accepted';
exception when invalid_parameter_value then
  if sqlerrm<>'ruler_balance' then raise; end if;
end $$;
select pg_temp.expect(not has_function_privilege('authenticated','public.skylon_ruler_create(uuid,integer)','execute'),'Users can create checkout for another account');
select pg_temp.expect(not has_function_privilege('authenticated','public.skylon_ruler_purchase(text,uuid,bigint,integer,text,text)','execute'),'Users can mark an order paid');
reset role;

insert into auth.mfa_factors values('22222222-2222-4222-8222-222222222222','verified');
update public.profiles set last_bonus=now() where id=auth.uid();
set role authenticated;
do $$ begin
  perform public.skylon_ruler_state(true);
  raise exception 'Password-only session passed MFA';
exception when insufficient_privilege then
  if sqlerrm<>'mfa_required' then raise; end if;
end $$;
select set_config('request.jwt.claims','{"role":"authenticated","aal":"aal2"}',true);
select pg_temp.expect((public.skylon_ruler_state(true)->>'xp')::int=150,'Verified session did not credit bonus');
select pg_temp.expect((public.skylon_ruler_state(true)->>'xp')::int=150,'Daily bonus granted twice');
reset role;

set role service_role;
select pg_temp.expect(public.skylon_ruler_create(current_setting('request.jwt.claim.sub')::uuid,501)->>'state'='pack','Arbitrary pack accepted');
select (public.skylon_ruler_create(current_setting('request.jwt.claim.sub')::uuid,5000)->>'id') as rc_order \gset
select pg_temp.expect(public.skylon_ruler_purchase('bind',:'rc_order',42)->>'rc'='5000','Wrong bot order');
select pg_temp.expect(public.skylon_ruler_purchase('checkout',:'rc_order',43,990,'XTR','wrong-payer')->>'state'='invalid','Another payer could use a bound checkout');
select pg_temp.expect(public.skylon_ruler_purchase('checkout',:'rc_order',42,99,'XTR','wrong-amount')->>'state'='invalid','Underpayment accepted');
select pg_temp.expect(public.skylon_ruler_purchase('credit',:'rc_order',42,990,'XTR','no-checkout')->>'state'='invalid','Credit without checkout accepted');
select pg_temp.expect(public.skylon_ruler_purchase('checkout',:'rc_order',42,990,'XTR','checkout-rc')->>'state'='ok','Correct checkout denied');
select pg_temp.expect(public.skylon_ruler_purchase('credit',:'rc_order',42,990,'XTR','receipt-rc')->>'state'='paid','Correct payment denied');
select pg_temp.expect(public.skylon_ruler_purchase('credit',:'rc_order',42,990,'XTR','receipt-rc')->>'state'='paid','Retry must return original purchase');
select pg_temp.expect(public.skylon_ruler_purchase('credit',:'rc_order',42,990,'XTR','different-receipt')->>'state'='invalid','Paid order accepted another receipt');
reset role;

set role authenticated;
select pg_temp.expect((public.skylon_ruler_state(false)->>'balance')::int=5000,'Replayed receipt affected wallet');
select public.skylon_ruler_spin('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',10) as result \gset
select pg_temp.expect(jsonb_array_length(:'result'::jsonb->'items')=10,'Batch did not award ten items');
select pg_temp.expect(public.skylon_ruler_spin('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',10)=:'result'::jsonb,'Retry changed results');
select pg_temp.expect((public.skylon_ruler_state(false)->>'balance')::int=0,'Wrong batch price');
select pg_temp.expect((select sum(value::int)=10 from jsonb_each_text(public.skylon_ruler_state(false)->'inventory')),'Awarded quantity differs from spin result');
select set_config('request.jwt.claim.sub','33333333-3333-4333-8333-333333333333',true);
select pg_temp.expect(public.skylon_ruler_state(false)->'inventory'='{}'::jsonb and public.skylon_ruler_state(false)->'orders'='{}'::jsonb,'Other account inventory or orders leaked');
reset role;

select set_config('request.jwt.claim.sub','22222222-2222-4222-8222-222222222222',true);
-- Use trusted season state to represent a player who reached the final level.
update skylon_ruler.players set pass_xp=700 where owner=auth.uid();
select skylon_ruler.award(auth.uid());
select pg_temp.expect((select count(*)=2 from skylon_achievements.unlocks where user_id=auth.uid()
  and achievement_id like 'winter_orbit_%'),'Free pass did not receive exactly bronze and silver');
set role service_role;
select (public.skylon_ruler_create(current_setting('request.jwt.claim.sub')::uuid,0)->>'id') as pass_order \gset
select pg_temp.expect(public.skylon_ruler_purchase('bind',:'pass_order',42)->>'stars'='99','Wrong premium price');
select pg_temp.expect(public.skylon_ruler_purchase('checkout',:'pass_order',42,99,'XTR','checkout-pass')->>'state'='ok','Premium checkout failed');
select pg_temp.expect(public.skylon_ruler_purchase('credit',:'pass_order',42,99,'XTR','receipt-pass')->>'state'='paid','Premium activation failed');
select pg_temp.expect(public.skylon_ruler_purchase('credit',:'pass_order',42,99,'XTR','receipt-pass')->>'state'='paid','Premium receipt retry failed');
select pg_temp.expect(public.skylon_ruler_create(current_setting('request.jwt.claim.sub')::uuid,0)->>'state'='owned','Premium was repeatedly offered');
reset role;
select pg_temp.expect((select count(*)=6 and sum(reward_xp)=0 from skylon_achievements.unlocks where user_id=auth.uid()
  and achievement_id like 'winter_orbit_%'),'Premium did not catch up on medals, or repeated their rewards');
rollback;
select 'Account MFA, Rulercoin, Roulette and Battle Pass SQL checks passed' as result;
