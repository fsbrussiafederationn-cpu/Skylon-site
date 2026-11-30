create table public."profiles" (
  "id" uuid not null,
  "email" text,
  "tg_id" bigint,
  "created_at" timestamp with time zone default now(),
  "gold" bigint default 0,
  "task_done" boolean default false,
  "display_id" bigint,
  "nickname" text,
  "is_banned" boolean default false,
  "ban_reason" text,
  "ban_until" timestamp with time zone,
  "is_verified" boolean default false,
  "is_admin" boolean default false,
  "banned_by" text,
  "is_premium" boolean default false,
  "name_color" text default '#ffffff'::text,
  "last_bonus" timestamp with time zone,
  "messages_count" integer default 0,
  "spins_count" integer default 0,
  "banner_url" text,
  "bot_started" boolean default false,
  "bio" text,
  "xp" integer default 0,
  "level" integer default 1,
  "prestige" integer default 0,
  "biggest_win" bigint default 0,
  "joined_at" timestamp with time zone default now(),
  "nick_changed_at" timestamp with time zone,
  "last_chat_xp" timestamp with time zone,
  "username" text,
  "skycoin" bigint default 0 not null,
  "avatar_url" text,
  "selected_medal" integer,
  "custom_id" text
);
alter table public."profiles" add constraint "profiles_display_id_key" UNIQUE (display_id);
alter table public."profiles" add constraint "profiles_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public."profiles" add constraint "profiles_pkey" PRIMARY KEY (id);
alter table public."profiles" add constraint "profiles_skycoin_check" CHECK ((skycoin >= 0));
alter table public."profiles" add constraint "skylon_custom_id_format" CHECK (((custom_id IS NULL) OR (custom_id ~ '^[A-Za-z0-9]{1,32}$'::text)));
alter table public."profiles" add constraint "skylon_username_format" CHECK (((username IS NULL) OR (username ~ '^[A-Za-z0-9_]{5,32}$'::text)));
CREATE UNIQUE INDEX skylon_username_unique ON public.profiles USING btree (lower(username));
CREATE UNIQUE INDEX skylon_custom_id_unique ON public.profiles USING btree (lower(COALESCE(custom_id, (display_id)::text)));
alter table public."profiles" enable row level security;
revoke all on table public."profiles" from public, anon, authenticated, service_role;
grant select, truncate, references, trigger, maintain on table public."profiles" to "anon";
grant insert, select, update, truncate, references, trigger, maintain on table public."profiles" to "authenticated";
grant truncate, references, trigger, maintain on table public."profiles" to "service_role";

create table public."skylon_payments" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "sc_amount" bigint not null,
  "amount_kopecks" bigint not null,
  "status" text default 'pending'::text not null,
  "operation_id" text,
  "created_at" timestamp with time zone default now() not null,
  "paid_at" timestamp with time zone
);
alter table public."skylon_payments" add constraint "skylon_payments_check" CHECK ((amount_kopecks = (sc_amount * 500)));
alter table public."skylon_payments" add constraint "skylon_payments_operation_id_key" UNIQUE (operation_id);
alter table public."skylon_payments" add constraint "skylon_payments_pkey" PRIMARY KEY (id);
alter table public."skylon_payments" add constraint "skylon_payments_sc_amount_check" CHECK ((sc_amount > 0));
alter table public."skylon_payments" add constraint "skylon_payments_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'paid'::text, 'cancelled'::text, 'refunded'::text])));
alter table public."skylon_payments" add constraint "skylon_payments_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id);
CREATE UNIQUE INDEX skylon_payments_operation_unique ON public.skylon_payments USING btree (operation_id);
alter table public."skylon_payments" enable row level security;
revoke all on table public."skylon_payments" from public, anon, authenticated, service_role;
grant insert, select, update, delete, truncate, references, trigger, maintain on table public."skylon_payments" to "service_role";
grant select on table public."skylon_payments" to "authenticated";

create table public."v10_withdrawals" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "game_id" text not null,
  "amount" bigint not null,
  "status" text default 'pending'::text not null,
  "created_at" timestamp with time zone default now() not null,
  "reserved_month" date
);
alter table public."v10_withdrawals" add constraint "v10_withdrawals_amount_check" CHECK (((amount >= 100) AND (amount <= 10000)));
alter table public."v10_withdrawals" add constraint "v10_withdrawals_pkey" PRIMARY KEY (id);
alter table public."v10_withdrawals" add constraint "v10_withdrawals_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'paid'::text, 'rejected'::text])));
alter table public."v10_withdrawals" add constraint "v10_withdrawals_user_id_fkey" FOREIGN KEY (user_id) REFERENCES profiles(id);
alter table public."v10_withdrawals" enable row level security;
revoke all on table public."v10_withdrawals" from public, anon, authenticated, service_role;
grant truncate, references, trigger, maintain on table public."v10_withdrawals" to "service_role";
grant select on table public."v10_withdrawals" to "authenticated";

-- Staging grants admin access through its own profiles, without a production email allowlist.
create function public.is_admin()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and is_admin);
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated, service_role;

create policy "p_admin_update" on public."profiles" as PERMISSIVE for UPDATE to "authenticated" using (public.is_admin()) with check (public.is_admin());
create policy "p_select" on public."profiles" as PERMISSIVE for SELECT to "authenticated" using (((id = auth.uid()) OR public.is_admin()));
create policy "payments_read_own" on public."skylon_payments" as PERMISSIVE for SELECT to "authenticated" using ((auth.uid() = user_id));
create policy "v10_read" on public."v10_withdrawals" as PERMISSIVE for SELECT to "authenticated" using (((user_id = auth.uid()) OR public.is_admin()));

create function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  new_display_id bigint;
  user_nickname text;
begin
  user_nickname := coalesce(new.raw_user_meta_data->>'nickname', split_part(new.email, '@', 1));
  loop
    new_display_id := floor(random() * 90000000 + 10000000)::bigint;
    exit when not exists (select 1 from public.profiles where display_id = new_display_id);
  end loop;
  insert into public.profiles (id, email, nickname, display_id, gold)
  values (new.id, new.email, user_nickname, new_display_id, 0);
  return new;
end;
$$;
revoke all on function public.handle_new_user() from public, anon, authenticated, service_role;

create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_user();
