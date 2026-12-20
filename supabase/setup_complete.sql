-- ÄRR Portal – komplette Einrichtung für eine LEERE Supabase-Datenbank
-- Einmal komplett im SQL Editor ausführen. Enthält schema.sql + rights_v2.sql + die bisherigen Rollen.

-- ÄRR Portal – Supabase-Schema
-- Läuft im selben Supabase-Projekt wie Squad Hub. Alle Tabellen und Funktionen
-- tragen das Präfix arr_, damit sich die beiden Seiten nicht in die Quere kommen.
-- Das Skript kann mehrfach ausgeführt werden.

create extension if not exists pgcrypto;

-- ───────────────────────── Tabellen ─────────────────────────
create table if not exists public.arr_roles (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(name) between 1 and 40),
  color text not null default '#57b99a' check (color ~ '^#[0-9a-fA-F]{6}$'),
  rank int not null default 10 check (rank between 0 and 999),
  perms text[] not null default '{}' check (perms <@ array[
    'members.approve','members.manage','roles.manage',
    'forum.post','forum.announce','forum.moderate',
    'calendar.create','calendar.manage','notify.broadcast']::text[]),
  created_at timestamptz not null default now()
);

create table if not exists public.arr_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 40),
  discord_name text check (discord_name is null or char_length(discord_name) <= 40),
  character_name text check (character_name is null or char_length(character_name) <= 60),
  bio text check (bio is null or char_length(bio) <= 400),
  role_id uuid references public.arr_roles(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','active','blocked')),
  is_owner boolean not null default false,
  show_online boolean not null default true,
  notify_enabled boolean not null default true,
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.arr_member_admin_details (
  user_id uuid primary key references public.arr_profiles(id) on delete cascade,
  service_number text check (service_number is null or service_number ~ '^[0-9]{1,8}$'),
  birthday date,
  requested_department text check (requested_department is null or char_length(requested_department) <= 80),
  updated_at timestamptz not null default now()
);

create table if not exists public.arr_posts (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 120),
  body text not null check (char_length(body) between 1 and 6000),
  category text not null default 'general' check (category in ('announcements','general','questions')),
  author_id uuid not null default auth.uid() references public.arr_profiles(id) on delete cascade,
  pinned boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.arr_replies (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.arr_posts(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 3000),
  author_id uuid not null default auth.uid() references public.arr_profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.arr_events (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 120),
  description text check (description is null or char_length(description) <= 3000),
  location text check (location is null or char_length(location) <= 120),
  starts_at timestamptz not null,
  ends_at timestamptz,
  created_by uuid not null default auth.uid() references public.arr_profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  check (ends_at is null or ends_at >= starts_at)
);

create table if not exists public.arr_rsvps (
  event_id uuid not null references public.arr_events(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.arr_profiles(id) on delete cascade,
  status text not null check (status in ('yes','maybe','no')),
  updated_at timestamptz not null default now(),
  primary key (event_id, user_id)
);

create table if not exists public.arr_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  kind text not null default 'info',
  title text not null check (char_length(title) between 1 and 120),
  body text not null default '' check (char_length(body) <= 1000),
  link text,
  read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists arr_posts_created_idx on public.arr_posts(created_at desc);
create index if not exists arr_replies_post_idx on public.arr_replies(post_id, created_at);
create index if not exists arr_events_starts_idx on public.arr_events(starts_at);
create index if not exists arr_notifications_user_idx on public.arr_notifications(user_id, created_at desc);
create index if not exists arr_profiles_role_idx on public.arr_profiles(role_id);
create index if not exists arr_posts_author_idx on public.arr_posts(author_id);
create index if not exists arr_replies_author_idx on public.arr_replies(author_id);
create index if not exists arr_events_creator_idx on public.arr_events(created_by);
create index if not exists arr_rsvps_user_idx on public.arr_rsvps(user_id);

-- Standardrollen (nur beim ersten Mal)
insert into public.arr_roles(name, color, rank, perms)
select * from (values
  ('Leitung',  '#d0ad68', 100, array['members.approve','members.manage','roles.manage','forum.post','forum.announce','forum.moderate','calendar.create','calendar.manage','notify.broadcast']),
  ('Arzt',     '#57b99a',  50, array['forum.post','calendar.create']),
  ('Sanitäter','#77a8bd',  30, array['forum.post','calendar.create']),
  ('Anwärter', '#92a19f',  10, array['forum.post'])
) v(name, color, rank, perms)
where not exists (select 1 from public.arr_roles);

-- ───────────────────────── Hilfsfunktionen ─────────────────────────
create or replace function public.arr_is_active()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.arr_profiles where id = (select auth.uid()) and status = 'active')
$$;

create or replace function public.arr_can(p text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.arr_profiles m left join public.arr_roles r on r.id = m.role_id
    where m.id = (select auth.uid()) and m.status = 'active'
      and (m.is_owner or p = any (coalesce(r.perms, '{}'))))
$$;

-- Rang einer Person: Inhaber 1000, sonst Rang der Rolle, ohne Rolle 0.
create or replace function public.arr_rank_of(p_user uuid)
returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select case when m.is_owner then 1000 else coalesce(r.rank, 0) end
    from public.arr_profiles m left join public.arr_roles r on r.id = m.role_id where m.id = p_user), -1)
$$;

create or replace function public.arr_notify_users(p_users uuid[], p_kind text, p_title text, p_body text, p_link text)
returns void language sql security definer set search_path = '' as $$
  insert into public.arr_notifications(user_id, kind, title, body, link)
  select distinct u, p_kind, left(p_title, 120), left(coalesce(p_body, ''), 1000), p_link
  from unnest(p_users) u where u is not null
$$;

-- ───────────────────────── Aufrufbare Funktionen (RPC) ─────────────────────────
-- Beim ersten Login: eigenes Portal-Profil anlegen. Die allererste Person wird Inhaber.
create or replace function public.arr_join(p_name text default null)
returns public.arr_profiles language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  u auth.users;
  prof public.arr_profiles;
  first_one boolean;
  lead_role uuid;
  nm text;
  disc text;
begin
  if uid is null then raise exception 'Nicht angemeldet.'; end if;
  select * into prof from public.arr_profiles where id = uid;
  if found then return prof; end if;

  select * into u from auth.users where id = uid;
  nm := left(coalesce(nullif(trim(p_name), ''),
                      nullif(u.raw_user_meta_data ->> 'display_name', ''),
                      nullif(u.raw_user_meta_data -> 'custom_claims' ->> 'global_name', ''),
                      nullif(u.raw_user_meta_data ->> 'full_name', ''),
                      nullif(split_part(u.email, '@', 1), ''), 'Mitglied'), 40);
  if u.raw_app_meta_data ->> 'provider' = 'discord' then
    disc := left(coalesce(u.raw_user_meta_data ->> 'full_name', u.raw_user_meta_data ->> 'name'), 40);
  end if;

  perform pg_advisory_xact_lock(hashtext('arr_join'));
  first_one := not exists (select 1 from public.arr_profiles where is_owner);
  select id into lead_role from public.arr_roles order by rank desc limit 1;

  insert into public.arr_profiles(id, display_name, discord_name, status, is_owner, role_id)
  values (uid, nm, disc, case when first_one then 'active' else 'pending' end, first_one,
          case when first_one then lead_role end)
  returning * into prof;

  if not first_one then
    perform public.arr_notify_users(array(
      select m.id from public.arr_profiles m left join public.arr_roles r on r.id = m.role_id
      where m.status = 'active' and (m.is_owner or 'members.approve' = any (coalesce(r.perms, '{}')))),
      'member', 'Neue Anmeldung', nm || ' wartet auf Freischaltung.', 'admin');
  end if;
  return prof;
