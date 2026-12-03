begin;

create schema skylon_dev;
revoke all on schema skylon_dev from public, anon, authenticated;

create table skylon_dev.members (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'Administrator'
    check (role in ('Owner','Administrator','Developer','Designer','Tester','DevOps'))
);

-- Match the existing administration entry points, using confirmed Auth accounts.
insert into skylon_dev.members(user_id,role)
select u.id, case when lower(u.email)='skylon.verified@gmail.com' then 'Owner' else 'Administrator' end
from auth.users u join public.profiles p on p.id=u.id
where u.email_confirmed_at is not null and p.is_admin is true
  and lower(u.email) in ('skylon.verified@gmail.com','angelinaskylona@gmail.com');

create table skylon_dev.entries (
  id bigint generated always as identity primary key,
  section text not null check (section in ('general','changelog','tasks','bugs','security','releases','builds','ideas','docs')),
  author uuid references auth.users(id) on delete set null,
  parent bigint references skylon_dev.entries(id),
  title text not null check (length(title)<=160),
  body text not null check (length(body)<=12000),
  status text not null default '',
  meta jsonb not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  edited boolean not null default false,
  pinned boolean not null default false,
  deleted boolean not null default false
);
create index dev_entries_feed on skylon_dev.entries(section,id desc) where not deleted;
create index dev_entries_replies on skylon_dev.entries(parent,id) where not deleted and parent is not null;

create table skylon_dev.files (
  id uuid primary key default gen_random_uuid(),
  owner uuid references auth.users(id) on delete set null,
  entry_id bigint references skylon_dev.entries(id) on delete cascade,
  created_at timestamptz not null default now(),
  name text not null,
  mime text not null,
  slot text not null check (slot in ('file','before','after')),
  content bytea not null check (octet_length(content) between 1 and 2097152)
);
create index dev_files_entry on skylon_dev.files(entry_id);
create index dev_files_drafts on skylon_dev.files(owner,created_at) where entry_id is null;

create table skylon_dev.reactions (
  entry_id bigint references skylon_dev.entries(id) on delete cascade,
  actor uuid references auth.users(id) on delete cascade,
  emoji text not null check (emoji in ('👍','❤️','🎉','👀','✅','🔥')),
  primary key(entry_id,actor,emoji)
);
create table skylon_dev.revisions (
  entry_id bigint references skylon_dev.entries(id) on delete cascade,
  revision bigint generated always as identity primary key,
  editor uuid references auth.users(id) on delete set null,
  edited_at timestamptz not null default now(),
  snapshot jsonb not null
);
create index dev_revisions_entry on skylon_dev.revisions(entry_id,revision desc);
create table skylon_dev.events (
  id bigint generated always as identity primary key,
  section text not null,
  kind text not null,
  actor uuid references auth.users(id) on delete set null,
  entry_id bigint references skylon_dev.entries(id) on delete set null,
  recipients uuid[] not null default '{}',
  created_at timestamptz not null default now()
);
create index dev_events_section on skylon_dev.events(section,id desc);
create table skylon_dev.reads (
  actor uuid references auth.users(id) on delete cascade,
  section text not null,
  through bigint not null,
  primary key(actor,section)
);
create table skylon_dev.presence (
  actor uuid primary key references auth.users(id) on delete cascade,
  seen_at timestamptz not null,
  typing_until timestamptz
);
create table skylon_dev.quota (
  actor uuid references auth.users(id) on delete cascade,
  bucket text not null,
  window_start timestamptz not null,
  hits integer not null,
  primary key(actor,bucket)
);

create function skylon_dev.eligible(p_actor uuid) returns boolean
language sql stable set search_path='' as $$
  select exists(
    select 1 from skylon_dev.members m join public.profiles p on p.id=m.user_id
      join auth.users u on u.id=m.user_id
    where m.user_id=p_actor and u.email_confirmed_at is not null and p.is_admin is true
      and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()))
  );
$$;

create function public.skylon_dev_allowed() returns boolean
language sql stable security definer set search_path='' as $$
  select coalesce(auth.uid() is not null and auth.jwt()->>'role'='authenticated'
    and skylon_dev.eligible(auth.uid()) and public.is_admin() is true
    and (auth.jwt()->>'aal'='aal2' or not exists(
      select 1 from auth.mfa_factors where user_id=auth.uid() and status='verified'
    )),false);
