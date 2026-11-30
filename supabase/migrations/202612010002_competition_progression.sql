begin;
create table skylon_competition.xp_rules (
  id boolean primary key check (id),
  base numeric not null check (base between 1 and 10000),
  exponent numeric not null check (exponent between 1 and 3)
);
insert into skylon_competition.xp_rules values (true,100,1.25);
create table skylon_competition.frame_rewards (
  frame_no integer primary key check (frame_no between 1 and 20),
  required_level integer unique check (required_level > 0),
  image_url text
);
insert into skylon_competition.frame_rewards(frame_no,required_level) values
 (1,10),(2,20),(3,50),(4,70),(5,100),(6,110),(7,120),(8,130),(9,null),(10,140),
 (11,150),(12,160),(13,165),(14,270),(15,275),(16,280),(17,285),(18,290),(19,295),(20,300);
create table skylon_competition.selected_frames (
  owner_id uuid primary key references auth.users(id),
  frame_no integer not null references skylon_competition.frame_rewards(frame_no)
);
alter table skylon_competition.xp_rules enable row level security;
alter table skylon_competition.frame_rewards enable row level security;
alter table skylon_competition.selected_frames enable row level security;
revoke all on all tables in schema skylon_competition from public, anon, authenticated, service_role;
create function public.competition_progression() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare viewer uuid := auth.uid(); current_level integer; current_xp bigint;
begin
  if viewer is null then raise exception 'Access denied' using errcode = '42501'; end if;
  select greatest(coalesce(level,1),1), greatest(coalesce(xp,0),0) into strict current_level,current_xp
    from public.profiles where id=viewer;
  return jsonb_build_object('level',current_level,'xp',current_xp,
    'required_xp',(select ceil(base*power(current_level::numeric, exponent)) from skylon_competition.xp_rules where id),
    'selected',(select frame_no from skylon_competition.selected_frames where owner_id=viewer),
    'frames',(select jsonb_agg(to_jsonb(f) || jsonb_build_object('owned',exists (
      select 1 from skylon_competition.inventory i where i.owner_id=viewer and i.category='frames'
        and i.source='progression' and i.reference=f.frame_no::text)) order by f.frame_no)
      from skylon_competition.frame_rewards f));
end
$$;

create function public.competition_sync_frames() returns integer
language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid(); current_level integer; awarded integer;
begin
  if viewer is null then raise exception 'Access denied' using errcode = '42501'; end if;
  select greatest(coalesce(level,1),1) into strict current_level from public.profiles where id=viewer;
  insert into skylon_competition.inventory(owner_id,category,title,image_url,rarity,source,reference)
    select viewer,'frames','Рамка №' || f.frame_no,f.image_url,'level reward','progression',f.frame_no::text
    from skylon_competition.frame_rewards f where f.required_level<=current_level and f.image_url is not null
    on conflict (owner_id,category,source,reference) do nothing;
  get diagnostics awarded = row_count;
  return awarded;
end
$$;

create function public.competition_select_frame(requested_frame integer) returns void
language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null or not exists(select 1 from skylon_competition.inventory
    where owner_id=viewer and category='frames' and source='progression' and reference=requested_frame::text)
  then raise exception 'Frame is not owned' using errcode = '42501'; end if;
  insert into skylon_competition.selected_frames values (viewer,requested_frame)
    on conflict (owner_id) do update set frame_no=excluded.frame_no;
end
$$;
revoke all on function public.competition_progression(), public.competition_sync_frames(),
  public.competition_select_frame(integer) from public, anon, authenticated, service_role;
grant execute on function public.competition_progression(), public.competition_sync_frames(),
  public.competition_select_frame(integer) to authenticated;
commit;
