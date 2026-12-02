begin;

create schema skylon_skyid;
revoke all on schema skylon_skyid from public, anon, authenticated;

create table skylon_skyid.accounts (
  owner uuid primary key references auth.users(id) on delete cascade,
  telegram_id bigint not null check (telegram_id>0),
  password_salt text check (password_salt ~ '^[0-9a-f]{64}$')
);
create table skylon_skyid.challenges (
  id uuid primary key default gen_random_uuid(),
  mode text not null check (mode in ('login','register','link')),
  skyid text not null check (skyid ~ '^[A-Za-z0-9]{1,32}$'),
  owner uuid references auth.users(id) on delete cascade,
  proof text not null check (proof ~ '^[0-9a-f]{64}$'),
  network text not null check (network ~ '^[0-9a-f]{64}$'),
  telegram_id bigint,
  code_hash text,
  password_salt text,
  attempts integer not null default 0,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now()+interval '8 minutes',
  used_at timestamptz,
  check ((telegram_id is null)=(code_hash is null))
);
create index skyid_challenge_network on skylon_skyid.challenges(network,created_at);
create index skyid_challenge_telegram on skylon_skyid.challenges(telegram_id,created_at);
create index skyid_challenge_expiry on skylon_skyid.challenges(expires_at);
alter table skylon_skyid.accounts enable row level security;
alter table skylon_skyid.challenges enable row level security;
revoke all on all tables in schema skylon_skyid from public, anon, authenticated;

create function public.skylon_skyid_start(p_mode text,p_skyid text,p_owner uuid,p_proof text,p_network text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  account_id uuid;
  alias text;
  ticket uuid;
begin
  if p_mode not in ('login','register','link') or p_mode is null
    or coalesce(p_proof,'') !~ '^[0-9a-f]{64}$' or coalesce(p_network,'') !~ '^[0-9a-f]{64}$' then
    return jsonb_build_object('state','invalid');
  end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-skyid-network:'||p_network,0));
  delete from skylon_skyid.challenges where expires_at<now()-interval '1 hour';
  if (select count(*) from skylon_skyid.challenges where network=p_network and created_at>now()-interval '10 minutes')>=25 then
    return jsonb_build_object('state','limited');
  end if;

  if p_mode='link' then
    select p.id,coalesce(p.custom_id,p.display_id::text) into account_id,alias
      from public.profiles p where p.id=p_owner
      and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()));
    if account_id is null or alias is null then return jsonb_build_object('state','invalid'); end if;
    if exists(select from skylon_skyid.accounts a where a.owner=account_id) then return jsonb_build_object('state','linked'); end if;
  else
    if coalesce(p_skyid,'') !~ '^[A-Za-z0-9]{1,32}$' then return jsonb_build_object('state','invalid'); end if;
    select p.id,coalesce(p.custom_id,p.display_id::text) into account_id,alias
      from public.profiles p where lower(coalesce(p.custom_id,p.display_id::text))=lower(p_skyid);
    if p_mode='register' and account_id is not null then return jsonb_build_object('state','taken'); end if;
    if p_mode='login' and (account_id is null or not exists(select from skylon_skyid.accounts a where a.owner=account_id)) then
      return jsonb_build_object('state','unlinked');
    end if;
    alias := coalesce(alias,p_skyid);
  end if;
  insert into skylon_skyid.challenges(mode,skyid,owner,proof,network)
    values(p_mode,alias,account_id,p_proof,p_network) returning id into ticket;
  return jsonb_build_object('state','ready','id',ticket);
end
$$;