end;
$$;

-- Mitglied freischalten, sperren oder Rolle ändern.
create or replace function public.arr_set_member(p_user uuid, p_status text, p_role uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  tgt public.arr_profiles;
  my_rank int := public.arr_rank_of(auth.uid());
  new_rank int;
  role_name text;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  select * into tgt from public.arr_profiles where id = p_user for update;
  if not found then raise exception 'Mitglied nicht gefunden.'; end if;
  if p_user = me then raise exception 'Du kannst deinen eigenen Zugang nicht ändern.'; end if;
  if tgt.is_owner then raise exception 'Der Portal-Inhaber kann nicht geändert werden.'; end if;
  if p_status not in ('pending','active','blocked') then raise exception 'Ungültiger Status.'; end if;

  if tgt.status = 'pending' then
    if not (public.arr_can('members.approve') or public.arr_can('members.manage')) then
      raise exception 'Dir fehlt das Recht, Mitglieder freizuschalten.'; end if;
  elsif not public.arr_can('members.manage') then
    raise exception 'Dir fehlt das Recht, Mitglieder zu verwalten.';
  end if;

  if public.arr_rank_of(p_user) >= my_rank then
    raise exception 'Diese Person steht im Rang gleich oder über dir.'; end if;
  if p_role is not null then
    select rank, name into new_rank, role_name from public.arr_roles where id = p_role;
    if not found then raise exception 'Rolle nicht gefunden.'; end if;
    if new_rank >= my_rank then raise exception 'Du kannst nur Rollen unter deinem eigenen Rang vergeben.'; end if;
  end if;

  update public.arr_profiles set status = p_status, role_id = p_role, updated_at = now() where id = p_user;

  if tgt.status <> 'active' and p_status = 'active' then
    perform public.arr_notify_users(array[p_user], 'member', 'Zugang freigeschaltet',
      'Willkommen bei den Ärzten Red Redriver!' || coalesce(' Deine Rolle: ' || role_name || '.', ''), 'overview');
  elsif p_status = 'active' and p_role is distinct from tgt.role_id then
    perform public.arr_notify_users(array[p_user], 'member', 'Neue Rolle',
      coalesce('Du bist jetzt ' || role_name || '.', 'Deine Rolle wurde entfernt.'), 'profile');
  end if;
end;
$$;

-- Rolle anlegen oder ändern.
create or replace function public.arr_save_role(p_id uuid, p_name text, p_color text, p_rank int, p_perms text[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  is_owner boolean := coalesce((select m.is_owner from public.arr_profiles m where m.id = auth.uid()), false);
  my_perms text[] := coalesce((select r.perms from public.arr_profiles m join public.arr_roles r on r.id = m.role_id where m.id = auth.uid()), '{}');
  old_rank int;
  rid uuid;
begin
  if not public.arr_can('roles.manage') then raise exception 'Dir fehlt das Recht, Rollen zu verwalten.'; end if;
  if p_rank >= my_rank then raise exception 'Der Rang muss unter deinem eigenen liegen (%).', my_rank; end if;
  if not is_owner and not (coalesce(p_perms, '{}') <@ my_perms) then
    raise exception 'Du kannst nur Rechte vergeben, die du selbst hast.'; end if;
  if p_id is null then
    insert into public.arr_roles(name, color, rank, perms) values (trim(p_name), p_color, p_rank, coalesce(p_perms, '{}')) returning id into rid;
  else
    select rank into old_rank from public.arr_roles where id = p_id for update;
    if not found then raise exception 'Rolle nicht gefunden.'; end if;
    if old_rank >= my_rank then raise exception 'Diese Rolle steht gleich oder über deiner.'; end if;
    update public.arr_roles set name = trim(p_name), color = p_color, rank = p_rank, perms = coalesce(p_perms, '{}')
    where id = p_id returning id into rid;
  end if;
  return rid;
end;
$$;

create or replace function public.arr_delete_role(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare old_rank int;
begin
  if not public.arr_can('roles.manage') then raise exception 'Dir fehlt das Recht, Rollen zu verwalten.'; end if;
  select rank into old_rank from public.arr_roles where id = p_id;
  if not found then raise exception 'Rolle nicht gefunden.'; end if;
  if old_rank >= public.arr_rank_of(auth.uid()) then raise exception 'Diese Rolle steht gleich oder über deiner.'; end if;
  delete from public.arr_roles where id = p_id;
end;
$$;

-- Rundschreiben an alle aktiven Mitglieder.
create or replace function public.arr_broadcast(p_title text, p_body text)
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('notify.broadcast') then raise exception 'Dir fehlt das Recht für Rundschreiben.'; end if;
  if char_length(trim(coalesce(p_title, ''))) = 0 then raise exception 'Bitte einen Titel angeben.'; end if;
  perform public.arr_notify_users(array(select id from public.arr_profiles where status = 'active'),
    'broadcast', trim(p_title), p_body, null);
  select count(*) into n from public.arr_profiles where status = 'active';
  return n;
end;
$$;

-- ───────────────────────── Trigger ─────────────────────────
create or replace function public.arr_posts_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    new.author_id := old.author_id;
    new.created_at := old.created_at;
    new.updated_at := now();
    if new.pinned is distinct from old.pinned and not public.arr_can('forum.moderate') then
      raise exception 'Nur Moderatoren können Beiträge anheften.'; end if;
  elsif new.pinned and not public.arr_can('forum.moderate') then
    raise exception 'Nur Moderatoren können Beiträge anheften.';
  end if;
  return new;
end;
$$;
drop trigger if exists arr_posts_guard on public.arr_posts;
create trigger arr_posts_guard before insert or update on public.arr_posts
for each row execute function public.arr_posts_guard();

create or replace function public.arr_replies_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.author_id := old.author_id; new.post_id := old.post_id;
  new.created_at := old.created_at; new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists arr_replies_guard on public.arr_replies;
create trigger arr_replies_guard before update on public.arr_replies
for each row execute function public.arr_replies_guard();

create or replace function public.arr_events_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.created_by := old.created_by; new.created_at := old.created_at;
  return new;
end;
$$;
drop trigger if exists arr_events_guard on public.arr_events;
create trigger arr_events_guard before update on public.arr_events
for each row execute function public.arr_events_guard();

create or replace function public.arr_profiles_touch()
returns trigger language plpgsql set search_path = '' as $$
begin
  if (new.display_name, new.discord_name, new.character_name, new.bio, new.show_online, new.notify_enabled)
     is distinct from (old.display_name, old.discord_name, old.character_name, old.bio, old.show_online, old.notify_enabled) then
    new.updated_at := now();
  end if;
  return new;
end;
$$;
drop trigger if exists arr_profiles_touch on public.arr_profiles;
create trigger arr_profiles_touch before update on public.arr_profiles
for each row execute function public.arr_profiles_touch();

-- Benachrichtigungen bei neuen Beiträgen, Antworten und Terminen
create or replace function public.arr_on_post()
returns trigger language plpgsql security definer set search_path = '' as $$
declare who text := (select display_name from public.arr_profiles where id = new.author_id);
begin
  perform public.arr_notify_users(array(
    select id from public.arr_profiles where status = 'active' and notify_enabled and id <> new.author_id),
    'post', case when new.category = 'announcements' then 'Neue Bekanntmachung' else 'Neuer Beitrag' end,
    coalesce(who, 'Jemand') || ': „' || new.title || '“', 'post:' || new.id);
  return null;
end;
$$;
drop trigger if exists arr_on_post on public.arr_posts;
create trigger arr_on_post after insert on public.arr_posts
for each row execute function public.arr_on_post();

create or replace function public.arr_on_reply()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  who text := (select display_name from public.arr_profiles where id = new.author_id);
  p public.arr_posts;
begin
  select * into p from public.arr_posts where id = new.post_id;
  perform public.arr_notify_users(array(
    select x.uid from (
      select p.author_id as uid
      union select author_id from public.arr_replies where post_id = new.post_id
    ) x join public.arr_profiles m on m.id = x.uid
    where m.status = 'active' and x.uid <> new.author_id),
    'reply', 'Neue Antwort', coalesce(who, 'Jemand') || ' hat auf „' || p.title || '“ geantwortet.', 'post:' || new.post_id);
  return null;
end;
$$;
drop trigger if exists arr_on_reply on public.arr_replies;
create trigger arr_on_reply after insert on public.arr_replies
for each row execute function public.arr_on_reply();

create or replace function public.arr_on_event()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.arr_notify_users(array(
    select id from public.arr_profiles where status = 'active' and notify_enabled and id <> new.created_by),
    'event', 'Neuer Termin',
    new.title || ' · ' || to_char(new.starts_at at time zone 'Europe/Berlin', 'DD.MM. HH24:MI') || ' Uhr', 'event:' || new.id);
  return null;
end;
$$;
drop trigger if exists arr_on_event on public.arr_events;
create trigger arr_on_event after insert on public.arr_events
for each row execute function public.arr_on_event();

-- ───────────────────────── Zugriffsrechte ─────────────────────────
do $$ declare t text; begin
  foreach t in array array['arr_roles','arr_profiles','arr_member_admin_details','arr_posts','arr_replies','arr_events','arr_rsvps','arr_notifications'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

grant select on public.arr_roles to authenticated;
grant select on public.arr_profiles to authenticated;
grant update (display_name, discord_name, character_name, bio, show_online, notify_enabled, last_seen_at) on public.arr_profiles to authenticated;
grant select, insert, delete on public.arr_posts to authenticated;
grant update (title, body, category, pinned) on public.arr_posts to authenticated;
grant select, insert, delete on public.arr_replies to authenticated;
grant update (body) on public.arr_replies to authenticated;
grant select, insert, delete on public.arr_events to authenticated;
grant update (title, description, location, starts_at, ends_at) on public.arr_events to authenticated;
grant select, insert, update, delete on public.arr_rsvps to authenticated;
grant select, delete on public.arr_notifications to authenticated;
grant update (read) on public.arr_notifications to authenticated;

do $$ declare f text; begin
  foreach f in array array['arr_is_active()','arr_can(text)','arr_rank_of(uuid)','arr_notify_users(uuid[],text,text,text,text)',
    'arr_join(text)','arr_set_member(uuid,text,uuid)','arr_save_role(uuid,text,text,int,text[])','arr_delete_role(uuid)',
    'arr_broadcast(text,text)','arr_on_post()','arr_on_reply()','arr_on_event()'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.arr_is_active() to authenticated;
grant execute on function public.arr_can(text) to authenticated;
grant execute on function public.arr_rank_of(uuid) to authenticated;
grant execute on function public.arr_join(text) to authenticated;
grant execute on function public.arr_set_member(uuid,text,uuid) to authenticated;
grant execute on function public.arr_save_role(uuid,text,text,int,text[]) to authenticated;
grant execute on function public.arr_delete_role(uuid) to authenticated;
grant execute on function public.arr_broadcast(text,text) to authenticated;

-- Rollen: alle Angemeldeten dürfen lesen (nur Namen/Farben), Änderungen nur per Funktion.
drop policy if exists arr_roles_read on public.arr_roles;
create policy arr_roles_read on public.arr_roles for select to authenticated using (true);

-- Profile: eigenes Profil immer; aktive Mitglieder sehen aktive Kollegen; Verwalter sehen auch Wartende.
drop policy if exists arr_profiles_read on public.arr_profiles;
create policy arr_profiles_read on public.arr_profiles for select to authenticated using (
  id = (select auth.uid())
  or ((select public.arr_is_active()) and (status = 'active'
      or (select public.arr_can('members.approve')) or (select public.arr_can('members.manage')))));
drop policy if exists arr_profiles_update_own on public.arr_profiles;
create policy arr_profiles_update_own on public.arr_profiles for update to authenticated
using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- Forum
drop policy if exists arr_posts_read on public.arr_posts;
create policy arr_posts_read on public.arr_posts for select to authenticated using ((select public.arr_is_active()));
drop policy if exists arr_posts_insert on public.arr_posts;
create policy arr_posts_insert on public.arr_posts for insert to authenticated with check (
  author_id = (select auth.uid()) and (select public.arr_can('forum.post'))
  and (category <> 'announcements' or (select public.arr_can('forum.announce'))));
drop policy if exists arr_posts_update on public.arr_posts;
create policy arr_posts_update on public.arr_posts for update to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_is_active())) or (select public.arr_can('forum.moderate')))
with check (category <> 'announcements' or (select public.arr_can('forum.announce')) or (select public.arr_can('forum.moderate')));
drop policy if exists arr_posts_delete on public.arr_posts;
create policy arr_posts_delete on public.arr_posts for delete to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_is_active())) or (select public.arr_can('forum.moderate')));