$$;
revoke all on function public.skylon_dev_allowed() from public,anon,authenticated;
grant execute on function public.skylon_dev_allowed() to authenticated;

-- Realtime rows only invalidate the client cache. All content is read through the RPC.
create table public.skylon_dev_signals (
  id bigint generated always as identity primary key
);
alter table public.skylon_dev_signals enable row level security;
revoke all on public.skylon_dev_signals from public,anon,authenticated;
grant select on public.skylon_dev_signals to authenticated;
create policy skylon_dev_live_read on public.skylon_dev_signals for select to authenticated
  using ((select public.skylon_dev_allowed()));
do $$
begin
  if exists(select from pg_publication where pubname='supabase_realtime' and puballtables) then
    raise exception 'Developer Workspace requires a Realtime publication with an explicit table list.';
  end if;
  if exists(select from pg_publication where pubname='supabase_realtime') then
    alter publication supabase_realtime add table public.skylon_dev_signals;
  end if;
end
$$;

do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname='skylon_dev' loop
    execute format('alter table skylon_dev.%I enable row level security',t);
  end loop;
end
$$;
revoke all on all tables in schema skylon_dev from public,anon,authenticated;

create function skylon_dev.limit_request(p_actor uuid,p_bucket text,p_limit integer) returns boolean
language sql volatile set search_path='' as $$
  insert into skylon_dev.quota as q(actor,bucket,window_start,hits)
    values(p_actor,p_bucket,clock_timestamp(),1)
  on conflict(actor,bucket) do update
    set hits=case when q.window_start<clock_timestamp()-interval '1 minute' then 1 else least(q.hits+1,p_limit+1) end,
        window_start=case when q.window_start<clock_timestamp()-interval '1 minute' then clock_timestamp() else q.window_start end
  returning hits<=p_limit;
$$;

create function skylon_dev.person(p_actor uuid) returns jsonb
language sql stable set search_path='' as $$
  select jsonb_build_object('id',p.id,'name',p.nickname,'username',p.username,'avatar',p.avatar_url,
    'role',m.role)
  from public.profiles p left join skylon_dev.members m on m.user_id=p.id where p.id=p_actor;
$$;
create function skylon_dev.entry(p_row skylon_dev.entries) returns jsonb
language sql stable set search_path='' as $$
  select to_jsonb(p_row)-'deleted'-'author' || jsonb_build_object(
    'author',skylon_dev.person(p_row.author),
    'files',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'name',f.name,'mime',f.mime,'slot',f.slot,'size',octet_length(f.content)) order by f.created_at)
      from skylon_dev.files f where f.entry_id=p_row.id),'[]'::jsonb),
    'reply', (select jsonb_build_object('id',q.id,'name',skylon_dev.person(q.author)->>'name','text',left(q.body,220))
      from skylon_dev.entries q where q.id=p_row.parent and not q.deleted),
    'reactions', coalesce((select jsonb_agg(to_jsonb(r) order by r.emoji) from (
      select emoji,count(*) as count,bool_or(actor=auth.uid()) as mine
      from skylon_dev.reactions where entry_id=p_row.id group by emoji
    ) r),'[]'::jsonb),
    'comments', (select count(*) from skylon_dev.entries e where e.parent=p_row.id and not e.deleted)
  );
$$;

create function skylon_dev.emit(p_actor uuid,p_section text,p_kind text,p_entry bigint,p_body text default '') returns void
language plpgsql set search_path='' as $$
begin
  insert into skylon_dev.events(actor,section,kind,entry_id,recipients)
  values(p_actor,p_section,p_kind,p_entry,array(
    select distinct p.id
    from regexp_matches(p_body,'(^|[^[:alnum:]_])@([[:alnum:]_]{2,32})','gi') as m
    join public.profiles p on lower(p.username)=lower(m[2])
    where p.id<>p_actor and skylon_dev.eligible(p.id)
  ));
  if p_kind not in ('file_staged','file_read','integration_read') then
    insert into public.skylon_dev_signals default values;
  end if;
end
$$;

