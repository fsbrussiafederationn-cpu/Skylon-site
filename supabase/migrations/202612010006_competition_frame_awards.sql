begin;
update skylon_competition.frame_rewards
set image_url = '/__skylon_competition/frame-' || frame_no || '.webp';

create function skylon_competition.award_frames(profile_id uuid, profile_level integer)
returns integer language plpgsql set search_path = ''
as $$
declare awarded integer;
begin
  insert into skylon_competition.inventory(owner_id,category,title,image_url,rarity,source,reference)
  select profile_id, 'frames', 'Рамка №' || f.frame_no, f.image_url, 'level reward', 'progression', f.frame_no::text
  from skylon_competition.frame_rewards f
  where f.required_level <= greatest(coalesce(profile_level, 1), 1) and f.image_url is not null
  on conflict (owner_id,category,source,reference) do nothing;
  get diagnostics awarded = row_count;
  return awarded;
end;
$$;

create function skylon_competition.award_frames_on_profile_level()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  perform skylon_competition.award_frames(new.id, new.level);
  return new;
end;
$$;

revoke all on function skylon_competition.award_frames(uuid,integer),
  skylon_competition.award_frames_on_profile_level() from public, anon, authenticated, service_role;

create trigger skylon_award_frames_on_profile_level
after insert or update of level on public.profiles
for each row execute function skylon_competition.award_frames_on_profile_level();

create or replace function public.competition_sync_frames() returns integer
language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid(); current_level integer;
begin
  if viewer is null then raise exception 'Access denied' using errcode = '42501'; end if;
  select level into strict current_level from public.profiles where id = viewer;
  return skylon_competition.award_frames(viewer, current_level);
end;
$$;

-- New level writes are covered by the trigger. Grant already eligible rewards in bulk.
insert into skylon_competition.inventory(owner_id,category,title,image_url,rarity,source,reference)
select p.id, 'frames', 'Рамка №' || f.frame_no, f.image_url, 'level reward', 'progression', f.frame_no::text
from public.profiles p join skylon_competition.frame_rewards f on f.required_level <= p.level
where f.image_url is not null
on conflict (owner_id,category,source,reference) do nothing;

update skylon_competition.inventory i set image_url = f.image_url
from skylon_competition.frame_rewards f
where i.category = 'frames' and i.source = 'progression' and i.reference = f.frame_no::text
  and i.image_url is distinct from f.image_url;
commit;