drop policy if exists arr_replies_read on public.arr_replies;
create policy arr_replies_read on public.arr_replies for select to authenticated using ((select public.arr_is_active()));
drop policy if exists arr_replies_insert on public.arr_replies;
create policy arr_replies_insert on public.arr_replies for insert to authenticated
with check (author_id = (select auth.uid()) and (select public.arr_can('forum.post')));
drop policy if exists arr_replies_update on public.arr_replies;
create policy arr_replies_update on public.arr_replies for update to authenticated
using (author_id = (select auth.uid()) and (select public.arr_is_active()))
with check (author_id = (select auth.uid()));
drop policy if exists arr_replies_delete on public.arr_replies;
create policy arr_replies_delete on public.arr_replies for delete to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_is_active())) or (select public.arr_can('forum.moderate')));

-- Kalender
drop policy if exists arr_events_read on public.arr_events;
create policy arr_events_read on public.arr_events for select to authenticated using ((select public.arr_is_active()));
drop policy if exists arr_events_insert on public.arr_events;
create policy arr_events_insert on public.arr_events for insert to authenticated
with check (created_by = (select auth.uid()) and (select public.arr_can('calendar.create')));
drop policy if exists arr_events_update on public.arr_events;
create policy arr_events_update on public.arr_events for update to authenticated
using ((created_by = (select auth.uid()) and (select public.arr_can('calendar.create'))) or (select public.arr_can('calendar.manage')))
with check (true);
drop policy if exists arr_events_delete on public.arr_events;
create policy arr_events_delete on public.arr_events for delete to authenticated
using ((created_by = (select auth.uid()) and (select public.arr_can('calendar.create'))) or (select public.arr_can('calendar.manage')));