create function public.skylon_skyid_bot(p_id uuid,p_telegram bigint,p_code_hash text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  challenge skylon_skyid.challenges;
  expected bigint;
begin
  if p_telegram is null or p_telegram<=0 or coalesce(p_code_hash,'') !~ '^[0-9a-f]{64}$' then
    return jsonb_build_object('state','invalid');
  end if;
  perform pg_advisory_xact_lock(hashtextextended('skylon-skyid-telegram:'||p_telegram,0));
  select * into challenge from skylon_skyid.challenges where id=p_id for update;
  if not found or challenge.expires_at<=now() or challenge.used_at is not null or challenge.attempts>=5 then
    return jsonb_build_object('state','expired');
  end if;
  select a.telegram_id into expected from skylon_skyid.accounts a where a.owner=challenge.owner;
  if (challenge.mode='login' and expected is null) or (expected is not null and expected<>p_telegram)
    or (challenge.telegram_id is not null and challenge.telegram_id<>p_telegram) then
    return jsonb_build_object('state','chat');
  end if;
  if challenge.telegram_id is null and (select count(*) from skylon_skyid.challenges
    where telegram_id=p_telegram and created_at>now()-interval '10 minutes')>=10 then
    return jsonb_build_object('state','limited');
  end if;
  update skylon_skyid.challenges set telegram_id=p_telegram,code_hash=p_code_hash where id=p_id;
  return jsonb_build_object('state','ready','skyid',challenge.skyid);
end
$$;

create function public.skylon_skyid_verify(p_id uuid,p_proof text,p_code_hash text,p_owner uuid)
returns jsonb language plpgsql security definer set search_path=pg_catalog,extensions as $$
declare
  challenge skylon_skyid.challenges;
  current_name text;
  login_email text;
  salt text;
  linked_chat bigint;
begin
  select * into challenge from skylon_skyid.challenges where id=p_id and proof=p_proof for update;
  if not found or challenge.expires_at<=now() or challenge.used_at is not null then
    return jsonb_build_object('state','expired');
  end if;
  if challenge.mode='link' and challenge.owner is distinct from p_owner then return jsonb_build_object('state','expired'); end if;
  if challenge.attempts>=5 then return jsonb_build_object('state','locked'); end if;
  if challenge.telegram_id is null then return jsonb_build_object('state','waiting'); end if;
  if challenge.code_hash is distinct from p_code_hash then
    update skylon_skyid.challenges set attempts=attempts+1 where id=p_id;
    return jsonb_build_object('state',case when challenge.attempts>=4 then 'locked' else 'code' end);
  end if;

  update skylon_skyid.challenges set used_at=now() where id=p_id;
  if challenge.mode='register' then
    if exists(select from public.profiles p where lower(coalesce(p.custom_id,p.display_id::text))=lower(challenge.skyid)) then
      return jsonb_build_object('state','taken');
    end if;
    salt := encode(gen_random_bytes(32),'hex');
    update skylon_skyid.challenges set password_salt=salt where id=p_id;
    return jsonb_build_object('state','register','skyid',challenge.skyid,'salt',salt,
      'email','skyid-'||replace(p_id::text,'-','')||'@login.skylon.invalid');
  end if;

  select coalesce(p.custom_id,p.display_id::text),u.email into current_name,login_email
    from public.profiles p join auth.users u on u.id=p.id where p.id=challenge.owner
    and not (coalesce(p.is_banned,false) and (p.ban_until is null or p.ban_until>now()));
  if not found or login_email is null then return jsonb_build_object('state','invalid'); end if;
  if challenge.mode='link' then
    insert into skylon_skyid.accounts(owner,telegram_id) values(challenge.owner,challenge.telegram_id) on conflict do nothing;
    select a.telegram_id into linked_chat from skylon_skyid.accounts a where a.owner=challenge.owner;
    return jsonb_build_object('state',case when linked_chat=challenge.telegram_id then 'linked' else 'invalid' end);
  end if;
  select a.telegram_id,a.password_salt into linked_chat,salt from skylon_skyid.accounts a where a.owner=challenge.owner;
  if linked_chat is distinct from challenge.telegram_id or lower(current_name) is distinct from lower(challenge.skyid) then
    return jsonb_build_object('state','invalid');
  end if;
  return jsonb_build_object('state','login','skyid',current_name,'email',login_email,'salt',salt,'owner',challenge.owner);
end
$$;

-- GoTrue writes custom app metadata after inserting the auth user and its profile.
-- Verify the private enrollment and finalize the profile at commit time.
create function skylon_skyid.register_profile() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  enrollment text;
  challenge skylon_skyid.challenges;
begin
  if new.email is null or new.email !~ '^skyid-[0-9a-f]{32}@login\.skylon\.invalid$' then return new; end if;
  select u.raw_app_meta_data->>'skylon_skyid_enrollment' into enrollment from auth.users u where u.id=new.id;
  if enrollment is null or enrollment !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then
    raise exception 'skyid_registration_required' using errcode='42501';
  end if;
  select * into challenge from skylon_skyid.challenges where id=enrollment::uuid and mode='register'
    and owner is null and used_at>now()-interval '2 minutes' and telegram_id is not null and password_salt is not null for update;
  if not found or new.email<>'skyid-'||replace(enrollment,'-','')||'@login.skylon.invalid' then
    raise exception 'skyid_registration_required' using errcode='42501';
  end if;
  update public.profiles set custom_id=challenge.skyid,nickname=challenge.skyid where id=new.id;
  insert into skylon_skyid.accounts(owner,telegram_id,password_salt) values(new.id,challenge.telegram_id,challenge.password_salt);
  update skylon_skyid.challenges set owner=new.id where id=challenge.id;
  return new;
end
$$;
create constraint trigger skylon_skyid_registration after insert on public.profiles
  deferrable initially deferred for each row execute function skylon_skyid.register_profile();

revoke all on function public.skylon_skyid_start(text,text,uuid,text,text),public.skylon_skyid_bot(uuid,bigint,text),
  public.skylon_skyid_verify(uuid,text,text,uuid),skylon_skyid.register_profile() from public, anon, authenticated;
grant execute on function public.skylon_skyid_start(text,text,uuid,text,text),public.skylon_skyid_bot(uuid,bigint,text),
  public.skylon_skyid_verify(uuid,text,text,uuid) to service_role;
notify pgrst, 'reload schema';
commit;
