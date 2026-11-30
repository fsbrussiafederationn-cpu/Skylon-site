begin;
create table skylon_evolution.cases (
  code text primary key check (code ~ '^[a-z][a-z0-9-]{1,39}$'),
  title text not null,
  description text not null,
  collection text not null,
  tint text not null check (tint ~ '^#[0-9A-Fa-f]{6}$'),
  motif text not null,
  enabled boolean not null default true
);
create table skylon_evolution.case_rewards (
  case_code text not null references skylon_evolution.cases(code),
  reward_code text not null,
  title text not null,
  rarity text not null check (rarity in ('common', 'rare', 'legendary')),
  weight integer not null check (weight between 1 and 10000),
  primary key (case_code, reward_code)
);
create table skylon_evolution.case_inventory (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  case_code text not null,
  reward_code text not null,
  reward_title text not null,
  rarity text not null,
  opened_day date not null,
  created_at timestamptz not null default now(),
  unique (user_id, request_id),
  unique (user_id, case_code, opened_day),
  foreign key (case_code, reward_code) references skylon_evolution.case_rewards(case_code, reward_code)
);
alter table skylon_evolution.cases enable row level security;
alter table skylon_evolution.case_rewards enable row level security;
alter table skylon_evolution.case_inventory enable row level security;
revoke all on all tables in schema skylon_evolution from public, anon, authenticated;

insert into skylon_evolution.cases(code,title,description,collection,tint,motif) values
 ('genesis','Genesis Case','Первый сигнал LumoPlatform.','Origins','#a79fff','◈'),
 ('shadow','Shadow Case','Следы пропадают в полумраке.','Origins','#7983be','☾'),
 ('lunar','Lunar Case','Архив наблюдений с лунной станции.','Cosmos','#d1d9f3','◐'),
 ('frost','Frost Case','Кристаллы из ледяных пещер.','Elements','#8bdafb','❄'),
 ('inferno','Inferno Case','Реликвии из центра огненного разлома.','Elements','#ff9571','✹'),
 ('emerald','Emerald Case','Знаки затерянной оранжереи.','Elements','#6de9b7','⬡'),
 ('neon','Neon Case','Огни города после полуночи.','Future','#ff8adc','⌁'),
 ('cyber','Cyber Case','Модули из цифрового архива.','Future','#78d8ce','▣'),
 ('phantom','Phantom Case','Метки эфемерных наблюдателей.','Night','#c188f7','◌'),
 ('astral','Astral Case','Послания из далёких созвездий.','Cosmos','#b399f7','✧'),
 ('aurora','Aurora Case','Отблески полярного неба.','Cosmos','#66e4e6','≋'),
 ('void','Void Case','Сигналы из пространства за картой.','Night','#ba9eec','⊙'),
 ('diamond','Diamond Case','Призматическая коллекция знаков.','Elements','#a2e3ff','◇'),
 ('revialgg','RevialGG Case','Коллекционные знаки команды.','Team','#c9ccd7','☆'),
 ('winter','Winter Collection Case','Свет зимнего города.','Seasonal','#b4c6ff','✣');
insert into skylon_evolution.case_rewards(case_code,reward_code,title,rarity,weight)
select c.code, tier.code, c.motif || ' ' || c.title || ' · ' || tier.label, tier.code, tier.weight
from skylon_evolution.cases c cross join
(values ('common','Знак',7500),('rare','Артефакт',2100),('legendary','Реликвия',400)) tier(code,label,weight);

create function public.evolution_case_catalog() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Access denied' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(to_jsonb(c) || jsonb_build_object('rewards', (
    select jsonb_agg(jsonb_build_object('code',r.reward_code,'title',r.title,'rarity',r.rarity,'weight',r.weight) order by r.weight desc)
    from skylon_evolution.case_rewards r where r.case_code = c.code)) order by c.collection,c.title)
    from skylon_evolution.cases c where c.enabled), '[]'::jsonb);
end
$$;

create function public.evolution_case_inventory() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Access denied' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(to_jsonb(i) - 'user_id' - 'request_id' order by i.id desc)
    from (select * from skylon_evolution.case_inventory where user_id = auth.uid()
      order by id desc limit 60) i), '[]'::jsonb);
end
$$;

create function public.evolution_open_case(case_id text, operation_id uuid) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  viewer uuid := auth.uid();
  utc_day date := (now() at time zone 'UTC')::date;
  prior skylon_evolution.case_inventory;
  reward skylon_evolution.case_rewards;
  draw integer;
begin
  if viewer is null then raise exception 'Access denied' using errcode = '42501'; end if;
  if case_id is null or operation_id is null then raise exception 'Invalid request' using errcode = '22023'; end if;
  if exists (select 1 from public.profiles p where p.id = viewer and p.is_banned
    and (p.ban_until is null or p.ban_until > now())) then
    raise exception 'Access denied' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(viewer::text, 0));
  select * into prior from skylon_evolution.case_inventory
    where user_id = viewer and (request_id = operation_id or (case_code = case_id and opened_day = utc_day))
    order by (request_id = operation_id) desc limit 1;
  if found then
    if prior.case_code <> case_id then raise exception 'Operation already used' using errcode = '22023'; end if;
    return to_jsonb(prior) - 'user_id' - 'request_id';
  end if;
  if not exists (select 1 from skylon_evolution.cases c where c.code = case_id and c.enabled) then
    raise exception 'Case not available' using errcode = '22023';
  end if;
  select floor(random() * sum(r.weight))::integer into draw
    from skylon_evolution.case_rewards r where r.case_code = case_id;
  select r.* into strict reward from skylon_evolution.case_rewards r
    join (select reward_code, sum(weight) over (order by reward_code) as ceiling
      from skylon_evolution.case_rewards where case_code = case_id) w using (reward_code)
    where r.case_code = case_id and w.ceiling > draw order by w.ceiling limit 1;
  insert into skylon_evolution.case_inventory(user_id,request_id,case_code,reward_code,reward_title,rarity,opened_day)
    values (viewer,operation_id,case_id,reward.reward_code,reward.title,reward.rarity,utc_day)
    returning * into prior;
  return to_jsonb(prior) - 'user_id' - 'request_id';
end
$$;

revoke all on function public.evolution_case_catalog(), public.evolution_case_inventory(),
  public.evolution_open_case(text,uuid) from public,anon,authenticated;
grant execute on function public.evolution_case_catalog(), public.evolution_case_inventory(),
  public.evolution_open_case(text,uuid) to authenticated;
commit;
