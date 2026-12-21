-- ÄRR Portal – Version 9: Zugang nur per Einladungslink, Login mit Benutzername oder E-Mail
-- • Keine Selbst-Registrierung mehr: arr_join legt keine neuen Profile mehr an (außer beim allerersten Konto).
-- • Neuer Status „invited“: angelegt, aber noch kein Passwort gesetzt. Mit dem Einladungslink wird das Konto aktiv.
-- • Benutzername (username) für den Login; Links (Einladung / Passwort neu setzen) in arr_access_links (nur Server).
-- • Neues Recht „Passwort-Links erstellen“ (password_links).
-- Nach rights_v8.sql ausführen. Kann mehrfach ausgeführt werden.

alter table public.arr_profiles drop constraint if exists arr_profiles_status_check;
alter table public.arr_profiles add constraint arr_profiles_status_check check (status in ('invited', 'pending', 'active', 'blocked'));

alter table public.arr_profiles add column if not exists username text;
alter table public.arr_profiles drop constraint if exists arr_profiles_username_check;
alter table public.arr_profiles add constraint arr_profiles_username_check check (username is null or username ~ '^[a-z0-9._-]{3,30}$');
create unique index if not exists arr_profiles_username_uq on public.arr_profiles (lower(username));

-- Benutzername aus dem Charakternamen vorschlagen (für bestehende Konten)
create or replace function public.arr_username_from(p_name text)
returns text language sql immutable set search_path = '' as $$
  select left(coalesce(nullif(trim(both '.' from regexp_replace(regexp_replace(
    replace(replace(replace(replace(lower(coalesce(p_name, '')), 'ä', 'ae'), 'ö', 'oe'), 'ü', 'ue'), 'ß', 'ss'),
    '\s+', '.', 'g'), '[^a-z0-9._-]', '', 'g')), ''), 'mitglied'), 26)
$$;
do $$ declare r record; base text; cand text; i int; begin
  for r in select id, display_name from public.arr_profiles where username is null order by created_at loop
    base := public.arr_username_from(r.display_name);
    if char_length(base) < 3 then base := base || 'xyz'; base := left(base, 3); end if;
    cand := base; i := 1;
    while exists (select 1 from public.arr_profiles where lower(username) = cand) loop i := i + 1; cand := base || i; end loop;
    update public.arr_profiles set username = cand where id = r.id;
  end loop;
end $$;

create table if not exists public.arr_access_links (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  kind text not null check (kind in ('invite', 'reset')),
  token_hash text not null unique,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists arr_access_links_user_idx on public.arr_access_links(user_id);
alter table public.arr_access_links enable row level security;
revoke all on public.arr_access_links from anon, authenticated;
grant select, insert, update, delete on public.arr_access_links to service_role;
-- Edge Functions (Service-Rolle) brauchen Zugriff auf diese Tabellen
grant select, insert, update, delete on public.arr_member_roles, public.arr_log to service_role;
grant select on public.arr_ranks to service_role;

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log','password_links'
  ]::text[]
$$;

-- Kein Profil ohne Einladung (Ausnahme: das allererste Konto wird Owner)
create or replace function public.arr_join(p_name text default null)
returns public.arr_profiles language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid(); u auth.users; prof public.arr_profiles; top_rank uuid; nm text;
begin
  if uid is null then raise exception 'Nicht angemeldet.'; end if;
  select * into prof from public.arr_profiles where id = uid;
  if found then return prof; end if;
  perform pg_advisory_xact_lock(hashtext('arr_join'));
  if exists (select 1 from public.arr_profiles where is_owner) then
    raise exception 'Kein Zugang: Konten werden nur über einen Einladungslink der Leitung angelegt.';
  end if;
  select * into u from auth.users where id = uid;
  nm := left(coalesce(nullif(trim(p_name), ''), nullif(u.raw_user_meta_data ->> 'display_name', ''), nullif(split_part(u.email, '@', 1), ''), 'Admin'), 60);
  select id into top_rank from public.arr_ranks order by number desc, created_at limit 1;
  insert into public.arr_profiles(id, display_name, username, status, is_owner, rank_id)
  values (uid, nm, public.arr_username_from(nm), 'active', true, top_rank)
  returning * into prof;
  return prof;
end;
$$;
revoke all on function public.arr_join(text) from public, anon, authenticated;
grant execute on function public.arr_join(text) to authenticated;
revoke all on function public.arr_username_from(text) from public, anon, authenticated;

-- Rollen mit allen bisherigen Rechten bekommen das neue dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['password_links']) x)
where cardinality(array(select x from unnest(perms) x where x <> 'password_links')) >= 39;