create function skylon_dev.validate_meta(p_section text,p_status text,p_meta jsonb) returns void
language plpgsql set search_path='' as $$
declare
  allowed text[];
  statuses text[];
  element jsonb;
  key text;
  priority constant text[]:=array['Low','Medium','High','Critical'];
begin
  case p_section
    when 'changelog' then
      allowed:=array['version','category','area','files_changed','reason','testing','commit']; statuses:=array['published','draft'];
    when 'tasks' then
      allowed:=array['assignee','priority','due','checklist']; statuses:=array['planned','working','testing','done'];
    when 'bugs' then
      allowed:=array['reproduce','expected','actual','device','severity','assignee','changelog']; statuses:=array['open','working','fixed','closed'];
    when 'security' then
      allowed:=array['severity']; statuses:=array['open','resolved'];
    when 'releases' then
      allowed:=array['version','environment','build_status','testing','commit']; statuses:=array['draft','published'];
    when 'builds' then
      allowed:=array['version','environment','build_status','testing','commit']; statuses:=array[''];
    when 'ideas' then allowed:=array[]::text[]; statuses:=array['open','accepted','declined'];
    else allowed:=array[]::text[]; statuses:=array[''];
  end case;
  if jsonb_typeof(p_meta) is distinct from 'object' or octet_length(p_meta::text)>26000
    or not (p_status=any(statuses)) then raise exception 'dev_invalid' using errcode='22023'; end if;
  for key,element in select * from jsonb_each(p_meta) loop
    if not (key=any(allowed)) or (key<>'checklist' and (jsonb_typeof(element)<>'string' or length(element#>>'{}')>4000))
    then raise exception 'dev_invalid' using errcode='22023'; end if;
  end loop;
  if p_section in ('changelog','releases','builds') and coalesce(p_meta->>'version','') !~ '^[A-Za-z0-9][A-Za-z0-9.+_-]{0,39}$' then
    raise exception 'dev_version' using errcode='22023';
  end if;
  if coalesce(p_meta->>'commit','')<>'' and p_meta->>'commit' !~ '^https://github[.]com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/(commit/[0-9A-Fa-f]{7,64}|pull/[0-9]+)/?$' then
    raise exception 'dev_commit' using errcode='22023';
  end if;
  if p_section='changelog' and (coalesce(p_meta->>'category','') not in ('FEATURE','FIX','UI/UX','SECURITY','PERFORMANCE','DATABASE','UPDATE')
    or length(btrim(coalesce(p_meta->>'area',''))) not between 1 and 120) then
    raise exception 'dev_category' using errcode='22023';
  end if;
  if p_section in ('releases','builds') and (coalesce(p_meta->>'environment','') not in ('Production','Preview','Development')
    or coalesce(p_meta->>'build_status','') not in ('queued','running','passed','failed','canceled','unverified')) then
    raise exception 'dev_build' using errcode='22023';
  end if;
  if p_section in ('bugs','security') and coalesce(p_meta->>'severity','')<>all(priority) then
    raise exception 'dev_priority' using errcode='22023';
  end if;
  if p_section='tasks' then
    if coalesce(p_meta->>'priority','')<>all(priority) then raise exception 'dev_priority' using errcode='22023'; end if;
    if coalesce(p_meta->>'due','')<>'' then
      if p_meta->>'due' !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' then raise exception 'dev_date' using errcode='22023'; end if;
      perform (p_meta->>'due')::date;
    end if;
    element:=coalesce(p_meta->'checklist','[]');
    if jsonb_typeof(element)<>'array' or jsonb_array_length(element)>25 then raise exception 'dev_checklist' using errcode='22023'; end if;
    for element in select value from jsonb_array_elements(element) loop
      if jsonb_typeof(element) is distinct from 'object' or jsonb_typeof(element->'done') is distinct from 'boolean'
        or jsonb_typeof(element->'text') is distinct from 'string' or length(btrim(element->>'text')) not between 1 and 160
        or element-'done'-'text'<>'{}'::jsonb then raise exception 'dev_checklist' using errcode='22023'; end if;
    end loop;
  end if;
  if coalesce(p_meta->>'assignee','')<>'' and not skylon_dev.eligible((p_meta->>'assignee')::uuid) then
    raise exception 'dev_assignee' using errcode='22023';
  end if;
  if p_section='bugs' then
    if length(btrim(coalesce(p_meta->>'reproduce','')))=0 or length(btrim(coalesce(p_meta->>'expected','')))=0
      or length(btrim(coalesce(p_meta->>'actual','')))=0 or length(btrim(coalesce(p_meta->>'device','')))=0 then
      raise exception 'dev_body' using errcode='22023';
    end if;
    if p_status='fixed' and coalesce(p_meta->>'changelog','')='' then raise exception 'dev_change_required' using errcode='22023'; end if;
    if coalesce(p_meta->>'changelog','')<>'' then
      perform 1 from skylon_dev.entries where id=(p_meta->>'changelog')::bigint
        and section='changelog' and status='published' and not deleted for share;
      if not found then raise exception 'dev_change_required' using errcode='22023'; end if;
    end if;
  end if;
end
$$;

create function skylon_dev.store_file(p_actor uuid,p_payload jsonb) returns uuid
language plpgsql set search_path='' as $$
declare
  data bytea;
  label text:=p_payload->>'name';
  slot text:=coalesce(p_payload->>'slot','file');
  encoded text:=p_payload->>'data';
  file_mime text;
  stored uuid;
begin
  if label is null or length(label) not between 1 and 120 or label ~ '[[:cntrl:]/\\<>:]'
     or label in ('.','..') or length(coalesce(encoded,'')) not between 4 and 2796204
     or slot not in ('file','before','after') then raise exception 'dev_file' using errcode='22023'; end if;
  data:=decode(encoded,'base64');
  if octet_length(data) not between 1 and 2097152 then raise exception 'dev_file' using errcode='22023'; end if;
  case
    when label ~* '[.]png$' and octet_length(data)>=45 and substring(data for 16)=decode('89504e470d0a1a0a0000000d49484452','hex')
      and substring(data from octet_length(data)-11)=decode('0000000049454e44ae426082','hex') then
      if get_byte(data,16)<>0 or get_byte(data,17)<>0 or get_byte(data,20)<>0 or get_byte(data,21)<>0
        or (256*get_byte(data,18)+get_byte(data,19)) not between 1 and 4096
        or (256*get_byte(data,22)+get_byte(data,23)) not between 1 and 4096 then raise exception 'dev_file' using errcode='22023'; end if;
      file_mime:='image/png';
    when label ~* '[.]jpe?g$' and octet_length(data)>=18 and substring(data for 3)=decode('ffd8ff','hex')
      and substring(data from octet_length(data)-1)=decode('ffd9','hex') then file_mime:='image/jpeg';
    when label ~* '[.]webp$' and octet_length(data)>=20 and substring(data for 4)=decode('52494646','hex')
      and substring(data from 9 for 4)=decode('57454250','hex')
      and substring(data from 13 for 4) in (decode('56503820','hex'),decode('5650384c','hex'),decode('56503858','hex'))
      then file_mime:='image/webp';
    when label ~* '[.]pdf$' and octet_length(data)>=32 and substring(data for 5)=decode('255044462d','hex')
      and position(decode('2525454f46','hex') in substring(data from greatest(1,octet_length(data)-30)))>0
      then file_mime:='application/pdf';
    when label ~* '[.](txt|md|log|csv|json|diff|patch|sql|js|ts|css|yml|yaml|py|sh)$' then
      perform convert_from(data,'UTF8');
      file_mime:='text/plain';
    else raise exception 'dev_file' using errcode='22023';
  end case;
  if slot<>'file' and file_mime not like 'image/%' then raise exception 'dev_file' using errcode='22023'; end if;
  delete from skylon_dev.files where owner=p_actor and entry_id is null and created_at<now()-interval '1 day';
  if (select count(*) from skylon_dev.files where owner=p_actor and entry_id is null)>=12 then
    raise exception 'dev_file_limit' using errcode='22023';
  end if;
  insert into skylon_dev.files(owner,name,mime,slot,content) values(p_actor,label,file_mime,slot,data) returning id into stored;
  perform skylon_dev.emit(p_actor,'general','file_staged',null);
  return stored;
end
$$;

create function skylon_dev.attach(p_actor uuid,p_entry bigint,p_items jsonb,p_section text) returns void
language plpgsql set search_path='' as $$
declare
  changed integer;
begin
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items)>4
    or (select count(*) from skylon_dev.files where entry_id=p_entry)+jsonb_array_length(p_items)>8
    then raise exception 'dev_file_limit' using errcode='22023'; end if;
  update skylon_dev.files set entry_id=p_entry
    where id in (select value::uuid from jsonb_array_elements_text(p_items)) and owner=p_actor and entry_id is null
      and (slot='file' or p_section='changelog');
  get diagnostics changed=row_count;
  if changed<>jsonb_array_length(p_items) then raise exception 'dev_file' using errcode='22023'; end if;
end
$$;

create function skylon_dev.home(p_actor uuid,p_since bigint,p_active boolean) returns jsonb
language plpgsql set search_path='' as $$
begin
  if p_active then
    insert into skylon_dev.presence as p(actor,seen_at) values(p_actor,now())
      on conflict (actor) do update set seen_at=excluded.seen_at where p.seen_at<now()-interval '5 seconds';
  end if;
  return jsonb_build_object(
    'viewer',skylon_dev.person(p_actor),
    'through',coalesce((select max(id) from skylon_dev.events),0),
    'unread',coalesce((select jsonb_object_agg(section,count) from (
      select e.section,count(*) from skylon_dev.events e
      left join skylon_dev.reads r on r.actor=p_actor and r.section=e.section
      join skylon_dev.entries d on d.id=e.entry_id and not d.deleted
      where e.id>coalesce(r.through,0) and e.actor is distinct from p_actor
        and e.kind in ('post','task','task_status','published','build_passed','build_failed','critical')
      group by e.section
    ) u),'{}'::jsonb),
    'notices',case when p_since is null then '[]'::jsonb else coalesce((select jsonb_agg(to_jsonb(n) order by n.id) from (
      select e.id,e.section,e.kind,e.entry_id,d.title,p_actor=any(e.recipients) as mention
      from skylon_dev.events e join skylon_dev.entries d on d.id=e.entry_id and not d.deleted
      left join skylon_dev.reads r on r.actor=p_actor and r.section=e.section
      where e.id>greatest(p_since,coalesce(r.through,0)) and e.actor is distinct from p_actor
        and (e.kind in ('post','task','task_status','published','build_passed','build_failed','critical') or p_actor=any(e.recipients))
      order by e.id desc limit 12
    ) n),'[]'::jsonb) end,
    'members',coalesce((select jsonb_agg(skylon_dev.person(m.user_id)||jsonb_build_object(
      'online',coalesce(p.seen_at>now()-interval '32 seconds',false),'typing',coalesce(p.typing_until>now(),false))
      order by m.role='Owner' desc,p.seen_at desc nulls last,m.user_id)
      from skylon_dev.members m left join skylon_dev.presence p on p.actor=m.user_id where skylon_dev.eligible(m.user_id)),'[]'::jsonb),
    'active_tasks',(select count(*) from skylon_dev.entries where section='tasks' and not deleted and parent is null and status<>'done'),
    'recent',coalesce((select jsonb_agg(skylon_dev.entry(c) order by c.id desc) from (
      select * from skylon_dev.entries where section='changelog' and parent is null and status='published' and not deleted order by id desc limit 3
    ) c),'[]'::jsonb),
    'release',(select skylon_dev.entry(r) from skylon_dev.entries r
      where section='releases' and parent is null and status='published' and meta->>'environment'='Production' and not deleted
      order by updated_at desc,id desc limit 1)
  );
end
$$;

create function skylon_dev.list_entries(p_section text,p_data jsonb) returns jsonb
language sql stable set search_path='' as $$
  with page as (
    select e.* from skylon_dev.entries e
    where e.section=p_section and not e.deleted and (p_section='general' or e.parent is null)
      and e.id < coalesce((p_data->>'before')::bigint,9223372036854775807)
      and (coalesce(p_data->>'q','')='' or position(lower(left(p_data->>'q',120)) in lower(e.body||' '||e.title))>0)
      and (coalesce(p_data->>'author','')='' or e.author::text=p_data->>'author')
      and (coalesce(p_data->>'category','')='' or e.meta->>'category'=p_data->>'category')
      and (coalesce(p_data->>'version','')='' or lower(e.meta->>'version')=lower(left(p_data->>'version',40)))
      and (coalesce(p_data->>'day','')='' or (e.created_at at time zone 'Europe/Moscow')::date=(nullif(p_data->>'day',''))::date)
    order by e.id desc limit 50
  )
  select jsonb_build_object(
    'entries',coalesce((select jsonb_agg(skylon_dev.entry(page) order by id desc) from page),'[]'::jsonb),
    'through',coalesce((select max(id) from skylon_dev.events where section=p_section),0),
    'pinned',case when p_section='general' then coalesce((select jsonb_agg(skylon_dev.entry(p) order by p.id desc) from (
      select * from skylon_dev.entries where section='general' and pinned and not deleted order by id desc limit 10
    ) p),'[]'::jsonb) else '[]'::jsonb end
  );
$$;

create function skylon_dev.save_entry(p_actor uuid,p_data jsonb) returns bigint
language plpgsql set search_path='' as $$
#variable_conflict use_variable
declare
  row_data skylon_dev.entries;
  entry_id bigint:=(p_data->>'id')::bigint;
  reply_to bigint:=(p_data->>'parent')::bigint;
  section text:=p_data->>'section';
  title text:=btrim(coalesce(p_data->>'title',''));
  body text:=btrim(coalesce(p_data->>'body',''));
  status text:=coalesce(p_data->>'status','');
  meta jsonb:=coalesce(p_data->'meta','{}');
  files jsonb:=coalesce(p_data->'files','[]');
  event_kind text;
begin
  if section is null or section not in ('general','changelog','tasks','bugs','security','releases','builds','ideas','docs') then
    raise exception 'dev_invalid' using errcode='22023';
  end if;
  if entry_id is not null then
    select * into row_data from skylon_dev.entries e where e.id=entry_id and not e.deleted for update;
    if not found or row_data.author is distinct from p_actor or row_data.section<>section then
      raise exception 'dev_entry_access' using errcode='42501';
    end if;
    reply_to:=row_data.parent;
  end if;
  if reply_to is not null then
    perform 1 from skylon_dev.entries e where e.id=reply_to and e.section=section
      and (section='general' or e.parent is null) and not e.deleted for share;
    if not found then raise exception 'dev_parent' using errcode='22023'; end if;
  end if;
  if section='general' or reply_to is not null then
    title:=''; status:=''; meta:='{}';
    if body='' and (jsonb_array_length(files)=0 and not exists(select from skylon_dev.files f where f.entry_id=entry_id)) then
      raise exception 'dev_body' using errcode='22023';
    end if;
  else
    if title='' or body='' then raise exception 'dev_body' using errcode='22023'; end if;
    perform skylon_dev.validate_meta(section,status,meta);
  end if;

  if entry_id is null then
    insert into skylon_dev.entries as e(section,author,parent,title,body,status,meta)
      values(section,p_actor,reply_to,title,body,status,meta) returning e.id into entry_id;
    event_kind:=case when section='tasks' and reply_to is null then 'task' else 'post' end;
  else
    if section='changelog' and reply_to is null then
      if status<>'published' and exists(
        select from skylon_dev.entries e where e.section='bugs' and e.meta->>'changelog'=entry_id::text and not e.deleted
      ) then raise exception 'dev_linked' using errcode='22023'; end if;
      insert into skylon_dev.revisions(entry_id,editor,snapshot)
        values(entry_id,p_actor,skylon_dev.entry(row_data)-'reactions'-'comments');
    end if;
    update skylon_dev.entries as e set title=title,body=body,status=status,
      meta=meta,edited=true,updated_at=now() where e.id=entry_id;
    event_kind:=case when section='tasks' and row_data.status<>status then 'task_status' else 'edit' end;
  end if;
  perform skylon_dev.attach(p_actor,entry_id,files,section);
  if reply_to is null then
    if section in ('releases','changelog') and status='published' and row_data.status is distinct from status then
      event_kind:='published';
    elsif section='builds' and coalesce(row_data.meta->>'build_status','')<>meta->>'build_status' then
      event_kind:=case meta->>'build_status' when 'passed' then 'build_passed' when 'failed' then 'build_failed' else event_kind end;
    elsif section in ('bugs','security') and meta->>'severity'='Critical' and row_data.meta->>'severity' is distinct from 'Critical' then
      event_kind:='critical';
    end if;
  end if;
  perform skylon_dev.emit(p_actor,section,event_kind,entry_id,body);
  return entry_id;
end
$$;

create function public.skylon_dev_command(p_action text,p_data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
#variable_conflict use_column
declare
  viewer_id uuid:=auth.uid();
  section_code text:=p_data->>'section';
  id_value bigint;
  action_group text;
  quota integer;
  row_data skylon_dev.entries;
  file_data skylon_dev.files;
  requested text;
begin
  if not public.skylon_dev_allowed() then raise exception 'dev_forbidden' using errcode='42501'; end if;
  if p_action in ('upload','file','integration') then action_group:=p_action; quota:=case when p_action='file' then 60 else 16 end;
  elsif p_action in ('save','delete','move','check','react','pin','role') then action_group:='write'; quota:=48;
  else action_group:='read'; quota:=200;
  end if;
  if not skylon_dev.limit_request(viewer_id,action_group,quota) then return jsonb_build_object('error','dev_rate'); end if;

  -- Keep the quota charge when a well-formed or malformed request is rejected.
  begin
    if jsonb_typeof(p_data) is distinct from 'object' or octet_length(p_data::text)> (case when p_action='upload' then 2802000 else 54000 end) then
      raise exception 'dev_invalid' using errcode='22023';
    end if;
    case p_action
      when 'home' then return skylon_dev.home(viewer_id,(p_data->>'since')::bigint,coalesce((p_data->>'active')::boolean,false));
      when 'list' then return skylon_dev.list_entries(section_code,p_data);
      when 'seen' then
        insert into skylon_dev.reads as r(actor,section,through)
          select viewer_id,section_code,least((p_data->>'through')::bigint,max(e.id))
          from skylon_dev.events e where e.section=section_code having count(*)>0
          on conflict (actor,section) do update set through=greatest(r.through,excluded.through);
      when 'typing' then
        insert into skylon_dev.presence as p(actor,seen_at,typing_until)
          values(viewer_id,now(),now()+interval '7 seconds')
          on conflict (actor) do update set seen_at=now(),typing_until=excluded.typing_until
          where p.typing_until is null or p.typing_until<now()+interval '4 seconds';
        if found then insert into public.skylon_dev_signals default values; end if;
      when 'upload' then return jsonb_build_object('id',skylon_dev.store_file(viewer_id,p_data));
      when 'file' then
        select f.* into file_data from skylon_dev.files f join skylon_dev.entries e on e.id=f.entry_id
          where f.id=(p_data->>'id')::uuid and not e.deleted;
        if not found then raise exception 'dev_entry_access' using errcode='42501'; end if;
        select e.section into section_code from skylon_dev.entries e where e.id=file_data.entry_id;
        perform skylon_dev.emit(viewer_id,section_code,'file_read',file_data.entry_id);
        return jsonb_build_object('name',file_data.name,'mime',file_data.mime,'content',encode(file_data.content,'base64'));
      when 'audit' then return jsonb_build_object('events',coalesce(
        (select jsonb_agg(to_jsonb(a) order by a.id desc) from (
          select e.id,e.kind,e.section,e.entry_id,e.created_at,skylon_dev.person(e.actor) as actor
          from skylon_dev.events e where e.id<coalesce((p_data->>'before')::bigint,9223372036854775807)
          order by e.id desc limit 50
        ) a),'[]'::jsonb));
      when 'integration_confirm' then return jsonb_build_object('ok',true);
      when 'integration' then
        perform skylon_dev.emit(viewer_id,'builds','integration_read',null);
      when 'save' then return jsonb_build_object('id',skylon_dev.save_entry(viewer_id,p_data));
      when 'role' then
        if not exists(select from skylon_dev.members m where m.user_id=viewer_id and m.role='Owner')
          or not skylon_dev.eligible((p_data->>'user')::uuid)
          or coalesce(p_data->>'role','') not in ('Administrator','Developer','Designer','Tester','DevOps')
          then raise exception 'dev_entry_access' using errcode='42501'; end if;
        update skylon_dev.members m set role=p_data->>'role' where m.user_id=(p_data->>'user')::uuid and m.role<>'Owner';
        if found then perform skylon_dev.emit(viewer_id,'general','role',null); end if;
      when 'detail','delete','move','check','react','pin' then
        id_value:=(p_data->>'id')::bigint;
        if p_action='detail' then
          select * into row_data from skylon_dev.entries e where e.id=id_value and not e.deleted;
        else
          select * into row_data from skylon_dev.entries e where e.id=id_value and not e.deleted for update;
        end if;
        if not found then raise exception 'dev_entry_access' using errcode='42501'; end if;
        case p_action
          when 'detail' then return jsonb_build_object('entry',skylon_dev.entry(row_data),
            'comments',coalesce((select jsonb_agg(skylon_dev.entry(c) order by c.id) from (
              select * from skylon_dev.entries e where e.parent=id_value and not e.deleted order by e.id desc limit 75
            ) c),'[]'::jsonb),
            'history',coalesce((select jsonb_agg((to_jsonb(v)-'entry_id'-'editor')||jsonb_build_object('editor',skylon_dev.person(v.editor)) order by v.revision desc)
              from (select * from skylon_dev.revisions r where r.entry_id=id_value order by revision desc limit 50) v),'[]'::jsonb));
          when 'delete' then
            if row_data.author is distinct from viewer_id then raise exception 'dev_entry_access' using errcode='42501'; end if;
            if row_data.section='changelog' and exists(
              select from skylon_dev.entries e where e.section='bugs' and e.meta->>'changelog'=id_value::text and not e.deleted
            ) then raise exception 'dev_linked' using errcode='22023'; end if;
            update skylon_dev.entries e set deleted=true,body='',title='',meta='{}',pinned=false,updated_at=now() where e.id=id_value;
            delete from skylon_dev.files f where f.entry_id=id_value;
          when 'move' then
            if row_data.section<>'tasks' or row_data.parent is not null or coalesce(p_data->>'status','') not in ('planned','working','testing','done')
              then raise exception 'dev_invalid' using errcode='22023'; end if;
            if row_data.status=p_data->>'status' then return jsonb_build_object('ok',true); end if;
            update skylon_dev.entries e set status=p_data->>'status',updated_at=now() where e.id=id_value;
          when 'check' then
            if row_data.section<>'tasks' or row_data.parent is not null or jsonb_typeof(p_data->'done') is distinct from 'boolean'
              or jsonb_typeof(p_data->'index') is distinct from 'number'
              or (p_data->>'index')::integer not between 0 and coalesce(jsonb_array_length(row_data.meta->'checklist'),0)-1
              then raise exception 'dev_invalid' using errcode='22023'; end if;
            update skylon_dev.entries e
              set meta=jsonb_set(e.meta,array['checklist',p_data->>'index','done'],p_data->'done',false),updated_at=now()
              where e.id=id_value;
          when 'react' then
            requested:=p_data->>'emoji';
            if coalesce(requested,'') not in ('👍','❤️','🎉','👀','✅','🔥') then raise exception 'dev_invalid' using errcode='22023'; end if;
            delete from skylon_dev.reactions r where r.entry_id=id_value and r.actor=viewer_id and r.emoji=requested;
            if not found then insert into skylon_dev.reactions(entry_id,actor,emoji) values(id_value,viewer_id,requested); end if;
          when 'pin' then
            if row_data.section<>'general' then raise exception 'dev_invalid' using errcode='22023'; end if;
            update skylon_dev.entries e set pinned=not e.pinned,updated_at=now() where e.id=id_value;
        end case;
        perform skylon_dev.emit(viewer_id,row_data.section,case when p_action='move' then 'task_status' else p_action end,id_value);
      else raise exception 'dev_invalid' using errcode='22023';
    end case;
    return jsonb_build_object('ok',true);
  exception
    when invalid_parameter_value or invalid_text_representation or datetime_field_overflow or invalid_datetime_format
      or not_null_violation or check_violation or character_not_in_repertoire or numeric_value_out_of_range
      or insufficient_privilege
    then return jsonb_build_object('error',case when sqlerrm like 'dev_%' then sqlerrm else 'dev_invalid' end);
  end;
end
$$;
revoke all on function public.skylon_dev_command(text,jsonb) from public,anon,authenticated;
grant execute on function public.skylon_dev_command(text,jsonb) to authenticated;
revoke all on all functions in schema skylon_dev from public,anon,authenticated;

notify pgrst,'reload schema';
commit;
