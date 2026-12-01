begin;
create table public.legal_documents (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('offer','privacy','consent')),
  version text not null check (length(version) between 1 and 60),
  body text not null check (octet_length(body) between 1 and 200000),
  checksum text not null check (checksum ~ '^[0-9a-f]{64}$'),
  effective_at timestamptz not null,
  published_at timestamptz not null default clock_timestamp(),
  requires_reacceptance boolean not null default true,
  unique(kind,version),
  unique(kind,effective_at)
);
create function public.legal_document_checksum()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.checksum := encode(sha256(convert_to(new.body,'UTF8')),'hex');
  return new;
end;
$$;
revoke all on function public.legal_document_checksum() from public,anon,authenticated,service_role;
create trigger legal_document_checksum before insert on public.legal_documents
for each row execute function public.legal_document_checksum();

create table public.legal_acceptances (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  document_id uuid not null references public.legal_documents(id),
  accepted_at timestamptz not null default clock_timestamp(),
  revoked_at timestamptz,
  status text generated always as (case when revoked_at is null then 'accepted' else 'revoked' end) stored
);
create unique index legal_one_active_acceptance on public.legal_acceptances(user_id,document_id) where revoked_at is null;
create table public.legal_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  requested_at timestamptz not null default clock_timestamp(),
  resolved_at timestamptz
);
create unique index legal_one_open_deletion_request on public.legal_deletion_requests(user_id) where resolved_at is null;

alter table public.legal_documents enable row level security;
alter table public.legal_acceptances enable row level security;
alter table public.legal_deletion_requests enable row level security;
revoke all on public.legal_documents, public.legal_acceptances, public.legal_deletion_requests from public, anon, authenticated, service_role;

create schema skylon_legal;
revoke all on schema skylon_legal from public, anon, authenticated;
create function skylon_legal.current_documents()
returns setof public.legal_documents language sql stable set search_path = ''
as $$
  select distinct on (kind) * from public.legal_documents
  where effective_at <= now() order by kind,effective_at desc
$$;
create function skylon_legal.accepted(viewer uuid, document uuid)
returns boolean language sql stable set search_path = ''
as $$
  select exists (
    select 1
    from public.legal_documents current_doc
    join public.legal_documents old on old.kind=current_doc.kind
    join public.legal_acceptances a on a.document_id=old.id
    where current_doc.id=document and a.user_id=viewer and a.revoked_at is null
      and old.effective_at<=current_doc.effective_at and (
        old.id=current_doc.id or (current_doc.kind <> 'consent' and not exists (
          select 1 from public.legal_documents required
          where required.kind=current_doc.kind and required.requires_reacceptance
            and required.effective_at>old.effective_at and required.effective_at<=current_doc.effective_at
        ))
      )
  )
$$;
create function skylon_legal.has_access()
returns boolean language sql stable security definer set search_path = ''
as $$
  select count(*) = 2 and coalesce(bool_and(skylon_legal.accepted(auth.uid(),id)),false)
  from skylon_legal.current_documents() where kind in ('offer','privacy')
$$;

create function public.legal_status()
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('allowed',skylon_legal.has_access(),
    'documents',coalesce(jsonb_agg(jsonb_build_object('id',id,'kind',kind,'version',version,
      'checksum',checksum,'body',body,'effective_at',effective_at,
      'accepted',skylon_legal.accepted(auth.uid(),id)) order by kind),'[]'::jsonb))
  from skylon_legal.current_documents()
$$;

create function public.legal_accept(selections jsonb)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare viewer uuid := auth.uid(); choice record; doc public.legal_documents;
begin
  if viewer is null or jsonb_typeof(selections) is distinct from 'array' or jsonb_array_length(selections)>3 then
    raise exception 'Invalid acceptance' using errcode='22023';
  end if;
  for choice in select * from jsonb_to_recordset(selections) as c(id uuid, checksum text) loop
    select * into doc from skylon_legal.current_documents() where id=choice.id and checksum=choice.checksum;
    if not found then raise exception 'Document version changed' using errcode='22023'; end if;
    insert into public.legal_acceptances(user_id,document_id) values(viewer,doc.id) on conflict do nothing;
  end loop;
  return skylon_legal.has_access();
end;
$$;

create function public.legal_revoke_consent()
returns void language plpgsql security definer set search_path = ''
as $$
begin
  update public.legal_acceptances a set revoked_at=clock_timestamp()
  from public.legal_documents d where a.document_id=d.id and d.kind='consent'
    and a.user_id=auth.uid() and a.revoked_at is null;
