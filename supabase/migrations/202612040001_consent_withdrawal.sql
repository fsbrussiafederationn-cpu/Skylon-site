begin;
set local lock_timeout = '5s';

-- Depends on the legal center schema and published documents.
create table if not exists skylon_legal.consent_reconfirmations (
  user_id uuid primary key references auth.users(id) on delete cascade,
  withdrawn_at timestamptz not null,
  reconfirmed_at timestamptz
);
alter table skylon_legal.consent_reconfirmations enable row level security;
revoke all on skylon_legal.consent_reconfirmations from public, anon, authenticated, service_role;

create or replace function skylon_legal.has_new_session(viewer uuid, after_withdrawal timestamptz)
returns boolean language sql stable set search_path = ''
as $$
  select exists (
    select 1 from auth.sessions s
    where s.id = nullif(auth.jwt()->>'session_id', '')::uuid
      and s.user_id = viewer and s.created_at > after_withdrawal
  )
$$;
revoke all on function skylon_legal.has_new_session(uuid,timestamptz) from public, anon, authenticated, service_role;

create or replace function skylon_legal.has_access()
returns boolean language sql stable security definer set search_path = ''
as $$
  select count(*) = 2 and coalesce(bool_and(skylon_legal.accepted(auth.uid(),id)),false)
    and not exists (
      select 1 from skylon_legal.consent_reconfirmations r where r.user_id = auth.uid()
        and (r.reconfirmed_at is null or not skylon_legal.has_new_session(r.user_id,r.withdrawn_at))
    )
  from skylon_legal.current_documents() where kind in ('offer','privacy')
$$;

create or replace function public.legal_status()
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'allowed',skylon_legal.has_access(),
    'consent_required',exists (
      select 1 from skylon_legal.consent_reconfirmations r
      where r.user_id=auth.uid() and r.reconfirmed_at is null
    ),
    'sign_in_required',exists (
      select 1 from skylon_legal.consent_reconfirmations r
      where r.user_id=auth.uid() and not skylon_legal.has_new_session(r.user_id,r.withdrawn_at)
    ),
    'can_revoke_consent',exists (
      select 1 from public.legal_acceptances a join public.legal_documents d on d.id=a.document_id
      where a.user_id=auth.uid() and d.kind='consent' and a.revoked_at is null
    ),
    'documents',coalesce(jsonb_agg(jsonb_build_object('id',id,'kind',kind,'version',version,
      'checksum',checksum,'body',body,'effective_at',effective_at,
      'accepted',skylon_legal.accepted(auth.uid(),id)) order by kind),'[]'::jsonb))
  from skylon_legal.current_documents()
$$;

create or replace function public.legal_accept(selections jsonb)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
  viewer uuid := auth.uid();
  choice record;
  doc public.legal_documents;
  withdrawal skylon_legal.consent_reconfirmations;
begin
  if viewer is null or jsonb_typeof(selections) is distinct from 'array' or jsonb_array_length(selections)>3 then
    raise exception 'Invalid acceptance' using errcode='22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-legal-consent:'||viewer::text,0));
  select * into withdrawal from skylon_legal.consent_reconfirmations where user_id=viewer;
  if found and not skylon_legal.has_new_session(viewer,withdrawal.withdrawn_at) then
    raise exception 'Sign in again after withdrawing consent' using errcode='42501';
  end if;

  for choice in select * from jsonb_to_recordset(selections) as c(id uuid, checksum text) loop
    select * into doc from skylon_legal.current_documents() where id=choice.id and checksum=choice.checksum;
    if not found then raise exception 'Document version changed' using errcode='22023'; end if;
    insert into public.legal_acceptances(user_id,document_id) values(viewer,doc.id) on conflict do nothing;
    if doc.kind='consent' then
      update skylon_legal.consent_reconfirmations set reconfirmed_at=clock_timestamp()
      where user_id=viewer and reconfirmed_at is null;
    end if;
  end loop;
  return skylon_legal.has_access();
end;
$$;

create or replace function public.legal_revoke_consent()
returns void language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid(); withdrawal_time timestamptz;
begin
  if viewer is null then raise exception 'Authentication required' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-legal-consent:'||viewer::text,0));
  withdrawal_time := clock_timestamp();
  update public.legal_acceptances a set revoked_at=withdrawal_time
  from public.legal_documents d where a.document_id=d.id and d.kind='consent'
    and a.user_id=viewer and a.revoked_at is null;
  if not found then return; end if;
  insert into skylon_legal.consent_reconfirmations(user_id,withdrawn_at)
    values(viewer,withdrawal_time)
    on conflict (user_id) do update set withdrawn_at=excluded.withdrawn_at,reconfirmed_at=null;
end;
$$;

commit;
