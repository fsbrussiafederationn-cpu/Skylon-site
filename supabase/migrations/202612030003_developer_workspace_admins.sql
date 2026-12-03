-- Enroll the two confirmed SKYLON administrators by their profile handles.
-- Workspace membership is stored by Auth user ID. Platform admin status is unchanged.
with requested(handle, workspace_role) as (
  values ('skylon','Owner'), ('angelina','Administrator')
), profile_matches as (
  select r.handle, r.workspace_role, p.id, p.is_admin, p.is_banned, p.ban_until,
    count(p.id) over (partition by r.handle) as matches
  from requested r
  left join public.profiles p on lower(btrim(p.username)) = r.handle
), checked as (
  select p.*,
    case
      when p.matches = 0 then 'profile_not_found'
      when p.matches > 1 then 'ambiguous_handle'
      when p.is_admin is distinct from true then 'platform_admin_required'
      when coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until > now()) then 'account_blocked'
      when u.email_confirmed_at is null then 'auth_confirmation_required'
      else 'eligible'
    end as status
  from profile_matches p
  left join auth.users u on u.id = p.id
), admitted as (
  insert into skylon_dev.members(user_id,role)
  select id, workspace_role from checked where status = 'eligible'
  on conflict (user_id) do nothing
  returning user_id,role
)
select distinct '@' || c.handle as account,
  case
    when c.status <> 'eligible' then c.status
    when a.user_id is not null then 'added'
    else 'already_member'
  end as workspace_status,
  case when c.status = 'eligible' then coalesce(a.role,m.role) end as workspace_role
from checked c
left join admitted a on a.user_id = c.id
left join skylon_dev.members m on m.user_id = c.id
order by account desc;