drop policy if exists arr_rsvps_read on public.arr_rsvps;
create policy arr_rsvps_read on public.arr_rsvps for select to authenticated using ((select public.arr_is_active()));
drop policy if exists arr_rsvps_write on public.arr_rsvps;
create policy arr_rsvps_write on public.arr_rsvps for insert to authenticated
with check (user_id = (select auth.uid()) and (select public.arr_is_active()));
drop policy if exists arr_rsvps_update on public.arr_rsvps;
create policy arr_rsvps_update on public.arr_rsvps for update to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()) and (select public.arr_is_active()));
drop policy if exists arr_rsvps_delete on public.arr_rsvps;
create policy arr_rsvps_delete on public.arr_rsvps for delete to authenticated using (user_id = (select auth.uid()));

-- Benachrichtigungen: nur die eigenen
drop policy if exists arr_notifications_read on public.arr_notifications;
create policy arr_notifications_read on public.arr_notifications for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists arr_notifications_update on public.arr_notifications;
create policy arr_notifications_update on public.arr_notifications for update to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
drop policy if exists arr_notifications_delete on public.arr_notifications;
create policy arr_notifications_delete on public.arr_notifications for delete to authenticated using (user_id = (select auth.uid()));

-- Live-Aktualisierung
do $$ declare t text; begin
  foreach t in array array['arr_posts','arr_replies','arr_events','arr_rsvps','arr_notifications'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ÄRR Portal – Rechte-System Version 2 (aufgebaut wie in Squad Hub)
-- • Rechte mit Squad-Hub-Namen in Gruppen (Forum, Bereiche, Moderation, Verwaltung)
-- • Reihenfolge der Rollen = Rangordnung, Owner steht über allen
-- • Standardrolle: gilt für freigeschaltete Mitglieder ohne eigene Rolle und kann nicht gelöscht werden
-- • Alle Rollen werden gemeinsam gespeichert ("Rollen speichern")
-- • Man kann nur Leute unter dem eigenen Rang verwalten, verwarnen, timeouten oder ihre Beiträge bearbeiten/löschen
-- • Verwarnungen mit automatischem Timeout, Timeouts sperren Schreiben, Protokoll der Verwaltungsaktionen
-- Kann mehrfach ausgeführt werden (nach schema.sql).

-- ───────── Private Zusatzdaten für die Benutzerverwaltung (nur über die Server-Funktion lesbar) ─────────
create table if not exists public.arr_member_admin_details (
  user_id uuid primary key references public.arr_profiles(id) on delete cascade,
  service_number text check (service_number is null or service_number ~ '^[0-9]{1,8}$'),
  birthday date,
  requested_department text check (requested_department is null or char_length(requested_department) <= 80),
  updated_at timestamptz not null default now()
);
alter table public.arr_member_admin_details enable row level security;
revoke all on public.arr_member_admin_details from anon, authenticated;

-- ───────── Rechte umstellen ─────────
create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array['forum_read','forum_new','forum_reply',
               'events_view','events_create','members_view',
               'pin','edit_others','events_edit','moderate','timeout','warn','warns_delete','announce',
               'assign_roles','manage_roles','remove_members','invite','view_log','broadcast']::text[]
$$;

alter table public.arr_roles drop constraint if exists arr_roles_perms_check;
update public.arr_roles r set perms = array(select distinct x from unnest(
    array['forum_read','events_view','members_view']
    || case when 'members.approve' = any(r.perms) then array['assign_roles'] else '{}' end
    || case when 'members.manage' = any(r.perms) then array['assign_roles','remove_members','invite','timeout','warn','warns_delete'] else '{}' end
    || case when 'roles.manage' = any(r.perms) then array['manage_roles','view_log'] else '{}' end
    || case when 'forum.post' = any(r.perms) then array['forum_new','forum_reply'] else '{}' end
    || case when 'forum.announce' = any(r.perms) then array['announce'] else '{}' end
    || case when 'forum.moderate' = any(r.perms) then array['pin','edit_others','moderate'] else '{}' end
    || case when 'calendar.create' = any(r.perms) then array['events_create'] else '{}' end
    || case when 'calendar.manage' = any(r.perms) then array['events_edit'] else '{}' end
    || case when 'notify.broadcast' = any(r.perms) then array['broadcast'] else '{}' end
    || array(select p from unnest(r.perms) p where p = any(public.arr_all_perms()))
  ) x)
where exists (select 1 from unnest(r.perms) p where p like '%.%') or cardinality(r.perms) = 0;
alter table public.arr_roles add constraint arr_roles_perms_check check (perms <@ public.arr_all_perms());

-- Rollennamen dürfen beim gemeinsamen Speichern kurz doppelt vorkommen (z. B. beim Tauschen)
alter table public.arr_roles drop constraint if exists arr_roles_name_key;
alter table public.arr_roles add constraint arr_roles_name_key unique (name) deferrable initially deferred;

-- Standardrolle
alter table public.arr_roles add column if not exists is_default boolean not null default false;
create unique index if not exists arr_roles_one_default on public.arr_roles (is_default) where is_default;
update public.arr_roles set is_default = true
where id = (select id from public.arr_roles order by rank asc, created_at desc limit 1)
  and not exists (select 1 from public.arr_roles where is_default);

-- Timeouts
alter table public.arr_profiles add column if not exists timeout_until timestamptz;
alter table public.arr_profiles add column if not exists timeout_reason text check (timeout_reason is null or char_length(timeout_reason) <= 300);

-- Verwarnungen
create table if not exists public.arr_warnings (
  id uuid primary key default gen_random_uuid(),
  target uuid not null references public.arr_profiles(id) on delete cascade,
  by_id uuid references public.arr_profiles(id) on delete set null,
  reason text not null check (char_length(reason) between 1 and 300),
  created_at timestamptz not null default now()
);
create index if not exists arr_warnings_target_idx on public.arr_warnings(target, created_at desc);
create index if not exists arr_warnings_by_idx on public.arr_warnings(by_id);

-- Einstellungen (eine Zeile)
create table if not exists public.arr_settings (
  id int primary key default 1 check (id = 1),
  warn_limit int not null default 3 check (warn_limit between 0 and 20),
  warn_timeout_hours int not null default 24 check (warn_timeout_hours between 1 and 8760),
  warn_days int not null default 90 check (warn_days between 0 and 3650)
);
insert into public.arr_settings(id) values (1) on conflict do nothing;

-- Protokoll
create table if not exists public.arr_log (
  id uuid primary key default gen_random_uuid(),
  actor uuid references public.arr_profiles(id) on delete set null,
  action text not null,
  target uuid references public.arr_profiles(id) on delete set null,
  detail text,
  created_at timestamptz not null default now()
);
create index if not exists arr_log_created_idx on public.arr_log(created_at desc);
create index if not exists arr_log_actor_idx on public.arr_log(actor);
create index if not exists arr_log_target_idx on public.arr_log(target);

-- ───────── Hilfsfunktionen ─────────
create or replace function public.arr_default_role()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.arr_roles where is_default limit 1
$$;

-- Rolle einer Person: eigene Rolle oder Standardrolle
create or replace function public.arr_can(p text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.arr_profiles m
    left join public.arr_roles r on r.id = coalesce(m.role_id, (select id from public.arr_roles where is_default limit 1))
    where m.id = (select auth.uid()) and m.status = 'active'
      and (m.is_owner or (p = any (coalesce(r.perms, '{}'))
        and not (p in ('forum_new','forum_reply','events_create') and coalesce(m.timeout_until, '-infinity') > now()))))
$$;

create or replace function public.arr_rank_of(p_user uuid)
returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select case when m.is_owner then 1000 else coalesce(r.rank, 0) end
    from public.arr_profiles m
    left join public.arr_roles r on r.id = coalesce(m.role_id, (select id from public.arr_roles where is_default limit 1))
    where m.id = p_user), -1)
