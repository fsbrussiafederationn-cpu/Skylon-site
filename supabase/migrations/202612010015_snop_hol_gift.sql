begin;
alter table public.skylon_gift_catalog add column if not exists release_price_rub bigint
  check (release_price_rub>0);

-- Keep a one-of-one edition in the existing inventory and Gold purchase flow.
insert into public.skylon_gift_catalog(code,name,rarity,price,supply,sold,release_price_rub)
values ('snop_hol','Snop Hol','Immortal',5684521,1,0,2458680)
on conflict (code) do update set release_price_rub=excluded.release_price_rub;

notify pgrst, 'reload schema';
commit;