end;
$$;

create function public.legal_request_deletion()
returns uuid language plpgsql security definer set search_path = ''
as $$
declare request_id uuid; viewer uuid := auth.uid();
begin
  if viewer is null then raise exception 'Authentication required' using errcode='42501'; end if;
  insert into public.legal_deletion_requests(user_id) values(viewer)
    on conflict (user_id) where resolved_at is null do update set user_id=excluded.user_id returning id into request_id;
  return request_id;
end;
$$;

create function public.legal_admin_publish(document_kind text, revision text, document_body text,
  starts_at timestamptz, require_again boolean)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare published uuid;
begin
  if auth.uid() is null or not coalesce(public.is_admin(),false) then raise exception 'Access denied' using errcode='42501'; end if;
  if starts_at is null or starts_at < statement_timestamp() - interval '1 minute' then
    raise exception 'Effective date cannot be backdated' using errcode='22023';
  end if;
  if document_body ~ '\[указать[^]]*\]' then raise exception 'Fill in the document particulars before publishing' using errcode='22023'; end if;
  insert into public.legal_documents(kind,version,body,effective_at,requires_reacceptance)
    values(document_kind,revision,document_body,starts_at,require_again) returning id into published;
  return published;
end;
$$;

create function public.legal_admin_history()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null or not coalesce(public.is_admin(),false) then raise exception 'Access denied' using errcode='42501'; end if;
  return jsonb_build_object('documents', coalesce((select jsonb_agg(to_jsonb(d) || jsonb_build_object(
    'accepted_count',(select count(*) from public.legal_acceptances a where a.document_id=d.id and a.revoked_at is null),
    'revoked_count',(select count(*) from public.legal_acceptances a where a.document_id=d.id and a.revoked_at is not null)
  ) order by d.effective_at desc) from public.legal_documents d),'[]'::jsonb),
  'deletion_requests',coalesce((select jsonb_agg(to_jsonb(r) order by r.requested_at desc)
    from public.legal_deletion_requests r where r.resolved_at is null),'[]'::jsonb));
end;
$$;

create function public.legal_admin_resolve_deletion(request_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null or not coalesce(public.is_admin(),false) then raise exception 'Access denied' using errcode='42501'; end if;
  update public.legal_deletion_requests set resolved_at=clock_timestamp()
    where id=request_id and resolved_at is null;
end;
$$;

-- Configured as PostgREST's pre-request hook by the deployment step.
-- Auth, recovery and support are outside PostgREST, and legal RPCs remain reachable.
create function public.skylon_legal_pre_request()
returns void language plpgsql stable security definer set search_path = ''
as $$
declare route text := regexp_replace(coalesce(current_setting('request.path',true),''),'^/rest/v1','');
begin
  if current_setting('role',true) not in ('anon','authenticated')
    or route in ('/rpc/legal_status','/rpc/legal_accept','/rpc/legal_revoke_consent',
      '/rpc/legal_request_deletion','/rpc/legal_admin_history','/rpc/legal_admin_publish','/rpc/legal_admin_resolve_deletion',
      '/rpc/get_maintenance')
    or skylon_legal.has_access() then return;
  end if;
  raise exception 'Current legal documents must be confirmed' using errcode='42501';
end;
$$;

revoke all on function public.legal_status(), public.legal_accept(jsonb), public.legal_revoke_consent(),
  public.legal_request_deletion(), public.legal_admin_publish(text,text,text,timestamptz,boolean),
  public.legal_admin_history(),public.legal_admin_resolve_deletion(uuid),public.skylon_legal_pre_request()
  from public, anon, authenticated, service_role;
grant execute on function public.legal_status(),public.skylon_legal_pre_request() to anon,authenticated,service_role;
grant execute on function public.legal_accept(jsonb),public.legal_revoke_consent(),public.legal_request_deletion(),
  public.legal_admin_publish(text,text,text,timestamptz,boolean),public.legal_admin_history(),
  public.legal_admin_resolve_deletion(uuid) to authenticated;
grant usage on schema skylon_legal to anon, authenticated;
grant execute on function skylon_legal.has_access() to anon, authenticated;
revoke execute on function skylon_legal.current_documents(),skylon_legal.accepted(uuid,uuid) from public;

commit;