$$;

-- true, wenn ich über der Person stehe (Squad Hub: "outr")
create or replace function public.arr_outranks(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_user is not null and p_user <> (select auth.uid())
     and public.arr_rank_of(p_user) < public.arr_rank_of((select auth.uid()))
$$;

create or replace function public.arr_log_add(p_action text, p_target uuid, p_detail text)
returns void language sql security definer set search_path = '' as $$
  insert into public.arr_log(actor, action, target, detail) values (auth.uid(), p_action, p_target, left(p_detail, 500))
$$;

-- ───────── Mitglieder: freischalten, Rolle zuweisen, entfernen ─────────
create or replace function public.arr_set_member(p_user uuid, p_status text, p_role uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tgt public.arr_profiles;
  my_rank int := public.arr_rank_of(auth.uid());
  new_role uuid := p_role;
  new_rank int;
  role_name text;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  select * into tgt from public.arr_profiles where id = p_user for update;
  if not found then raise exception 'Mitglied nicht gefunden.'; end if;
  if p_user = auth.uid() then raise exception 'Die eigene Rolle kann nur der Owner ändern.'; end if;
  if tgt.is_owner then raise exception 'Der Owner kann nicht geändert werden.'; end if;
  if p_status not in ('pending','active','blocked') then raise exception 'Ungültiger Status.'; end if;

  if p_status = 'blocked' or tgt.status = 'blocked' then
    if not public.arr_can('remove_members') then raise exception 'Dir fehlt das Recht „Mitglieder entfernen“.'; end if;
  elsif not public.arr_can('assign_roles') then
    raise exception 'Dir fehlt das Recht „Rollen zuweisen“.';
  end if;
  if public.arr_rank_of(p_user) >= my_rank then raise exception 'Gleiche oder höhere Rolle – nicht änderbar.'; end if;

  if p_status = 'active' then
    new_role := coalesce(new_role, public.arr_default_role());
    select rank, name into new_rank, role_name from public.arr_roles where id = new_role;
    if not found then raise exception 'Rolle nicht gefunden.'; end if;
    if new_rank >= my_rank then raise exception 'Du kannst nur Rollen unterhalb deiner eigenen vergeben.'; end if;
  else
    new_role := case when p_status = 'blocked' then tgt.role_id else null end;
  end if;

  update public.arr_profiles set status = p_status, role_id = new_role, updated_at = now() where id = p_user;

  if tgt.status <> 'active' and p_status = 'active' then
    perform public.arr_log_add(case when tgt.status = 'blocked' then 'hat wieder aufgenommen:' else 'hat freigeschaltet:' end, p_user, '→ ' || role_name);
    perform public.arr_notify_users(array[p_user], 'member', 'Zugang freigeschaltet',
      'Willkommen bei den Ärzten Red Redriver! Deine Rolle: ' || role_name || '.', 'overview');
  elsif p_status = 'active' and new_role is distinct from tgt.role_id then
    perform public.arr_log_add('hat eine Rolle zugewiesen:', p_user, '→ ' || role_name);
    perform public.arr_notify_users(array[p_user], 'member', 'Neue Rolle', 'Du bist jetzt ' || role_name || '.', 'profile');
  elsif p_status = 'pending' and tgt.status = 'active' then
    perform public.arr_log_add('hat die Freischaltung entzogen:', p_user, null);
  elsif p_status = 'pending' and tgt.status = 'blocked' then
    perform public.arr_log_add('hat zurück in die Anfragen gesetzt:', p_user, null);
  elsif p_status = 'blocked' and tgt.status <> 'blocked' then
    perform public.arr_log_add(case when tgt.status = 'pending' then 'hat die Anfrage abgelehnt:' else 'hat entfernt:' end, p_user, null);
  end if;
end;
$$;

-- ───────── Rollen gemeinsam speichern (wie "Rollen speichern" in Squad Hub) ─────────
-- p_roles: [{ "id": uuid|null, "name": text, "color": "#rrggbb", "perms": [..] }, …] von oben (höchste) nach unten
-- p_default_idx: Position (0-basiert) der Standardrolle in p_roles
create or replace function public.arr_save_roles(p_roles jsonb, p_default_idx int)
returns void language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  owner boolean := coalesce((select m.is_owner from public.arr_profiles m where m.id = auth.uid()), false);
  my_perms text[] := coalesce((select r.perms from public.arr_profiles m join public.arr_roles r on r.id = coalesce(m.role_id, public.arr_default_role()) where m.id = auth.uid()), '{}');
  n int; k int; i int; base int; step int;
  item jsonb; rid uuid; o_role public.arr_roles; nm text; col text; v_perms text[];
  locked uuid[]; given uuid[] := '{}'; ids uuid[] := '{}';
  def_id uuid; old_def uuid := public.arr_default_role();
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen & Rechte bearbeiten“.'; end if;
  if jsonb_typeof(p_roles) <> 'array' then raise exception 'Ungültige Rollenliste.'; end if;
  n := jsonb_array_length(p_roles);
  if n = 0 then raise exception 'Es muss mindestens eine Rolle geben.'; end if;
  if n > 40 then raise exception 'Höchstens 40 Rollen.'; end if;
  if p_default_idx is null or p_default_idx < 0 or p_default_idx >= n then raise exception 'Bitte eine Standardrolle wählen.'; end if;

  select coalesce(array_agg(id order by rank desc, created_at), '{}') into locked from public.arr_roles where rank >= my_rank;
  k := cardinality(locked);
  for i in 0..n - 1 loop
    given := given || nullif(p_roles -> i ->> 'id', '')::uuid;
  end loop;
  if k > 0 and not (given[1:k] @> locked and locked @> given[1:k]) then
    raise exception 'Rollen auf oder über deiner Stufe kannst du nicht verschieben oder entfernen.'; end if;
  if not owner and p_default_idx < k and given[p_default_idx + 1] is distinct from old_def then
    raise exception 'Du kannst nur eine Rolle unterhalb deiner eigenen als Standard festlegen.'; end if;

  -- entfernte Rollen
  if exists (select 1 from public.arr_roles where id = old_def and not (id = any(given))) then
    raise exception 'Die Standardrolle kann nicht entfernt werden.'; end if;
  delete from public.arr_roles where rank < my_rank and not (id = any(array_remove(given, null)));

  base := least(my_rank, 1000);
  step := greatest(1, least(10, base / (n - k + 1)));
  if base - step * (n - k) < 0 then raise exception 'Zu viele Rollen unter deiner Stufe.'; end if;

  for i in 0..n - 1 loop
    item := p_roles -> i;
    rid := given[i + 1];
    if i < k then ids := ids || rid; continue; end if;   -- gesperrte Rollen bleiben, wie sie sind
    nm := trim(coalesce(item ->> 'name', ''));
    col := coalesce(item ->> 'color', '#57b99a');
    if nm = '' then raise exception 'Jede Rolle braucht einen Namen.'; end if;
    if char_length(nm) > 40 then raise exception 'Rollennamen dürfen höchstens 40 Zeichen haben.'; end if;
    if col !~ '^#[0-9a-fA-F]{6}$' then col := '#57b99a'; end if;
    select coalesce(array_agg(distinct x), '{}') into v_perms from jsonb_array_elements_text(case when jsonb_typeof(item -> 'perms') = 'array' then item -> 'perms' else '[]'::jsonb end) x where x = any(public.arr_all_perms());
    o_role := null;
    if rid is not null then select * into o_role from public.arr_roles r where r.id = rid; end if;
    if not owner and not (v_perms <@ (my_perms || coalesce(o_role.perms, '{}'))) then
      raise exception 'Du kannst nur Rechte vergeben, die du selbst hast („%“).', nm; end if;
    if o_role.id is null then
      insert into public.arr_roles(name, color, rank, perms) values (nm, col, base - step * (i - k + 1), v_perms) returning id into rid;
    else
      update public.arr_roles r set name = nm, color = col, perms = v_perms, rank = base - step * (i - k + 1) where r.id = rid;
    end if;
    ids := ids || rid;
  end loop;

  def_id := ids[p_default_idx + 1];
  if def_id is distinct from old_def then
    update public.arr_roles set is_default = false where is_default;
    update public.arr_roles set is_default = true where id = def_id;
  end if;
  perform public.arr_log_add('hat Rollen & Rechte geändert', null, null);
end;
$$;

drop function if exists public.arr_save_role(uuid, text, text, int, text[]);
drop function if exists public.arr_delete_role(uuid);
drop function if exists public.arr_reorder_roles(uuid[]);

-- ───────── Timeouts & Verwarnungen ─────────
create or replace function public.arr_timeout(p_user uuid, p_hours int, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('timeout') then raise exception 'Dir fehlt das Recht „Timeout vergeben“.'; end if;
  if not public.arr_outranks(p_user) then raise exception 'Gleiche oder höhere Rolle – nicht möglich.'; end if;
  if (select is_owner from public.arr_profiles where id = p_user) then raise exception 'Der Owner kann keinen Timeout bekommen.'; end if;
  if coalesce(p_hours, 0) <= 0 then
    update public.arr_profiles set timeout_until = null, timeout_reason = null where id = p_user;
    perform public.arr_log_add('hat den Timeout aufgehoben:', p_user, null);
    perform public.arr_notify_users(array[p_user], 'member', 'Timeout aufgehoben', 'Du kannst wieder schreiben.', null);
  else
    if p_hours > 8760 then raise exception 'Höchstens ein Jahr.'; end if;
    update public.arr_profiles set timeout_until = now() + make_interval(hours => p_hours), timeout_reason = nullif(left(trim(coalesce(p_reason, '')), 300), '') where id = p_user;
    perform public.arr_log_add('hat einen Timeout vergeben:', p_user, p_hours || ' Std.' || coalesce(' – ' || nullif(trim(p_reason), ''), ''));
    perform public.arr_notify_users(array[p_user], 'member', 'Timeout',
      'Du kannst bis ' || to_char((now() + make_interval(hours => p_hours)) at time zone 'Europe/Berlin', 'DD.MM. HH24:MI') || ' Uhr nichts schreiben.' || coalesce(' Grund: ' || nullif(trim(p_reason), ''), ''), null);
  end if;
end;
$$;

create or replace function public.arr_warn(p_user uuid, p_reason text)
returns int language plpgsql security definer set search_path = '' as $$
declare s public.arr_settings; active int;
begin
  if not public.arr_can('warn') then raise exception 'Dir fehlt das Recht „Verwarnungen geben“.'; end if;
  if not public.arr_outranks(p_user) then raise exception 'Gleiche oder höhere Rolle – nicht möglich.'; end if;
  if char_length(trim(coalesce(p_reason, ''))) = 0 then raise exception 'Bitte einen Grund angeben.'; end if;
  insert into public.arr_warnings(target, by_id, reason) values (p_user, auth.uid(), left(trim(p_reason), 300));
  select * into s from public.arr_settings where id = 1;
  select count(*) into active from public.arr_warnings
    where target = p_user and (s.warn_days = 0 or created_at >= now() - make_interval(days => s.warn_days));
  perform public.arr_log_add('hat verwarnt:', p_user, trim(p_reason));
  perform public.arr_notify_users(array[p_user], 'member', 'Verwarnung', trim(p_reason), 'profile');
  if s.warn_limit > 0 and active % s.warn_limit = 0 then
    update public.arr_profiles set timeout_until = now() + make_interval(hours => s.warn_timeout_hours),
      timeout_reason = 'Automatisch nach ' || active || ' Verwarnungen' where id = p_user;
    perform public.arr_log_add('automatischer Timeout:', p_user, s.warn_timeout_hours || ' Std. nach ' || active || ' Verwarnungen');
    perform public.arr_notify_users(array[p_user], 'member', 'Timeout',
      'Automatischer Timeout nach ' || active || ' Verwarnungen – bis ' || to_char((now() + make_interval(hours => s.warn_timeout_hours)) at time zone 'Europe/Berlin', 'DD.MM. HH24:MI') || ' Uhr.', null);
  end if;
  return active;
end;
$$;

create or replace function public.arr_delete_warning(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare w public.arr_warnings;
begin
  if not public.arr_can('warns_delete') then raise exception 'Dir fehlt das Recht „Verwarnungen löschen“.'; end if;
  select * into w from public.arr_warnings where id = p_id;
  if not found then return; end if;
  if not public.arr_outranks(w.target) then raise exception 'Gleiche oder höhere Rolle – nicht möglich.'; end if;
  delete from public.arr_warnings where id = p_id;
  perform public.arr_log_add('hat eine Verwarnung gelöscht:', w.target, w.reason);
end;
$$;

create or replace function public.arr_save_settings(p_limit int, p_hours int, p_days int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen & Rechte bearbeiten“.'; end if;
  update public.arr_settings set warn_limit = p_limit, warn_timeout_hours = p_hours, warn_days = p_days where id = 1;
  perform public.arr_log_add('hat die Verwarnungs-Regeln geändert', null, p_limit || ' → ' || p_hours || ' Std., verfallen nach ' || p_days || ' Tagen');
end;
$$;

create or replace function public.arr_broadcast(p_title text, p_body text)
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('broadcast') then raise exception 'Dir fehlt das Recht „Rundschreiben senden“.'; end if;
  if char_length(trim(coalesce(p_title, ''))) = 0 then raise exception 'Bitte einen Titel angeben.'; end if;
  perform public.arr_notify_users(array(select id from public.arr_profiles where status = 'active'), 'broadcast', trim(p_title), p_body, null);
  perform public.arr_log_add('hat ein Rundschreiben gesendet:', null, trim(p_title));
  select count(*) into n from public.arr_profiles where status = 'active';
  return n;
end;
$$;

-- Neue Anmeldungen: Benachrichtigung an alle mit „Rollen zuweisen“
create or replace function public.arr_join(p_name text default null)
returns public.arr_profiles language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid(); u auth.users; prof public.arr_profiles; first_one boolean; top_role uuid; nm text; disc text;
begin
  if uid is null then raise exception 'Nicht angemeldet.'; end if;
  select * into prof from public.arr_profiles where id = uid;
  if found then return prof; end if;
  select * into u from auth.users where id = uid;
  nm := left(coalesce(nullif(trim(p_name), ''), nullif(u.raw_user_meta_data ->> 'display_name', ''),
    nullif(u.raw_user_meta_data -> 'custom_claims' ->> 'global_name', ''), nullif(u.raw_user_meta_data ->> 'full_name', ''),
    nullif(split_part(u.email, '@', 1), ''), 'Mitglied'), 40);
  if u.raw_app_meta_data ->> 'provider' = 'discord' then
    disc := left(coalesce(u.raw_user_meta_data ->> 'full_name', u.raw_user_meta_data ->> 'name'), 40);
  end if;
  perform pg_advisory_xact_lock(hashtext('arr_join'));
  first_one := not exists (select 1 from public.arr_profiles where is_owner);
  select id into top_role from public.arr_roles order by rank desc limit 1;
  insert into public.arr_profiles(id, display_name, discord_name, status, is_owner, role_id)
  values (uid, nm, disc, case when first_one then 'active' else 'pending' end, first_one, case when first_one then top_role end)
  returning * into prof;
  if not first_one then
    perform public.arr_notify_users(array(
      select m.id from public.arr_profiles m left join public.arr_roles r on r.id = coalesce(m.role_id, public.arr_default_role())
      where m.status = 'active' and (m.is_owner or 'assign_roles' = any (coalesce(r.perms, '{}')))),
      'member', 'Neue Anmeldung', nm || ' wartet auf Freischaltung.', 'admin');
  end if;
  return prof;
end;
$$;

-- Beiträge: Anpinnen braucht „Beiträge anpinnen“
create or replace function public.arr_posts_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    new.author_id := old.author_id; new.created_at := old.created_at; new.updated_at := now();
    if new.pinned is distinct from old.pinned and not public.arr_can('pin') then
      raise exception 'Dir fehlt das Recht „Beiträge anpinnen“.'; end if;
  elsif new.pinned and not public.arr_can('pin') then
    raise exception 'Dir fehlt das Recht „Beiträge anpinnen“.';
  end if;
  return new;
end;
$$;

create or replace function public.arr_pin(p_post uuid, p_pinned boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  if not public.arr_can('pin') then raise exception 'Dir fehlt das Recht „Beiträge anpinnen“.'; end if;
  update public.arr_posts set pinned = coalesce(p_pinned, false) where id = p_post returning title into t;
  if t is null then raise exception 'Beitrag nicht gefunden.'; end if;
  perform public.arr_log_add(case when p_pinned then 'hat angepinnt:' else 'hat gelöst:' end, null, '„' || t || '“');
end;
$$;

-- Moderation protokollieren (fremde Inhalte gelöscht/bearbeitet)
create or replace function public.arr_mod_log()
returns trigger language plpgsql security definer set search_path = '' as $$
declare j jsonb := to_jsonb(old); owner_id uuid; what text;
begin
  if tg_op = 'UPDATE' and tg_table_name = 'arr_posts' and (to_jsonb(new) - 'pinned' - 'updated_at') = (j - 'pinned' - 'updated_at') then return null; end if;
  owner_id := coalesce(j ->> 'author_id', j ->> 'created_by')::uuid;
  if auth.uid() is null or owner_id = auth.uid() then return null; end if;
  what := case tg_table_name when 'arr_posts' then 'Beitrag „' || (j ->> 'title') || '“'
                             when 'arr_replies' then 'eine Antwort'
                             else 'Termin „' || (j ->> 'title') || '“' end;
  perform public.arr_log_add(case tg_op when 'DELETE' then 'hat gelöscht:' else 'hat bearbeitet:' end, owner_id, what);
  return null;
end;
$$;
drop trigger if exists arr_posts_modlog on public.arr_posts;
create trigger arr_posts_modlog after update or delete on public.arr_posts for each row execute function public.arr_mod_log();
drop trigger if exists arr_replies_modlog on public.arr_replies;
create trigger arr_replies_modlog after update or delete on public.arr_replies for each row execute function public.arr_mod_log();
drop trigger if exists arr_events_modlog on public.arr_events;
create trigger arr_events_modlog after update or delete on public.arr_events for each row execute function public.arr_mod_log();

-- ───────── Zugriffsrechte ─────────
do $$ declare t text; begin
  foreach t in array array['arr_warnings','arr_settings','arr_log'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
grant select on public.arr_warnings, public.arr_settings, public.arr_log to authenticated;

drop policy if exists arr_warnings_read on public.arr_warnings;
create policy arr_warnings_read on public.arr_warnings for select to authenticated
using (target = (select auth.uid()) or (select public.arr_can('warn')));
drop policy if exists arr_settings_read on public.arr_settings;
create policy arr_settings_read on public.arr_settings for select to authenticated using (true);
drop policy if exists arr_log_read on public.arr_log;
create policy arr_log_read on public.arr_log for select to authenticated using ((select public.arr_can('view_log')));

-- Profile: aktive Mitglieder sehen aktive Kollegen; wer zuweisen/entfernen darf, sieht auch Wartende und Entfernte
drop policy if exists arr_profiles_read on public.arr_profiles;
create policy arr_profiles_read on public.arr_profiles for select to authenticated using (
  id = (select auth.uid())
  or ((select public.arr_is_active()) and (status = 'active'
      or (select public.arr_can('assign_roles')) or (select public.arr_can('remove_members')))));

-- Forum
drop policy if exists arr_posts_read on public.arr_posts;
create policy arr_posts_read on public.arr_posts for select to authenticated using ((select public.arr_can('forum_read')));
drop policy if exists arr_posts_insert on public.arr_posts;
create policy arr_posts_insert on public.arr_posts for insert to authenticated with check (
  author_id = (select auth.uid()) and (select public.arr_can('forum_new'))
  and (category <> 'announcements' or (select public.arr_can('announce'))));
drop policy if exists arr_posts_update on public.arr_posts;
create policy arr_posts_update on public.arr_posts for update to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_is_active()))
    or ((select public.arr_can('edit_others')) and public.arr_outranks(author_id)))
with check (category <> 'announcements' or (select public.arr_can('announce')) or author_id <> (select auth.uid()));
drop policy if exists arr_posts_delete on public.arr_posts;
create policy arr_posts_delete on public.arr_posts for delete to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_is_active()))
    or ((select public.arr_can('moderate')) and public.arr_outranks(author_id)));

drop policy if exists arr_replies_read on public.arr_replies;
create policy arr_replies_read on public.arr_replies for select to authenticated using ((select public.arr_can('forum_read')));
drop policy if exists arr_replies_insert on public.arr_replies;
create policy arr_replies_insert on public.arr_replies for insert to authenticated
with check (author_id = (select auth.uid()) and (select public.arr_can('forum_reply')));
drop policy if exists arr_replies_update on public.arr_replies;
create policy arr_replies_update on public.arr_replies for update to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_is_active()))
    or ((select public.arr_can('edit_others')) and public.arr_outranks(author_id)))
