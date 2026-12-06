begin;

-- These Gold editions use the normal purchase, ownership, serial and profile-pin flows.
-- Their only supply ceiling is the range of the existing integer serial.
insert into public.skylon_gift_catalog (code,name,rarity,price,supply,sold) values
  ('plush_pepe_emo_boi','Plush Pepe · Emo Boi','Immortal',20000,2147483647,0),
  ('voodoo_doll_emo_curse','Voodoo Doll · Emo Curse','Immortal',35000,2147483647,0),
  ('snoop_dogg_black_diamond','Snoop Dogg · Black Diamond','Immortal',30000,2147483647,0)
on conflict (code) do nothing;

do $$
begin
  if (select count(*) from public.skylon_gift_catalog where rarity='Immortal'
      and supply=2147483647 and release_price_sc is null
      and (code,name,price) in (
        ('plush_pepe_emo_boi','Plush Pepe · Emo Boi',20000),
        ('voodoo_doll_emo_curse','Voodoo Doll · Emo Curse',35000),
        ('snoop_dogg_black_diamond','Snoop Dogg · Black Diamond',30000)
      )) <> 3 then
    raise exception 'A conflicting collectible gift edition exists';
  end if;
end $$;

commit;
