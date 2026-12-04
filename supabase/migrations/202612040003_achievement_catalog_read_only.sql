begin;

create or replace function skylon_achievements.is_team_rgg_member(p_user uuid)
returns boolean language plpgsql stable set search_path = '' as $$
declare required_clan bigint; membership jsonb;
begin
  if p_user is null or p_user is distinct from auth.uid() then return false; end if;
  -- The legacy action locks the player row. A catalogue read only needs the
  -- saved unlock; the authenticated achievement tick checks clan eligibility.
  if current_setting('transaction_read_only') = 'on' then return false; end if;
  select clan_id into required_clan from skylon_achievements.team_rgg_clan;
  if required_clan is null then return false; end if;
  membership := to_jsonb(public.v113_action('my_clan','',''));
  return coalesce(membership->>'id'=required_clan::text,false);
exception when insufficient_privilege or raise_exception then
  return false;
end
$$;
revoke all on function skylon_achievements.is_team_rgg_member(uuid) from public, anon, authenticated;

commit;

select 'achievement_catalog_ready' as status;