with check (true);
drop policy if exists arr_replies_delete on public.arr_replies;
create policy arr_replies_delete on public.arr_replies for delete to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_is_active()))
    or ((select public.arr_can('moderate')) and public.arr_outranks(author_id)));

-- Kalender
drop policy if exists arr_events_read on public.arr_events;
create policy arr_events_read on public.arr_events for select to authenticated using ((select public.arr_can('events_view')));
drop policy if exists arr_events_insert on public.arr_events;
create policy arr_events_insert on public.arr_events for insert to authenticated
with check (created_by = (select auth.uid()) and (select public.arr_can('events_create')));
drop policy if exists arr_events_update on public.arr_events;
create policy arr_events_update on public.arr_events for update to authenticated
using ((created_by = (select auth.uid()) and (select public.arr_is_active()))
    or ((select public.arr_can('events_edit')) and public.arr_outranks(created_by)))
with check (true);
drop policy if exists arr_events_delete on public.arr_events;
create policy arr_events_delete on public.arr_events for delete to authenticated
using ((created_by = (select auth.uid()) and (select public.arr_is_active()))
    or ((select public.arr_can('events_edit')) and public.arr_outranks(created_by)));

drop policy if exists arr_rsvps_read on public.arr_rsvps;
create policy arr_rsvps_read on public.arr_rsvps for select to authenticated using ((select public.arr_can('events_view')));
drop policy if exists arr_rsvps_write on public.arr_rsvps;
create policy arr_rsvps_write on public.arr_rsvps for insert to authenticated
with check (user_id = (select auth.uid()) and (select public.arr_can('events_view')));
drop policy if exists arr_rsvps_update on public.arr_rsvps;
create policy arr_rsvps_update on public.arr_rsvps for update to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()) and (select public.arr_can('events_view')));

