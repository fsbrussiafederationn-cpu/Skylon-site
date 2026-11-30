begin;
create table skylon_competition.case_catalog (
  code text primary key,
  title text not null,
  price_g integer check (price_g > 0),
  approval_status text not null default 'draft' check (approval_status = 'draft')
);
insert into skylon_competition.case_catalog(code,title,price_g) values
 ('fragments','Fragments',10),('gift-box','Gift Box',null);
create table skylon_competition.case_item_drafts (
  case_code text not null references skylon_competition.case_catalog(code),
  item_code text not null,
  title text not null,
  rarity text,
  image_url text,
  primary key (case_code,item_code)
);
insert into skylon_competition.case_item_drafts(case_code,item_code,title) values
 ('gift-box','de-predator','Desert Eagle Predator'),('gift-box','awm-v2','AWM V2'),
 ('gift-box','charm-v2','Charm V2'),('gift-box','karambit-gold','Karambit Gold'),
 ('gift-box','g22-relic','G22 Relic'),('gift-box','awm-treasure-hunter','AWM Treasure Hunter'),
 ('gift-box','charm-black-spot','Charm Black Spot');
create table skylon_competition.case_probability_drafts (
  case_code text not null references skylon_competition.case_catalog(code),
  rarity text not null,
  requested_milli_percent integer not null check (requested_milli_percent between 0 and 100000),
  test_milli_percent integer check (test_milli_percent between 0 and 100000),
  primary key (case_code,rarity)
);
insert into skylon_competition.case_probability_drafts values
 ('fragments','Uncommon',82120,82118),('fragments','Rare',12620,12620),
 ('fragments','Epic',4730,4730),('fragments','Legendary',470,470),
 ('fragments','Arcane',60,60),('fragments','Nameless',2,2);
alter table skylon_competition.case_catalog enable row level security;
alter table skylon_competition.case_item_drafts enable row level security;
alter table skylon_competition.case_probability_drafts enable row level security;
revoke all on all tables in schema skylon_competition from public, anon, authenticated, service_role;
commit;