-- Funktionsrechte
do $$ declare f text; begin
  foreach f in array array['arr_all_perms()','arr_default_role()','arr_outranks(uuid)','arr_log_add(text,uuid,text)',
    'arr_save_roles(jsonb,int)','arr_timeout(uuid,int,text)','arr_warn(uuid,text)','arr_delete_warning(uuid)',
    'arr_save_settings(int,int,int)','arr_mod_log()','arr_pin(uuid,boolean)','arr_set_member(uuid,text,uuid)','arr_broadcast(text,text)',
    'arr_join(text)','arr_can(text)','arr_rank_of(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.arr_all_perms() to authenticated;
grant execute on function public.arr_default_role() to authenticated;
grant execute on function public.arr_outranks(uuid) to authenticated;
grant execute on function public.arr_can(text) to authenticated;
grant execute on function public.arr_rank_of(uuid) to authenticated;
grant execute on function public.arr_join(text) to authenticated;
grant execute on function public.arr_set_member(uuid,text,uuid) to authenticated;
grant execute on function public.arr_save_roles(jsonb,int) to authenticated;
grant execute on function public.arr_timeout(uuid,int,text) to authenticated;
grant execute on function public.arr_warn(uuid,text) to authenticated;
grant execute on function public.arr_delete_warning(uuid) to authenticated;
grant execute on function public.arr_save_settings(int,int,int) to authenticated;
grant execute on function public.arr_broadcast(text,text) to authenticated;
grant execute on function public.arr_pin(uuid,boolean) to authenticated;

do $$ declare t text; begin
  foreach t in array array['arr_warnings','arr_log'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ───────── Rollen wie im bisherigen Portal (nur bei frischer Datenbank) ─────────
-- Wer sich als Erstes anmeldet, wird 👑 Owner mit der obersten Rolle (Administrator).
do $$ begin
  if not exists (select 1 from public.arr_profiles) then
    delete from public.arr_roles;
    insert into public.arr_roles(name, color, rank, perms, is_default) values
      ('Administrator', '#57b99a', 990, public.arr_all_perms(), false),
      ('Leitung',       '#d0ad68', 980, public.arr_all_perms(), false),
      ('Arzt',          '#57b99a', 970, array['events_create','events_view','forum_new','forum_read','forum_reply','members_view'], false),
      ('Sanitäter',     '#77a8bd', 960, array['events_create','events_view','forum_new','forum_read','forum_reply','members_view'], false),
      ('Anwärter',      '#92a19f', 950, array['events_view','forum_new','forum_read','forum_reply','members_view'], true);
  end if;
end $$;
