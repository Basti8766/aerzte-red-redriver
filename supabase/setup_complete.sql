-- ÄRR Portal – komplette Einrichtung für eine LEERE Supabase-Datenbank
-- Einmal komplett im SQL Editor ausführen. Enthält schema.sql + rights_v2/v3/v4 + die bisherigen Ränge.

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
                      nullif(split_part(u.email, '@', 1), ''), 'Mitglied'), 60);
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
      'Willkommen bei den Ärzten Red River!' || coalesce(' Deine Rolle: ' || role_name || '.', ''), 'overview');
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
      'Willkommen bei den Ärzten Red River! Deine Rolle: ' || role_name || '.', 'overview');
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
    nullif(split_part(u.email, '@', 1), ''), 'Mitglied'), 60);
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


-- ÄRR Portal – Rechte Version 3: eine eigene Berechtigung für jede Aktion
-- Nach schema.sql und rights_v2.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    -- Forum
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    -- Kalender
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    -- Mitglieder & Profil
    'members_view','members_lastseen','profile_edit',
    -- Moderation
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    -- Verwaltung
    'approve_members','assign_roles','remove_members','manage_roles','users_view','users_edit','invite','warn_settings','view_log','broadcast'
  ]::text[]
$$;

-- Bestehende Rollen behalten alles, was sie bisher konnten
alter table public.arr_roles drop constraint if exists arr_roles_perms_check;
update public.arr_roles r set perms = array(select distinct x from unnest(
    r.perms
    || array['forum_edit_own','forum_delete_own','events_edit_own','events_rsvp','events_rsvp_view','members_lastseen','profile_edit']
    || case when 'assign_roles' = any(r.perms) then array['approve_members','users_view','users_edit'] else '{}' end
    || case when 'events_edit' = any(r.perms) then array['events_delete'] else '{}' end
    || case when 'warn' = any(r.perms) then array['warns_view'] else '{}' end
    || case when 'manage_roles' = any(r.perms) then array['warn_settings'] else '{}' end
  ) x where x = any(public.arr_all_perms()))
where not ('profile_edit' = any(r.perms)) and not ('events_rsvp' = any(r.perms));
alter table public.arr_roles add constraint arr_roles_perms_check check (perms <@ public.arr_all_perms());

-- ───────── Mitglieder: freischalten / Rolle zuweisen / entziehen / entfernen ─────────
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
  if public.arr_rank_of(p_user) >= my_rank then raise exception 'Gleiche oder höhere Rolle – nicht änderbar.'; end if;

  if p_status = 'blocked' or tgt.status = 'blocked' then
    if not public.arr_can('remove_members') then raise exception 'Dir fehlt das Recht „Mitglieder entfernen“.'; end if;
  elsif p_status = 'active' and tgt.status = 'pending' then
    if not public.arr_can('approve_members') then raise exception 'Dir fehlt das Recht „Mitglieder freischalten“.'; end if;
    if p_role is not null and p_role is distinct from public.arr_default_role() and not public.arr_can('assign_roles') then
      raise exception 'Ohne „Rollen zuweisen“ kannst du nur mit der Standardrolle freischalten.'; end if;
  elsif not public.arr_can('assign_roles') then
    raise exception 'Dir fehlt das Recht „Rollen zuweisen“.';
  end if;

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
      'Willkommen bei den Ärzten Red River! Deine Rolle: ' || role_name || '.', 'overview');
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

-- Verwarnungs-Regeln: eigenes Recht
create or replace function public.arr_save_settings(p_limit int, p_hours int, p_days int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('warn_settings') then raise exception 'Dir fehlt das Recht „Verwarnungs-Regeln ändern“.'; end if;
  update public.arr_settings set warn_limit = p_limit, warn_timeout_hours = p_hours, warn_days = p_days where id = 1;
  perform public.arr_log_add('hat die Verwarnungs-Regeln geändert', null, p_limit || ' → ' || p_hours || ' Std., verfallen nach ' || p_days || ' Tagen');
end;
$$;

-- Neue Anmeldungen: Benachrichtigung an alle, die freischalten dürfen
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
    nullif(split_part(u.email, '@', 1), ''), 'Mitglied'), 60);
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
      where m.status = 'active' and (m.is_owner or 'approve_members' = any (coalesce(r.perms, '{}')))),
      'member', 'Neue Anmeldung', nm || ' wartet auf Freischaltung.', 'admin');
  end if;
  return prof;
end;
$$;

-- Eigenes Profil bearbeiten: eigenes Recht (Wartende dürfen ihre Angaben immer ergänzen)
create or replace function public.arr_profiles_touch()
returns trigger language plpgsql set search_path = '' as $$
begin
  if (new.display_name, new.discord_name, new.character_name, new.bio)
     is distinct from (old.display_name, old.discord_name, old.character_name, old.bio) then
    if old.status = 'active' and new.id = auth.uid() and not public.arr_can('profile_edit') then
      raise exception 'Dir fehlt das Recht „Eigenes Profil bearbeiten“.'; end if;
    new.updated_at := now();
  elsif (new.show_online, new.notify_enabled) is distinct from (old.show_online, old.notify_enabled) then
    new.updated_at := now();
  end if;
  return new;
end;
$$;

-- ───────── Sicherheitsregeln ─────────
drop policy if exists arr_profiles_read on public.arr_profiles;
create policy arr_profiles_read on public.arr_profiles for select to authenticated using (
  id = (select auth.uid())
  or ((select public.arr_is_active()) and (status = 'active'
      or (select public.arr_can('approve_members')) or (select public.arr_can('assign_roles'))
      or (select public.arr_can('remove_members')) or (select public.arr_can('users_view')))));

drop policy if exists arr_warnings_read on public.arr_warnings;
create policy arr_warnings_read on public.arr_warnings for select to authenticated
using (target = (select auth.uid()) or (select public.arr_can('warns_view')));

-- Forum: eigene Beiträge bearbeiten/löschen sind eigene Rechte
drop policy if exists arr_posts_update on public.arr_posts;
create policy arr_posts_update on public.arr_posts for update to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_can('forum_edit_own')))
    or ((select public.arr_can('edit_others')) and public.arr_outranks(author_id)))
with check (category <> 'announcements' or (select public.arr_can('announce')) or author_id <> (select auth.uid()));
drop policy if exists arr_posts_delete on public.arr_posts;
create policy arr_posts_delete on public.arr_posts for delete to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_can('forum_delete_own')))
    or ((select public.arr_can('moderate')) and public.arr_outranks(author_id)));
drop policy if exists arr_replies_update on public.arr_replies;
create policy arr_replies_update on public.arr_replies for update to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_can('forum_edit_own')))
    or ((select public.arr_can('edit_others')) and public.arr_outranks(author_id)))
with check (true);
drop policy if exists arr_replies_delete on public.arr_replies;
create policy arr_replies_delete on public.arr_replies for delete to authenticated
using ((author_id = (select auth.uid()) and (select public.arr_can('forum_delete_own')))
    or ((select public.arr_can('moderate')) and public.arr_outranks(author_id)));

-- Kalender: eigene / fremde Termine, Zusagen
drop policy if exists arr_events_update on public.arr_events;
create policy arr_events_update on public.arr_events for update to authenticated
using ((created_by = (select auth.uid()) and (select public.arr_can('events_edit_own')))
    or ((select public.arr_can('events_edit')) and public.arr_outranks(created_by)))
with check (true);
drop policy if exists arr_events_delete on public.arr_events;
create policy arr_events_delete on public.arr_events for delete to authenticated
using ((created_by = (select auth.uid()) and (select public.arr_can('events_edit_own')))
    or ((select public.arr_can('events_delete')) and public.arr_outranks(created_by)));

drop policy if exists arr_rsvps_read on public.arr_rsvps;
create policy arr_rsvps_read on public.arr_rsvps for select to authenticated
using (user_id = (select auth.uid()) or (select public.arr_can('events_rsvp_view')));
drop policy if exists arr_rsvps_write on public.arr_rsvps;
create policy arr_rsvps_write on public.arr_rsvps for insert to authenticated
with check (user_id = (select auth.uid()) and (select public.arr_can('events_rsvp')));
drop policy if exists arr_rsvps_update on public.arr_rsvps;
create policy arr_rsvps_update on public.arr_rsvps for update to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()) and (select public.arr_can('events_rsvp')));
drop policy if exists arr_rsvps_delete on public.arr_rsvps;
create policy arr_rsvps_delete on public.arr_rsvps for delete to authenticated
using (user_id = (select auth.uid()) and (select public.arr_can('events_rsvp')));


-- ÄRR Portal – Version 4: Ränge + Rollen getrennt
-- • Jeder Benutzer hat genau EINEN Rang (Name, Nummer, Farbe, Grundrechte). Die Nummer bestimmt die Rangordnung.
-- • Zusätzlich beliebig viele ROLLEN (einzeln angelegt, jede mit eigenen Rechten).
-- • Rechte eines Benutzers = Rechte seines Rangs + Rechte aller seiner Rollen. Der Owner hat alle Rechte.
-- Nach schema.sql, rights_v2.sql und rights_v3.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast'
  ]::text[]
$$;

create table if not exists public.arr_ranks (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 40),
  number int not null default 1 check (number between 0 and 99),
  color text not null default '#a78bfa' check (color ~ '^#[0-9a-fA-F]{6}$'),
  perms text[] not null default '{}' check (perms <@ public.arr_all_perms()),
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);
create unique index if not exists arr_ranks_one_default on public.arr_ranks (is_default) where is_default;
create unique index if not exists arr_ranks_name_key on public.arr_ranks (lower(name));

create table if not exists public.arr_member_roles (
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  role_id uuid not null references public.arr_roles(id) on delete cascade,
  assigned_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (user_id, role_id)
);
create index if not exists arr_member_roles_role_idx on public.arr_member_roles(role_id);
create index if not exists arr_member_roles_by_idx on public.arr_member_roles(assigned_by);

alter table public.arr_profiles add column if not exists rank_id uuid references public.arr_ranks(id) on delete set null;
create index if not exists arr_profiles_rank_idx on public.arr_profiles(rank_id);

-- Einmalige Umstellung: bisherige "Rollen" werden zu Rängen (gleiche Rechte), die Rollenliste startet leer
do $$ begin
  if not exists (select 1 from public.arr_ranks) then
    insert into public.arr_ranks(name, number, color, perms, is_default, created_at)
    select name,
           (count(*) over () - row_number() over (order by rank desc, created_at) + 1)::int,
           color,
           array(select distinct x from unnest(perms
             || case when 'assign_roles' = any(perms) then array['assign_ranks'] else '{}' end
             || case when 'manage_roles' = any(perms) then array['manage_ranks'] else '{}' end) x where x = any(public.arr_all_perms())),
           is_default, created_at
    from public.arr_roles;
    update public.arr_profiles p set rank_id = k.id
      from public.arr_roles r join public.arr_ranks k on k.name = r.name where p.role_id = r.id;
    update public.arr_profiles set role_id = null where role_id is not null;
    delete from public.arr_roles;
  end if;
  if not exists (select 1 from public.arr_ranks where is_default) then
    update public.arr_ranks set is_default = true where id = (select id from public.arr_ranks order by number asc, created_at desc limit 1);
  end if;
end $$;
update public.arr_roles set is_default = false where is_default;

-- ───────── Rechte & Rangordnung ─────────
create or replace function public.arr_default_rank()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.arr_ranks where is_default limit 1
$$;
create or replace function public.arr_default_role()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.arr_ranks where is_default limit 1
$$;

-- Alle Rechte einer Person (Rang + Rollen); null, wenn nicht freigeschaltet
create or replace function public.arr_perms_of(p_user uuid)
returns text[] language sql stable security definer set search_path = '' as $$
  select case when m.is_owner then public.arr_all_perms() else array(
    select distinct x from (
      select unnest(k.perms) x from public.arr_ranks k where k.id = coalesce(m.rank_id, (select id from public.arr_ranks where is_default limit 1))
      union all
      select unnest(r.perms) from public.arr_member_roles mr join public.arr_roles r on r.id = mr.role_id where mr.user_id = m.id
    ) s) end
  from public.arr_profiles m where m.id = p_user and m.status = 'active'
$$;

create or replace function public.arr_can(p text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((
    select m.is_owner or (p = any(public.arr_perms_of(m.id))
      and not (p in ('forum_new','forum_reply','events_create') and coalesce(m.timeout_until, '-infinity') > now()))
    from public.arr_profiles m where m.id = (select auth.uid()) and m.status = 'active'), false)
$$;

create or replace function public.arr_rank_of(p_user uuid)
returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select case when m.is_owner then 1000 else coalesce(k.number, 0) end
    from public.arr_profiles m
    left join public.arr_ranks k on k.id = coalesce(m.rank_id, (select id from public.arr_ranks where is_default limit 1))
    where m.id = p_user), -1)
$$;

-- ───────── Freischalten / Rang zuweisen / entziehen / entfernen ─────────
drop function if exists public.arr_set_member(uuid, text, uuid);
create or replace function public.arr_set_member(p_user uuid, p_status text, p_rank uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tgt public.arr_profiles;
  my_rank int := public.arr_rank_of(auth.uid());
  new_rank uuid := p_rank;
  new_num int;
  rank_name text;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  select * into tgt from public.arr_profiles where id = p_user for update;
  if not found then raise exception 'Mitglied nicht gefunden.'; end if;
  if p_user = auth.uid() then raise exception 'Den eigenen Rang kann nur der Owner ändern.'; end if;
  if tgt.is_owner then raise exception 'Der Owner kann nicht geändert werden.'; end if;
  if p_status not in ('pending','active','blocked') then raise exception 'Ungültiger Status.'; end if;
  if public.arr_rank_of(p_user) >= my_rank then raise exception 'Gleicher oder höherer Rang – nicht änderbar.'; end if;

  if p_status = 'blocked' or tgt.status = 'blocked' then
    if not public.arr_can('remove_members') then raise exception 'Dir fehlt das Recht „Mitglieder entfernen“.'; end if;
  elsif tgt.status = 'pending' and p_status = 'active' then
    if not public.arr_can('approve_members') then raise exception 'Dir fehlt das Recht „Mitglieder freischalten“.'; end if;
    if p_rank is not null and p_rank is distinct from public.arr_default_rank() and not public.arr_can('assign_ranks') then
      raise exception 'Ohne „Ränge zuweisen“ kannst du nur mit dem Standardrang freischalten.'; end if;
  elsif tgt.status = 'active' and p_status = 'pending' then
    if not public.arr_can('approve_members') then raise exception 'Dir fehlt das Recht „Mitglieder freischalten“.'; end if;
  elsif not public.arr_can('assign_ranks') then
    raise exception 'Dir fehlt das Recht „Ränge zuweisen“.';
  end if;

  if p_status = 'active' then
    new_rank := coalesce(new_rank, public.arr_default_rank());
    select number, name into new_num, rank_name from public.arr_ranks where id = new_rank;
    if not found then raise exception 'Rang nicht gefunden.'; end if;
    if new_num >= my_rank then raise exception 'Du kannst nur Ränge unterhalb deines eigenen vergeben.'; end if;
  else
    new_rank := tgt.rank_id;
  end if;

  update public.arr_profiles set status = p_status, rank_id = new_rank, updated_at = now() where id = p_user;
  if p_status = 'pending' then delete from public.arr_member_roles where user_id = p_user; end if;

  if tgt.status <> 'active' and p_status = 'active' then
    perform public.arr_log_add(case when tgt.status = 'blocked' then 'hat wieder aufgenommen:' else 'hat freigeschaltet:' end, p_user, '→ ' || rank_name);
    perform public.arr_notify_users(array[p_user], 'member', 'Zugang freigeschaltet',
      'Willkommen bei den Ärzten Red River! Dein Rang: ' || rank_name || '.', 'overview');
  elsif p_status = 'active' and new_rank is distinct from tgt.rank_id then
    perform public.arr_log_add('hat einen Rang zugewiesen:', p_user, '→ ' || rank_name);
    perform public.arr_notify_users(array[p_user], 'member', 'Neuer Rang', 'Dein Rang ist jetzt ' || rank_name || '.', 'profile');
  elsif p_status = 'pending' and tgt.status = 'active' then
    perform public.arr_log_add('hat die Freischaltung entzogen:', p_user, null);
  elsif p_status = 'pending' and tgt.status = 'blocked' then
    perform public.arr_log_add('hat zurück in die Anfragen gesetzt:', p_user, null);
  elsif p_status = 'blocked' and tgt.status <> 'blocked' then
    perform public.arr_log_add(case when tgt.status = 'pending' then 'hat die Anfrage abgelehnt:' else 'hat entfernt:' end, p_user, null);
  end if;
end;
$$;

-- ───────── Rollen eines Benutzers festlegen ─────────
create or replace function public.arr_set_member_roles(p_user uuid, p_roles uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  my_perms text[] := coalesce(public.arr_perms_of(auth.uid()), '{}');
  tgt public.arr_profiles;
  cur uuid[]; want uuid[]; bad text; added text; removed text;
begin
  if not public.arr_can('assign_roles') then raise exception 'Dir fehlt das Recht „Rollen zuweisen“.'; end if;
  select * into tgt from public.arr_profiles where id = p_user;
  if not found then raise exception 'Mitglied nicht gefunden.'; end if;
  if tgt.status <> 'active' then raise exception 'Rollen gibt es erst nach der Freischaltung.'; end if;
  if not owner and not public.arr_outranks(p_user) then raise exception 'Gleicher oder höherer Rang – nicht änderbar.'; end if;
  want := array(select distinct x from unnest(coalesce(p_roles, '{}')) x where exists (select 1 from public.arr_roles r where r.id = x));
  select coalesce(array_agg(role_id), '{}') into cur from public.arr_member_roles where user_id = p_user;
  if not owner then
    select string_agg(r.name, ', ') into bad from public.arr_roles r
      where ((r.id = any(want)) <> (r.id = any(cur))) and not (r.perms <@ my_perms);
    if bad is not null then raise exception 'Diese Rolle hat Rechte, die du selbst nicht hast: %', bad; end if;
  end if;
  select string_agg(name, ', ') into added from public.arr_roles where id = any(want) and not (id = any(cur));
  select string_agg(name, ', ') into removed from public.arr_roles where id = any(cur) and not (id = any(want));
  delete from public.arr_member_roles where user_id = p_user and not (role_id = any(want));
  insert into public.arr_member_roles(user_id, role_id, assigned_by)
    select p_user, x, me from unnest(want) x on conflict do nothing;
  if added is not null then
    perform public.arr_log_add('hat Rollen gegeben:', p_user, added);
    perform public.arr_notify_users(array[p_user], 'member', 'Neue Rolle', 'Du hast jetzt: ' || added || '.', 'profile');
  end if;
  if removed is not null then perform public.arr_log_add('hat Rollen entzogen:', p_user, removed); end if;
end;
$$;

-- ───────── Ränge verwalten ─────────
create or replace function public.arr_save_rank(p_id uuid, p_name text, p_number int, p_color text, p_perms text[], p_default boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  my_perms text[] := coalesce(public.arr_perms_of(auth.uid()), '{}');
  o public.arr_ranks; rid uuid; v_perms text[];
begin
  if not public.arr_can('manage_ranks') then raise exception 'Dir fehlt das Recht „Ränge bearbeiten“.'; end if;
  if char_length(trim(coalesce(p_name, ''))) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  if p_number is null or p_number < 0 or p_number > 99 then raise exception 'Die Nummer muss zwischen 0 und 99 liegen.'; end if;
  v_perms := array(select distinct x from unnest(coalesce(p_perms, '{}')) x where x = any(public.arr_all_perms()));
  if p_id is not null then select * into o from public.arr_ranks where id = p_id for update; if not found then raise exception 'Rang nicht gefunden.'; end if; end if;
  if not owner then
    if p_number >= my_rank then raise exception 'Die Nummer muss unter deiner eigenen (%) liegen.', my_rank; end if;
    if o.id is not null and o.number >= my_rank then raise exception 'Dieser Rang steht gleich oder über deinem.'; end if;
    if not (v_perms <@ (my_perms || coalesce(o.perms, '{}'))) then raise exception 'Du kannst nur Rechte vergeben, die du selbst hast.'; end if;
  end if;
  if o.id is not null and o.is_default and not coalesce(p_default, false) then
    raise exception 'Es muss immer einen Standardrang geben – lege dafür einen anderen Rang als Standard fest.'; end if;
  if coalesce(p_default, false) then update public.arr_ranks set is_default = false where is_default and id is distinct from p_id; end if;
  if o.id is null then
    insert into public.arr_ranks(name, number, color, perms, is_default) values (trim(p_name), p_number, coalesce(nullif(p_color, ''), '#a78bfa'), v_perms, coalesce(p_default, false)) returning id into rid;
    perform public.arr_log_add('hat einen Rang angelegt:', null, trim(p_name) || ' (' || p_number || ')');
  else
    update public.arr_ranks set name = trim(p_name), number = p_number, color = coalesce(nullif(p_color, ''), color), perms = v_perms, is_default = coalesce(p_default, false) where id = p_id returning id into rid;
    perform public.arr_log_add('hat einen Rang bearbeitet:', null, trim(p_name) || ' (' || p_number || ')');
  end if;
  return rid;
end;
$$;

create or replace function public.arr_delete_rank(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare o public.arr_ranks;
begin
  if not public.arr_can('manage_ranks') then raise exception 'Dir fehlt das Recht „Ränge bearbeiten“.'; end if;
  select * into o from public.arr_ranks where id = p_id;
  if not found then return; end if;
  if o.is_default then raise exception 'Der Standardrang kann nicht gelöscht werden.'; end if;
  if o.number >= public.arr_rank_of(auth.uid()) then raise exception 'Dieser Rang steht gleich oder über deinem.'; end if;
  delete from public.arr_ranks where id = p_id;
  perform public.arr_log_add('hat einen Rang gelöscht:', null, o.name);
end;
$$;

-- ───────── Rollen verwalten ─────────
drop function if exists public.arr_save_roles(jsonb, int);
create or replace function public.arr_save_role(p_id uuid, p_name text, p_color text, p_perms text[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  my_perms text[] := coalesce(public.arr_perms_of(auth.uid()), '{}');
  o public.arr_roles; rid uuid; v_perms text[];
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen bearbeiten“.'; end if;
  if char_length(trim(coalesce(p_name, ''))) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  v_perms := array(select distinct x from unnest(coalesce(p_perms, '{}')) x where x = any(public.arr_all_perms()));
  if p_id is not null then select * into o from public.arr_roles where id = p_id for update; if not found then raise exception 'Rolle nicht gefunden.'; end if; end if;
  if not owner then
    if o.id is not null and not (o.perms <@ my_perms) then raise exception 'Diese Rolle hat Rechte, die du selbst nicht hast.'; end if;
    if not (v_perms <@ my_perms) then raise exception 'Du kannst nur Rechte vergeben, die du selbst hast.'; end if;
  end if;
  if o.id is null then
    insert into public.arr_roles(name, color, rank, perms) values (trim(p_name), coalesce(nullif(p_color, ''), '#a78bfa'), 0, v_perms) returning id into rid;
    perform public.arr_log_add('hat eine Rolle angelegt:', null, trim(p_name));
  else
    update public.arr_roles set name = trim(p_name), color = coalesce(nullif(p_color, ''), color), perms = v_perms where id = p_id returning id into rid;
    perform public.arr_log_add('hat eine Rolle bearbeitet:', null, trim(p_name));
  end if;
  return rid;
end;
$$;

create or replace function public.arr_delete_role(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare o public.arr_roles;
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen bearbeiten“.'; end if;
  select * into o from public.arr_roles where id = p_id;
  if not found then return; end if;
  if not coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false) and not (o.perms <@ coalesce(public.arr_perms_of(auth.uid()), '{}')) then
    raise exception 'Diese Rolle hat Rechte, die du selbst nicht hast.'; end if;
  delete from public.arr_roles where id = p_id;
  perform public.arr_log_add('hat eine Rolle gelöscht:', null, o.name);
end;
$$;

-- Erste Anmeldung: Owner mit dem höchsten Rang; danach Benachrichtigung an alle, die freischalten dürfen
create or replace function public.arr_join(p_name text default null)
returns public.arr_profiles language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid(); u auth.users; prof public.arr_profiles; first_one boolean; top_rank uuid; nm text; disc text;
begin
  if uid is null then raise exception 'Nicht angemeldet.'; end if;
  select * into prof from public.arr_profiles where id = uid;
  if found then return prof; end if;
  select * into u from auth.users where id = uid;
  nm := left(coalesce(nullif(trim(p_name), ''), nullif(u.raw_user_meta_data ->> 'display_name', ''),
    nullif(u.raw_user_meta_data -> 'custom_claims' ->> 'global_name', ''), nullif(u.raw_user_meta_data ->> 'full_name', ''),
    nullif(split_part(u.email, '@', 1), ''), 'Mitglied'), 60);
  if u.raw_app_meta_data ->> 'provider' = 'discord' then
    disc := left(coalesce(u.raw_user_meta_data ->> 'full_name', u.raw_user_meta_data ->> 'name'), 40);
  end if;
  perform pg_advisory_xact_lock(hashtext('arr_join'));
  first_one := not exists (select 1 from public.arr_profiles where is_owner);
  select id into top_rank from public.arr_ranks order by number desc, created_at limit 1;
  insert into public.arr_profiles(id, display_name, discord_name, status, is_owner, rank_id)
  values (uid, nm, disc, case when first_one then 'active' else 'pending' end, first_one, case when first_one then top_rank end)
  returning * into prof;
  if not first_one then
    perform public.arr_notify_users(array(
      select m.id from public.arr_profiles m where m.status = 'active' and 'approve_members' = any(coalesce(public.arr_perms_of(m.id), '{}'))),
      'member', 'Neue Anmeldung', nm || ' wartet auf Freischaltung.', 'admin');
  end if;
  return prof;
end;
$$;

-- ───────── Zugriffsrechte ─────────
alter table public.arr_ranks enable row level security;
alter table public.arr_member_roles enable row level security;
revoke all on public.arr_ranks, public.arr_member_roles from anon, authenticated;
grant select on public.arr_ranks, public.arr_member_roles to authenticated;
drop policy if exists arr_ranks_read on public.arr_ranks;
create policy arr_ranks_read on public.arr_ranks for select to authenticated using (true);
drop policy if exists arr_member_roles_read on public.arr_member_roles;
create policy arr_member_roles_read on public.arr_member_roles for select to authenticated
using (user_id = (select auth.uid()) or (select public.arr_is_active()));

drop policy if exists arr_profiles_read on public.arr_profiles;
create policy arr_profiles_read on public.arr_profiles for select to authenticated using (
  id = (select auth.uid())
  or ((select public.arr_is_active()) and (status = 'active'
      or (select public.arr_can('approve_members')) or (select public.arr_can('assign_ranks'))
      or (select public.arr_can('remove_members')) or (select public.arr_can('users_view')))));

do $$ declare f text; begin
  foreach f in array array['arr_default_rank()','arr_perms_of(uuid)','arr_set_member(uuid,text,uuid)','arr_set_member_roles(uuid,uuid[])',
    'arr_save_rank(uuid,text,int,text,text[],boolean)','arr_delete_rank(uuid)','arr_save_role(uuid,text,text,text[])','arr_delete_role(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ declare t text; begin
  foreach t in array array['arr_member_roles','arr_ranks'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ───────── Ränge wie im bisherigen Portal (nur bei frischer Datenbank) ─────────
-- Wer sich als Erstes anmeldet, wird 👑 Owner mit dem höchsten Rang (Administrator).
do $$ begin
  if not exists (select 1 from public.arr_profiles) then
    delete from public.arr_member_roles; delete from public.arr_roles; delete from public.arr_ranks;
    insert into public.arr_ranks(name, number, color, perms, is_default) values
      ('Administrator', 5, '#57b99a', array['forum_delete_own','manage_ranks','warns_view','broadcast','events_view','events_edit_own','pin','timeout','events_delete','invite','announce','events_rsvp_view','assign_ranks','approve_members','forum_new','members_view','warn','edit_others','warns_delete','forum_reply','events_create','view_log','users_edit','members_lastseen','profile_edit','moderate','forum_edit_own','forum_read','users_view','assign_roles','manage_roles','warn_settings','events_rsvp','events_edit','remove_members'], false),
      ('Leitung',       4, '#d0ad68', array['forum_delete_own','manage_ranks','warns_view','broadcast','events_view','events_edit_own','pin','timeout','events_delete','invite','announce','events_rsvp_view','assign_ranks','approve_members','forum_new','members_view','warn','edit_others','warns_delete','forum_reply','events_create','view_log','users_edit','members_lastseen','profile_edit','moderate','forum_edit_own','forum_read','users_view','assign_roles','manage_roles','warn_settings','events_rsvp','events_edit','remove_members'], false),
      ('Arzt',          3, '#57b99a', array['forum_delete_own','events_view','events_edit_own','events_rsvp_view','forum_new','members_view','forum_reply','events_create','members_lastseen','profile_edit','forum_edit_own','forum_read','events_rsvp'], false),
      ('Sanitäter',     2, '#77a8bd', array['forum_delete_own','events_view','events_edit_own','events_rsvp_view','forum_new','members_view','forum_reply','events_create','members_lastseen','profile_edit','forum_edit_own','forum_read','events_rsvp'], false),
      ('Anwärter',      1, '#92a19f', array['forum_delete_own','events_edit_own','events_rsvp_view','members_lastseen','profile_edit','forum_edit_own','events_rsvp'], true);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_roles') then
    alter publication supabase_realtime add table public.arr_roles;
  end if;
end $$;

-- ───────── Ränge sortieren (▲ ▼ / Ziehen): Nummern werden nach der Reihenfolge neu vergeben ─────────
create or replace function public.arr_reorder_ranks(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  cur_ids uuid[]; locked uuid[]; movable uuid[]; k int; m int;
begin
  if not public.arr_can('manage_ranks') then raise exception 'Dir fehlt das Recht „Ränge bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_ranks;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Rangliste ist nicht mehr aktuell – bitte neu laden.'; end if;
  if owner then locked := '{}';
  else select coalesce(array_agg(id), '{}') into locked from public.arr_ranks where number >= my_rank; end if;
  k := cardinality(locked);
  if k > 0 and not (p_ids[1:k] @> locked and locked @> p_ids[1:k]) then
    raise exception 'Ränge auf oder über deiner Stufe kannst du nicht verschieben.'; end if;
  movable := p_ids[k + 1 : cardinality(p_ids)];
  m := cardinality(movable);
  if m = 0 then return; end if;
  if m > 99 or (not owner and m >= my_rank) then raise exception 'Zu viele Ränge unter deiner Stufe zum Durchnummerieren.'; end if;
  for i in 1..m loop
    update public.arr_ranks set number = m - i + 1 where id = movable[i];
  end loop;
  perform public.arr_log_add('hat die Rang-Reihenfolge geändert', null, null);
end;
$$;
revoke all on function public.arr_reorder_ranks(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_reorder_ranks(uuid[]) to authenticated;

-- ───────── Rollen sortieren (▲ ▼ / Ziehen): nur Anzeige-Reihenfolge, Spalte rank = Position ─────────
create or replace function public.arr_reorder_roles(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[]; n int;
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_roles;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Rollenliste ist nicht mehr aktuell – bitte neu laden.'; end if;
  n := cardinality(p_ids);
  if n > 999 then raise exception 'Zu viele Rollen.'; end if;
  for i in 1..n loop
    update public.arr_roles set rank = n - i + 1 where id = p_ids[i];
  end loop;
  perform public.arr_log_add('hat die Rollen-Reihenfolge geändert', null, null);
end;
$$;
revoke all on function public.arr_reorder_roles(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_reorder_roles(uuid[]) to authenticated;

-- ───────── Dienstnummern für die Mitgliederübersicht (nur DN, sonst nichts aus den privaten Zusatzdaten) ─────────
create or replace function public.arr_service_numbers()
returns table(user_id uuid, service_number text) language sql stable security definer set search_path = '' as $$
  select d.user_id, d.service_number from public.arr_member_admin_details d
  join public.arr_profiles p on p.id = d.user_id and p.status = 'active'
  where public.arr_is_active() and d.service_number is not null
$$;
revoke all on function public.arr_service_numbers() from public, anon, authenticated;
grant execute on function public.arr_service_numbers() to authenticated;
-- ÄRR Portal – Version 5: Rechte NUR noch über Rollen
-- • Ränge = Titel + Rangordnung (Nummer), ohne Rechte.
-- • Rechte eines Benutzers = Rechte aller seiner Rollen. Der Owner hat immer alle Rechte.
-- • Standardrolle: wird beim Freischalten/Einladen automatisch vergeben.
-- Nach rights_v4.sql ausführen. Kann mehrfach ausgeführt werden.

-- Bestehende Rechte über Ränge in Rollen umziehen (nur für Mitglieder, die sie bisher genutzt haben)
do $$ declare k record; rid uuid; begin
  for k in select * from public.arr_ranks where cardinality(perms) > 0 loop
    if exists (select 1 from public.arr_profiles p where p.status = 'active' and not p.is_owner
               and coalesce(p.rank_id, (select id from public.arr_ranks where is_default limit 1)) = k.id) then
      select id into rid from public.arr_roles where lower(name) = lower(k.name) limit 1;
      if rid is null then
        insert into public.arr_roles(name, color, rank, perms) values (k.name, k.color, 0, k.perms) returning id into rid;
      else
        update public.arr_roles set perms = array(select distinct x from unnest(perms || k.perms) x) where id = rid;
      end if;
      insert into public.arr_member_roles(user_id, role_id)
        select p.id, rid from public.arr_profiles p
        where p.status = 'active' and not p.is_owner
          and coalesce(p.rank_id, (select id from public.arr_ranks where is_default limit 1)) = k.id
        on conflict do nothing;
    end if;
  end loop;
  update public.arr_ranks set perms = '{}' where cardinality(perms) > 0;
end $$;

-- Rechte nur noch aus Rollen
create or replace function public.arr_perms_of(p_user uuid)
returns text[] language sql stable security definer set search_path = '' as $$
  select case when m.is_owner then public.arr_all_perms() else array(
    select distinct x from (
      select unnest(r.perms) x from public.arr_member_roles mr join public.arr_roles r on r.id = mr.role_id where mr.user_id = m.id
    ) s) end
  from public.arr_profiles m where m.id = p_user and m.status = 'active'
$$;

create or replace function public.arr_default_member_role()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.arr_roles where is_default limit 1
$$;

-- Freischalten: Standardrolle automatisch vergeben
create or replace function public.arr_give_default_role()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'active' and (tg_op = 'INSERT' or old.status <> 'active') and not new.is_owner then
    insert into public.arr_member_roles(user_id, role_id)
      select new.id, r.id from public.arr_roles r where r.is_default
      on conflict do nothing;
  end if;
  return null;
end;
$$;
drop trigger if exists arr_give_default_role on public.arr_profiles;
create trigger arr_give_default_role after insert or update of status on public.arr_profiles
for each row execute function public.arr_give_default_role();

-- Ränge speichern: ohne Rechte
create or replace function public.arr_save_rank(p_id uuid, p_name text, p_number int, p_color text, p_perms text[], p_default boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  o public.arr_ranks; rid uuid;
begin
  if not public.arr_can('manage_ranks') then raise exception 'Dir fehlt das Recht „Ränge bearbeiten“.'; end if;
  if char_length(trim(coalesce(p_name, ''))) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  if p_number is null or p_number < 0 or p_number > 99 then raise exception 'Die Nummer muss zwischen 0 und 99 liegen.'; end if;
  if p_id is not null then select * into o from public.arr_ranks where id = p_id for update; if not found then raise exception 'Rang nicht gefunden.'; end if; end if;
  if not owner then
    if p_number >= my_rank then raise exception 'Die Nummer muss unter deiner eigenen (%) liegen.', my_rank; end if;
    if o.id is not null and o.number >= my_rank then raise exception 'Dieser Rang steht gleich oder über deinem.'; end if;
  end if;
  if o.id is not null and o.is_default and not coalesce(p_default, false) then
    raise exception 'Es muss immer einen Standardrang geben – lege dafür einen anderen Rang als Standard fest.'; end if;
  if coalesce(p_default, false) then update public.arr_ranks set is_default = false where is_default and id is distinct from p_id; end if;
  if o.id is null then
    insert into public.arr_ranks(name, number, color, perms, is_default) values (trim(p_name), p_number, coalesce(nullif(p_color, ''), '#a78bfa'), '{}', coalesce(p_default, false)) returning id into rid;
    perform public.arr_log_add('hat einen Rang angelegt:', null, trim(p_name) || ' (' || p_number || ')');
  else
    update public.arr_ranks set name = trim(p_name), number = p_number, color = coalesce(nullif(p_color, ''), color), perms = '{}', is_default = coalesce(p_default, false) where id = p_id returning id into rid;
    perform public.arr_log_add('hat einen Rang bearbeitet:', null, trim(p_name) || ' (' || p_number || ')');
  end if;
  return rid;
end;
$$;

-- Rollen speichern: mit Standardrolle
drop function if exists public.arr_save_role(uuid, text, text, text[]);
create or replace function public.arr_save_role(p_id uuid, p_name text, p_color text, p_perms text[], p_default boolean default false)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  my_perms text[] := coalesce(public.arr_perms_of(auth.uid()), '{}');
  o public.arr_roles; rid uuid; v_perms text[];
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen bearbeiten“.'; end if;
  if char_length(trim(coalesce(p_name, ''))) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  v_perms := array(select distinct x from unnest(coalesce(p_perms, '{}')) x where x = any(public.arr_all_perms()));
  if p_id is not null then select * into o from public.arr_roles where id = p_id for update; if not found then raise exception 'Rolle nicht gefunden.'; end if; end if;
  if not owner then
    if o.id is not null and not (o.perms <@ my_perms) then raise exception 'Diese Rolle hat Rechte, die du selbst nicht hast.'; end if;
    if not (v_perms <@ my_perms) then raise exception 'Du kannst nur Rechte vergeben, die du selbst hast.'; end if;
  end if;
  if coalesce(p_default, false) then update public.arr_roles set is_default = false where is_default and id is distinct from p_id; end if;
  if o.id is null then
    insert into public.arr_roles(name, color, rank, perms, is_default)
    values (trim(p_name), coalesce(nullif(p_color, ''), '#a78bfa'), 0, v_perms, coalesce(p_default, false)) returning id into rid;
    perform public.arr_log_add('hat eine Rolle angelegt:', null, trim(p_name));
  else
    update public.arr_roles set name = trim(p_name), color = coalesce(nullif(p_color, ''), color), perms = v_perms, is_default = coalesce(p_default, false)
    where id = p_id returning id into rid;
    perform public.arr_log_add('hat eine Rolle bearbeitet:', null, trim(p_name));
  end if;
  return rid;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_perms_of(uuid)','arr_default_member_role()','arr_save_rank(uuid,text,int,text,text[],boolean)','arr_save_role(uuid,text,text,text[],boolean)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.arr_give_default_role() from public, anon, authenticated;

-- ───────── Nur noch ein Name: der Charaktername (gespeichert in display_name) ─────────
alter table public.arr_profiles drop constraint if exists arr_profiles_display_name_check;
alter table public.arr_profiles add constraint arr_profiles_display_name_check check (char_length(display_name) between 1 and 60);
update public.arr_profiles set display_name = left(trim(character_name), 60) where nullif(trim(character_name), '') is not null;
update public.arr_profiles set character_name = null where character_name is not null;
-- ÄRR Portal – Version 6: Dienst-Anmeldung mit Städten und Dienstprotokoll
-- • Jedes aktive Mitglied kann sich im Dienst an- und abmelden; beim Anmelden wird die Stadt gewählt.
-- • Städte werden in der Verwaltung angelegt, bearbeitet, gelöscht und sortiert (Recht „Städte verwalten“).
-- • Jede Dienstzeit wird protokolliert (Recht „Dienstprotokoll sehen“).
-- Nach rights_v5.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log'
  ]::text[]
$$;

create table if not exists public.arr_cities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 40),
  sort int not null default 0,
  created_at timestamptz not null default now()
);
create unique index if not exists arr_cities_name_uq on public.arr_cities (lower(name));

create table if not exists public.arr_duty (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  city_id uuid references public.arr_cities(id) on delete set null,
  city_name text not null,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  check (ended_at is null or ended_at >= started_at)
);
create unique index if not exists arr_duty_open_uq on public.arr_duty (user_id) where ended_at is null;
create index if not exists arr_duty_started_idx on public.arr_duty (started_at desc);

alter table public.arr_cities enable row level security;
alter table public.arr_duty enable row level security;
revoke all on public.arr_cities, public.arr_duty from anon, authenticated;
grant select on public.arr_cities, public.arr_duty to authenticated;

drop policy if exists arr_cities_read on public.arr_cities;
create policy arr_cities_read on public.arr_cities for select to authenticated using ((select public.arr_is_active()));

-- Eigene Dienstzeiten, wer gerade im Dienst ist (für alle aktiven Mitglieder) und mit Recht das ganze Protokoll
drop policy if exists arr_duty_read on public.arr_duty;
create policy arr_duty_read on public.arr_duty for select to authenticated using (
  user_id = (select auth.uid())
  or ((select public.arr_is_active()) and ended_at is null)
  or (select public.arr_can('duty_log'))
);

-- ───────── Dienst an- und abmelden ─────────
create or replace function public.arr_duty_start(p_city uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.arr_cities; did uuid;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  select * into c from public.arr_cities where id = p_city;
  if not found then raise exception 'Diese Stadt gibt es nicht mehr – bitte neu laden.'; end if;
  -- Eine evtl. noch offene Dienstzeit wird beendet (Stadtwechsel)
  update public.arr_duty set ended_at = now() where user_id = auth.uid() and ended_at is null;
  insert into public.arr_duty(user_id, city_id, city_name) values (auth.uid(), c.id, c.name) returning id into did;
  return did;
end;
$$;

create or replace function public.arr_duty_end()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Kein Zugriff.'; end if;
  update public.arr_duty set ended_at = now() where user_id = auth.uid() and ended_at is null;
end;
$$;

-- Wer entfernt wird, ist automatisch außer Dienst
create or replace function public.arr_duty_close_on_leave()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status is distinct from 'active' then
    update public.arr_duty set ended_at = now() where user_id = new.id and ended_at is null;
  end if;
  return new;
end;
$$;
drop trigger if exists arr_duty_close_on_leave on public.arr_profiles;
create trigger arr_duty_close_on_leave after update of status on public.arr_profiles
for each row when (old.status = 'active' and new.status <> 'active') execute function public.arr_duty_close_on_leave();

-- ───────── Städte verwalten ─────────
create or replace function public.arr_save_city(p_id uuid, p_name text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v text := trim(coalesce(p_name, '')); old text; cid uuid;
begin
  if not public.arr_can('manage_cities') then raise exception 'Dir fehlt das Recht „Städte verwalten“.'; end if;
  if char_length(v) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  if char_length(v) > 40 then raise exception 'Der Name darf höchstens 40 Zeichen haben.'; end if;
  if exists (select 1 from public.arr_cities where lower(name) = lower(v) and id is distinct from p_id) then
    raise exception 'Diese Stadt gibt es schon.'; end if;
  if p_id is null then
    insert into public.arr_cities(name, sort) values (v, coalesce((select max(sort) from public.arr_cities), 0) + 1) returning id into cid;
    perform public.arr_log_add('hat eine Stadt angelegt:', null, v);
  else
    select name into old from public.arr_cities where id = p_id for update;
    if not found then raise exception 'Stadt nicht gefunden.'; end if;
    update public.arr_cities set name = v where id = p_id returning id into cid;
    -- laufende Dienste zeigen den neuen Namen
    update public.arr_duty set city_name = v where city_id = p_id and ended_at is null;
    perform public.arr_log_add('hat eine Stadt umbenannt:', null, old || ' → ' || v);
  end if;
  return cid;
end;
$$;

create or replace function public.arr_delete_city(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  if not public.arr_can('manage_cities') then raise exception 'Dir fehlt das Recht „Städte verwalten“.'; end if;
  delete from public.arr_cities where id = p_id returning name into v;
  if v is null then raise exception 'Stadt nicht gefunden.'; end if;
  perform public.arr_log_add('hat eine Stadt gelöscht:', null, v);
end;
$$;

create or replace function public.arr_reorder_cities(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[]; n int;
begin
  if not public.arr_can('manage_cities') then raise exception 'Dir fehlt das Recht „Städte verwalten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_cities;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Städteliste ist nicht mehr aktuell – bitte neu laden.'; end if;
  n := cardinality(p_ids);
  for i in 1..n loop update public.arr_cities set sort = i where id = p_ids[i]; end loop;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_duty_start(uuid)','arr_duty_end()','arr_save_city(uuid,text)','arr_delete_city(uuid)','arr_reorder_cities(uuid[])'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.arr_duty_close_on_leave() from public, anon, authenticated;

-- Live-Updates
do $$ declare t text; begin
  foreach t in array array['arr_cities','arr_duty'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Rollen, die bisher alle 35 Rechte hatten (z. B. „Administrator“), bekommen die neuen Rechte dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['manage_cities','duty_log']) x)
where cardinality(array(select x from unnest(perms) x where x not in ('manage_cities','duty_log'))) >= 35;
-- ÄRR Portal – Version 7: automatische Abmeldung aus dem Dienst
-- • Offene Seiten melden sich jede Minute (arr_duty_ping). Kommt zu lange kein Lebenszeichen,
--   wird der Dienst beendet – als Ende gilt das letzte Lebenszeichen.
-- • In der Verwaltung ein- und ausschaltbar, Wartezeit 5 / 10 / 15 / 20 Minuten (Recht „Städte verwalten“).
-- • Läuft jede Minute per pg_cron (falls vorhanden) und zusätzlich bei jedem Lebenszeichen.
-- Nach rights_v6.sql ausführen. Kann mehrfach ausgeführt werden.

alter table public.arr_settings add column if not exists duty_auto_off boolean not null default true;
alter table public.arr_settings add column if not exists duty_timeout_min int not null default 10;
alter table public.arr_settings drop constraint if exists arr_settings_duty_timeout_check;
alter table public.arr_settings add constraint arr_settings_duty_timeout_check check (duty_timeout_min in (5, 10, 15, 20));

alter table public.arr_duty add column if not exists auto_ended boolean not null default false;

-- Lebenszeichen getrennt speichern (nicht in Live-Updates, damit nicht jede Minute alle Seiten neu laden)
create table if not exists public.arr_duty_seen (
  user_id uuid primary key references public.arr_profiles(id) on delete cascade,
  seen_at timestamptz not null default now()
);
alter table public.arr_duty_seen enable row level security;
revoke all on public.arr_duty_seen from anon, authenticated;
insert into public.arr_duty_seen(user_id, seen_at) select user_id, now() from public.arr_duty where ended_at is null
on conflict (user_id) do update set seen_at = excluded.seen_at;

-- Abgelaufene Dienste beenden
create or replace function public.arr_duty_sweep()
returns int language plpgsql security definer set search_path = '' as $$
declare s public.arr_settings; n int;
begin
  select * into s from public.arr_settings where id = 1;
  if not found or not s.duty_auto_off then return 0; end if;
  update public.arr_duty d set ended_at = greatest(coalesce(x.seen_at, d.started_at), d.started_at), auto_ended = true
  from public.arr_duty d2 left join public.arr_duty_seen x on x.user_id = d2.user_id
  where d.id = d2.id and d.ended_at is null
    and greatest(coalesce(x.seen_at, d.started_at), d.started_at) < now() - make_interval(mins => s.duty_timeout_min);
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Lebenszeichen der offenen Seite; gibt zurück, ob man (noch) im Dienst ist
create or replace function public.arr_duty_ping()
returns boolean language plpgsql security definer set search_path = '' as $$
declare on_duty boolean;
begin
  if auth.uid() is null then return false; end if;
  perform public.arr_duty_sweep();
  insert into public.arr_duty_seen(user_id, seen_at) values (auth.uid(), now())
  on conflict (user_id) do update set seen_at = excluded.seen_at;
  select exists (select 1 from public.arr_duty where user_id = auth.uid() and ended_at is null) into on_duty;
  return on_duty;
end;
$$;

create or replace function public.arr_duty_start(p_city uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.arr_cities; did uuid;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  select * into c from public.arr_cities where id = p_city;
  if not found then raise exception 'Diese Stadt gibt es nicht mehr – bitte neu laden.'; end if;
  update public.arr_duty set ended_at = now() where user_id = auth.uid() and ended_at is null;
  insert into public.arr_duty(user_id, city_id, city_name) values (auth.uid(), c.id, c.name) returning id into did;
  insert into public.arr_duty_seen(user_id, seen_at) values (auth.uid(), now())
  on conflict (user_id) do update set seen_at = excluded.seen_at;
  return did;
end;
$$;

create or replace function public.arr_save_duty_settings(p_on boolean, p_minutes int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('manage_cities') then raise exception 'Dir fehlt das Recht „Städte verwalten“.'; end if;
  if p_minutes not in (5, 10, 15, 20) then raise exception 'Bitte 5, 10, 15 oder 20 Minuten wählen.'; end if;
  update public.arr_settings set duty_auto_off = coalesce(p_on, true), duty_timeout_min = p_minutes where id = 1;
  perform public.arr_log_add(case when coalesce(p_on, true) then 'hat die automatische Dienst-Abmeldung eingestellt:' else 'hat die automatische Dienst-Abmeldung ausgeschaltet' end,
    null, case when coalesce(p_on, true) then p_minutes || ' Minuten' end);
end;
$$;

revoke all on function public.arr_duty_sweep() from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['arr_duty_ping()','arr_duty_start(uuid)','arr_save_duty_settings(boolean,int)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- Jede Minute aufräumen (nur wenn pg_cron installiert ist)
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'arr-duty-sweep';
    perform cron.schedule('arr-duty-sweep', '* * * * *', 'select public.arr_duty_sweep()');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_settings') then
    alter publication supabase_realtime add table public.arr_settings;
  end if;
end $$;
-- ÄRR Portal – Version 8: Dienstzeiten bearbeiten/löschen und Dienstprotokoll löschen
-- • Recht „Dienstzeiten bearbeiten“ (duty_edit): einzelne Einträge ändern (Stadt, Beginn, Ende) oder löschen.
-- • Recht „Dienstprotokoll löschen“ (duty_delete_log): alle abgeschlossenen Einträge im gewählten Filter löschen.
-- Nach rights_v7.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log'
  ]::text[]
$$;

-- Einzelne Dienstzeit ändern. p_city = null → Stadt bleibt. p_end = null nur bei laufendem Dienst erlaubt.
create or replace function public.arr_duty_update(p_id uuid, p_city uuid, p_start timestamptz, p_end timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
declare d public.arr_duty; c public.arr_cities;
begin
  if not public.arr_can('duty_edit') then raise exception 'Dir fehlt das Recht „Dienstzeiten bearbeiten“.'; end if;
  select * into d from public.arr_duty where id = p_id for update;
  if not found then raise exception 'Dieser Eintrag existiert nicht mehr.'; end if;
  if p_start is null then raise exception 'Bitte einen Beginn angeben.'; end if;
  if p_start > now() + interval '1 minute' then raise exception 'Der Beginn darf nicht in der Zukunft liegen.'; end if;
  if p_end is null and d.ended_at is not null then raise exception 'Bitte ein Ende angeben.'; end if;
  if p_end is not null and p_end < p_start then raise exception 'Das Ende liegt vor dem Beginn.'; end if;
  if p_end is not null and p_end > now() + interval '1 minute' then raise exception 'Das Ende darf nicht in der Zukunft liegen.'; end if;
  if p_city is not null then
    select * into c from public.arr_cities where id = p_city;
    if not found then raise exception 'Diese Stadt gibt es nicht mehr – bitte neu laden.'; end if;
  end if;
  update public.arr_duty set
    city_id = coalesce(c.id, city_id), city_name = coalesce(c.name, city_name),
    started_at = p_start, ended_at = p_end, auto_ended = case when p_end is distinct from d.ended_at then false else auto_ended end
  where id = p_id;
  perform public.arr_log_add('hat eine Dienstzeit geändert von', d.user_id,
    coalesce(c.name, d.city_name) || ', ' || to_char(p_start at time zone 'Europe/Berlin', 'DD.MM.YY HH24:MI')
    || ' – ' || coalesce(to_char(p_end at time zone 'Europe/Berlin', 'DD.MM.YY HH24:MI'), 'läuft'));
end;
$$;

create or replace function public.arr_duty_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare d public.arr_duty;
begin
  if not public.arr_can('duty_edit') then raise exception 'Dir fehlt das Recht „Dienstzeiten bearbeiten“.'; end if;
  delete from public.arr_duty where id = p_id returning * into d;
  if d.id is null then raise exception 'Dieser Eintrag existiert nicht mehr.'; end if;
  perform public.arr_log_add('hat eine Dienstzeit gelöscht von', d.user_id,
    d.city_name || ', ' || to_char(d.started_at at time zone 'Europe/Berlin', 'DD.MM.YY HH24:MI'));
end;
$$;

-- Dienstprotokoll löschen (nur abgeschlossene Einträge; laufende Dienste bleiben).
-- p_from = null → ohne Zeitgrenze; p_user / p_city = null → alle.
create or replace function public.arr_duty_clear(p_from timestamptz, p_user uuid, p_city text)
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('duty_delete_log') then raise exception 'Dir fehlt das Recht „Dienstprotokoll löschen“.'; end if;
  delete from public.arr_duty
  where ended_at is not null
    and (p_from is null or started_at >= p_from)
    and (p_user is null or user_id = p_user)
    and (p_city is null or city_name = p_city);
  get diagnostics n = row_count;
  perform public.arr_log_add('hat das Dienstprotokoll gelöscht:', p_user,
    n || ' Einträge' || case when p_from is null then '' else ' ab ' || to_char(p_from at time zone 'Europe/Berlin', 'DD.MM.YY HH24:MI') end
    || case when p_city is null then '' else ', ' || p_city end);
  return n;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_duty_update(uuid,uuid,timestamptz,timestamptz)','arr_duty_delete(uuid)','arr_duty_clear(timestamptz,uuid,text)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- Rollen mit allen bisherigen Rechten bekommen die neuen dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['duty_edit','duty_delete_log']) x)
where cardinality(array(select x from unnest(perms) x where x not in ('duty_edit','duty_delete_log'))) >= 37;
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
-- ÄRR Portal – Version 10: Benutzer endgültig löschen & Medikamente
-- • Recht „Benutzer endgültig löschen“ (users_delete): archivierte Benutzer komplett entfernen (über Edge Function).
--   Forum-Beiträge, Antworten und Termine bleiben erhalten und zeigen „Ehemaliges Mitglied“.
-- • Neue Seite „Medikamente“ (Tabelle) mit den Rechten „Medikamente ansehen“ (meds_view) und „Medikamente bearbeiten“ (meds_edit).
-- Nach rights_v9.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit'
  ]::text[]
$$;

-- Beiträge, Antworten und Termine bleiben beim Löschen eines Benutzers erhalten
alter table public.arr_posts alter column author_id drop not null;
alter table public.arr_posts drop constraint if exists arr_posts_author_id_fkey;
alter table public.arr_posts add constraint arr_posts_author_id_fkey foreign key (author_id) references public.arr_profiles(id) on delete set null;
alter table public.arr_replies alter column author_id drop not null;
alter table public.arr_replies drop constraint if exists arr_replies_author_id_fkey;
alter table public.arr_replies add constraint arr_replies_author_id_fkey foreign key (author_id) references public.arr_profiles(id) on delete set null;
alter table public.arr_events alter column created_by drop not null;
alter table public.arr_events drop constraint if exists arr_events_created_by_fkey;
alter table public.arr_events add constraint arr_events_created_by_fkey foreign key (created_by) references public.arr_profiles(id) on delete set null;

-- Wird das Anmeldekonto noch außerhalb des Portals benutzt (z. B. Squad Hub)? Nur für die Edge Function.
create or replace function public.arr_auth_user_used_elsewhere(p_user uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare r record; n int;
begin
  for r in
    select c.table_schema, c.table_name, c.column_name
    from information_schema.columns c
    join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name and t.table_type = 'BASE TABLE'
    where c.data_type = 'uuid'
      and c.table_schema not in ('auth','storage','pg_catalog','information_schema','realtime','supabase_functions','extensions','net','cron','vault','graphql','graphql_public','pgsodium','supabase_migrations','pgbouncer')
      and c.table_name not like 'arr\_%'
  loop
    execute format('select count(*) from %I.%I where %I = $1', r.table_schema, r.table_name, r.column_name) into n using p_user;
    if n > 0 then return true; end if;
  end loop;
  return false;
end;
$$;
revoke all on function public.arr_auth_user_used_elsewhere(uuid) from public, anon, authenticated;
grant execute on function public.arr_auth_user_used_elsewhere(uuid) to service_role;

-- ───────── Medikamente ─────────
create table if not exists public.arr_medications (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  ingredient text check (ingredient is null or char_length(ingredient) <= 120),
  usage text check (usage is null or char_length(usage) <= 300),
  dosage text check (dosage is null or char_length(dosage) <= 200),
  notes text check (notes is null or char_length(notes) <= 600),
  sort int not null default 0,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.arr_profiles(id) on delete set null
);
alter table public.arr_medications enable row level security;
revoke all on public.arr_medications from anon, authenticated;
grant select on public.arr_medications to authenticated;
drop policy if exists arr_medications_read on public.arr_medications;
create policy arr_medications_read on public.arr_medications for select to authenticated using ((select public.arr_can('meds_view')));

create or replace function public.arr_save_med(p_id uuid, p_name text, p_ingredient text, p_usage text, p_dosage text, p_notes text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v text := trim(coalesce(p_name, '')); mid uuid;
  f text := nullif(trim(coalesce(p_ingredient, '')), ''); u text := nullif(trim(coalesce(p_usage, '')), '');
  d text := nullif(trim(coalesce(p_dosage, '')), ''); n text := nullif(trim(coalesce(p_notes, '')), '');
begin
  if not public.arr_can('meds_edit') then raise exception 'Dir fehlt das Recht „Medikamente bearbeiten“.'; end if;
  if char_length(v) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  if char_length(v) > 80 then raise exception 'Der Name darf höchstens 80 Zeichen haben.'; end if;
  if p_id is null then
    insert into public.arr_medications(name, ingredient, usage, dosage, notes, sort, updated_by)
    values (v, left(f, 120), left(u, 300), left(d, 200), left(n, 600), coalesce((select max(sort) from public.arr_medications), 0) + 1, auth.uid())
    returning id into mid;
    perform public.arr_log_add('hat ein Medikament angelegt:', null, v);
  else
    update public.arr_medications set name = v, ingredient = left(f, 120), usage = left(u, 300), dosage = left(d, 200), notes = left(n, 600),
      updated_at = now(), updated_by = auth.uid() where id = p_id returning id into mid;
    if mid is null then raise exception 'Dieses Medikament gibt es nicht mehr – bitte neu laden.'; end if;
    perform public.arr_log_add('hat ein Medikament bearbeitet:', null, v);
  end if;
  return mid;
end;
$$;

create or replace function public.arr_delete_med(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  if not public.arr_can('meds_edit') then raise exception 'Dir fehlt das Recht „Medikamente bearbeiten“.'; end if;
  delete from public.arr_medications where id = p_id returning name into v;
  if v is null then raise exception 'Dieses Medikament gibt es nicht mehr.'; end if;
  perform public.arr_log_add('hat ein Medikament gelöscht:', null, v);
end;
$$;

create or replace function public.arr_reorder_meds(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[];
begin
  if not public.arr_can('meds_edit') then raise exception 'Dir fehlt das Recht „Medikamente bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_medications;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Liste ist nicht mehr aktuell – bitte neu laden.'; end if;
  for i in 1..cardinality(p_ids) loop update public.arr_medications set sort = i where id = p_ids[i]; end loop;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_med(uuid,text,text,text,text,text)','arr_delete_med(uuid)','arr_reorder_meds(uuid[])'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_medications') then
    alter publication supabase_realtime add table public.arr_medications;
  end if;
end $$;

-- Rollen mit allen bisherigen Rechten bekommen die neuen dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['users_delete','meds_view','meds_edit']) x)
where cardinality(array(select x from unnest(perms) x where x not in ('users_delete','meds_view','meds_edit'))) >= 40;
-- ÄRR Portal – Version 11: Medikamente erweitert (Kategorie, Wirkung, Empfehlung, Natives, Preis, Herstellung)
-- Nach rights_v10.sql ausführen. Kann mehrfach ausgeführt werden.

alter table public.arr_medications add column if not exists category text check (category is null or char_length(category) <= 60);
alter table public.arr_medications add column if not exists effect text check (effect is null or char_length(effect) <= 200);
alter table public.arr_medications add column if not exists recommendation text check (recommendation is null or char_length(recommendation) <= 400);
alter table public.arr_medications add column if not exists natives text check (natives is null or natives in ('yes', 'no', 'unknown'));
alter table public.arr_medications add column if not exists price text check (price is null or char_length(price) <= 30);
alter table public.arr_medications add column if not exists recipe text check (recipe is null or char_length(recipe) <= 300);
alter table public.arr_medications drop constraint if exists arr_medications_ingredient_check;
alter table public.arr_medications add constraint arr_medications_ingredient_check check (ingredient is null or char_length(ingredient) <= 200);

drop function if exists public.arr_save_med(uuid, text, text, text, text, text);
create or replace function public.arr_save_med(p_id uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v text := trim(coalesce(p ->> 'name', '')); mid uuid;
  t text[] := array[]::text[];
  nat text := nullif(p ->> 'natives', '');
  f jsonb := jsonb_build_object(
    'category', left(nullif(trim(coalesce(p ->> 'category', '')), ''), 60),
    'usage', left(nullif(trim(coalesce(p ->> 'usage', '')), ''), 300),
    'effect', left(nullif(trim(coalesce(p ->> 'effect', '')), ''), 200),
    'recommendation', left(nullif(trim(coalesce(p ->> 'recommendation', '')), ''), 400),
    'notes', left(nullif(trim(coalesce(p ->> 'notes', '')), ''), 600),
    'ingredient', left(nullif(trim(coalesce(p ->> 'ingredient', '')), ''), 200),
    'price', left(nullif(trim(coalesce(p ->> 'price', '')), ''), 30),
    'recipe', left(nullif(trim(coalesce(p ->> 'recipe', '')), ''), 300));
begin
  if not public.arr_can('meds_edit') then raise exception 'Dir fehlt das Recht „Medikamente bearbeiten“.'; end if;
  if char_length(v) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  if char_length(v) > 80 then raise exception 'Der Name darf höchstens 80 Zeichen haben.'; end if;
  if nat is not null and nat not in ('yes', 'no', 'unknown') then nat := null; end if;
  if p_id is null then
    insert into public.arr_medications(name, category, usage, effect, recommendation, natives, notes, ingredient, price, recipe, sort, updated_by)
    values (v, f ->> 'category', f ->> 'usage', f ->> 'effect', f ->> 'recommendation', nat, f ->> 'notes', f ->> 'ingredient', f ->> 'price', f ->> 'recipe',
      coalesce((select max(sort) from public.arr_medications), 0) + 1, auth.uid())
    returning id into mid;
    perform public.arr_log_add('hat ein Medikament angelegt:', null, v);
  else
    update public.arr_medications set name = v, category = f ->> 'category', usage = f ->> 'usage', effect = f ->> 'effect',
      recommendation = f ->> 'recommendation', natives = nat, notes = f ->> 'notes', ingredient = f ->> 'ingredient',
      price = f ->> 'price', recipe = f ->> 'recipe', updated_at = now(), updated_by = auth.uid()
    where id = p_id returning id into mid;
    if mid is null then raise exception 'Dieses Medikament gibt es nicht mehr – bitte neu laden.'; end if;
    perform public.arr_log_add('hat ein Medikament bearbeitet:', null, v);
  end if;
  return mid;
end;
$$;
revoke all on function public.arr_save_med(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.arr_save_med(uuid, jsonb) to authenticated;
-- Medikamentenliste aus dem Dienstblatt der Ärztekammer (nur wenn die Tabelle noch leer ist)
insert into public.arr_medications(category, name, usage, effect, recommendation, natives, notes, ingredient, price, recipe, sort)
select * from (values
('Erste Hilfe','Adrenalinspritze | Epinephrinspritze','Bewusstlosigkeit','stimulierend | "belebend"','Injektion in den Oberschenkel ➔ Wirkt nach 30-45 Sek.','no','Beachten ob Nativ oder nicht!','Epinephrin',null,null,1),
('Erste Hilfe','Riechsalz','Bewusstlosigkeit','stimulierend | "belebend"','Riechsalz unter die Nase halten ➔ Wirkt "sofort"','yes','Riecht sehr unangenehm!','Salz & Kräuter',null,null,2),
('Erste Hilfe','Bandagen','Wundversorgung (Erste hilfe) | Verletzungen','Blutungsstillend','Nutzbar mit Klemmbrett oder "Heilen" um Wunden zu versorgen','yes','Bandagen sind nur von Ärzten nutzbar!','Stoff',null,'2× Stoff',3),
('Desinfektionsmittel','Alkohol','Desinfizierend','Desinfizierend & Wundreinigend','allg. Wunden vor und nach der Behandlung desinfizieren','no','Wirkt stark Antibakteriell | Brennt in Wunden','Alkohol',null,null,4),
('Desinfektionsmittel','Jod','Desinfizierend','Desinfizierend & Wundreinigend','wird bei größeren OP´s verwenden','no','Sehr starkes Brennen in Wunden','Jod & Salz',null,null,5),
('Desinfektionsmittel','Karbol','Pflanzliche Desinfektion','Desinfizierend & Wundreinigend','allg. Wunden vor und nach der Behandlung desinfizieren','yes','Brennt in Wunden','Kräuter',null,null,6),
('Betäubungsmittel','Morphintablette','sehr starke Schmerzen (Skala 9-?)','Betäubend | Sedierend','Patient vor der Behandlung die Tablette geben und einnehmen lassen (evtl. Kamillentee dazu geben)','no','Achtung, keine Einnahme mit Alkohol!','Morphium',null,'Ergibt 5 Stück: 2× Schlafmohn, 1× Schwefel, 1× Nitrite, 1× Salz',7),
('Betäubungsmittel','Brennesseltinktur','sehr starke Schmerzen (Skala 9-?)','Betäubend | Sedierend','Patient vor der Behandlung zum Trinken geben. (3-4 Schlücke reichen)','yes','zum Trinken | Wirkt ähnlich wie Morphin! Vorsicht!','Brennessel, Agave, Kamille, Kaktuspulver, Zwiebeln, Wasser',null,null,8),
('Betäubungsmittel','Kokainspritze','Offene Wunden (z.b. Schuss & Schnittverletzungen)','Lokale Betäubung starker Schmerzen','wird um die offene Wunde "injiziert" um eine lokale Betäubung zu gewährleisten','yes','Nur eine Lokale Betäubung','Kokain',null,null,9),
('Betäubungsmittel','Weidenrindentinktur','Starke Schmerzen (Skala 6-9)','Betäubend | leicht Sedierend','Wird dem Patient zum Trinken gegeben. (3-4 Schlücke reichen)','yes','länger anhaltende, starke Wirkung (Wirkungseintritt verzögert)','Kräuter',null,null,10),
('Betäubungsmittel','Aether','Wird bei Operationen eingesetzt!','Betäubend | Sedierend! Patient schläft!','Flüssigen Aether auf ein Tuch auftragen & den Patienten inhalieren lassen','no','Wirkung hält lange an | zum aufwecken Riechsalz benutzen ;)','Alkohol & Schwefel',null,null,11),
('Betäubungsmittel','Med. Zigarette','Leichte - Mittelgradige Schmerzen (Skala 1-5)','Betäubend | Schmerzstillend','Für Angstpatienten geeignet','yes','Fenster auf & lüften!','Cannabis & Tabak','$5,00','1× Zigaretten, 1× Kokablatt',12),
('Betäubungsmittel','Med. Schnupftabak','Leichte - Mittelgradige Schmerzen (Skala 1-5)','Betäubend | Schmerzstillend','Für Angstpatienten geeignet','yes',null,'Tabak, Kokablatt, Rosmarin, Hagebutten, Kohle',null,null,13),
('Betäubungsmittel','Gute Laune Tee','Leichte - Mittelgradige Schmerzen (Skala 1-5) | Angstpatienten','Beruhigend | Entspannend','Für Angstpatienten geeignet','yes','zum Trinken (Wirkungseintritt verzögert)','Hagebutten, Orangen, Cannabis, Trinkwasser, Bienenhonig','$5,00',null,14),
('Salben, Cremes & Tinkturen','Aloe Vera Gel','Hämatome | Hautreizungen | leichte Verbrennungen','Beruhigend | Kühlend','zum Auftragen auf der Haut, danach Verband umlegen | kann nach der Behandlung mitgegeben werden','yes','Darf nicht in die Wunde kommen','Aloe Vera',null,null,15),
('Salben, Cremes & Tinkturen','Arnika Lavendel Tinktur','Gehirnerschütterung','Beruhigend | Wundheilungsfördernd','Die Tinktur wird auf die Stirn aufgetragen.','yes',null,'Arnika, Lavendel',null,null,16),
('Salben, Cremes & Tinkturen','Senf Minz Salbe','Prellungen | Hämatome','Beruhigend | schnellere Wundheilung','Vorsichtig auf die Verletzung auftragen','yes','Starker Senfgeruch, kann reizung der Atemwege verursachen','Senf, Minze',null,null,17),
('Salben, Cremes & Tinkturen','Knoblauch Ingwer Salbe','Entzündungen','Entzündungshemmend | beruhigend','Um entzündete Wunde salben','yes','Riecht stark nach Knoblauch','Knoblauch, Ingwer',null,null,18),
('Salben, Cremes & Tinkturen','Ringelblumen Salbe','Hämatome | Hautreizungen','Kühlend | Wundheilungsfördernd','vorsichtig auftragen, nicht auf offene Wunden/nach nähen ok','yes','Verschmutzt die Kleidung','Ringelblume',null,null,19),
('Salben, Cremes & Tinkturen','Schafgarben Salbe','Operationen | offene Verletzungen','Blutstillend und entzündungshemmend','Patient muss es selbst auftragen/ Nachsorge Produkt','yes',null,'Honig, Kamille, Baumwolle','$19,00',null,20),
('Salben, Cremes & Tinkturen','Aktivkohle Salbe','Schlangenbisse | entzündete Wunden','Desinfizierend | Entzündungshemmend | zieht "rückstände" aus der Wunde.','Zum auftragen auf eine entzündete Stelle oder Nachsorgeprodukt','yes','Verschmutzt die Kleidung','Schwarzer Balsam, Harz, Zwiebeln, Hagebutten, Bienenhonig',null,null,21),
('Teesorten','Kamillen Tee','Hals & Magenbeschwerden','Beruhigend | wohltuend','Patient zum trinken geben/ mitgeben','yes','Wird für Quetschungen am Hals verwendet','Kamille, Honig','$3,00','1× Kamille, 1× Sauberes Trinkwasser, 1× Bienenhonig',22),
('Teesorten','Minz Tee','Hals & Magenbeschwerden','erfrischend | wohltuend','Patient zum trinken geben /mitgeben','yes',null,'Minze, Honig','$3,00','1× Wilde Minze, 1× Sauberes Trinkwasser, 1× Bienenhonig',23),
('Teesorten','Fenchel Salbei Tee','Hals & Magenbeschwerden','krampflösend | schleimlösend','Patient zum trinken geben /mitgeben','yes','Wird für Magenkrämpfe verwendet','Fenchel, Salbei, Honig','$3,00','1× Sauberes Trinkwasser, 1× Fenchel, 1× Salbei, 1× Bienenhonig',24),
('Sonstige Medikamente','Hustensaft','Husten | Erkältung | Halsbeschwerden','zur Linderung von Symptomen','Patient zum trinken geben/ ggf. mitgeben für Abends/Morgens','yes','Medikament ohne merkbare Wirkung','Kamille, Fenchel, Salbei, Minze','$5,00','1× Sauberes Trinkwasser, 2× Kamille, 1× Fenchel, 1× Salbei, 2× Wilde Minze',25),
('Sonstige Medikamente','Medizin','Erschöpftheit | Schwindel | Wasser in Lunge usw.','zur Linderung von Symptomen','Patient zum trinken geben','yes','Patient könnte sich Übergeben','Agave, Salbei, Wasser','$20,00','1× Sauberes Trinkwasser, 2× Agave, 2× Salbei',26),
('Sonstige Medikamente','Med. Honig','Verbrennungen | Schnittverletzungen','Bessere Wundheilung','Patienten Verabreichen / Auf Wunden geben','yes','Dünn auftragen weil Klebrig','Honig, Salz, Nitrit, Medizin','$18,00',null,27),
('Sonstige Medikamente','Schlangen Antidot','Gegengift','Wirkt dem Gift der Schlange entgegen','Dem Patienten selbst verabreichen lassen (Spritze)','yes','Auf sofortige Einnahme achten!','Schlangengift, Kamille, Seidenpflanze','$8,00','1× Schlangengift, 1× Sauberes Trinkwasser, 1× Kamille, 1× Indianer-Seidenpflanze',28),
('Sonstige Medikamente','Acetylsalicylsäuretabletten','Kopfschmerzen | sehr leichte Schmerzen','Hilft ohne merkbare Wirkung','Ist dem Patienten zu verabreichen oder mitzugeben','no','Schwächstes Schmerzmittel','Cannabis, Salbei, Schwefel','$5,00','Ergibt 5 Stück: 1× Schwefel, 1× Cannabis, 1× Kamille, 1× Salbei, 1× Nitrite',29),
('Sonstige Medikamente','Medizinische Kohletablette','Vergiftungen | Magenkrämpfe | Durchfall','Hilft ohne merkbare Wirkung','Ist dem Patienten zu verabreichen oder mitzugeben','yes',null,'Minze, Kamille, Hagebutten, Thymian, Harz, Speisesalz, Kohle',null,null,30),
('Veterinärprodukte','Aufbau Tonikum für Pferde (Blau)','Injektion zum Aufbau des Pferdes','Herz und Lunge werden wieder gestärkt','Der Besitzer spritzt seinem Pferd die Spritze in den Nacken',null,null,'Schwefel, Heidelbeere','$40,00','5× Schwefel, 1× Sauberes Trinkwasser, 3× Heidelbeere, 1× Spritze',31),
('Veterinärprodukte','Vitamin Serum für Pferde (Grün)','Injektion zum Aufbau des Pferdes','Die Ausdauer wird gestärkt','Der Besitzer spritzt seinem Pferd die Spritze in den Nacken',null,null,'Schwefel, Heidelbeere','$20,00','5× Schwefel, 1× Sauberes Trinkwasser, 3× Heidelbeere, 1× Spritze',32),
('Veterinärprodukte','Immun Tonikum für Pferde (Rot)','Injektion zum Aufbau des Pferdes','Stärkt das Herz | Heu Ersatz','Der Besitzer spritzt seinem Pferd die Spritze in den Nacken',null,null,'Schwefel, Heidelbeere','$15,00','5× Schwefel, 1× Sauberes Trinkwasser, 3× Heidelbeere, 1× Spritze',33),
('Veterinärprodukte','Verbandskit für Haustiere','Schwere Verletzungen am Haustier | Bewusstlose Haustiere','Haustier wird geheilt','Der Besitzer gibt seinem Tier eine "Tablette" bzw. "Tropfen" ➔ ab ins Körbchen ausruhen :)',null,null,'Verband/Tabletten','$18,00','2× Bandagen',34),
('Veterinärprodukte','Tierwasser','Trinkwasser für Haustiere','Wirkt gegen Dehydration','Der Besitzer gibt seinem Tier das Wasser zum trinken',null,null,'Wasser','$3,00','1× Sauberes Trinkwasser',35),
('Veterinärprodukte','Tierfutter','Futter für Haustiere','Wirkt Hunger entgegen','Der Besitzer gibt seinem Tier das Futter zum Essen',null,null,'Fleisch, Mais','$3,00','2× Mais, 2× Wildfleisch',36),
('Apothekenprodukte','Druckverband','zum Verbinden von Verletzungen','Blutstillende Wirkung','Für den Eigengebrauch','yes',null,'Stoff','$18,00','2× Stoff',37),
('Apothekenprodukte','Heilsalbe','zum auftragen auf die Haut','Stärkt das Herz','Für den Eigengebrauch','yes',null,'Salbei, Agave, Kaktuspulver','$19,00','2× Kaktuspulver, 1× Agave, 1× Salbei',38)
) v(category, name, usage, effect, recommendation, natives, notes, ingredient, price, recipe, sort)
where not exists (select 1 from public.arr_medications);
-- ÄRR Portal – Version 12: Lehrbuch (Behandlungsleitfaden der Ärztekammer)
-- Kapitel + Einträge (Symptome, Behandlung, Nachsorge), Rechte „Lehrbuch ansehen“ (book_view) und „Lehrbuch bearbeiten“ (book_edit).
-- Nach rights_v11.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit'
  ]::text[]
$$;

create table if not exists public.arr_book_chapters (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  intro text check (intro is null or char_length(intro) <= 2000),
  sort int not null default 0,
  updated_at timestamptz not null default now()
);
create table if not exists public.arr_book_entries (
  id uuid primary key default gen_random_uuid(),
  chapter_id uuid not null references public.arr_book_chapters(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  symptoms text check (symptoms is null or char_length(symptoms) <= 3000),
  treatment text check (treatment is null or char_length(treatment) <= 6000),
  aftercare text check (aftercare is null or char_length(aftercare) <= 4000),
  sort int not null default 0,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.arr_profiles(id) on delete set null
);
create index if not exists arr_book_entries_chapter_idx on public.arr_book_entries(chapter_id, sort);

alter table public.arr_book_chapters enable row level security;
alter table public.arr_book_entries enable row level security;
revoke all on public.arr_book_chapters, public.arr_book_entries from anon, authenticated;
grant select on public.arr_book_chapters, public.arr_book_entries to authenticated;
drop policy if exists arr_book_chapters_read on public.arr_book_chapters;
create policy arr_book_chapters_read on public.arr_book_chapters for select to authenticated using ((select public.arr_can('book_view')));
drop policy if exists arr_book_entries_read on public.arr_book_entries;
create policy arr_book_entries_read on public.arr_book_entries for select to authenticated using ((select public.arr_can('book_view')));

create or replace function public.arr_save_book_chapter(p_id uuid, p_name text, p_intro text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v text := trim(coalesce(p_name, '')); i text := nullif(trim(coalesce(p_intro, '')), ''); cid uuid;
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  if char_length(v) = 0 or char_length(v) > 80 then raise exception 'Der Kapitelname muss 1–80 Zeichen haben.'; end if;
  if p_id is null then
    insert into public.arr_book_chapters(name, intro, sort) values (v, left(i, 2000), coalesce((select max(sort) from public.arr_book_chapters), 0) + 1) returning id into cid;
    perform public.arr_log_add('hat ein Lehrbuch-Kapitel angelegt:', null, v);
  else
    update public.arr_book_chapters set name = v, intro = left(i, 2000), updated_at = now() where id = p_id returning id into cid;
    if cid is null then raise exception 'Dieses Kapitel gibt es nicht mehr – bitte neu laden.'; end if;
    perform public.arr_log_add('hat ein Lehrbuch-Kapitel bearbeitet:', null, v);
  end if;
  return cid;
end;
$$;

create or replace function public.arr_delete_book_chapter(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  delete from public.arr_book_chapters where id = p_id returning name into v;
  if v is null then raise exception 'Dieses Kapitel gibt es nicht mehr.'; end if;
  perform public.arr_log_add('hat ein Lehrbuch-Kapitel gelöscht:', null, v);
end;
$$;

create or replace function public.arr_reorder_book_chapters(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[];
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_book_chapters;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Liste ist nicht mehr aktuell – bitte neu laden.'; end if;
  for i in 1..cardinality(p_ids) loop update public.arr_book_chapters set sort = i where id = p_ids[i]; end loop;
end;
$$;

create or replace function public.arr_save_book_entry(p_id uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v text := trim(coalesce(p ->> 'title', '')); ch uuid := nullif(p ->> 'chapter_id', '')::uuid; eid uuid;
  sy text := left(nullif(trim(coalesce(p ->> 'symptoms', '')), ''), 3000);
  tr text := left(nullif(trim(coalesce(p ->> 'treatment', '')), ''), 6000);
  af text := left(nullif(trim(coalesce(p ->> 'aftercare', '')), ''), 4000);
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  if char_length(v) = 0 or char_length(v) > 200 then raise exception 'Der Titel muss 1–200 Zeichen haben.'; end if;
  if not exists (select 1 from public.arr_book_chapters where id = ch) then raise exception 'Bitte ein Kapitel auswählen.'; end if;
  if p_id is null then
    insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort, updated_by)
    values (ch, v, sy, tr, af, coalesce((select max(sort) from public.arr_book_entries where chapter_id = ch), 0) + 1, auth.uid()) returning id into eid;
    perform public.arr_log_add('hat einen Lehrbuch-Eintrag angelegt:', null, v);
  else
    update public.arr_book_entries set
      sort = case when chapter_id = ch then sort else coalesce((select max(sort) from public.arr_book_entries where chapter_id = ch), 0) + 1 end,
      chapter_id = ch, title = v, symptoms = sy, treatment = tr, aftercare = af, updated_at = now(), updated_by = auth.uid()
    where id = p_id returning id into eid;
    if eid is null then raise exception 'Dieser Eintrag existiert nicht mehr – bitte neu laden.'; end if;
    perform public.arr_log_add('hat einen Lehrbuch-Eintrag bearbeitet:', null, v);
  end if;
  return eid;
end;
$$;

create or replace function public.arr_delete_book_entry(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  delete from public.arr_book_entries where id = p_id returning title into v;
  if v is null then raise exception 'Dieser Eintrag existiert nicht mehr.'; end if;
  perform public.arr_log_add('hat einen Lehrbuch-Eintrag gelöscht:', null, v);
end;
$$;

create or replace function public.arr_reorder_book_entries(p_chapter uuid, p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[];
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_book_entries where chapter_id = p_chapter;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Liste ist nicht mehr aktuell – bitte neu laden.'; end if;
  for i in 1..cardinality(p_ids) loop update public.arr_book_entries set sort = i where id = p_ids[i]; end loop;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_book_chapter(uuid,text,text)','arr_delete_book_chapter(uuid)','arr_reorder_book_chapters(uuid[])',
    'arr_save_book_entry(uuid,jsonb)','arr_delete_book_entry(uuid)','arr_reorder_book_entries(uuid,uuid[])'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ declare t text; begin
  foreach t in array array['arr_book_chapters','arr_book_entries'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Rollen mit allen bisherigen Rechten bekommen die neuen dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['book_view','book_edit']) x)
where cardinality(array(select x from unnest(perms) x where x not in ('book_view','book_edit'))) >= 43;

-- Inhalt aus dem Dienstblatt der Ärztekammer (Blatt „Lehrbuch“). Nur auf einer leeren Datenbank ausführen.
with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Grundsätze', null, 1) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Grundsätzliches', null, '• Lebensbedrohliche Verletzungen haben Vorrang!
• Die Behandlung beginnt IMMER mit der Versorgung der schwersten Verletzung!
• Bei JEDER Behandlung MÜSSEN Mundschutz & Handschuhe getragen werden!
•  Dies dient sowohl dem Schutz des Arztes als auch dem Schutz des Patienten!', null, 1),
  ('Nachbehandlungen', null, '• Der Patient muss über notwendige Nachbehandlungen informiert & aufgeklärt werden.

• Ein ärztlich ausgesprochenes Berufsverbot ist nicht gültig!', null, 2),
  ('Mehrere Verletzte', null, '• Wenn mehrere Verletzte gleichzeitig "hochgeholt" | behandelt werden müssen gilt:
•  Alle Patienten werden zunächst "hoch geholt" bevor mit Behandlungen begonnen wird!
• Den Patienten nach dem "hochholen" z.B. ein Stofftuch auf die Wunden halten lassen
oder einen vorübergehenden Druckverband anlegen!
•  Patienten werden dann nach Schwere der Verletzungen behandelt!', null, 3)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Patienten & Erstkontakt', null, 2) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Patient ist nicht ansprechbar', '• Der Patient ist bewusstlos & wird von einer Begleitperson in die Praxis gebracht.

Achtung:
Stadtbürger | Stadtwachen (NPC´s):
•  Körper ist kalt
➔ hat keinen Herzschlag
➔ "Beerdigen"', '1. Begleitpersonen befragen:
➔ Was ist passiert?
➔ Was wurde evtl beobachtet?
2. Vitalfunktionen überprüfen:
➔ Puls & Atmung kontrollieren
➔ Atmung wird anhand der Brustkorbbewegung oder mit einem Spiegel/Messer vor Mund | Nase gehalten & geprüft
3. Bewusstlosigkeit behandeln:
➔  Je nach Patient Adrenalin | Riechsalz einsetzen!
➔ Bei Natives ausschließlich Riechsalz!
4. Sobald der Patient ansprechbar ist, beruhigen und erklären wo er sich gerade befindet
5. Den Patienten selbst befragen! Die weitere Behandlung richtet sich nach seinen Angaben!
6. Unverträglichkeiten erfragen! Allergien fragen!
7. Schmerzmittel anbieten: Bei Bedarf ein Schmerzmittel entsprechend der Verletzungen bzw. Schmerzen (Skala 1-?) verabreichen!', '•  Sollte die Ursache der Bewusstlosigkeit des Patienten unklar sein oder kann der Patient keine Angabe dazu machen, einmal mit (/doc1) nachsehen & dementsprechend danach Behandeln.

• Erst ab Assistenzarzt möglich!', 1),
  ('Patient ist ansprechbar', '• Der Patient kommt selbstständig in die Praxis
•  Der Patient kann angaben zu Beschwerden & Schmerzen machen', '1. Unfallhergang erfragen:
➔ Was ist passiert?
➔ Woran erinnert sich der Patient?
2. Beschwerden ermitteln:
➔ Wo befinden sich die Schmerzen?
➔ Gibt es weitere Symptome oder Verletzungen?
3. Untersuchung durchführen:
➔  Zustand & Verletzungen beurteilen
4. Unverträglichkeiten erfragen! Allergien fragen!
5. Schmerzmittel anbieten: Bei Bedarf ein Schmerzmittel entsprechend der Verletzungen bzw. Schmerzen (Skala 1-?) verabreichen! Siehe Lehrbuch!', '• Dem Patienten erklären, welche Nachbehandlung notwendig ist und worauf er achten sollte.', 2),
  ('Umgang mit schwierigen Patienten', '• Der Patient verhält sich unfreundlich, gereizt oder beleidigend.
• Der Patient lehnt die Behandlung ab oder reagiert aggressiv.', '1. Ruhe bewahren:
➔ Auch bei unfreundlichem Verhalten sachlich & respektvoll bleiben!
2. Gespräch führen:
➔ Dem Patienten zuhören & versuchen, den Grund für seine Reaktion zu verstehen!
3. Situation "beruhigen":
➔ Deeskalierend wirken!
4. Bei Bedarf einen Gute-Laune-Tee anbieten.
➔ Ziel ist es, die Situation zu deeskalieren & eine sichere Behandlung zu ermöglichen!', null, 3),
  ('Umgang mit Angstpatienten', '• Der Patient wirkt ängstlich, nervös oder beinahe Ohnmächtig
• Der Patient hat Angst vor Spritzen, Medikamenten oder der Behandlung selbst.', '1. Patienten beruhigen:
➔ Ruhig sprechen & Verständnis zeigen.
2. Behandlung erklären:
➔ Die einzelnen Behandlungsschritte verständlich erklären & Fragen zulassen!
3. Ablenkung anbieten:
➔ Bei Bedarf dem Patienten eine Medizinische Zigarette oder einen Gute-Laune-Tee anbieten!
4. Auf den Patienten eingehen:
➔ Die Behandlung an seine Ängste anpassen & Sicherheit vermitteln!
• Der Patient soll sich ernst genommen fühlen & die Behandlung ruhig & vertrauensvoll erleben!', null, 4)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Wundreinigung', null, 3) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Säuberung einer Wunde', '• Wunden können durch Schmutz, Staub, Erde oder andere Rückstände verunreinigt sein.', '➔ Vor der weiteren Versorgung muss die Wunde auf Verschmutzungen geprüft werden!
➔ Ein sauberes Stofftuch mit Wasser verwenden
➔ Schmutz vorsichtig von der Wunde entfernen', null, 1),
  ('Desinfektion einer Wunde', '• Jede Wunde muss vor der weiteren Versorgung Desinfiziert werden!', 'Faustregel: Lieber einmal zu viel Desinfizieren als einmal zu wenig!
➔ Das Desinfizieren einer Wunde darf auf keinen Fall vergessen werden!!
➔ Infektionsgefahr!!!
➔ Vor der Anwendung ist der Patient zu fragen ob Alkohol oder Karbol (Pflanzliche Alternative) benutzt werden darf!
➔ Desinfektion vorsichtig auf die Wunde auftragen
➔ Bei Natives darf kein Alkohol verwendet werden! Karbol ist die Pflanzliche Alternative!
➔ Ausnahme: Sollte ein Native sagen das Alkohol in Ordnung ist, darf dieser zur Desinfektion benutzt werden!', null, 2),
  ('Spülen einer Wunde', '• Eine Wundspülung kann bei tiefen oder stark verschmutzten Wunden sowie bei Durchschüssen erforderlich sein!
• Die Notwendigkeit richtet sich nach der Art & Schwere der Verletzung!', '➔ Vor dem Spülen der Wunde, die stelle lokal mit einer Kokainspritze betäuben!
-falls Patient keine Betäubung möchte, Beißriemen anbieten-

➔ Abwarten bis die betäubung wirkt!
➔ eine Spritze (ohne Nadel) mit Desinfektionmittel (Alkohol | Karbol) aufziehen und die Wunde vorsichtig durchspülen

➔ immer saubere Stofftücher zur Hand haben
(bei Durchschüssen saubere Stofftücher unterlegen!)', null, 3)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Brüche', null, 4) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Geschlossene Brüche', '• Schmerzen an der betroffenen Stelle

• Schwellung der betroffenen Stelle

• Bewegung nur eingeschränkt möglich', '1. Bruch untersuchen:
➔ Vorsichtig abtasten & prüfen, ob der Knochen richtig sitzt oder verschoben ist.

2. Schmerzen lindern:
➔ Bei Bedarf ein geeignetes Schmerzmittel geben!
➔ Bei Natives: Weidenrindentinktur | Kokainspritze.
➔ Medizinische Zigarette + Weidenrindentinktur = komplette Betäubung

3. Knochen richten:
➔Ist der Knochen verschoben, diesen vorsichtig wieder in die richtige Position bringen.

4. Schwellung behandeln:
➔Es wird vorsichtig eine geeignete Salbe aufgetragen!
➔ Ringelblumensalbe | Aloe Vera Gel | Senf-Minz salbe!

5. Bruch stabilisieren:
➔ Die betroffene Stelle bandagieren und eine Schiene anlegen.

Aufbau der Schiene:
➔ Drei Stöcke verwenden
➔ Zwei davon seitlich und einen hinten an der betroffenen Stelle anlegen.
➔ Alles mit einer Bandage festigen, damit der Bruch möglichst ruhig bleibt!
➔ Bei Rippenbrüchen wird ein Stützkorsett angelegt!
➔ Das Korsett wird von den Ärzten angelegt!', '• Nachsorge -nach jeder Behandlung-
1. geeignetes Schmerzmittel anbieten & mitgeben!
2. Den Patienten nach 3 - 4 Tagen zur Kontrolle ins Ärztehaus kommen lassen.
• Entscheidung wie der Bruch verheilt ist
3. Den Patienten darauf hinweisen, das er bei starker Schwellung früher wiederkommen soll!

• Nachbehandlung
1. Verband & gegebenenfalls Stützkorsett entfernen.
2. Den Bruch kontrollieren.
• Bei offenen Brüchen zusätzlich die Naht prüfen & evtl Fäden ziehen.
3. Die betroffene Stelle bei Bedarf erneut bandagieren & ruhigstellen, bis der Bruch ausreichend verheilt ist.', 1),
  ('Offene Brüche', '• Starke Schmerzen an der betroffenen Stelle

• Knochen ist sichtbar oder ragt aus der Wunde heraus

• Wunde blutet', '1. Schmerzen lindern:
➔ Es wird ein geeignetes Schmerzmittel angeboten!
➔ Bei Natives: Weidenrindentinktur | Kokainspritze
➔ Medizinische Zigarette + Weidenrindentinktur = komplette Betäubung!
2. Wunde reinigen:
➔ Schmutz & Blut vorsichtig entfernen & die Wunde desinfizieren.
➔ Patient fragen ob man Alkohol, Jod oder Karbol (Pflanzliche Alternative) verwenden darf!
3. Blutung stillen:
➔ Die Blutung wird vorsichtig versorgt, ohne zusätzlichen Druck auf den herausragenden Knochen auszuüben!
4. Knochen versorgen:
➔ Knochen vorsichtig wieder in die richtige Position bringen & danach unnötige Bewegungen vermeiden!
5. Verletzung erneut untersuchen: erneut Prüfen, ob weitere Verletzungen vorhanden sind.
➔ Sollten Innere Verletzungen vorhanden sein, mit einem Seidenfaden nähen oder kauterisieren (ausbrennen)
6. Die Wunde wird erneut gereinigt & desinfiziert!
7. Die Wunde wird mit einem Stofffaden vernäht und um die Wundränder der Naht wird Salbe auftragen
➔ Aktivkohle-Salbe
8. Bruch stabilisieren: Die betroffene Stelle wird mit einer Schiene oder einem Stützkorsett ruhig gestellt!

Aufbau der Schiene:
➔ Drei Stöcke verwenden
➔ Zwei davon seitlich und einen hinten an der betroffenen Stelle anlegen.
➔ Alles mit einer Bandage festigen, damit der Bruch möglichst ruhig bleibt!
➔ Bei Rippenbrüchen wird ein Stützkorsett angelegt!
➔ Das Korsett wird von den Ärzten angelegt!', '• Nachsorge -nach jeder Behandlung-

1. geeignetes Schmerzmittel anbieten & mitgeben!

2. Den Patienten nach 3 - 4 Tagen zur Kontrolle ins Ärztehaus kommen lassen.

3. Den Patienten darauf hinweisen, die Wunde sauber zu halten und sich bei Entzündungszeichen oder anderen Auffälligkeiten früher im Ärztehaus zu melden.

Nachbehandlung:

1. Verband und gegebenenfalls Stützkorsett entfernen.

2. Den gebrochenen Knochen & die Wunde kontrollieren!
➔ Bei einer genähten Wunde auch die Naht & die Fäden prüfen!

3. Die betroffene Stelle erneut bandagieren & ruhigstellen, bis sie ausreichend verheilt ist!', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Pferdetritte', null, 5) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Tritt gegen den Kopf', '• Schmerzen im Kopfbereich

• Platzwunde
 (siehe Behandlung Platzwunde)

• Hämatome
 (siehe Hämatome)', 'Wichtig: Zuerst prüfen, ob eine Gehirnerschütterung vorliegt!

Schmerztherapie:
➔ Bei leichten, nicht sichtbaren Blutungen können ASS-Tabletten (Acetylsalicylsäuretabletten) eingesetzt werden.
➔ Bei starken, anhaltenden Schmerzen kann eine Morphintablette angeboten werden.

Kleinere Platzwunde | Muss nicht zwingend genäht werden!
➔ Wunde mit Alkohol | Karbol desinfizieren & die Blutung durch vorsichtigen Druck stillen.
➔ Wunde untersuchen und einen Schafgarbensalben-Verband mit etwas Druck verwenden.
➔ Wunde anschließend verbinden.

Größere Platzwunde | Muss genäht werden!
1. Wunde reinigen, desinfizieren und die Blutung anschließend mit Druck versuchen zu stillen.
2. Die Wunde wird bei Bedarf örtlich mit einer Kokainspritze betäubt.
➔ Sollte der Patient die betäubung ablehnen, kann alternativ ein Beißriemen angeboten werden!
3. Die Wunde wird mit einem Stofffaden vernäht.
4. Aktivkohle-Salbe vorsichtig auftragen.
5. Wunde verbinden

Normales Hämatom
1. Den Bereich säubern & anschließend mit Senf Minz-Salbe | Ringelblumen Salbe oder Aloe Vera Gel einreiben
2. Es wird nur eine Bandage angelegt wenn sich das Hämatom unter der Kleidung befindet um diese nicht schmutzig zu machen.', 'Nachsorge -nach jeder Behandlung-

1. Verband kontrollieren & bei Bedarf täglich wechseln.

2. Der Patient sollte nach 3-4 Tagen zur Kontrolle ins Ärztehaus kommen.

Nachbehandlung

1. Nach 3-4 Tagen prüfen, wie die Wunde verheilt ist, & gegebenenfalls können die Fäden gezogen werden.

2. Bei Verschlimmerung nochmals 1-2 Tage warten & erneut untersuchen.', 1),
  ('Tritt gegen den Oberkörper', '• Schmerzen im Brust oder Rückenbereich

• Schwellung oder Druckschmerz

• Eingeschränkte Beweglichkeit

• Hämatom
• siehe Hämatome

• Mögliche Brüche von Rippen, Schlüsselbein oder anderen Knochen!', '1. Atmung kontrollieren!
➔ Den Patienten auffordern, ruhig & gleichmäßig zu atmen.
➔ Auf Atemnot, starke Schmerzen oder auffällige Atemgeräusche achten!
➔ knistert oder pfeift es beim Atmen, könnte eine Rippe die Lunge durchstoßen haben!
➔ Falls der Patient hustet: Stofftuch vor den Mund halten. Sollte Blut ausgehustet werden ist ein Operativer Eingriff nötig!

2. Normales Hämatom
➔ siehe bei Abschnitt Hämatom

3. geschlossener Bruch
➔ siehe bei Abschnitt Brüche

Aufbau der Schiene:
➔ Drei Stöcke verwenden
➔ Zwei davon seitlich und einen hinten an der betroffenen Stelle anlegen.
➔ Alles mit einer Bandage festigen, damit der Bruch möglichst ruhig bleibt!
➔ Bei Rippenbrüchen wird ein Stützkorsett angelegt!
➔ Das Korsett wird von den Ärzten angelegt!', '• Bei einem Hämatom:
➔ siehe Abschnitt „Hämatom“

• Bei einem geschlossenen Bruch:
➔ siehe Abschnitt „Geschlossene Brüche“', 2),
  ('Tritt im Magenbereich | Bauchraum', '• Schmerzen im Bauchraum, besonders bei Druck

• Schwellung oder Verhärtung des Bauches
➔ dies könnte ein Hinweis auf innere Verletzungen sein.

• Hämatom oder sichtbare Verletzungen

• Mögliche innere Verletzungen, beispielsweise an Magen oder Darm

• Weitere Beschwerden wie Übelkeit, Erbrechen oder Kreislaufprobleme', '1. Zustand des Patienten prüfen!
➔ Den Patienten nach Stärkte & Ort der Schmerzen fragen.
➔ Den Bauch vorsichtig untersuchen & auf Schwellungen, Verhärtungen & Druckschmerz achten!
➔ Auf Anzeichen innerer Verletzungen achten, insbesondere bei starken oder zunehmenden Schmerzen!

2. Schmerztherapie:
➔ Bei leichten Schmerzen ohne Hinweise auf innere Verletzungen kann eine Weidenrindentinktur verabreicht werden.
➔ Bei starken Schmerzen und Verdacht auf innere Verletzungen den Patienten sorgfältig untersuchen und gegebenenfalls eine Morphintablette anbieten.
➔ Bei Natives: Brennesseltinktur als Alternative!
Patient husten lassen und Stofftuch über den Mund halten.  Falls Blut kommt, ist das ein Hinweis auf innere Verletzungen und kann zur OP führen.
Bei kleinsten Anzeichen von innernen Verletzungen, den unteren Bauchraum abtasten. Sollte dieser extrem verhärtet sein dann ist von einer inneren Blutung auszugehen.
Diese kann nur durch eine Operation gestoppt werden.
➔ Siehe Operation allg.

Normales Hämatom
1. Den Bereich mit Senf Minz-Salbe | Ringelblumen Salbe oder Aloe Vera Gel vorsichtig einreiben.
2. Eine Bandage wird nur angelegt wenn sich das Hämatom direkt unter der Kleidung befindet, um die Kleidung nicht zu verschmutzen!', '• Bei einem Hämatom:
➔ siehe Abschnitt „Hämatom“

• Sollte es zu einer Operation kommen:
➔ siehe „Operationen allgemein“', 3)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Blutergüsse | Hämatome', null, 6) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Normales Hämatom', '• Blut sammelt sich unter der Haut im Gewebe an.

• Die betroffene Stelle ist druckempfindlich & kann schmerzen.

• Sichtbare Verfärbung, beispielsweise:
➔ blau, gelb oder grün', '1. Betroffene Stelle untersuchen:
➔ Prüfen, wo sich das Hämatom befindet & wie groß es ist.
2. Salbe auftragen:
➔ Den Patienten mit einbeziehen & fragen welche Salbe er bevorzugt.
➔ Ringelblumensalbe | Aloe Vera Gel oder Senf-Minz Salbe stehen zur auswahl.
3. Bei Bedarf bandagieren:
➔ Einen Verband nur dann anlegen, wenn er notwendig ist, beispielsweise um die Kleidung vor verschmutzung zu schützen.', 'Nachsorge -nach jeder Behandlung-
1. Den Verband nach 1-2 Tagen wechseln, sofern einer angelegt wurde.
2. Nach 3 Tagen kann der Verband komplett weg gelassen werden.

Nachbehandlung:
• bei gewürgten Patienten:
• Bei Bedarf einen Tee anbieten.
• Den Tee mit dem Hinweis mitgeben, ihn morgens & abends einzunehmen.', 1),
  ('Schwarzes Hämatom', '• Blut sammelt sich unter der Haut im Gewebe an.

• Die betroffene Stelle ist druckempfindlich & kann schmerzen.

• Sichtbare dunkle Verfärbung durch geronnenes Blut
➔ Schwarze verfärbung!', '1. Betäubung vorbereiten:
➔ Die betroffene Stelle örtlich mit einer Kokainspritze betäuben.
➔ Bei Natives: Weidenrindentinktur
2. Wunde öffnen:
➔ Stelle desinfizieren und mit einem Skalpell vorsichtig öffnen.
3. Blutgerinnsel entfernen:
➔ Das geronnene Blut vorsichtig mit einem Messer entfernen oder ausdrücken.
4. Wunde reinigen:
➔ Die Wunde gründlich reinigen, ausspülen & desinfizieren! -Alkohol | Jod oder Karbol-
➔ Vor dem Desinfizieren nachfragen was dafür benutzt werden darf!
➔ ggf. Schafgarbensalbe in die Wunde geben.
5. Wunde verschließen:
➔ Die Wunde wird mit einem Stofffaden vernäht.
➔ Anschließend wird eine Aktivkohle Salbe aufgetragen.
6. Wunde verbinden:
➔ Zum Schluss wird eine Bandage angelegt!', 'Nachsorge -nach jeder Behandlung-

1. Verband täglich wechseln!

2. Den Patienten nach 3-4 Tagen zur Kontrolle & gegebenenfalls zum Fädenziehen wiederkommen lassen.

Nachbehandlung

1. Nach 3-4 Tagen kontrollieren, ob die Wunde gut verheilt ist, & gegebenenfalls die Fäden ziehen.

2. Bei verschlimmerung oder neuen Beschwerden den Patienten bitten, umgehend wieder ins Ärztehaus zu kommen.', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Kopfverletzungen', null, 7) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Gehirnerschütterung', '• Kopfschmerzen

• Übelkeit

• Lichtempfindlichkeit

• Doppelbilder

• Schwindel

• Verwirrtheit', '1. Kopf untersuchen:
➔ Den Kopf auf Verletzungen, Beulen & Platzwunden untersuchen. Sichtbare Wunden reinigen & versorgen.
2. Kontrollfragen stellen:
➔ Prüfen, ob der Patient einfache Fragen richtig beantworten kann. Falsche oder ausbleibende Antworten können auf eine Gehirnerschütterung hinweisen.
3. Arnika-Lavendel-Tinktur anwenden:
➔ Die Tinktur auf die Stirn auftragen. Bei einer Gehirnerschütterung keine Morphintablette, sondern bei Bedarf ASS geben.
4. Dem Patient ein kühles Tuch auf die Stirn legen & ihn bitten, sich ein paar minuten auszuruhen.
5. Kontrollfragen wiederholen:
➔Die Fragen nach einer gewissen Zeit erneut stellen. Kann der Patient sie weiterhin nicht richtig beantworten, erneut Arnika-Lavendel-Tinktur auftragen & den Zustand weiter beobachten.
➔Kann der Patient die Fragen beantworten ist ein Abklingen der Gehirnerschütterung erkennbar.
6. Dem Patienten beim Aufstehen & Verlassen des Ärztehauses helfen, wenn er noch unsicher auf den Beinen ist.

Beispiel Fragen:
  ➔  einfache Rechenaufgabe
  ➔  Welche Tageszeit ist es ungefähr?
  ➔   Wo befinden wir uns gerade?', 'Nachsorge -nach jeder Behandlung-

1. Den Patienten darauf hinweisen, sich bei zunehmenden Kopfschmerzen, Schwindel, Übelkeit oder anderen Beschwerden sofort wieder im Ärztehaus vorzustellen!

2. Am nächsten bzw. am übernächsten Tag eine Nachkontrolle durchführen.

Nachbehandlung

1. Die Verletzung erneut kontrollieren

2. Prüfen, ob der Patient die Kontrollfragen wieder richtig beantworten kann

3. Bei einer deutlichen Verbesserung kann die Behandlung abgeschlossen werden.

4. Bei einer Verschlechterung muss der Patient erneut untersucht werden.', 1),
  ('Platzwunde', '• Häufig an gespannten Hautpartien

• Starke Blutung möglich

• Haut ist sichtbar aufgerissen

• Wundränder können weit auseinanderstehen', 'Kleinere Platzwunde | Muss nicht zwingend genäht werden!
1. Blutung stillen:
➔ Mit einem sauberen Stofftuch vorsichtig Druck auf die Wunde ausüben
2. Wunde reinigen:
➔ Die Wunde vorsichtig mit klarem Wasser säubern & anschließend desinfizieren!
(Vorher fragen was an desinfektion benutzt werden darf!)
3. Wunde versorgen:
➔ Schafgarbensalbe auftragen, einen Verband anlegen & die Wunde verbinden.
4. Naht prüfen:
➔ Eine kleinere Platzwunde muss nicht zwingend genäht werden. Entscheidend ist, wie weit die Wundränder auseinanderstehen!

Bei tieferer Platzwunde
1. Blutung mit Druck stoppen oder abbinden!
 ➔ anschließend Wunde säubern & desinfizieren (Alkohol | Jod | Karbol)
(Vorher fragen was an desinfektion benutzt werden darf!)
2. Örtlich betäuben (Kokainspritze) (falls nicht gewünscht Beißriemen anbieten)
➔ Wunde vernähen & anschließend mit Aktivkohle-Salbe versorgen!
3. Wunde verbinden', 'Nachsorge -nach jeder Behandlung-

1. Den Patienten darauf hinweisen, sich in den nächsten Tagen körperlich zu schonen.

2. Den Verband bei Bedarf selbst wechseln oder erneut ins Ärztehaus kommen, falls man dies nicht selbst schafft oder kann.

3. Den Patienten informieren, dass er sich bei Schmerzen, Entzündungsanzeichen oder einer allgemeinen Verschlechterung erneut im Ärztehaus vorstellen soll.

4. Nach 3-4 Tagen ist eine Nachkontrolle mit evtl Fäden ziehen vorgesehen.

Nachbehandlung

1. Verbände zum wechseln & Aloe Vera Gel bzw Aktivkohle-Salbe zum selbstständigen "behandeln" mitgeben.

2. Nach 3-4 Tagen die Wunde kontrollieren & Fäden ziehen.', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Giftschlangenbisse', null, 8) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Schlangenbiss', '• Schwarz vor Augen

• Schwindelgefühle

• Pulsierende Schmerzen

• Übelkeit

• in schweren Fällen Bewusstlosigkeit', '1. Gegengift verabreichen:
➔ Dem Patienten das vorgesehene Schlangenantidot geben.
2. Bissstelle untersuchen:
➔ Die Bissstelle auf Schwellungen, Verfärbungen & weitere Auffälligkeiten untersuchen.
3. Wunde reinigen:
➔ Die Bissstelle vorsichtig säubern & desinfizieren.
➔ Bei Natives: Karbol statt Alkohol! (außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
4. Wunde versorgen:
➔ Nach der Reinigung & Desinfektion, eine Saugglocke über die Wunde stülpen & das Gift "raus ziehen".
➔ Anschließend aktivkohle-salbe auftragen & die Bissstelle mit einem Verband umwickeln.', 'Nachsorge -nach jeder Behandlung-

1. Aktivkohle-Salbe zur vorbeugung von Entzündungen mitgeben
2. Den Patient darauf hinweisen, die Wunde sauber & trocken zu halten
3. Bei zunehmenden Schmerzen, Schwellungen, Entzündungsanzeichen oder anderen Beschwerden eine sofortige Wiedervorstellung empfehlen!
4. Eine Nachkontrolle nach 3-4 Tagen vereinbaren.

Nachbehandlung:

1.Kontrollieren, ob die Bissstelle gut verheilt ist.
2. Den Verband bei Bedarf erneuern & gegebenenfalls die Wunde erneut mit Knoblauch-Ingwer Salbe einreiben.
3. Bei guter Heilung kann der Verband entfernt werden.', 1)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Schussverletzungen', null, 9) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Streifschuss', '• Blutende Wunde, meist an der Außenseite von Arm, Bein oder Ohr

• Haut & Gewebe sind durch das Geschoss verletzt worden

• Schmerzen & mögliche Schwellung der betroffenen Stelle', '1. Blutung stillen:
➔ Die Blutung durch direkten Druck oder Abbinden stoppen.
2. Wunde reinigen:
➔ Die Wunde säubern & desinfizieren.
➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!
(Außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
3. Innere Verletzungen ausschließen:
➔ Prüfen, ob das Geschoss möglicherweise innenliegendes Gewebe verletzt hat.
➔ Wenn innere Verletzungen vorhanden sind, mit Seidenfaden nähen oder Kauterisieren
➔ Bei Kauterisierung und Nähen der Wunde die Stelle vorher lokal oder vollständig betäuben!
4. Wunde versorgen:
➔ Je nach Größe & Tiefe wird die Wunde äußerlich vernäht!
5. Naht versorgen:
➔ Aktivkohle-Salbe um die Naht herum auftragen
6. Verband anlegen:
➔ Die Wunde wird mit einem sauberen Verband abgedeckt!', 'Nachsorge -nach jeder Behandlung-

1. Der Patient erhält bei Bedarf Schmerzmittel und Aktivkohle-Salbe um die Wunde für die nächsten 2 Tage selbst zu versorgen.
2. Die Wunde muss bei Selbstversorgung mit klarem Wasser gereinigt , mit Aktivkohle-Salbe vorsichtig eingerieben und neu bandagiert werden.
 (ggf. Aloe Vera Gel)
3. Die Wunde wird nach 3-4 Tagen nachkontrolliert und auf Infektionen geprüft.
➔ Sollte alles soweit gut verheilt sein, können die Fäden gezogen werden.

Nachbehandlung:
1. Den Verband vorsichtig entfernen.
2. Wunde und Naht kontrollieren.
3. Patient fragen ob er Schmerzmittel möchte ggf. kann die Stelle auch lokal betäubt werden.
4. Wenn die Wunde gut verheilt ist, werden die Fäden vorsichtig aufgeschnitten und mit einer sterilisierten Pinzette entfernt.
5. Bei Bedarf erneut Aktivkohle Salbe auftragen & einen frischen Verband anlegen.
6. Dem Patienten mitteilen, das er den Verband nach 1-2 Tagen ablegen darf.', 1),
  ('Durchschuss', '• Blutende Ein- & Austrittswunde

• Schmerzen im Bereich der Verletzung

• Mögliche innere Verletzungen durch das Geschoss', '1. Blutung stillen:
➔ Die Blutung durch direkten Druck oder Abbinden stoppen.
2. Wunde reinigen:
➔ Die ein- & austrittsstelle vorsichtig säubern & desinfizieren!
➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!
(Außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
3. Betäubung & prüfen auf innere Verletzungen:
➔ Stelle Lokal betäuben & prüfen ob innenliegendes Gewebe oder Organe verletzt wurden.
➔ Sollten innere Verletzungen vorhanden sein, Kauterisieren!
➔ Sind keine inneren Verletzungen vorhanden, die Wunden mit einem Stofffaden zunähen.
4. Salbe auftragen:
➔ Schafgarbensalbe oder Aktivkohle Salbe um die Naht herum auftragen.
5. Verband anlegen:
➔ Es wird ein sauberer Verband um die Wunden herum angelegt!

Bei inneren Verletzungen: (Kauterisieren):
1. Die  Blutung durch direkten Druck oder Abbinden stillen
2.  Stelle Lokal betäuben oder ggf. andere Betäubung anbieten
3.  Wunde(n) Säubern und mit Alkohol desinfizieren.
➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!
(Außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
4.  Kauterisierung durchführen.
➔ Mit einem heißen Draht oder Messer!
5. Schafgarbensalbe vorsichtig in die Wunde "packen"
6. Die Wunde äußerlich mit einem Stofffaden vernähen.
7. Aktivkohle-Salbe auftragen & eine Bandage anlegen!', 'Nachsorge -nach jeder Behandlung-

1. Der Patient erhält bei Bedarf Schmerzmittel und Aktivkohle-Salbe um die Wunde für die nächsten 2 Tage selbst zu versorgen.
2. Die Wunde muss bei Selbstversorgung mit klarem Wasser gereinigt , mit Aktivkohle-Salbe vorsichtig eingerieben und neu bandagiert werden.
3. Die Wunde wird nach 3-4 Tagen nachkontrolliert und auf Infektionen geprüft.
➔ Sollte alles soweit gut verheilt sein, können die Fäden gezogen werden.

Nachbehandlung:

1. Den Verband vorsichtig entfernen.
2. Wunde und Naht kontrollieren.
3. Patient fragen ob er Schmerzmittel möchte ggf. kann die Stelle auch lokal betäubt werden.
4. Wenn die Wunde gut verheilt ist, werden die Fäden vorsichtig aufgeschnitten und mit einer sterilisierten Pinzette entfernt.
5. Bei Bedarf erneut Aktivkohle Salbe auftragen & einen frischen Verband anlegen.
6. Dem Patienten mitteilen, das er den Verband nach 1-2 Tagen ablegen darf.', 2),
  ('Steckschuss', '• Stark blutende Wunde

• Keine Austrittswunde

• Die Kugel steckt noch in der Wunde', '1. Wunde reinigen:
➔ Die Wunde vorsichtig säubern & desinfizieren.
➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!
(Außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
➔ bei sehr starken Schmerzen kann eine Weidenrindentinktur, ein Gute-Laune-Tee oder eine Morphin Tbl. gegeben werden.
➔ Alternativ zur Morphin Tablette ist die Brennnesseltinktur für Natives anzubieten!
2. Die Wunde wird lokal betäubt.
3. Prüfen, ob Munitionsrückstände in der Wunde stecken und die Rückstände mit einem Wundspreizer und einer Pinzette entfernen.
➔ Sollte es nötig sein, wird das Geschoss operativ entfernt!
   (Operationen erst ab Assistenzarzt mit begleitung oder unter Anleitung auch als Student!)
4. Bei starker Blutung nach der entfernung der Munitionsrückstände, diese durch direkten Druck oder "Abbinden" versuchen zu stoppen. Gegebenenfalls Kauterisieren!
5. Noch einmal auf innere Verletzungen kontrollieren & die Wunde erneut säubern & desinfizieren!
6. Schafgarbensalbe vorsichtig in die Wunde "packen" & die Wunde anschließend mit einem Stofffaden vernähen.
7. Aktivkohle-Salbe um die Wunde herum auftragen
8. Bandage anlegen', 'Nachsorge -nach jeder Behandlung-

1. Der Patient erhält bei Bedarf Schmerzmittel und Aktivkohle-Salbe um die Wunde für die nächsten 2 Tage selbst zu versorgen.
2. Die Wunde muss bei Selbstversorgung mit klarem Wasser gereinigt , mit Aktivkohle-Salbe vorsichtig eingerieben und neu bandagiert werden.
3. Die Wunde wird nach 3-4 Tagen nachkontrolliert und auf Infektionen geprüft.
➔ Sollte alles soweit gut verheilt sein, können die Fäden gezogen werden.

Nachbehandlung:

1. Den Verband vorsichtig entfernen.
2. Wunde und Naht kontrollieren.
3. Patient fragen ob er Schmerzmittel möchte ggf. kann die Stelle auch lokal betäubt werden.
4. Wenn die Wunde gut verheilt ist, werden die Fäden vorsichtig aufgeschnitten und mit einer sterilisierten Pinzette entfernt.
5. Bei Bedarf erneut Aktivkohle Salbe auftragen & einen frischen Verband anlegen.
6. Dem Patienten mitteilen, das er den Verband nach 1-2 Tagen ablegen darf.', 3),
  ('Schrotschuss', '• Mehrere kleine Metallkugeln oder Splitter in der Haut

• Häufig befinden sich etwa 2-7 "splitter" in der Wunde

• Mehrere kleine Wunden statt einer einzelnen großen', '1. Stellen säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
2. vorher örtlich betäuben, Position aller kleinen Schrotsplittern feststellen
3. Schrotsplitter mit Pinzette und/oder Spreizer entfernen
4. Wunden erneut desinfiziernen
5. in die tiefen Wunden Schafgarben-Salbe auftragen
6. bei Bedarf vernähen und auf die Naht Aktivkohle-Salbe auftragen
7. Bandagieren', 'Nachsorge (Immer nach Behandlung):
1. Eigenständiger Verbandswechsel nach 1-2 Tagen
2. Wunden immer sauber und trocken halten
3. Bei Verschlimmerung sofort in einem ÄH vorstellen
4. Nach 3-4 Tagen nochmals zur Kontrolle kommen

Nachbehandlung:
1. Verband vorsichtig entfernen
2. Wunde kontrollieren
3. Aktivkohle-Salbe auftragen
4. Verband anlegen und Patient mitteilen, dass er den Verband nach 1-2 Tagen ablegen darf', 4),
  ('Pfeilschuss', '-Pfeil steckt sichtbar im Körper
-Pfeilspitze noch im Körper
-stark blutend
-große Entzündungsgefahr', 'Normale Pfeilverletzung
1. Patient nach Betäubung fragen
2. Blutung stillen
3. Wunde genauer betrachten und Holzstiel wenn vorhanden fixieren und abbrechen
4. örtlich betäuben und Wunde desinfizieren, Wunde spreizen mit Spreizer
5. vorsichtig Spitze herausziehen
5a. Stelle säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
6. ggf. operieren falls Innere Verletzungen vorhanden
7. nach Behandlung vorsichtig zunähen
8. Aktivkohle-Salbe auftragen
9. Verband anlegen', 'Nachsorge (Immer nach Behandlung):
1. Bei Verschlimmerungen oder erneuter Blutung sofort beim nächsten Ärztehaus vorstellen
2. Wunde Sauber und trocken halten
3. Nach 3-4 Tagen zur Nachkontrolle kommen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. Ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aktivkohle-Salbe auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 5),
  ('Giftpfeil', '-Pfeil steckt sichtbar im Körper
-Pfeilspitze noch im Körper
-stark blutend
-große Entzündungsgefahr
-Vergiftungserscheinungen
-Übelkeit
-Magenkrämpfe und Magenbeschwerden
-Blassheit
-Schwindel
- stark gerötete Haut um die Wunde herum', 'Normale Pfeilverletzung
1. Patient nach Betäubung fragen
2. Blutung stillen
3. Wunde genauer betrachten und Holzstiel wenn vorhanden fixieren und abbrechen
4. Örtlich betäuben und Wunde desinfizieren, Wunde spreizen mit Spreizer
5. Pfeilspitze vorsichtig herausziehen
5a. Stelle säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
6. ggf. operieren falls Innere Verletzungen vorhanden
7. nach Behandlung vorsichtig zunähen
8. Aktivkohle-Salbe
9. Verband anlegen
Vergiftung
1. Medizinische Kohletablette verabreichen (zieht Giftstoffe aus dem Körper)
2. Das Gift eventuell mit der Saugglocke aus der Wunde ziehen.
3. Am Ende einen Kamillentee verabreichen (magenschonend)', 'Nachsorge (Immer nach Behandlung):
1. bei Verschlimmerung oder erneuter Blutung sofort beim nächsten Ärztehaus vorstellen
2. Aktivkohle-Salbe mitgeben
3. Wunde sauber und trocken halten
4. Nach 3-4 Tagen zur Nachkontrolle kommen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4.  Aktivkohle-Salbe auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann

Vergiftung
1. Kamillentee und Fenchelsalbei Tee mitgeben, zum beruhigen des Magens
2. Nach 3-4 Tagen zur Nachkontrolle in ein ÄH und bei Verschlimmerung sofortige Wiedervorstellung

Nachbehandlung:
1. Erneut Medizin verabreichen und nochmals einen Tee mitgeben', 6),
  ('Brandpfeil', '- sichtbarer verkohlter Pfeilstiel
- Pfeilspitze noch im Körper
- Schmerzen
- Blasenbildung (ab 2ten Grad)
- Schwellung
- Hautverlust
- verschmorte Kleidung', '1. Patient mit Äther betäuben
2. Wunde genauer betrachten und verkohlten Holzstiel wenn vorhanden fixieren und abbrechen
3. örtlich betäuben und Wunde desinfizieren, Wunde spreizen mit Spreizer
4. Vorsichtig Spitze herausziehen
4a. Stelle säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
5. ggf. operieren, falls Innere Verletzungen vorhanden
6. nach Behandlung vorsichtig zunähen
7. Aktivkohle-Salbe auf die Nähte auftragen
Verbrennung:
1. Wunden sorgfältig reinigen und desinfizieren
2. verkohltes Gewebe mit sauberen Wasser und Stofftuch erst einweichen und dann Gewebe vorsichtig abtragen, Wunde vernähen
3. Medizinischen Honig großflächig auftragen, auf die Naht selbst Aktivkohle-Salbe / Natives: Aktivkohle-Salbe
4. Wunde verbinden', 'Nachsorge (Immer nach Behandlung):
1. Aktivkohle-Salbe ggf. Schmerzmittel
2. Patient darauf hinweisen, dass die Wunde sauber und trocken gehalten werden muss
3. Bei Verschlimmerung oder Entzündung sofortige Wiedervorstellung empfehlen
4. Nachkontrolle nach 3-4 Tagen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4.  Aktivkohle-Salbe mitgeben
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 7),
  ('Explosionspfeil', '-zerfetzte Areale am Körper
-Gefahr des Verblutens
-Hautverlust
-zerfetzte Kleidung
- stärkste Schmerzen', '1. Patienten mit Äther betäuben
2. örtlich betäuben und Wunden säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3. offene Wunden wenn möglich vernähen
4. Salbe (siehe Medikamentenempfehlung) grosszügig auftragen
5. Wunden Verbinden', 'Nachsorge (Immer nach Behandlung):
1. Aktivkohle-Salbe und Schmerzmittel mitgeben
2. Patient darauf hinweisen die Wunde sauber und trocken zu halten.
3. Bei Verschlimmerung oder Entzündung sofortige Wiedervorstellung empfehlen
4. Nachkontrolle nach 3-4 Tagen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. Ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aktivkohle-Salbe auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 8)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Verbrennungen', null, 10) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Verbrennungen | Verbrühungen', '-Schmerzen
- stark gerötete Haut
-Blasenbildung (ab 2ten Grad)
-Schwellung
-Hautverlust
- Verschmorte Kleidung', 'Leichte Verbrennung:
1. kühle Wasserwickel zum Kühlen verabreichen
2. Wunden sorgfältig säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3. Aloe Vera Gel oder ggf. Salbe nach Medikamentenempfehlung wählen und großzügig auftragen(nur auf geschlossene Wunden)
4. Wunden Verbinden

Stärkere Verbrennung:
1. kühle Wasserwickel zum Kühlen verabreichen
2.Wunden sorgfältig säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3.verkohltes Gewebe entfernen, Wunde vernähen örtliche Betäubung (Kokainspritze)
4.Medizinischen Honig großflächig auftragen / Native Aloe Vera Gel
5.Wunde verbinden
Brandblasen werden nicht eröffnet oder vernäht! Infektionsgefahr!', 'Nachsorge (Immer nach Behandlung):
1. Aloe Vera Gel mitgeben ggf. eine medizinische Zigarette oder Weidenrindentinktur
2. Patient darauf hinweisen die Wunde sauber und trocken zu halten.
3. Bei Verschlimmerung oder Entzündung sofortige Wiedervorstellung empfehlen
4. Nachkontrolle nach 3-4 Tagen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 1),
  ('Explosionen', '-Zerfetzte Areale am Körper
-Gefahr des Verblutens
- hohe Infektionsgefahr!
-Hautverlust
-Zerfetzte Kleidung
-Schmerzen', '1. Patient mit Äther betäuben
1a.  Wasserwickel zum Kühlen verabreichen
2. Wunden säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3. tiefe Wunden mit Schafgarbensalbe behandeln
4. vernähen und Aktivkohle-Salbe auf die Naht geben
5. Wunden Verbinden', 'Nachsorge (Immer nach Behandlung):
1. Aktivkohle-Salbe mitgeben ggf. Schmerzmittel
2. Patient darauf hinweisen die Wunde sauber und trocken zu halten.
3. Bei Verschlimmerung oder Entzündung sofortige Wiedervorstellung empfehlen
4. Nachkontrolle nach 3-4 Tagen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Verletzungen durch Tiere', null, 11) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Tierbiss', '-Schmerzen
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- zerfetzte Kleidung
- oberflächliche bis tiefe Wunden', '1. Wunde säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
2. Blutung stillen (bei starker Blutung kautarisieren und nochmals desinfizieren, Schafgabensalbe)
3. Wunde vernähen (wenn die Haut sehr zerfetzt ist kauterisieren) siehe auch allg. Operationen
4. Aktivkohle-Salbe auftragen und bandagieren', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält eine Aktivkohle-Salbe zur Pflege
3. 3-4 Tage zur Nachkontrolle mit ggf. Fädenziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 1),
  ('Kratzspuren', '-Schmerzen
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- zerfetzte Kleidung', '1. Wunde betrachten ggf. Blutung stoppen
2. säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3. Je nach Wundgrad behandeln

Wundgrad 1: oberflächliche Wunde-> Ringelblumensalbe auftragen
Wundgrad 2: tiefe Kratzwunde -> Desinfizieren, nähen, Aktivkohle-Salbe auftragen und verbinden
entzündete Wunden: Aktivkohle-Salbe auftragen', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält ein Aktivkohle-Salbe zur Pflege
3. nach 3-4 Tagen zur Nachkontrolle und ggf. zum Fädenziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Schnitt- und Stichverletzungen', null, 12) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Schnittverletzung', '-Schmerzen
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- zerfetzte Kleidung', '1. Wunde säubern und desinfizieren/spülen (Alkohol/Jod/Karbol)
2. Wunde untersuchen und ggf. nähen.
3. Aktivkohle-Salbe auftragen', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält eine Aktivkohle-Salbe zur Pflege
3. 3-4 Tage zur Nachkontrolle mit ggf. Fäden ziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 1),
  ('Stichverletzung', '-Schmerzen
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- zerfetzte Kleidung', '1. Blutung stillen (Druck oder Abbindung)
2. Wunde(n) säubern und desinfizieren/spülen (Alkohol/Jod/Karbol)
3. Auf innere Verletzungen untersuchen. Wenn ja nähen (Seidenfaden) oder kauterisieren
3.1 Bei Kauterisierung und Nähen vorher lokal oder vollständig betäuben
4. Wunde vernähen
5. Salbe auftragen
6. Bandage anlegen', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält eine Aktivkohle-Salbe zur Pflege
3. 3-4 Tage zur Nachkontrolle mit ggf. Fäden ziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. Ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 2),
  ('Schnittverletzung mit steckendem Gegenstand', '-Schmerzen
- sichtbar steckender Gegenstand
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- Zerfetzte Kleidung', '1. Messer stabilisieren, danach  Patient oder Wunde lokal betäuben
2. Wunde säubern und desinfizieren/spülen (Alkohol/Jod/Karbol)
3. Wunde wenn nötig etwas erweitern um Gegenstand ohne weitere Verletztungen herauszuziehen
4. Messer langsam rausziehen
5. auf innere Verletzungen untersuchen.  Wenn ja nähen (Seidenfaden) oder kauterisieren
6. Wunde vernähen
7. Salbe auftragen (siehe Medikamentenempfehlung) und Bandage anlegen', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält ein Aktivkohle-Salbe zur Pflege
3. 3-4 Tage zur Nachkontrolle mit ggf. Fäden ziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. Ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 3)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Sonstige Krankheitsbilder', null, 13) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Erkrankungen des Magen-Darm-Traktes
z.B. Alkohol- oder Lebensmittelvergiftung (nach Verzehr von Fliegenpilzen, zu viel Alkohol)', '- Durchfall
- Übelkeit
- Erbrechen
- Schwindel', '- Patient bei Vergiftung erst Medizin verabreichen und zum Erbrechen bringen (Eimer bereit halten)
- Bei Durchfall und Erbrechen medizinische Kohletablette verabreichen und Tee anbieten', 'Nachsorge: (Immer nach der Behandlung):
1. Aktivkohle-Tabletten und/oder Medizin mitgeben
2. Tee mitgeben
3. Auf ausreichende Trinkmenge hinweisen

Nachbehandlung:
- Wiedervorstellung nur notwendig, wenn die Symptome nicht besser werden. Nochmals wie gehabt vorgehen', 1),
  ('Nasenbluten und ggf. Nasenbruch', '- stark blutende Nase
- Schmerzen
- Nase sichtbar verschoben
- bei zu großem Blutverlust Schwindel', '- Blutung stillen (2 saubere Stoffstreifen vorsichtig in die Nase stopfen
- etwas Kaltes in den Nacken legen
- Schmerzmittel anbieten (Kein ASS! und kein med. Schnupftabak!)
- warten bis Blutung aufhört

- bei Bruch:
- siehe oben
- Pat. Beißriemen anbieten, tief einatmen lassen. Auf 3 ausatmen lassen und in diesem Moment Nase wieder richten (Pat. könnte kurz schwindelig werden)
- Aloe-Vera-Gel auf den Nasenrücken auftragen', 'Nachsorge:
- Schmerzmittel und Stofftücher mitgeben
- Aloe-Vera-Gel mitgeben
- Pat. darauf hinweisen, dass er die nächsten 3-4 Tage langsam machen soll.
- Wiedervorstellung nur nötig, wenn Blutung erneut auftritt. Dann wie gehabt vorgehen.', 2),
  ('Verletzungen durch Elektrizität | Blitzeinschläge', '- Verbrennung der Ein- und     Austrittswunde
- Verwirrtheit/Schwindel/Aufregung
- unregelmäßiger/erhöhter Puls
-  starke (Kopf)Schmerzen
- Taubheitsgefühl der Gliedmaßen
- Ohnmacht', '- Erfragen der Symptome und Allergien
- Schmerzmittel verabreichen
- nach der Ein- und Austrittswunde suchen
- Wunde säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
- medizinischen Honig auftragen
- Puls fühlen und Herz abhören (wenn unregelm. muss der Patient die nächsten Tage ruhen
- Patienten beruhigen. Falls verwirrt Arnika-Lavendel-Tinktur auftragen', '- die Wunden sauber und trocken halten (med. Honig und Verband mitgeben)
- der Patient soll sich die nächsten 3-4 Tage körperlich schonen
- auf ausreichende Flüssigkeitsaufnahme achten
- sofortige Wiedervorstellung in einem der ÄH bei Verschlechterung oder bei erneutem Auftreten der Symptome', 3),
  ('Verschlucken von Fremdkörpern', '- Patient hat starke Atemnot (japst)
- starker Husten und Würgereiz
- Patient läuft ggf. blau an
- kann kaum sprechen
- Halsschmerzen/Schluckbeschwerden', '- Patient soll sich nach vorne beugen
- Eimer nehmen falls der Pat. erbrechen muss
- Arzt soll dem Pat. zwischen die Schulterblätter klopfen bist Fremdkörper rauskommt
- anschließend Pat. einen warmen Tee anbieten, Hustensaft oder ein Bonbon
- Pat. unter Beobachtung stellen, bis es ihm sichtlich wieder gut geht', '- Tee mitgeben
- auf ausreichende Flüssigkeitszufuhr achten', 4),
  ('Ausgerenkte Gelenke', '- sichtbare Fehlstellung des Gelenks
- starke Schmerzen  und Bewegungsunfähigkeit
- kaum Gefühl bzw. Kribbeln der betroffenen Gliedmaße', '- Patient sichten: ist der eine Arm länger als der andere? Dann ist die Schulter ausgerenkt
- Erfragen der Symptome und Allergien und dementsprechend  Schmerzmittel verabreichen
- betroffenes Gelenk vorsichtig abtasten. Erfühlen, ob Gelenk noch in der Gelenkpfanne sitzt. (in diesem Fall nein)
- Beißriemen oder Kokainspritze anbieten
- Mit gezieltem Zug und Druck das Gelenk wieder in richtige Position bringen. (z.B. Pat. einatmenlassen, bei 3 ausatmen lassen und in dem Moment Gelenk einrenken
- wenn Gelenk wieder auf richtiger Position mit Salbe einreiben und ruhig stellen. (Schulterschlaufe, Bandage oder Tuch zum fixieren)', 'Nachsorge: (immer nach Behandlung)
- Pat. Salbe (siehe Medi-Empf) mitgeben
- körperliche Schonung für die nächsten 3-4 Tage
- Tragen der Bandage/Armschlinge usw. empfohlen
- sofortige Wiedervorstellung in einem der ÄH falls wieder Schmerzen auftreten oder das Gelenk erneut aus der Pfanne springt
Nachbehandlung:
- soll nach 3-4 Tagen zur Kontrolle kommen, ob Gelenk wieder richtig sitzt. Bandage/Schiene usw. kann abgenommen werden.', 5),
  ('Wasser in Lunge', '-Husten
-Lunge hört sich beim Abhören belegt an
- Patient bekommt schlecht Luft/Atemnot', '1. Lunge von vorne und von hinten abhören. Mehrfach ein- und ausatmen lassen.
2.Patienten vorsichtig zwischen die Schulterblätter klopfen
2. Seitenlage
3. Wasser aushusten lassen (Medizin verabreichen bis der Patient sich erbricht)', 'Nachsorge (Immer nach Behandlung):
1. Lunge erneut abhören, ob das Wasser komplett ausgehustet wurde
2. Patient darauf hinweisen, dass er sich nochmal im ÄH vorstellen soll, wenn er erneut Atemnot oder Husten hat.
3. ggf. Hustensaft mitgeben zur Verbesserung des Hustens

Nachbehandlung:
1. Sollte Patient wieder kommen nochmals kontrollieren und erneut Hustensaft mitgeben für Morgens und Abends', 6),
  ('Schwindel, Magen- und Herz-Kreislauf-Beschwerden', '-Übelkeit
-Magenkrämpfe und Magenbeschwerden
-Blassheit
-Schwindel', '1. Patient fragen was er gemacht hat
2. Genau erklären lassen was für Probleme er genau hat
3. Patient Medizin verabreichen und Eimer holen, da er sich übergeben könnte
4. Am Schluss der Behandlung einen Tee geben', 'Nachsorge (Immer nach Behandlung):
1. Kamillentee, Minztee oder Fenchelsalbei Tee mitgeben
2. Bitten nach 3-4 Tagen zur Nachkontrolle zu kommen und bei Verschlimmerung sofort im ÄH vorstellen. Patient darauf hinweisen, dass er ausreichend Flüssigkeit und Nahrung zu sich nehmen soll
Nachbehandlung:
1. Kontrolle ob alles wieder in Ordnung ist, Patienten dann entlassen', 7),
  ('Vergiftungen', '-Vergiftungserscheinungen
-Übelkeit
-Magenkrämpfe/Schmerzen
-Blassheit
-Schwindel', '1. Patient fragen was er getrunken oder gegessen hat
2. Patient unter Beobachtung halten
3. Patient Medizin verabreichen damit er sich übergibt
4. Am Ende einen Kamillentee verabreichen', 'Nachsorge (Immer nach Behandlung):
1. Kamillentee und Fenchelsalbei Tee mitgeben, zum beruhigen des Magens
2. Bitten nach 3-4 Tagen zur Nachkontrolle zu kommen und bei Verschlimmerung sich sofort vorzustellen wieder

Nachbehandlung:
1. Erneut Medizin verabreichen und nochmals einen Tee mitgeben', 8),
  ('Augenverletzungen', '- Schmerzen im Auge
- Sehverlust
- gerötete Augen
- entzündete/eitrige Augen', '1. Patient nach Symptomen fragen
2. Auge genauer betrachten
3. Sehtest durchführen
4. Fremdkörper, Splitter oder ähnliches entfernen
5. Auge mit verdünntem Kamillentee ausspülen. (auf keinen Fall mit Alkohol -> Erblindungsgefahr!!)
6. Patient muss bei der Behandlung liegen, das erkrankte Auge unten, damit beim Ausspülen das gesunde Auge nicht auch noch verletzt wird.
7. Auge verbinden. (Pat soll sich z.B. beim Schneider eine  Augenklappe holen, damit der Verband besser hält)', 'Nachsorge (Immer nach Behandlungen):
1. Kamillentee mitgeben zum spülen
2. 3-4 Tagen zur Nachkontrolle in eine Praxis bitten
3. bei Verschlimmerung sofortigen Besuch in einer Praxis

Nachbehandlung:
1. Auge anschauen, ggf. erneut ausspülen', 9),
  ('Dehydrierung', '- Schwindel
- Kopfschmerzen
- Bewusstlosigkeit
- Benommenheit
- Verwirrtheit
- trockener Mund', '1. Patienten befragen, welcher Tag etc.
2. bei leichten Kopfschmerzen ASS verabreichen
3. Patienten genügend zu Trinken geben, leicht zuführen (Kamillen Tee)', 'Nachsorge (Immer nach Behandlungen):
1. Kamillentee mitgeben
2. Patienten an ausreichend Flüssigkeitsaufnahme erinnern

Nachbehandlung:
ggf. bei Verschlechterung noch mal Vorstellen', 10),
  ('Entzündungen', '-juckend
- stark gerötete Wundränder
-heiße/überwärmte Wunde
- aus der Wunde tritt gelber Eiter aus
-pochende Schmerzen
-ggf. Fieber', '1. sichten und entscheiden, ob man noch mal eröffnen muss (evtl. Abszessbildung)
2. Nähte vorsichtig ziehend und Wunde mit einem sauberen Skalpell eröffnen
3. Wundflüssigkeit rauslaufen lassen (Eiter, Blut usw.)
4. Wunde säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
5. Nach dem die Wunde ausgeräumt und gesäubert wurde wenn nötig erneut vernähen.
6. Um Wundränder und Wunde die Knoblauch Ingwer Salbe schmieren und neu verbinden
7. nach 3-4 Tagen muss der Patient nochmals zur Nachkontrolle in eines der ÄH.', 'Nachsorge (Immer nach Behandlung):
1. Aktivkohle-Salbe mitgeben
2. Bei Verschlimmerung sofort melden
3. Wunde sauber und trocken halten
4. Nach 3-4 Tagen zur Nachkontrolle und ggf. Fadenzug in ein ÄH kommen

Nachbehandlung:
1. Wunde betrachten und Kontrollieren ggf. Fäden ziehen
2. Bei Verschlimmerung nochmals Knoblauch Ingwer Salbe auftragen
3. Bei Verbesserung Aloe Vera Gel oder Senf Minz Salbe auftragen
4. Bandagieren
5. Nach 3 Tagen darf er Verband abnehmen', 11)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Musterung', null, 14) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Musterung für die Army', 'Musterung für die Army', 'Vorlage für Ärzte Dokument :
Musterung
von (Name) / TG xxx
am xx.xx.1899 (Datum) durch xxx (Arzt)

- hiermit bestätigen wir die erfolgreiche Musterung von Mr./Ms. (Name)
- hiermit bestätigen wir die nicht bestandene Musterung von (Anwärter Name)

Sehtest:
Körperliche Eignung:
Hörtest:
Auffälligkeiten/Einschränkungen:

Empfehlung:
Unterschrift des ausführenden Arztes', 'Hat er Vorerkrankungen?
Hat er eine Suchterkrankungen? ( Drogen, Alkohol, Tabak)
Körpercheck: (Gewicht - Körpergröße - Prüfung, ob alle Glieder vorhanden sind)
Alte Verletzungen (an Wand stellen und nach Deformierungen schauen - Mund-check )
Lunge & Herz abhören (Puls vor dem körperlichen Test messen)
Leistenbruch-Check (Leistengriff - prüfen, ob man einen Leistenbruch spürt)
Körperlicher Test: (5 Runden joggen - Puls messen -  5 Runden rennen - Puls messen!)
Sehtest: (jeweilige Umgebung nutzen und z.B. erfragen, ob Rekrut lesen kann, was auf einem Schild steht)
Hörtest: (Prüfer flüstert - Anwärter muss nachsprechen)
Flüstern und der Anwärter muss mit geschlossenen Augen die Richtung sagen)', 1)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Operationen', 'Operationen sind erst ab Assistenzarzt und nach Freigabe des Ausbilders gestattet!
Studenten dürfen nur unter Anleitung des Ausbilders Operieren!', 15) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Betäubung', '- Wirkt Schläfrig
- betäubt die Wunden
- Zur Operation oder Lokal Betäubung
- Wahlweise geben', '1. Kokainspritze (für örtliche Betäubung, Nativ geeignet)
2. Morphintablette (Nicht für Natives geeignet, lindert starke Schmerzen)
3. Weidenrindentinktur, wirkt schmerzlindernd, die Wirkung hält aber an
4. Medizinische Zigarette/Gute-Laune-Tee (bsp. wenn Patient vor Nadeln Angst hat)
5. Aether (betäubt, verwenden bei sehr starken Schmerzen, Patienten zum einschlafen bringen)
Patient aufwecken, Dosierung herabsetzten, bei Natives: Weidenrindentinktur/ Kokainspritze.
(Medizinische Zigarette/Gute-Laune-Tee + Weidenrindentinktur komplette Betäubung)
6. Acetylsalicylsäuretabletten ASS ( Kopfschmerzen etc.)', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel nur bei bedarf rausgeben

Nachbehandlung:
2. Schmerzmittel nur bei bedarf rausgeben', 1),
  ('Operation allg.', '- bei Inneren Verletzungen
- verletzten Adern
- verletzten Organe
- Zum Entfernen von Munition/Fremdkörpern', '1.Maske aufziehen/Hygiene aufgrund offener Wunde
2.Wunde Lokal betäuben oder Patienten nach entsprechender Betäubung fragen
3.Blutung stoppen, anschließend  säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
4.Betroffene Stelle genau anschauen
5.Bei Bedarf spreizen
6.Bei Schuss mit desinfizierter Pinzette die Kugel herausziehen
7.Wunde erneut desinfizieren um Munitionsrückständ endgültig zu entfernen
8.Ggf. Wunde Kauterisieren (ausbrennen) mit heißen Draht, Heißen Messer oder Löffel, je nach Größe der Wunde oder wenn Adern getroffen wurden
9.Erneut alles ausspülen und desinfizieren (Alkohol, Nativs Karbol)
10.Bei Inneren Verletzungen die genäht werden müssen Bsp. an Organen einen Seidenfaden zum nähen verwenden
11.Erneut alles desinfizieren
12.Am Ende mit Stofffaden die Wunde außen zunähen', 'Nachsorge (Immer nach Behandlung):
1. Bei Verschlimmerung sofort melden
2. Wunde Sauber und trocken halten
3. Nach 3-4 Tagen zur Kontrolle kommen aufgrund Fäden

Nachbehandlung:
1. Wunde betrachten und Kontrollieren ggf. Fäden ziehen
2. Bei Verschlimmerung nochmals Knoblauch Ingwer Salbe auftragen
3. Bei Verbesserung Ringelblumensalbe oder Senf Minz Salbe auftragen
4. Bandagieren
5. Nach 3 Tagen darf er Verband abnehmen', 2)
) v(title, symptoms, treatment, aftercare, sort);

insert into public.arr_book_chapters(name, intro, sort) values ('Rangordnung', 'Sofern Themen in einer Praxis aufkommen, diese wie folgt angehen:
1. Student oder Assistenzarzt hat ein Problem, so meldet er dieses einem Rang höheren Angestellten, oder seinen Oberarzt
2. Sofern dieses Problem nicht von dem jeweiligen höheren Angestellten, oder Oberarzt gelöst werden kann, so geht er auf einen der Fach-Oberärzte zu.
3. Kann der Fach-Oberarzt dieses Problem nicht lösen, so geht er auf die Direktion zu.', 16);

update public.arr_book_entries set symptoms = null, treatment = 'Ablauf der Musterung:' || chr(10) || aftercare || chr(10) || chr(10) || treatment, aftercare = null where title = 'Musterung für die Army' and aftercare is not null;
-- ÄRR Portal – Version 13: Zuständigkeiten auf der Übersicht
-- Rechte „Zuständigkeiten ansehen“ (resp_view) und „Zuständigkeiten bearbeiten“ (resp_edit).
-- Nach rights_v12.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit'
  ]::text[]
$$;

create table if not exists public.arr_responsibilities (
  id uuid primary key default gen_random_uuid(),
  grp text not null check (char_length(grp) between 1 and 60),
  title text not null check (char_length(title) between 1 and 80),
  people text check (people is null or char_length(people) <= 600),
  sort int not null default 0,
  updated_at timestamptz not null default now()
);
alter table public.arr_responsibilities enable row level security;
revoke all on public.arr_responsibilities from anon, authenticated;
grant select on public.arr_responsibilities to authenticated;
drop policy if exists arr_responsibilities_read on public.arr_responsibilities;
create policy arr_responsibilities_read on public.arr_responsibilities for select to authenticated using ((select public.arr_can('resp_view')));

create or replace function public.arr_save_resp(p_id uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare g text := trim(coalesce(p ->> 'grp', '')); t text := trim(coalesce(p ->> 'title', ''));
  pe text := left(nullif(trim(coalesce(p ->> 'people', '')), ''), 600); rid uuid;
begin
  if not public.arr_can('resp_edit') then raise exception 'Dir fehlt das Recht „Zuständigkeiten bearbeiten“.'; end if;
  if char_length(g) = 0 or char_length(g) > 60 then raise exception 'Bitte einen Bereich angeben (max. 60 Zeichen).'; end if;
  if char_length(t) = 0 or char_length(t) > 80 then raise exception 'Bitte eine Bezeichnung angeben (max. 80 Zeichen).'; end if;
  if p_id is null then
    insert into public.arr_responsibilities(grp, title, people, sort) values (g, t, pe, coalesce((select max(sort) from public.arr_responsibilities), 0) + 1) returning id into rid;
  else
    update public.arr_responsibilities set grp = g, title = t, people = pe, updated_at = now() where id = p_id returning id into rid;
    if rid is null then raise exception 'Dieser Eintrag existiert nicht mehr – bitte neu laden.'; end if;
  end if;
  perform public.arr_log_add('hat die Zuständigkeiten geändert:', null, g || ' – ' || t);
  return rid;
end;
$$;

create or replace function public.arr_delete_resp(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  if not public.arr_can('resp_edit') then raise exception 'Dir fehlt das Recht „Zuständigkeiten bearbeiten“.'; end if;
  delete from public.arr_responsibilities where id = p_id returning grp || ' – ' || title into v;
  if v is null then raise exception 'Dieser Eintrag existiert nicht mehr.'; end if;
  perform public.arr_log_add('hat eine Zuständigkeit gelöscht:', null, v);
end;
$$;

create or replace function public.arr_reorder_resp(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[];
begin
  if not public.arr_can('resp_edit') then raise exception 'Dir fehlt das Recht „Zuständigkeiten bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_responsibilities;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Liste ist nicht mehr aktuell – bitte neu laden.'; end if;
  for i in 1..cardinality(p_ids) loop update public.arr_responsibilities set sort = i where id = p_ids[i]; end loop;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_resp(uuid,jsonb)','arr_delete_resp(uuid)','arr_reorder_resp(uuid[])'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_responsibilities') then
    alter publication supabase_realtime add table public.arr_responsibilities;
  end if;
end $$;

-- Inhalt aus dem Dienstblatt (Blatt „Mitarbeiterliste aktuell“) – nur wenn noch leer
insert into public.arr_responsibilities(grp, title, people, sort)
select * from (values
  ('Direktion', 'Direktorin', 'Rosie Bolt', 1),
  ('Direktion', 'Stellvertretende Direktorin', 'Kate Brown', 2),
  ('Fachbereiche', 'Pharmazie', 'Rosie Bolt
Jax Carter
Jonny Motz', 3),
  ('Fachbereiche', 'Ausbildung', 'Runa Carter', 4),
  ('Fachbereiche', 'Veterinärmedizin', 'Maria Cruz', 5),
  ('Praxisleitung', 'Saint Denis', 'Percival Harrington – Oberarzt', 6),
  ('Praxisleitung', 'Rhodes', 'Johnathan Starrk – Oberarzt
Jonny Motz – Fachoberarzt', 7),
  ('Praxisleitung', 'Valentine', 'Rosie Bolt – Direktion', 8),
  ('Praxisleitung', 'Blackwater', 'Karl Wilson – Oberarzt', 9),
  ('Praxisleitung', 'Armadillo', 'Jax Carter – Fachoberarzt
Runa Carter – Fachoberärztin
Evelyn Clark – Oberarzt', 10),
  ('Praxisleitung', 'Strawberry', 'Maria Cruz – Fachoberärztin', 11)
) v(grp, title, people, sort)
where not exists (select 1 from public.arr_responsibilities);

-- Rollen mit allen bisherigen Rechten bekommen die neuen dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['resp_view','resp_edit']) x)
where cardinality(array(select x from unnest(perms) x where x not in ('resp_view','resp_edit'))) >= 45;
-- ÄRR Portal – Version 14: TG-Nummer (Telegramm) im Profil
-- Nach rights_v13.sql ausführen. Kann mehrfach ausgeführt werden.
alter table public.arr_profiles add column if not exists tg text;
alter table public.arr_profiles drop constraint if exists arr_profiles_tg_check;
alter table public.arr_profiles add constraint arr_profiles_tg_check check (tg is null or tg ~ '^[0-9]{1,8}$');
grant update (tg) on public.arr_profiles to authenticated;

-- Eigene TG-Nummer (Recht „Eigenes Profil bearbeiten“) oder die eines rangniedrigeren Benutzers (Recht „Benutzerdaten bearbeiten“)
create or replace function public.arr_set_tg(p_user uuid, p_tg text)
returns void language plpgsql security definer set search_path = '' as $$
declare v text := nullif(regexp_replace(coalesce(p_tg, ''), '\s', '', 'g'), '');
begin
  if v is not null and v !~ '^[0-9]{1,8}$' then raise exception 'Die TG-Nummer darf nur aus 1 bis 8 Ziffern bestehen.'; end if;
  if p_user = auth.uid() then
    if not public.arr_can('profile_edit') then raise exception 'Dir fehlt das Recht „Eigenes Profil bearbeiten“.'; end if;
  else
    if not public.arr_can('users_edit') then raise exception 'Dir fehlt das Recht „Benutzerdaten bearbeiten“.'; end if;
    if not public.arr_outranks(p_user) then raise exception 'Du kannst nur Benutzer unter deinem eigenen Rang bearbeiten.'; end if;
  end if;
  update public.arr_profiles set tg = v where id = p_user;
  if not found then raise exception 'Benutzer wurde nicht gefunden.'; end if;
end;
$$;
revoke all on function public.arr_set_tg(uuid, text) from public, anon, authenticated;
grant execute on function public.arr_set_tg(uuid, text) to authenticated;

-- ===== v15: Adressbuch, Pharmazie, Ausrüstung, Bewerbungen, Kündigungen, Abwesenheit, Fachbereiche =====
-- ÄRR Portal – Version 15: Abwesenheiten & Fachbereiche, Adressbuch, Bewerbungen, Kündigungen, Pharmazie, Ausrüstung
-- Nach rights_v14.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_edit','contacts_view','contacts_edit','applicants_view','applicants_edit',
    'resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit'
  ]::text[]
$$;

-- ───────── Abwesenheit & Fachbereiche ─────────
alter table public.arr_profiles add column if not exists absent_until date;
alter table public.arr_profiles add column if not exists absent_reason text check (absent_reason is null or char_length(absent_reason) <= 200);
alter table public.arr_profiles add column if not exists qual_vet boolean not null default false;
alter table public.arr_profiles add column if not exists qual_aus boolean not null default false;
alter table public.arr_profiles add column if not exists qual_pha boolean not null default false;
alter table public.arr_profiles add column if not exists oath boolean not null default false;

create or replace function public.arr_set_absence(p_user uuid, p_until date, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user = auth.uid() then
    if not public.arr_can('profile_edit') then raise exception 'Dir fehlt das Recht „Eigenes Profil bearbeiten“.'; end if;
  else
    if not public.arr_can('absence_others') then raise exception 'Dir fehlt das Recht „Abwesenheiten anderer setzen“.'; end if;
    if not public.arr_outranks(p_user) then raise exception 'Du kannst nur Benutzer unter deinem eigenen Rang bearbeiten.'; end if;
  end if;
  if p_until is not null and p_until > current_date + 365 then raise exception 'Bitte ein Datum innerhalb eines Jahres wählen.'; end if;
  update public.arr_profiles set absent_until = p_until,
    absent_reason = case when p_until is null then null else left(nullif(trim(coalesce(p_reason, '')), ''), 200) end
  where id = p_user;
  if not found then raise exception 'Benutzer wurde nicht gefunden.'; end if;
end;
$$;

create or replace function public.arr_set_quals(p_user uuid, p_vet boolean, p_aus boolean, p_pha boolean, p_oath boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('quals_edit') then raise exception 'Dir fehlt das Recht „Fachbereiche & Eid vergeben“.'; end if;
  if p_user <> auth.uid() and not public.arr_outranks(p_user) then raise exception 'Du kannst nur Benutzer unter deinem eigenen Rang bearbeiten.'; end if;
  update public.arr_profiles set qual_vet = coalesce(p_vet, false), qual_aus = coalesce(p_aus, false), qual_pha = coalesce(p_pha, false), oath = coalesce(p_oath, false)
  where id = p_user;
  if not found then raise exception 'Benutzer wurde nicht gefunden.'; end if;
  perform public.arr_log_add('hat Fachbereiche/Eid geändert für', p_user,
    concat_ws(', ', case when p_vet then 'Vet.' end, case when p_aus then 'Aus.' end, case when p_pha then 'Pha.' end, case when p_oath then 'Eid' end));
end;
$$;

-- ───────── Allgemeine Datensätze (Adressbuch, Bewerbungen, Kündigungen, Pharmazie, Ausrüstung) ─────────
create table if not exists public.arr_records (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon')),
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 8000),
  sort int not null default 0,
  created_at timestamptz not null default now(),
  created_by uuid references public.arr_profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.arr_profiles(id) on delete set null
);
create index if not exists arr_records_kind_idx on public.arr_records(kind, sort);

create or replace function public.arr_record_can(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when p_kind in ('contact','partner') then public.arr_can(case when p_write then 'contacts_edit' else 'contacts_view' end)
    when p_kind = 'applicant' then public.arr_can(case when p_write then 'applicants_edit' else 'applicants_view' end)
    when p_kind = 'resignation' then public.arr_can('resign_manage')
    when p_kind = 'pharma_cash' then public.arr_can('pharma_cash') and (not p_write or public.arr_can('pharma_edit'))
    when p_kind in ('pharma_stock','pharma_sale','pharma_collect') then public.arr_can(case when p_write then 'pharma_edit' else 'pharma_view' end)
    when p_kind in ('horse','carriage','weapon') then public.arr_can(case when p_write then 'equip_edit' else 'equip_view' end)
    else false end
$$;

alter table public.arr_records enable row level security;
revoke all on public.arr_records from anon, authenticated;
grant select on public.arr_records to authenticated;
drop policy if exists arr_records_read on public.arr_records;
create policy arr_records_read on public.arr_records for select to authenticated using (public.arr_record_can(kind, false));

create or replace function public.arr_save_record(p_kind text, p_id uuid, p_data jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare rid uuid; d jsonb;
begin
  if not public.arr_record_can(p_kind, true) then raise exception 'Dazu fehlt dir das Recht.'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'Ungültige Daten.'; end if;
  -- leere Felder entfernen
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into d from jsonb_each(p_data)
  where value <> 'null'::jsonb and value <> '""'::jsonb;
  if pg_column_size(d) >= 8000 then raise exception 'Der Eintrag ist zu lang.'; end if;
  if p_id is null then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values (p_kind, d, coalesce((select max(sort) from public.arr_records where kind = p_kind), 0) + 1, auth.uid(), auth.uid()) returning id into rid;
  else
    update public.arr_records set data = d, updated_at = now(), updated_by = auth.uid() where id = p_id and kind = p_kind returning id into rid;
    if rid is null then raise exception 'Dieser Eintrag existiert nicht mehr – bitte neu laden.'; end if;
  end if;
  return rid;
end;
$$;

create or replace function public.arr_delete_record(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  select kind into k from public.arr_records where id = p_id;
  if k is null then raise exception 'Dieser Eintrag existiert nicht mehr.'; end if;
  if not public.arr_record_can(k, true) then raise exception 'Dazu fehlt dir das Recht.'; end if;
  delete from public.arr_records where id = p_id;
end;
$$;

create or replace function public.arr_reorder_records(p_kind text, p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[];
begin
  if not public.arr_record_can(p_kind, true) then raise exception 'Dazu fehlt dir das Recht.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_records where kind = p_kind;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Liste ist nicht mehr aktuell – bitte neu laden.'; end if;
  for i in 1..cardinality(p_ids) loop update public.arr_records set sort = i where id = p_ids[i]; end loop;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_set_absence(uuid,date,text)','arr_set_quals(uuid,boolean,boolean,boolean,boolean)',
    'arr_save_record(text,uuid,jsonb)','arr_delete_record(uuid)','arr_reorder_records(text,uuid[])','arr_record_can(text,boolean)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_records') then
    alter publication supabase_realtime add table public.arr_records;
  end if;
end $$;

-- Rollen mit allen bisherigen Rechten bekommen die neuen dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['absence_others','quals_edit','contacts_view','contacts_edit','applicants_view','applicants_edit','resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit']) x)
where cardinality(array(select x from unnest(perms) x where x not in ('absence_others','quals_edit','contacts_view','contacts_edit','applicants_view','applicants_edit','resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit'))) >= 47;

-- Aus dem Dienstblatt: Eid von Ducky Woodman
update public.arr_profiles set oath = true where username = 'ducky.woodman';

-- Startdaten aus dem Dienstblatt (nur wenn noch leer)
insert into public.arr_records(kind,data,sort) select * from (values
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "General", "name": "Benjamin Hopkins", "tg": "4890", "prio": true}'::jsonb,1),
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "Lieutenant General", "name": "Skinny Mc Coy", "tg": "4537", "prio": true}'::jsonb,2),
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "Lieutenant General", "name": "Hermann McClane", "tg": "8943", "prio": true}'::jsonb,3),
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "Lieutenant General", "name": "Jongo Mahoan", "tg": "12915", "prio": true}'::jsonb,4),
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "Major General", "name": "Frank Hunt", "tg": "7432", "prio": true}'::jsonb,5),
('contact','{"group": "Army of the United States", "sub": "Fort Wallace", "rank": "Colonel", "name": "Josie Roberts", "tg": "13038", "prio": true}'::jsonb,6),
('contact','{"group": "Army of the United States", "sub": "Fort Wallace", "rank": "Lieutenant Colonel", "name": "Maverick Smith", "tg": "5313", "prio": true}'::jsonb,7),
('contact','{"group": "Army of the United States", "sub": "Fort Wallace", "rank": "Major", "name": "Jolene Monroe", "tg": "18703", "prio": true}'::jsonb,8),
('contact','{"group": "Army of the United States", "sub": "Fort Wallace", "rank": "1st Lieutenant", "name": "Danny Wolf", "tg": "29699", "prio": true}'::jsonb,9),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Colonel", "name": "Phil Tinamou", "tg": "603", "prio": true}'::jsonb,10),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Lieutenant Colonel", "name": "Johnathan McManus", "tg": "14743", "prio": true}'::jsonb,11),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Lieutenant Colonel", "name": "Shawn Kenway", "tg": "26076", "prio": true}'::jsonb,12),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Major", "name": "Nic West", "tg": "9926", "prio": true}'::jsonb,13),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Captain", "name": "Erik Clinton", "tg": "8951", "prio": true}'::jsonb,14),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "Colonel", "name": "Walter Bishop", "tg": "2853", "prio": true}'::jsonb,15),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "Lieutenant Colonel", "name": "Michael Steel", "tg": "18298", "prio": true}'::jsonb,16),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "Captain", "name": "Dusty Finster", "tg": "21574", "prio": true}'::jsonb,17),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "Captain", "name": "Bob Brown", "tg": "22044"}'::jsonb,18),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "1st Lieutenant", "name": "Volker Rosenbaum", "tg": "18117"}'::jsonb,19),
('contact','{"group": "Army of the United States", "sub": "Ärzteschutz", "rank": "Corporal", "name": "Jack Blackwood", "tg": "29798", "prio": true}'::jsonb,20),
('contact','{"group": "Army of the United States", "sub": "Ärzteschutz", "rank": "Corporal", "name": "Merlin Salzmann", "tg": "20314", "prio": true}'::jsonb,21),
('contact','{"group": "Marshals & Sheriffs", "sub": "U.S. Marshals", "rank": "Marshal Direktor", "name": "Charles Barrington", "tg": "113"}'::jsonb,22),
('contact','{"group": "Marshals & Sheriffs", "sub": "U.S. Marshals", "rank": "Marshal Stv. Direktor", "name": "Elaine Bancock", "tg": "28762"}'::jsonb,23),
('contact','{"group": "Marshals & Sheriffs", "sub": "U.S. Marshals", "rank": "Federal Marshal", "name": "Willy Turner"}'::jsonb,24),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Valentine", "rank": "Town Sheriff Valentine", "name": "Garry Galway", "tg": "18783", "prio": true}'::jsonb,25),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Valentine", "rank": "Senior Deputy", "name": "Astrid Nyström", "tg": "25861"}'::jsonb,26),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Rhodes", "rank": "Town Sheriff Rhodes", "name": "Emma Kid", "tg": "25407", "prio": true}'::jsonb,27),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Rhodes", "rank": "Deputy Lieutenant", "name": "Johnsen Wood", "tg": "11773"}'::jsonb,28),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Rhodes", "rank": "Deputy Sergeant", "name": "Charles Lancaster", "tg": "22626"}'::jsonb,29),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff St. Denis", "rank": "Town Sheriff St.Denis", "name": "Igor Nedozorova", "tg": "12844", "prio": true}'::jsonb,30),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff St. Denis", "rank": "Deputy Sergeant", "name": "John Redfield", "tg": "471"}'::jsonb,31),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Strawberry", "rank": "Town Sheriff Strawberry", "name": "Bill Bankock", "tg": "21901", "prio": true}'::jsonb,32),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Blackwater", "rank": "Town Sheriff Blackwater", "name": "David Nyström", "tg": "17963", "prio": true}'::jsonb,33),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Blackwater", "rank": "Deputy Sergeant", "name": "Ennis Nelson", "tg": "20129"}'::jsonb,34),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Armadillo", "rank": "Town Sheriff Armadillo", "name": "Collin Kid", "tg": "26274", "prio": true}'::jsonb,35),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Armadillo", "rank": "Deputy Sergeant", "name": "James Parker", "tg": "24611"}'::jsonb,36),
('contact','{"group": "Justiz", "rank": "Justiz Minister", "name": "Seppel Forcher", "tg": "31141"}'::jsonb,37),
('contact','{"group": "Justiz", "rank": "Richter", "name": "Katelyn Collins", "tg": "26308", "prio": true}'::jsonb,38),
('contact','{"group": "Justiz", "rank": "Richter", "name": "May Ashbringer", "tg": "24444", "prio": true}'::jsonb,39),
('contact','{"group": "Justiz", "rank": "Staatsanwalt", "name": "Sherok Rodrigez", "tg": "19694"}'::jsonb,40),
('contact','{"group": "Justiz", "rank": "Staatsanwalt", "name": "David Carpazo", "tg": "22932"}'::jsonb,41),
('contact','{"group": "Regierung & Sonstiges", "rank": "Regierung – Gouverneur", "name": "Jack Johnson", "tg": "11382"}'::jsonb,42)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='contact');

insert into public.arr_records(kind,data,sort) select * from (values
('partner','{"company": "Holy Gun", "contact": "Thomas von Duckstein", "tg": "22264", "benefits": "Munition 29$, Waffenöl 23$, Waffen sind auch reduziert – nachfragen (nur Bargeld)"}'::jsonb,1)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='partner');

insert into public.arr_records(kind,data,sort) select * from (values
('applicant','{"name": "Barry Smith", "date": "01.11.", "by": "W.W", "tg": "10393", "info": "Kein wunsch, Kein Stationierungs wunsch -- bitte in VT einstellen --- Kontaktiert, Motz, 14/11", "reminded": true}'::jsonb,1),
('applicant','{"name": "Emillia Mason", "date": "07.11.", "by": "M.A", "tg": "35330", "info": "Kein wunsch, Kein Stationierungs wunsch --- Kontaktiert, Motz, 14/11", "reminded": true}'::jsonb,2),
('applicant','{"name": "Scarlett Sinclaire", "date": "16.11.", "by": "K.B.", "tg": "35435", "info": "Keine Wunschstationierung, Führungszeugnis da", "reminded": true}'::jsonb,3),
('applicant','{"name": "Bruce Hunter", "date": "30.11.", "by": "J.M.", "tg": "33311", "info": "Keine Wunschstationierung", "reminded": true}'::jsonb,4),
('applicant','{"name": "Josephine Calloway", "date": "19.11", "by": "P.H.", "tg": "34248", "info": "Klaerung wird noch erfolgt wegen eh. Zugehörigkeit - Kann am morgen 22.11 um 20:00 Uhr eingestellt werden. Kate", "reminded": true}'::jsonb,5),
('applicant','{"name": "Edward Schneider", "date": "09.07", "tg": "33857", "info": "Aus der Abgleichliste (früher eingetragen)"}'::jsonb,6),
('applicant','{"name": "Maverick McCall", "tg": "24524", "info": "Aus der Abgleichliste (früher eingetragen)"}'::jsonb,7)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='applicant');

insert into public.arr_records(kind,data,sort) select * from (values
('pharma_stock','{"name": "Bandagen", "amount": "3171"}'::jsonb,1),
('pharma_stock','{"name": "Spritzen", "amount": "2545"}'::jsonb,2),
('pharma_stock','{"name": "Morphintabletten", "amount": "494"}'::jsonb,3),
('pharma_stock','{"name": "ASS-Tabletten", "amount": "213"}'::jsonb,4),
('pharma_stock','{"name": "Druckverband", "amount": "19"}'::jsonb,5),
('pharma_stock','{"name": "Schlangenantidot", "amount": "395"}'::jsonb,6),
('pharma_stock','{"name": "Aloeveragel", "amount": "71"}'::jsonb,7),
('pharma_stock','{"name": "Medizin", "amount": "320"}'::jsonb,8),
('pharma_stock','{"name": "Mesklaintee", "amount": "95"}'::jsonb,9),
('pharma_stock','{"name": "Heilsalbe", "amount": "0"}'::jsonb,10),
('pharma_stock','{"name": "Hustensaft", "amount": "65"}'::jsonb,11),
('pharma_stock','{"name": "Medizin Zigarette", "amount": "388"}'::jsonb,12),
('pharma_stock','{"name": "Seife", "amount": "58"}'::jsonb,13),
('pharma_stock','{"name": "Ärztedokument", "amount": "35"}'::jsonb,14),
('pharma_stock','{"name": "Minzetee", "amount": "365"}'::jsonb,15),
('pharma_stock','{"name": "Fenchelsalbeitee", "amount": "332"}'::jsonb,16),
('pharma_stock','{"name": "Kamilletee", "amount": "247"}'::jsonb,17),
('pharma_stock','{"name": "Aufbautonikum / beides", "target": "300", "amount": "293"}'::jsonb,18),
('pharma_stock','{"name": "Vitamin-Serum / Ausdauer", "target": "300", "amount": "200"}'::jsonb,19),
('pharma_stock','{"name": "Immuntonikum / Leben", "amount": "315"}'::jsonb,20),
('pharma_stock','{"name": "Verbandskit für Hunde", "target": "300", "amount": "272"}'::jsonb,21),
('pharma_stock','{"name": "Tierwasser", "amount": "273"}'::jsonb,22),
('pharma_stock','{"name": "Tierfutter", "amount": "302"}'::jsonb,23),
('pharma_stock','{"name": "Sauberes Trinkwasser", "amount": "2277"}'::jsonb,24),
('pharma_stock','{"name": "Stoff", "amount": "6101"}'::jsonb,25),
('pharma_stock','{"name": "Schlangengift", "amount": "1172"}'::jsonb,26),
('pharma_stock','{"name": "Wildfleisch", "amount": "597"}'::jsonb,27),
('pharma_stock','{"name": "Zigaretten", "amount": "2136"}'::jsonb,28),
('pharma_stock','{"name": "Bienenhonig", "amount": "4139"}'::jsonb,29),
('pharma_stock','{"name": "Salbei", "amount": "1330"}'::jsonb,30),
('pharma_stock','{"name": "Kamille", "amount": "1266"}'::jsonb,31),
('pharma_stock','{"name": "Agave", "amount": "2052"}'::jsonb,32),
('pharma_stock','{"name": "Kaktuspulver", "amount": "6282"}'::jsonb,33),
('pharma_stock','{"name": "Kokablatt", "amount": "1258"}'::jsonb,34),
('pharma_stock','{"name": "Fenchel", "amount": "1345"}'::jsonb,35),
('pharma_stock','{"name": "Wilde Minze", "amount": "1165"}'::jsonb,36),
('pharma_stock','{"name": "Indianer Seide", "amount": "587"}'::jsonb,37),
('pharma_stock','{"name": "Schlafmohn", "amount": "1238"}'::jsonb,38),
('pharma_stock','{"name": "Heidelbeere", "amount": "2610"}'::jsonb,39),
('pharma_stock','{"name": "Mais", "amount": "1110"}'::jsonb,40),
('pharma_stock','{"name": "Schwefelpulver", "amount": "5525"}'::jsonb,41),
('pharma_stock','{"name": "Nitrit Pulver", "amount": "2023"}'::jsonb,42),
('pharma_stock','{"name": "Cannabis", "amount": "949"}'::jsonb,43),
('pharma_stock','{"name": "Speisesalz", "amount": "1660"}'::jsonb,44),
('pharma_stock','{"name": "Eimer", "amount": "50"}'::jsonb,45)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='pharma_stock');

insert into public.arr_records(kind,data,sort) select * from (values
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Sophia Clark", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,1),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Sophia Clark", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,2),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Alfred Carter", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,3),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Alfred Carter", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,4),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Mia Flower", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,5),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Mia Flower", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,6),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Clay Mason", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,7),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Clay Mason", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,8),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Jack Walker", "date": "10.11", "doctor": "J. Baker"}'::jsonb,9),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Jack Walker", "date": "10.11", "doctor": "J. Baker"}'::jsonb,10),
('pharma_sale','{"product": "Tierverbände", "qty": "5", "buyer": "Yakari Tsitaga", "date": "11.11", "doctor": "L. Mason"}'::jsonb,11),
('pharma_sale','{"product": "Medizin", "qty": "1", "buyer": "Jack West", "date": "11.11", "doctor": "L. Mason"}'::jsonb,12),
('pharma_sale','{"product": "Tierverbände", "qty": "5", "buyer": "Virgina Hudson", "date": "11.11", "doctor": "L. Black"}'::jsonb,13),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Igor Nedozorova", "date": "11.11", "doctor": "J. Hunter"}'::jsonb,14),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "jack walker", "date": "11.11", "doctor": "L. Black"}'::jsonb,15),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "jack walker", "date": "11.11", "doctor": "L. Black"}'::jsonb,16),
('pharma_sale','{"product": "Antidot", "qty": "5", "buyer": "Charles Blackfield", "date": "11.11", "doctor": "J. Baker"}'::jsonb,17),
('pharma_sale','{"product": "Tierverbände", "qty": "2", "buyer": "Jessica Johnes", "date": "11.11", "doctor": "L. Black"}'::jsonb,18),
('pharma_sale','{"product": "Tierfutter", "qty": "2", "buyer": "Jessica Johnes", "date": "11.11", "doctor": "L. Black"}'::jsonb,19),
('pharma_sale','{"product": "Medizin Zigarette", "qty": "5", "buyer": "Skinny McCoy", "date": "12.11", "doctor": "R. Springs"}'::jsonb,20),
('pharma_sale','{"product": "Tierfutter", "qty": "5", "buyer": "Skinny McCoy", "date": "12.11", "doctor": "R. Springs"}'::jsonb,21),
('pharma_sale','{"product": "Tierverbände", "qty": "5", "buyer": "James Hunter", "date": "12.11", "doctor": "J. Hunter"}'::jsonb,22),
('pharma_sale','{"product": "Medizin Zigarette", "qty": "5", "buyer": "Skinny McCoy", "date": "14.11", "doctor": "R. Claymore"}'::jsonb,23),
('pharma_sale','{"product": "Medizin", "qty": "1", "buyer": "Loreen Black", "date": "14.11", "doctor": "R. Bolt"}'::jsonb,24)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='pharma_sale');
insert into public.arr_records(kind,data,sort) select * from (values
('pharma_cash','{"date": "03.07", "staff": "Eisenhauer", "item": "Verkauf von Vitaminspritzen an das Sheriff Dep.", "income": 2000.0}'::jsonb,1),
('pharma_cash','{"date": "03.07", "staff": "Eisenhauer", "item": "Ankauf Baumwolle Garcia Farm", "expense": 1920.0}'::jsonb,2),
('pharma_cash','{"date": "03.07", "staff": "Eisenhauer", "item": "Übertrag in die Apotheke Valentine", "expense": 5000.0}'::jsonb,3),
('pharma_cash','{"date": "03.07", "staff": "Finch", "item": "Dienstwaffen Lemat 25 Stk.", "expense": 11000.0}'::jsonb,4),
('pharma_cash','{"date": "04.07", "staff": "Eisenhauer", "item": "Ankauf Goldkutsche - 3200 Stauraum", "expense": 2000.0}'::jsonb,5),
('pharma_cash','{"date": "06.07", "staff": "Eisenhauer", "item": "Ankauf Baumwolle Carolines Farm", "expense": 660.0}'::jsonb,6),
('pharma_cash','{"date": "08.07", "staff": "Braun", "item": "Apotheke Verkauf", "income": 2500.0}'::jsonb,7),
('pharma_cash','{"date": "09.07", "staff": "Braun", "item": "Ankauf Stoff Garcia Farm", "expense": 1500.0}'::jsonb,8),
('pharma_cash','{"date": "13.07.", "staff": "Ming", "item": "Kauf 4 Lampen für Ärztehaus", "expense": 300.0}'::jsonb,9),
('pharma_cash','{"date": "14.07", "staff": "Eisenhauer", "item": "Ankauf Schwefel", "expense": 800.0}'::jsonb,10),
('pharma_cash','{"date": "15.07", "staff": "Slim", "item": "Einkauf Essen & Trinken", "expense": 495.0}'::jsonb,11),
('pharma_cash','{"date": "15.07", "staff": "Slim", "item": "Ankauf Baumwolle Garcia Farm", "expense": 360.0}'::jsonb,12),
('pharma_cash','{"date": "16.07", "staff": "Slim", "item": "Ankauf Nitrite Mine Annesburg", "expense": 300.0}'::jsonb,13),
('pharma_cash','{"date": "18.07", "staff": "Eisenhauer", "item": "Ankauf Zigaretten Teddy Tabacco", "expense": 450.0}'::jsonb,14),
('pharma_cash','{"date": "18.07", "staff": "Eisenhauer", "item": "Verkauf Weintrauben", "income": 125.0}'::jsonb,15),
('pharma_cash','{"date": "19.07", "staff": "Braun", "item": "Ärztedokumente 50x", "expense": 120.0}'::jsonb,16),
('pharma_cash','{"date": "19.07.", "staff": "Braun", "item": "Indianer-Seidenpflanze alte bestellung", "expense": 400.0}'::jsonb,17),
('pharma_cash','{"date": "19.07", "staff": "Braun", "item": "Apotheke Verkauf", "income": 3000.0}'::jsonb,18),
('pharma_cash','{"date": "21.07", "staff": "Slim", "item": "Wildfleisch Ankauf Hunting West", "expense": 220.0}'::jsonb,19),
('pharma_cash','{"date": "22.07", "staff": "Eisenhauer", "item": "Ankauf Flaschen", "expense": 325.0}'::jsonb,20),
('pharma_cash','{"date": "23.07", "staff": "Braun", "item": "Apotheke Verkauf", "income": 1800.0}'::jsonb,21),
('pharma_cash','{"date": "24.07", "staff": "Slim", "item": "Ankauf Heidelbeeren + Cannabis", "expense": 400.0}'::jsonb,22),
('pharma_cash','{"date": "26.07", "staff": "Slim", "item": "Ankauf Stoff - Privatverkauf", "expense": 756.0}'::jsonb,23),
('pharma_cash','{"date": "27.07", "staff": "Eisenhauer", "item": "Ankauf Stoff - Privatverkauf", "expense": 750.0}'::jsonb,24),
('pharma_cash','{"date": "27.07", "staff": "Eisenhauer", "item": "Ankauf Minze - Privatankauf", "expense": 2.0}'::jsonb,25),
('pharma_cash','{"date": "27.07", "staff": "Eisenhauer", "item": "Ankauf Baumwolle - O''Neils Farm", "expense": 1100.0}'::jsonb,26),
('pharma_cash','{"date": "14.07", "item": "Zigaretten / Teddy Tabacco", "delivery_date": "14.07", "stored": true}'::jsonb,27),
('pharma_cash','{"date": "14.07", "item": "Schwefel / Annesberg Mining Company", "delivery_date": "14.07", "stored": true}'::jsonb,28),
('pharma_cash','{"date": "15.07", "item": "Tacos / Saloon Armadillo", "delivery_date": "15.07", "stored": true, "expense": 110.0}'::jsonb,29),
('pharma_cash','{"date": "15.07", "item": "Sommersalat / Saloon Armadillo", "delivery_date": "15.07", "stored": true, "expense": 80.0}'::jsonb,30),
('pharma_cash','{"date": "15.07", "item": "Apfelsaft / Rauchels Weinstübchen", "delivery_date": "15.07", "stored": true, "expense": 70.0}'::jsonb,31),
('pharma_cash','{"date": "15.07", "item": "Mehrfruchtsaft / Devil Drinks", "delivery_date": "15.07", "stored": true, "expense": 60.0}'::jsonb,32),
('pharma_cash','{"date": "15.07", "item": "Honigrippchen / Onkelchens Bienenstock", "delivery_date": "15.07", "stored": true, "expense": 100.0}'::jsonb,33),
('pharma_cash','{"date": "15.07", "item": "Honigrippchen / Onkelchens Bienenstock", "delivery_date": "15.07", "stored": true, "expense": 75.0}'::jsonb,34),
('pharma_cash','{"date": "15.07", "item": "Baumwolle / Carolines Farm", "delivery_date": "15.07", "stored": true, "expense": 360.0}'::jsonb,35),
('pharma_cash','{"item": "Salbei / Carolines Farm", "stored": true}'::jsonb,36),
('pharma_cash','{"item": "Mais / Carolines Farm", "stored": true}'::jsonb,37),
('pharma_cash','{"date": "22.07", "item": "Agave / Carolines Farm", "delivery_date": "23.07", "stored": true, "expense": 600.0}'::jsonb,38),
('pharma_cash','{"item": "Cannabis / Carolines Farm", "stored": true}'::jsonb,39),
('pharma_cash','{"date": "24.07", "item": "Heidelbeere / Carolines Farm", "delivery_date": "26.07", "stored": true, "expense": 400.0}'::jsonb,40),
('pharma_cash','{"date": "26.07", "item": "Stoff / Privatverkauf", "stored": true, "expense": 756.0}'::jsonb,41),
('pharma_cash','{"date": "27.07", "item": "Baumwolle / O''Neil", "delivery_date": "27.07", "stored": true, "expense": 1100.0}'::jsonb,42),
('pharma_cash','{"date": "27.07", "item": "Stoff / Privatverkauf", "delivery_date": "27.07", "stored": true, "expense": 750.0}'::jsonb,43),
('pharma_cash','{"date": "08.11", "staff": "James Hunter", "party": "Kashanti White 8139 (Versorgung für ärzte)", "accepted": "James Hunter", "item": "Abverkauif von Bäckerei", "stored": true, "paid": true, "expense": 970.0}'::jsonb,44),
('pharma_cash','{"date": "08.11", "staff": "James Hunter", "party": "Lucky Horse Ranch", "accepted": "James Hunter", "item": "50x Tierwasser, 50x Tierfutter", "delivered": true, "paid": true, "income": 300.0}'::jsonb,45),
('pharma_cash','{"date": "08.11", "staff": "James Hunter", "party": "Lakota Stamm", "accepted": "James Hunter", "item": "100x Meskalintee", "ordered": true, "order_date": "08.11", "delivered": true, "delivery_date": "08.11", "stored": true, "paid": true, "expense": 1500.0}'::jsonb,46),
('pharma_cash','{"date": "09.11", "staff": "James Hunter", "party": "Valentine Gemischtwarenladen", "accepted": "James Hunter", "item": "1x 150kg Rucksack", "paid": true, "expense": 1700.0}'::jsonb,47),
('pharma_cash','{"date": "09.11.", "staff": "Rose Claymore", "party": "Spiritus Salutis", "accepted": "Rose Claymore", "item": "100x Aloevera Gel", "delivered": true, "delivery_date": "9.11", "stored": true, "paid": true, "expense": 1000.0}'::jsonb,48),
('pharma_cash','{"date": "09.11.", "staff": "Rose Claymore", "party": "Garcia Farm", "accepted": "Rose Claymore", "item": "2000x Stoff, 500x Mais, 500x Fenchel", "ordered": true, "order_date": "9.11", "delivered": true, "delivery_date": "10.11", "stored": true, "paid": true}'::jsonb,49),
('pharma_cash','{"date": "09.11", "staff": "James Hunter", "party": "Privatankauf Stoff", "accepted": "James Hunter", "item": "333x Stoff", "stored": true, "paid": true, "expense": 999.0}'::jsonb,50),
('pharma_cash','{"date": "10.11", "staff": "James Hunter", "party": "Garcia Farm", "accepted": "James Hunter", "item": "50x Tierwasser, 50x Tierfutter", "paid": true, "income": 300.0}'::jsonb,51),
('pharma_cash','{"date": "11.11.", "staff": "James Hunter", "party": "Celtic Harvest Tobacco/ 4454", "accepted": "Rose Claymore", "item": "1000x Zigaretten", "ordered": true, "order_date": "11.11", "delivered": true, "delivery_date": "11.11", "stored": true, "paid": true, "expense": 1250.0}'::jsonb,52),
('pharma_cash','{"date": "12.11.", "staff": "James Hunter", "party": "Teddy Tobacco /  10966", "accepted": "James Hunter", "item": "1000x Zigaretten ( Hat erst nach 4 Tagen geantwortet aber schon prodziert, daher Annahme)", "ordered": true, "order_date": "06.11", "delivered": true, "delivery_date": "12.11", "stored": true, "paid": true, "expense": 1500.0}'::jsonb,53),
('pharma_cash','{"date": "12.11", "staff": "James Hunter", "party": "Brieftaubenzucht", "accepted": "James Hunter", "item": "1x Adler", "paid": true, "expense": 1000.0}'::jsonb,54),
('pharma_cash','{"date": "12.11.", "staff": "James Hunter", "party": "Schreibwarenladen", "accepted": "James Hunter", "item": "100x Telegrammpapier", "paid": true, "expense": 80.0}'::jsonb,55),
('pharma_cash','{"date": "12.11", "staff": "Rose Claymore", "party": "Katelyn Slade", "accepted": "Rose Claymore", "item": "2000x Schwefel", "ordered": true, "order_date": "12.11", "delivered": true, "delivery_date": "12.11", "stored": true, "paid": true, "expense": 1200.0}'::jsonb,56),
('pharma_cash','{"date": "12.11", "staff": "James Hunter", "party": "Paradise Drinks", "accepted": "Rose Claymore", "item": "300x Getränke in 5 Varianten", "delivered": true, "stored": true, "paid": true, "expense": 950.0}'::jsonb,57),
('pharma_cash','{"date": "12.11.", "staff": "James Hunter", "party": "Army / Benjamin Hopkins", "accepted": "James Hunter", "item": "200x Medizinische Zigaretten", "delivered": true, "delivery_date": "12.11"}'::jsonb,58),
('pharma_cash','{"date": "13.11", "staff": "Loreen Black", "party": "Igor Nedozorova", "accepted": "Loreen Black", "item": "5x Vitaminserum", "delivery_date": "13.11", "paid": true, "income": 50.0}'::jsonb,59),
('pharma_cash','{"date": "13.11", "staff": "Loreen Black", "party": "Billy Mason", "accepted": "Loreen Black", "item": "5x Verbandskit", "delivery_date": "13.11", "paid": true, "income": 50.0}'::jsonb,60),
('pharma_cash','{"date": "13.11", "staff": "James Hunter", "party": "Süße Versuchung", "accepted": "Rose Claymore", "item": "300xSüssigkeiten in 3  Varianten", "ordered": true, "order_date": "13.11", "stored": true, "paid": true, "expense": 570.0}'::jsonb,61),
('pharma_cash','{"date": "13.11", "staff": "Evelyn Clark", "party": "Auslage Ärztehaus + Auffüllen Auslage", "accepted": "Evelyn Clark", "item": "4500 $, 50x Medizin, 50x Tierverbände/Tierwasser/Tierfutter, 50x Antidot, 50x Seife, 20x Med Zigaretten", "income": 4500.0}'::jsonb,62),
('pharma_cash','{"date": "14.11", "staff": "James Hunter", "party": "Auslage Valentine", "accepted": "James Hunter", "item": "450x Auslagenslot und Steuer", "paid": true, "expense": 4550.0}'::jsonb,63),
('pharma_cash','{"date": "14.11", "staff": "Rose Claymore", "party": "Privatankauf StoffJems King", "accepted": "Rose Claymore", "item": "200x Stoff", "delivery_date": "14.11", "stored": true, "expense": 600.0}'::jsonb,64),
('pharma_cash','{"date": "14.11.", "staff": "James Hunter", "party": "Privatankauf Stoff", "accepted": "James Hunter", "item": "350x Stoff", "delivered": true, "delivery_date": "14.11", "stored": true, "paid": true, "expense": 1050.0}'::jsonb,65),
('pharma_cash','{"date": "15.11.", "staff": "James Hunter", "party": "Privatankauf Stoff", "accepted": "James Hunter", "item": "50x Stoff", "stored": true, "paid": true, "expense": 150.0}'::jsonb,66),
('pharma_cash','{"date": "15.11", "staff": "James Hunter", "party": "Zum goldenen Hammer", "accepted": "Loreen Black", "item": "10x Eimer", "stored": true, "paid": true, "expense": 300.0}'::jsonb,67),
('pharma_cash','{"date": "15.11", "staff": "James Hunter", "party": "Liberty Druckwerk", "accepted": "James Hunter", "item": "Zeitungsartikel", "paid": true, "expense": 400.0}'::jsonb,68),
('pharma_cash','{"date": "15.11", "staff": "James Hunter", "party": "Privatankauf Stoff", "accepted": "James Hunter", "item": "50x Stoff", "stored": true, "paid": true, "expense": 150.0}'::jsonb,69),
('pharma_cash','{"date": "15.11", "staff": "James Hunter", "party": "Lucky Horse Ranch", "accepted": "James Hunter", "item": "50x Tierverband", "stored": true, "paid": true, "income": 500.0}'::jsonb,70),
('pharma_cash','{"date": "16.11", "staff": "Rose Claymore", "party": "Onkelchen", "accepted": "Rose Claymore", "item": "70x Honigrippchen", "stored": true, "paid": true, "expense": 350.0}'::jsonb,71),
('pharma_cash','{"date": "16.11", "staff": "Rose Claymore", "party": "The Blue", "accepted": "Rosie Bolt", "item": "260x Gerichte a 13 Varianten", "paid": true, "expense": 1480.0}'::jsonb,72),
('pharma_cash','{"date": "16.11", "staff": "James Hunter", "party": "Auslage Valentine", "accepted": "James Hunter", "item": "1x Steuer", "paid": true, "expense": 50.0}'::jsonb,73),
('pharma_cash','{"date": "16.11", "staff": "James Hunter", "party": "Sheriffsdepartment", "accepted": "James Hunter", "item": "200x Aloe Vera Gel", "stored": true, "paid": true, "income": 2000.0}'::jsonb,74),
('pharma_cash','{"date": "16.11", "staff": "James Hunter", "party": "Spiritus Salutis", "accepted": "James Hunter", "item": "500x Aloe Vera Gel", "stored": true, "paid": true, "expense": 5000.0}'::jsonb,75),
('pharma_cash','{"date": "16.11.", "staff": "James Hunter", "party": "Valentine Gemischtwarenladen", "accepted": "James Hunter", "item": "Schreibwaren", "paid": true, "expense": 428.22}'::jsonb,76),
('pharma_cash','{"date": "16.11.", "staff": "James Hunter", "party": "June Coldeman", "accepted": "James Hunter", "item": "Entwurf für Zeitungsartikel", "paid": true, "expense": 400.0}'::jsonb,77),
('pharma_cash','{"date": "16.11", "staff": "James Hunter", "party": "Liberty Druckwerk", "accepted": "James Hunter", "item": "Zeitungsartikel", "paid": true, "expense": 800.0}'::jsonb,78),
('pharma_cash','{"date": "18.11", "staff": "Evelyn Clark", "party": "Auslage Ärztehaus", "accepted": "Evelyn Clark", "item": "2300$", "income": 2300.0}'::jsonb,79),
('pharma_cash','{"date": "18.11", "staff": "Evelyn Clark", "party": "Auslage Ärztehaus", "accepted": "Evelyn Clark", "item": "25 Seife, 40 Medizin, 30 Kamillentee, 40 Minztee"}'::jsonb,80),
('pharma_cash','{"date": "19.11", "staff": "Evelyn Clark", "party": "Dienstkutsxhe, Möbel Ärztehaus", "accepted": "Evelyn Clark", "expense": 3000.0}'::jsonb,81),
('pharma_cash','{"date": "20.11", "staff": "Evelyn Clark", "party": "Auslage Ärztehaus", "accepted": "Evelyn Clark", "item": "50 Seife, 50 Tierwasser/Tierverbände/Tierfutter, 20 Med. Zigaretten"}'::jsonb,82)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='pharma_cash');

insert into public.arr_records(kind,data,sort) select * from (values
('pharma_collect','{"item": "Sand", "amount": "Alle Steine können weg", "who": "jeder der mag"}'::jsonb,1),
('pharma_collect','{"item": "Orangen", "amount": "500", "who": "Florence"}'::jsonb,2),
('pharma_collect','{"item": "Orangen", "amount": "500", "who": "Percival"}'::jsonb,3)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='pharma_collect');

insert into public.arr_records(kind,data,sort) select * from (values
('horse','{"name": "Anis", "sex": "Hengst", "stall": "46545", "status": "Im Stall", "info": "i.o. / 11 Jahre"}'::jsonb,1),
('horse','{"name": "Brombeere", "sex": "Stute", "stall": "46546", "status": "Im Stall", "info": "10 Jahre"}'::jsonb,2),
('horse','{"name": "Hagebutte", "sex": "Stute", "stall": "46553", "status": "Im Stall", "info": "6 Jahre i.o"}'::jsonb,3),
('horse','{"name": "Ingwer", "sex": "Hengst", "status": "Im Stall", "info": "15 Jahre i.o"}'::jsonb,4),
('horse','{"name": "Kamille", "sex": "Stute", "stall": "46557", "status": "Im Stall", "info": "11 Jahre i.o"}'::jsonb,5),
('horse','{"name": "Lavendel", "sex": "Stute", "stall": "46558", "status": "Im Stall", "info": "10 Jahre i.o.", "recipient": "Samantha Morgan"}'::jsonb,6),
('horse','{"name": "Malve", "sex": "Hengst", "stall": "111435", "status": "Im Stall", "info": "6 Jahre i.o."}'::jsonb,7),
('horse','{"name": "Narzisse", "sex": "Stute", "stall": "46560", "status": "Im Stall", "info": "10 Jahre i.o."}'::jsonb,8),
('horse','{"name": "Rosmarin", "sex": "Stute", "stall": "46564", "status": "Im Stall"}'::jsonb,9),
('horse','{"name": "Thymian", "sex": "Hengst", "stall": "46566", "status": "Im Stall", "info": "9 Jahre"}'::jsonb,10),
('horse','{"name": "Quitte", "sex": "Stute", "stall": "46563", "status": "Im Stall", "info": "19 Jahre"}'::jsonb,11),
('horse','{"name": "Dienstpferd 2", "sex": "Stute", "stall": "19962", "status": "Im Stall", "info": "i.o. 8"}'::jsonb,12),
('horse','{"name": "Dienstpferd 3", "sex": "Stute", "stall": "20216", "status": "Im Stall", "info": "7 Jahre i.o."}'::jsonb,13),
('horse','{"name": "Dienstpferd 4", "sex": "Stute", "stall": "19964", "status": "Im Stall", "info": "7 Jahre i.o."}'::jsonb,14),
('horse','{"name": "Dienstpferd 5", "sex": "Stute", "stall": "20023", "status": "Im Stall", "info": "7 Jahre i.o."}'::jsonb,15),
('horse','{"name": "Dienstpferd 6", "sex": "Stute", "stall": "20024", "status": "Im Stall", "info": "7 Jahre i.o."}'::jsonb,16),
('horse','{"name": "Medic4", "sex": "Stute", "stall": "30169", "status": "Im Stall", "info": "6 Jahre"}'::jsonb,17),
('horse','{"name": "Medic6", "sex": "Stute", "stall": "30171", "status": "Im Stall", "info": "6 Jahre"}'::jsonb,18),
('horse','{"name": "Medic7", "sex": "Stute", "stall": "30172", "status": "Im Stall", "info": "7 Jahre"}'::jsonb,19),
('horse','{"name": "Medic8", "sex": "Stute", "stall": "30317", "status": "Im Stall", "info": "7 Jahre"}'::jsonb,20),
('horse','{"name": "Medic9", "sex": "Stute", "stall": "31789", "status": "Im Stall", "info": "7 Jahre"}'::jsonb,21),
('horse','{"name": "Medic10", "sex": "Stute", "status": "Im Einsatz", "recipient": "Annie Colter"}'::jsonb,22),
('horse','{"name": "Morphini", "sex": "Hengst", "stall": "93321", "status": "Im Einsatz", "issued_by": "Runa", "info": "i.o.", "recipient": "Annie Colter"}'::jsonb,23),
('horse','{"name": "Diestel", "sex": "Stute", "stall": "93320", "status": "Im Einsatz", "issued_at": "11.09.1899", "issued_by": "Runa", "info": "i.o.", "recipient": "Rosie Bolt"}'::jsonb,24),
('horse','{"name": "Apfel-Zimt", "sex": "Hengst", "stall": "93322", "status": "Im Stall", "info": "10 Jahre i.o."}'::jsonb,25),
('horse','{"name": "Zimt-Zucker", "sex": "Stute", "stall": "93323", "status": "Im Stall", "info": "i.o."}'::jsonb,26),
('horse','{"name": "Rosienchen", "sex": "Stute", "stall": "93324", "status": "Im Einsatz", "issued_at": "11.09.1899", "issued_by": "Runa", "info": "i.o.", "recipient": "Walter Stone"}'::jsonb,27),
('horse','{"name": "Henry", "sex": "Hengst", "stall": "106275", "status": "Im Einsatz", "issued_at": "20.04.1899", "issued_by": "Rosie", "info": "6 Jahre  i.o.", "recipient": "Kate Brown"}'::jsonb,28)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='horse');

insert into public.arr_records(kind,data,sort) select * from (values
('carriage','{"name": "Kutsche Pharmazeut 2", "status": "Bei Rosie", "recipient": "Rosie Bolt"}'::jsonb,1),
('carriage','{"name": "Kutsche Pharmazeut James Hunter", "status": "Bei Rosie"}'::jsonb,2),
('carriage','{"name": "Kutsche Ärztelager", "status": "Bei Rosie"}'::jsonb,3),
('carriage','{"name": "Berufskutsche DOC1 Handel", "status": "Bei Rosie"}'::jsonb,4),
('carriage','{"name": "Kutsche Ärztelager", "status": "Bei Rosie", "issued_at": "30.04.1899", "issued_by": "Evelyn"}'::jsonb,5),
('carriage','{"name": "Berufskutsche DOC1 Handel", "status": "Im Einsatz", "issued_at": "28.04.1899", "issued_by": "Evelyn"}'::jsonb,6),
('carriage','{"name": "Arzt Armadillo", "status": "Im Einsatz", "issued_at": "09.04.1899", "issued_by": "Rosie", "recipient": "Davin Collins"}'::jsonb,7),
('carriage','{"name": "Pharmazie 3", "status": "Im Einsatz", "issued_at": "25.07.1899", "issued_by": "Kate Brown", "recipient": "Kate Brown"}'::jsonb,8),
('carriage','{"name": "Doc 3", "status": "Bei Kate"}'::jsonb,9),
('carriage','{"name": "Praxis-Kutsche Blackwater", "status": "Im Einsatz", "issued_at": "13.04.1899", "issued_by": "Rosie", "recipient": "Walter Stone wo ist die kutsche"}'::jsonb,10),
('carriage','{"name": "Praxis-Kutsche Rhodes", "status": "Im Einsatz", "issued_at": "12.04.1899", "issued_by": "Daniel", "recipient": "Jonathan Starrk"}'::jsonb,11),
('carriage','{"name": "Praxis-Kutsche Armadillo", "status": "Im Einsatz", "issued_at": "11.04.1899", "issued_by": "Rosie", "recipient": "Davin Collins wo ist die Kutsche"}'::jsonb,12),
('carriage','{"name": "Praxis-Kutsche Valentine", "status": "Bei Kate", "issued_at": "27.06.1899", "issued_by": "Kate", "recipient": "Bei Kate"}'::jsonb,13),
('carriage','{"name": "Praxis-Kutsche Annesburg", "status": "Im Einsatz", "issued_at": "28.04.1899", "issued_by": "Daniel", "recipient": "Maria Blackwood"}'::jsonb,14),
('carriage','{"name": "Praxis-Kutsche St. Denis", "status": "Im Einsatz", "issued_at": "15.11.1899", "issued_by": "Kate", "recipient": "Karl Wilson"}'::jsonb,15),
('carriage','{"name": "Praxis-Kutsche Strawberry", "status": "Im Einsatz", "issued_at": "28.04.2026", "issued_by": "Daniel", "recipient": "Katy Hill wo ist die Kutsche"}'::jsonb,16)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='carriage');

insert into public.arr_records(kind,data,sort) select * from (values
('weapon','{"model": "Navy", "serial": "1705058675-2005", "status": "Im Lager"}'::jsonb,1),
('weapon','{"model": "Navy", "status": "Im Einsatz"}'::jsonb,2),
('weapon','{"model": "Navy", "status": "Im Einsatz", "approved_by": "Cassandra", "recipient": "Vanessa Havens"}'::jsonb,3),
('weapon','{"model": "Navy", "serial": "1705058675-6794", "status": "Im Einsatz", "approved_by": "Cassandra", "recipient": "Cassandra Jones"}'::jsonb,4),
('weapon','{"model": "Navy", "status": "Im Einsatz", "approved_by": "Eleanor", "recipient": "Eleanor Hopkins"}'::jsonb,5),
('weapon','{"model": "Navy", "serial": "1705058675-6389", "status": "Im Einsatz", "issued_at": "29.03.1899", "approved_by": "Sally", "recipient": "Shari Sanchez"}'::jsonb,6),
('weapon','{"model": "Navy", "serial": "1705058675-9588", "status": "Im Lager"}'::jsonb,7),
('weapon','{"model": "Navy", "serial": "1705058675-7697", "status": "Im Lager"}'::jsonb,8),
('weapon','{"model": "Navy", "serial": "1705058675-2937", "status": "Im Lager"}'::jsonb,9),
('weapon','{"model": "Navy", "serial": "1705058675-3069", "status": "Im Lager"}'::jsonb,10),
('weapon','{"model": "Navy", "serial": "1705058675-5403", "status": "Im Lager"}'::jsonb,11),
('weapon','{"model": "Navy", "serial": "1705058675-8994", "status": "Im Lager"}'::jsonb,12),
('weapon','{"model": "Navy", "serial": "1705058675-1338", "status": "Im Lager"}'::jsonb,13),
('weapon','{"model": "Navy", "serial": "1705058675-7885", "status": "Im Lager"}'::jsonb,14),
('weapon','{"model": "Navy", "serial": "1705058675-9106", "status": "Im Lager"}'::jsonb,15),
('weapon','{"model": "LeMat", "serial": "1707846533-3864", "status": "Im Lager"}'::jsonb,16),
('weapon','{"model": "LeMat", "serial": "1707846541-7904", "status": "Im Lager"}'::jsonb,17),
('weapon','{"model": "LeMat", "serial": "1707846509-4723", "status": "Im Lager"}'::jsonb,18),
('weapon','{"model": "LeMat", "serial": "1707849776-9774", "status": "Im Lager"}'::jsonb,19),
('weapon','{"model": "LeMat", "serial": "1707849784-7249", "status": "Im Lager"}'::jsonb,20),
('weapon','{"model": "LeMat", "serial": "1707849871-3177", "status": "Im Lager"}'::jsonb,21),
('weapon','{"model": "LeMat", "serial": "1707846463-7908", "status": "Im Lager"}'::jsonb,22),
('weapon','{"model": "LeMat", "serial": "1707846472-3527", "status": "Im Lager"}'::jsonb,23),
('weapon','{"model": "LeMat", "serial": "1707846494-3763", "status": "Im Lager"}'::jsonb,24),
('weapon','{"model": "LeMat", "serial": "1705058675-6553", "status": "Im Lager"}'::jsonb,25),
('weapon','{"model": "Navy", "serial": "1705058675-6185", "status": "Zerstört", "issued_at": "20.03.1899", "approved_by": "Cassandra", "recipient": "Bruno Rembrandt"}'::jsonb,26),
('weapon','{"model": "LeMat", "serial": "1707846487-7052", "status": "Im Einsatz", "issued_at": "20.03.1899", "approved_by": "Cassandra", "recipient": "Judith Rembrandt"}'::jsonb,27),
('weapon','{"model": "LeMat", "serial": "1707846550-2128", "status": "Im Einsatz", "issued_at": "14.04.1899", "approved_by": "Cassandra", "recipient": "Madelin Llyod"}'::jsonb,28),
('weapon','{"status": "Im Lager", "recipient": "Nancy Blackfield"}'::jsonb,29),
('weapon','{"model": "LeMat", "serial": "1707849781-2963", "status": "Im Einsatz", "approved_by": "Cassandra", "recipient": "Django Cotton"}'::jsonb,30),
('weapon','{"status": "Im Lager", "recipient": "Tom Braun"}'::jsonb,31),
('weapon','{"status": "Im Lager", "recipient": "Gregg McGoil"}'::jsonb,32),
('weapon','{"model": "Navy", "serial": "1706043469-8016", "status": "Im Einsatz", "approved_by": "Cassandra", "recipient": "Colt Graver"}'::jsonb,33)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='weapon');

-- ===== v16: Reiter Fachbereiche =====
-- ÄRR Portal – Version 16: eigener Reiter „Fachbereiche“ (Recht quals_view zum Ansehen, quals_edit zum Vergeben)
-- Nach rights_v15.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_edit','contacts_view','contacts_edit','applicants_view','applicants_edit',
    'resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit','quals_view'
  ]::text[]
$$;

-- Wer Fachbereiche vergeben darf, darf sie auch sehen
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['quals_view']) x)
where 'quals_edit' = any(perms) and not 'quals_view' = any(perms);

-- ===== v17: Preisliste =====
-- ÄRR Portal – Version 17: Preisliste (Rechte prices_view / prices_edit)
-- Nach rights_v16.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_edit','contacts_view','contacts_edit','applicants_view','applicants_edit',
    'resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit','quals_view','prices_view','prices_edit'
  ]::text[]
$$;

alter table public.arr_records drop constraint if exists arr_records_kind_check;
alter table public.arr_records add constraint arr_records_kind_check check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon','price'));

create or replace function public.arr_record_can(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when p_kind in ('contact','partner') then public.arr_can(case when p_write then 'contacts_edit' else 'contacts_view' end)
    when p_kind = 'applicant' then public.arr_can(case when p_write then 'applicants_edit' else 'applicants_view' end)
    when p_kind = 'resignation' then public.arr_can('resign_manage')
    when p_kind = 'pharma_cash' then public.arr_can('pharma_cash') and (not p_write or public.arr_can('pharma_edit'))
    when p_kind in ('pharma_stock','pharma_sale','pharma_collect') then public.arr_can(case when p_write then 'pharma_edit' else 'pharma_view' end)
    when p_kind in ('horse','carriage','weapon') then public.arr_can(case when p_write then 'equip_edit' else 'equip_view' end)
    when p_kind = 'price' then public.arr_can(case when p_write then 'prices_edit' else 'prices_view' end)
    else false end
$$;

-- Administrator & Leitung (alle anderen Rechte) bekommen die neuen Rechte
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['prices_view','prices_edit']) x)
where 'quals_view' = any(perms) and 'pharma_cash' = any(perms) and 'equip_edit' = any(perms) and 'contacts_edit' = any(perms);

-- Preise aus dem Dienstblatt (nur wenn noch leer)
insert into public.arr_records(kind,data,sort) select * from (values
('price','{"section": "Verkauf", "name": "Tabletten ASS", "price": 5}'::jsonb,1),
('price','{"section": "Verkauf", "name": "Medizinischer Honig", "price": 18, "note": "wie Druckverband"}'::jsonb,2),
('price','{"section": "Verkauf", "name": "Antidot", "price": 8}'::jsonb,3),
('price','{"section": "Verkauf", "name": "Medizin", "price": 20}'::jsonb,4),
('price','{"section": "Verkauf", "name": "Tee", "price": 3}'::jsonb,5),
('price','{"section": "Verkauf", "name": "Zigaretten Med. / Hustensaft / Gute Laune Tee", "price": 5}'::jsonb,6),
('price','{"section": "Verkauf", "name": "Seife", "price": 1.75}'::jsonb,7),
('price','{"section": "Verkauf", "name": "Aufbautonikum", "price": 40}'::jsonb,8),
('price','{"section": "Verkauf", "name": "Vitaminspritze", "price": 20}'::jsonb,9),
('price','{"section": "Verkauf", "name": "Immunspritze", "price": 15}'::jsonb,10),
('price','{"section": "Verkauf", "name": "Tierverband", "price": 18, "note": "Nur von Tierärzten"}'::jsonb,11),
('price','{"section": "Verkauf", "name": "Tierfutter & Trinken", "price": 3, "note": "Nur von Tierärzten"}'::jsonb,12),
('price','{"section": "Verkauf", "name": "Schafgarbensalbe", "price": 19, "note": "wie Heilsalbe"}'::jsonb,13),
('price','{"section": "Behandlung", "name": "Spritze & Bandage", "price": 40, "note": "bei Bewusstlosigkeit"}'::jsonb,14),
('price','{"section": "Behandlung", "name": "Behandlung mit Bandage", "price": 30}'::jsonb,15),
('price','{"section": "Einkauf", "name": "Agave", "price": 0.35}'::jsonb,16),
('price','{"section": "Einkauf", "name": "Baumwolle", "price": 0.55}'::jsonb,17),
('price','{"section": "Einkauf", "name": "Bienenhonig", "price": 1.5}'::jsonb,18),
('price','{"section": "Einkauf", "name": "Cannabis", "price": 0.4}'::jsonb,19),
('price','{"section": "Einkauf", "name": "Fenchel", "price": 0.4}'::jsonb,20),
('price','{"section": "Einkauf", "name": "Heidelbeere", "price": 0.35}'::jsonb,21),
('price','{"section": "Einkauf", "name": "Kaktuspulver", "price": 1}'::jsonb,22),
('price','{"section": "Einkauf", "name": "Kamille", "price": 0.4}'::jsonb,23),
('price','{"section": "Einkauf", "name": "Kokablatt", "price": 0.2}'::jsonb,24),
('price','{"section": "Einkauf", "name": "Mais", "price": 0.4}'::jsonb,25),
('price','{"section": "Einkauf", "name": "Nitrite", "price": 0.3}'::jsonb,26),
('price','{"section": "Einkauf", "name": "Salbei", "price": 0.35}'::jsonb,27),
('price','{"section": "Einkauf", "name": "Salz", "price": 0.7}'::jsonb,28),
('price','{"section": "Einkauf", "name": "Schlangengift", "price": 1}'::jsonb,29),
('price','{"section": "Einkauf", "name": "Schwefel", "price": 0.8}'::jsonb,30),
('price','{"section": "Einkauf", "name": "Stoff", "price": 3}'::jsonb,31),
('price','{"section": "Einkauf", "name": "Weintraube", "price": 0.4}'::jsonb,32),
('price','{"section": "Einkauf", "name": "Wilde Minze", "price": 0.4}'::jsonb,33),
('price','{"section": "Einkauf", "name": "Wildfleisch", "price": 0.3}'::jsonb,34),
('price','{"section": "Einkauf", "name": "Zigaretten", "price": 1.25}'::jsonb,35),
('price','{"section": "Einkauf", "name": "Zitrone", "price": 0.4}'::jsonb,36)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='price');

-- ===== v18: feinere Rechte =====
-- ÄRR Portal – Version 18: feinere Rechte
-- • Dienst: Ein-/Ausstempeln (duty_clock), „Wer ist im Dienst“ sehen (duty_board), automatische Abmeldung einstellen (duty_settings)
-- • Profil: sich selbst abmelden (absence_self)
-- • Adressbuch: Kooperationen getrennt (partners_view/edit)
-- • Pharmazie: Bestand, Verkäufe, Kassenbuch, Sammelliste je einzeln ansehen/bearbeiten
-- • Ausrüstung: Pferde, Kutschen, Waffen je einzeln ansehen/verwalten
-- • Kündigungen: ansehen und bearbeiten getrennt
-- Bestehende Rollen werden automatisch umgestellt (niemand verliert etwas). Nach rights_v17.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit'
  ]::text[]
$$;

-- Rollen umstellen: alte Sammelrechte → neue Einzelrechte
do $$
declare r record; p text[]; n text[];
begin
  for r in select id, perms from public.arr_roles loop
    p := r.perms; n := p;
    if 'pharma_view' = any(p) then n := n || array['pstock_view','psale_view','pcollect_view']; end if;
    if 'pharma_edit' = any(p) then n := n || array['pstock_edit','psale_edit','pcollect_edit']; end if;
    if 'pharma_cash' = any(p) then n := n || array['pcash_view']; end if;
    if 'pharma_cash' = any(p) and 'pharma_edit' = any(p) then n := n || array['pcash_edit']; end if;
    if 'equip_view' = any(p) then n := n || array['horses_view','carriages_view','weapons_view']; end if;
    if 'equip_edit' = any(p) then n := n || array['horses_edit','carriages_edit','weapons_edit']; end if;
    if 'resign_manage' = any(p) then n := n || array['resign_view','resign_edit']; end if;
    if 'contacts_view' = any(p) then n := n || array['partners_view']; end if;
    if 'contacts_edit' = any(p) then n := n || array['partners_edit']; end if;
    if 'manage_cities' = any(p) then n := n || array['duty_settings']; end if;
    if 'profile_edit' = any(p) then n := n || array['duty_clock','duty_board','absence_self']; end if;
    n := array(select distinct x from unnest(n) x where x = any(public.arr_all_perms()));
    update public.arr_roles set perms = n where id = r.id;
  end loop;
end $$;

-- Datensätze: Rechte je Art
create or replace function public.arr_record_can(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select case p_kind
    when 'contact' then public.arr_can(case when p_write then 'contacts_edit' else 'contacts_view' end)
    when 'partner' then public.arr_can(case when p_write then 'partners_edit' else 'partners_view' end)
    when 'applicant' then public.arr_can(case when p_write then 'applicants_edit' else 'applicants_view' end)
    when 'resignation' then public.arr_can(case when p_write then 'resign_edit' else 'resign_view' end)
    when 'pharma_stock' then public.arr_can(case when p_write then 'pstock_edit' else 'pstock_view' end)
    when 'pharma_sale' then public.arr_can(case when p_write then 'psale_edit' else 'psale_view' end)
    when 'pharma_cash' then public.arr_can(case when p_write then 'pcash_edit' else 'pcash_view' end)
    when 'pharma_collect' then public.arr_can(case when p_write then 'pcollect_edit' else 'pcollect_view' end)
    when 'horse' then public.arr_can(case when p_write then 'horses_edit' else 'horses_view' end)
    when 'carriage' then public.arr_can(case when p_write then 'carriages_edit' else 'carriages_view' end)
    when 'weapon' then public.arr_can(case when p_write then 'weapons_edit' else 'weapons_view' end)
    when 'price' then public.arr_can(case when p_write then 'prices_edit' else 'prices_view' end)
    else false end
$$;

-- Einstempeln nur mit Recht (Ausstempeln geht immer, damit niemand im Dienst „hängen“ bleibt)
create or replace function public.arr_duty_start(p_city uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.arr_cities; did uuid;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if not public.arr_can('duty_clock') then raise exception 'Dir fehlt das Recht „Ein- und ausstempeln“.'; end if;
  select * into c from public.arr_cities where id = p_city;
  if not found then raise exception 'Diese Stadt gibt es nicht mehr – bitte neu laden.'; end if;
  update public.arr_duty set ended_at = now() where user_id = auth.uid() and ended_at is null;
  insert into public.arr_duty(user_id, city_id, city_name) values (auth.uid(), c.id, c.name) returning id into did;
  insert into public.arr_duty_seen(user_id, seen_at) values (auth.uid(), now())
  on conflict (user_id) do update set seen_at = excluded.seen_at;
  return did;
end;
$$;

-- Wer im Dienst ist, sieht nur, wer „duty_board“ hat (den eigenen Dienst sieht man immer)
drop policy if exists arr_duty_read on public.arr_duty;
create policy arr_duty_read on public.arr_duty for select to authenticated using (
  user_id = (select auth.uid())
  or ((select public.arr_is_active()) and (select public.arr_can('duty_board')) and ended_at is null)
  or (select public.arr_can('duty_log'))
);

create or replace function public.arr_save_duty_settings(p_on boolean, p_minutes int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('duty_settings') then raise exception 'Dir fehlt das Recht „Automatische Abmeldung einstellen“.'; end if;
  if p_minutes not in (5, 10, 15, 20) then raise exception 'Bitte 5, 10, 15 oder 20 Minuten wählen.'; end if;
  update public.arr_settings set duty_auto_off = coalesce(p_on, true), duty_timeout_min = p_minutes where id = 1;
  perform public.arr_log_add(case when coalesce(p_on, true) then 'hat die automatische Dienst-Abmeldung eingestellt:' else 'hat die automatische Dienst-Abmeldung ausgeschaltet' end,
    null, case when coalesce(p_on, true) then p_minutes || ' Minuten' end);
end;
$$;

create or replace function public.arr_set_absence(p_user uuid, p_until date, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user = auth.uid() then
    if not public.arr_can('absence_self') then raise exception 'Dir fehlt das Recht „Sich selbst abmelden“.'; end if;
  else
    if not public.arr_can('absence_others') then raise exception 'Dir fehlt das Recht „Abwesenheiten anderer setzen“.'; end if;
    if not public.arr_outranks(p_user) then raise exception 'Du kannst nur Benutzer unter deinem eigenen Rang bearbeiten.'; end if;
  end if;
  if p_until is not null and p_until > current_date + 365 then raise exception 'Bitte ein Datum innerhalb eines Jahres wählen.'; end if;
  update public.arr_profiles set absent_until = p_until,
    absent_reason = case when p_until is null then null else left(nullif(trim(coalesce(p_reason, '')), ''), 200) end
  where id = p_user;
  if not found then raise exception 'Benutzer wurde nicht gefunden.'; end if;
end;
$$;

-- ===== v19 =====
-- ÄRR Portal – Version 19: eigener Reiter „Abmeldungen“
-- • Tabelle arr_absences (mehrere Abmeldungen je Mitglied, von–bis, Grund)
-- • Rechte: absence_view (ansehen), absence_self (eigene erstellen/bearbeiten), absence_others (andere bearbeiten & für andere erstellen)
-- • Bisherige Abmeldung aus dem Profil wird übernommen. Nach rights_v18.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit'
  ]::text[]
$$;

create table if not exists public.arr_absences (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  date_from date not null,
  date_until date not null,
  reason text check (reason is null or char_length(reason) <= 200),
  created_at timestamptz not null default now(),
  created_by uuid references public.arr_profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  check (date_until >= date_from)
);
create index if not exists arr_absences_user_idx on public.arr_absences(user_id, date_until);

alter table public.arr_absences enable row level security;
revoke all on public.arr_absences from anon, authenticated;
grant select on public.arr_absences to authenticated;
drop policy if exists arr_absences_read on public.arr_absences;
create policy arr_absences_read on public.arr_absences for select to authenticated using (
  user_id = (select auth.uid()) or (select public.arr_can('absence_view'))
);

create or replace function public.arr_absence_check(p_user uuid)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_user = auth.uid() then
    if not (public.arr_can('absence_self') or public.arr_can('absence_others')) then raise exception 'Dir fehlt das Recht „Eigene Abmeldungen erstellen & bearbeiten“.'; end if;
  else
    if not public.arr_can('absence_others') then raise exception 'Dir fehlt das Recht „Abmeldungen anderer bearbeiten“.'; end if;
    if not public.arr_outranks(p_user) then raise exception 'Du kannst nur Abmeldungen von Benutzern unter deinem eigenen Rang bearbeiten.'; end if;
  end if;
end;
$$;

create or replace function public.arr_save_absence(p_id uuid, p_user uuid, p_from date, p_until date, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare rid uuid; old_user uuid;
begin
  if p_user is null or p_from is null or p_until is null then raise exception 'Bitte Mitglied, Von und Bis angeben.'; end if;
  if p_until < p_from then raise exception '„Bis“ darf nicht vor „Von“ liegen.'; end if;
  if p_until > current_date + 365 then raise exception 'Bitte ein Ende innerhalb eines Jahres wählen.'; end if;
  if p_from < current_date - 365 then raise exception 'Der Beginn liegt zu weit in der Vergangenheit.'; end if;
  if not exists (select 1 from public.arr_profiles where id = p_user and status in ('active','invited')) then raise exception 'Benutzer wurde nicht gefunden.'; end if;
  perform public.arr_absence_check(p_user);
  if p_id is null then
    insert into public.arr_absences(user_id, date_from, date_until, reason, created_by)
    values (p_user, p_from, p_until, left(nullif(trim(coalesce(p_reason, '')), ''), 200), auth.uid()) returning id into rid;
  else
    select user_id into old_user from public.arr_absences where id = p_id;
    if old_user is null then raise exception 'Diese Abmeldung gibt es nicht mehr – bitte neu laden.'; end if;
    perform public.arr_absence_check(old_user);
    update public.arr_absences set user_id = p_user, date_from = p_from, date_until = p_until,
      reason = left(nullif(trim(coalesce(p_reason, '')), ''), 200), updated_at = now() where id = p_id returning id into rid;
  end if;
  if p_user <> auth.uid() then
    perform public.arr_log_add('hat eine Abmeldung eingetragen für', p_user, to_char(p_from, 'DD.MM.') || ' – ' || to_char(p_until, 'DD.MM.YYYY'));
  end if;
  return rid;
end;
$$;

create or replace function public.arr_delete_absence(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare u uuid;
begin
  select user_id into u from public.arr_absences where id = p_id;
  if u is null then raise exception 'Diese Abmeldung gibt es nicht mehr.'; end if;
  perform public.arr_absence_check(u);
  delete from public.arr_absences where id = p_id;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_absence_check(uuid)','arr_save_absence(uuid,uuid,date,date,text)','arr_delete_absence(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_absences') then
    alter publication supabase_realtime add table public.arr_absences;
  end if;
end $$;

-- Bisherige Abmeldungen aus dem Profil übernehmen
insert into public.arr_absences(user_id, date_from, date_until, reason, created_by)
select id, least(current_date, absent_until), absent_until, absent_reason, id from public.arr_profiles p
where absent_until is not null and absent_until >= current_date
  and not exists (select 1 from public.arr_absences a where a.user_id = p.id);

-- Rechte: wer bisher Mitglieder sehen konnte, darf Abmeldungen sehen
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['absence_view']) x)
where ('members_view' = any(perms) or 'absence_others' = any(perms)) and not 'absence_view' = any(perms);

-- ===== v20 =====
-- ÄRR Portal – Version 20: Menü „Zusammenarbeit“ sortieren (Recht manage_nav). Nach rights_v19.sql ausführen.
create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit'
  ]::text[]
$$;

alter table public.arr_settings add column if not exists nav_order text[] not null default '{}';
create or replace function public.arr_save_nav_order(p_order text[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('manage_nav') then raise exception 'Dir fehlt das Recht „Menü sortieren“.'; end if;
  if p_order is null or cardinality(p_order) > 40 or exists (select 1 from unnest(p_order) x where x !~ '^[a-z]{1,30}$') then
    raise exception 'Ungültige Reihenfolge.'; end if;
  update public.arr_settings set nav_order = p_order where id = 1;
  perform public.arr_log_add('hat die Reihenfolge im Menü „Zusammenarbeit“ geändert', null, null);
end;
$$;
revoke all on function public.arr_save_nav_order(text[]) from public, anon;
grant execute on function public.arr_save_nav_order(text[]) to authenticated;
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['manage_nav']) x)
where 'manage_roles' = any(perms) and not 'manage_nav' = any(perms);

-- ===== v21: Rezepte & Mindestbesetzung =====
-- ÄRR Portal – Version 21: Pharmazie-Rezepte (precipe_view/edit) und Praxis-Mindestbesetzung je Stadt. Nach rights_v20.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit'
  ]::text[]
$$;

alter table public.arr_records drop constraint if exists arr_records_kind_check;
alter table public.arr_records add constraint arr_records_kind_check check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon','price','recipe'));

create or replace function public.arr_record_can(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select case p_kind
    when 'contact' then public.arr_can(case when p_write then 'contacts_edit' else 'contacts_view' end)
    when 'partner' then public.arr_can(case when p_write then 'partners_edit' else 'partners_view' end)
    when 'applicant' then public.arr_can(case when p_write then 'applicants_edit' else 'applicants_view' end)
    when 'resignation' then public.arr_can(case when p_write then 'resign_edit' else 'resign_view' end)
    when 'pharma_stock' then public.arr_can(case when p_write then 'pstock_edit' else 'pstock_view' end)
    when 'pharma_sale' then public.arr_can(case when p_write then 'psale_edit' else 'psale_view' end)
    when 'pharma_cash' then public.arr_can(case when p_write then 'pcash_edit' else 'pcash_view' end)
    when 'pharma_collect' then public.arr_can(case when p_write then 'pcollect_edit' else 'pcollect_view' end)
    when 'horse' then public.arr_can(case when p_write then 'horses_edit' else 'horses_view' end)
    when 'carriage' then public.arr_can(case when p_write then 'carriages_edit' else 'carriages_view' end)
    when 'weapon' then public.arr_can(case when p_write then 'weapons_edit' else 'weapons_view' end)
    when 'recipe' then public.arr_can(case when p_write then 'precipe_edit' else 'precipe_view' end)
    when 'price' then public.arr_can(case when p_write then 'prices_edit' else 'prices_view' end)
    else false end
$$;

-- Wer den Pharmazie-Bestand sehen/bearbeiten darf, bekommt die Rezepte dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['precipe_view']) x) where 'pstock_view' = any(perms) and not 'precipe_view' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['precipe_edit']) x) where 'pstock_edit' = any(perms) and not 'precipe_edit' = any(perms);

-- Mindestbesetzung je Stadt
alter table public.arr_cities add column if not exists min_staff int not null default 0;
alter table public.arr_cities drop constraint if exists arr_cities_min_staff_check;
alter table public.arr_cities add constraint arr_cities_min_staff_check check (min_staff between 0 and 20);
create or replace function public.arr_set_city_min(p_id uuid, p_min int)
returns void language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.arr_can('manage_cities') then raise exception 'Dir fehlt das Recht „Städte verwalten“.'; end if;
  if p_min is null or p_min < 0 or p_min > 20 then raise exception 'Bitte eine Zahl von 0 bis 20 angeben.'; end if;
  update public.arr_cities set min_staff = p_min where id = p_id returning name into n;
  if n is null then raise exception 'Diese Stadt gibt es nicht mehr – bitte neu laden.'; end if;
  perform public.arr_log_add('hat die Mindestbesetzung geändert:', null, n || ' → ' || p_min);
end;
$$;
revoke all on function public.arr_set_city_min(uuid, int) from public, anon;
grant execute on function public.arr_set_city_min(uuid, int) to authenticated;

-- Rezepte aus dem Dienstblatt (nur wenn noch leer)
insert into public.arr_records(kind,data,sort) select * from (values
('recipe','{"name": "Ärztedokument", "yield": 1, "ingredients": [{"qty": 1, "item": "Schreibpapier"}], "cost": 1.0, "note": "Schreibpapier im Gemischtwarenladen kaufen"}'::jsonb,1),
('recipe','{"name": "Druckverband", "yield": 1, "ingredients": [{"qty": 2, "item": "Stoff"}], "cost": 6.0}'::jsonb,2),
('recipe','{"name": "Schlangenantidot", "yield": 1, "ingredients": [{"qty": 1, "item": "Schlangengift"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 1, "item": "Kamille"}, {"qty": 1, "item": "Indianer Seide"}], "cost": 2.45}'::jsonb,3),
('recipe','{"name": "Morphintabletten", "yield": 5, "ingredients": [{"qty": 2, "item": "Schlafmohn"}, {"qty": 1, "item": "Schwefelpulver"}, {"qty": 1, "item": "Nitrit Pulver"}, {"qty": 1, "item": "Speisesalz"}], "cost": 2.0}'::jsonb,4),
('recipe','{"name": "ASS-Tabletten", "yield": 5, "ingredients": [{"qty": 1, "item": "Schwefelpulver"}, {"qty": 1, "item": "Cannabis"}, {"qty": 1, "item": "Kamille"}, {"qty": 1, "item": "Salbei"}, {"qty": 1, "item": "Nitrit Pulver"}], "cost": 2.9}'::jsonb,5),
('recipe','{"name": "Fenchelsalbeitee", "yield": 1, "ingredients": [{"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 1, "item": "Fenchel"}, {"qty": 1, "item": "Salbei"}, {"qty": 1, "item": "Bienenhonig"}], "cost": 3.15}'::jsonb,6),
('recipe','{"name": "Medizin Zigarette", "yield": 1, "ingredients": [{"qty": 1, "item": "Zigaretten"}, {"qty": 1, "item": "Kokablatt"}], "cost": 1.7}'::jsonb,7),
('recipe','{"name": "Immuntonikum", "yield": 1, "ingredients": [{"qty": 5, "item": "Schwefelpulver"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 3, "item": "Heidelbeere"}, {"qty": 1, "item": "Spritzen"}], "cost": 6.05}'::jsonb,8),
('recipe','{"name": "Vitamin-Serum", "yield": 1, "ingredients": [{"qty": 5, "item": "Schwefelpulver"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 3, "item": "Heidelbeere"}, {"qty": 1, "item": "Spritzen"}], "cost": 6.05}'::jsonb,9),
('recipe','{"name": "Aufbautonikum", "yield": 1, "ingredients": [{"qty": 5, "item": "Schwefelpulver"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 3, "item": "Heidelbeere"}, {"qty": 1, "item": "Spritzen"}], "cost": 6.05}'::jsonb,10),
('recipe','{"name": "Tierfutter", "yield": 1, "ingredients": [{"qty": 2, "item": "Mais"}, {"qty": 2, "item": "Wildfleisch"}], "cost": 0.6}'::jsonb,11),
('recipe','{"name": "Tierwasser", "yield": 1, "ingredients": [{"qty": 1, "item": "Sauberes Trinkwasser"}], "cost": 0.85}'::jsonb,12),
('recipe','{"name": "Verbandskit für Hunde", "yield": 1, "ingredients": [{"qty": 2, "item": "Bandagen"}], "cost": 12.0}'::jsonb,13),
('recipe','{"name": "Kamilletee", "yield": 1, "ingredients": [{"qty": 1, "item": "Kamille"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 1, "item": "Bienenhonig"}], "cost": 2.75}'::jsonb,14),
('recipe','{"name": "Minzetee", "yield": 1, "ingredients": [{"qty": 1, "item": "Wilde Minze"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 1, "item": "Bienenhonig"}], "cost": 2.75}'::jsonb,15),
('recipe','{"name": "Seife", "yield": 1, "ingredients": [{"qty": 1, "item": "Nitrit Pulver"}, {"qty": 1, "item": "Schwefelpulver"}, {"qty": 1, "item": "Salbei"}, {"qty": 1, "item": "Agave"}], "cost": 2.5}'::jsonb,16),
('recipe','{"name": "Heilsalbe", "yield": 1, "ingredients": [{"qty": 2, "item": "Kaktuspulver"}, {"qty": 1, "item": "Agave"}, {"qty": 1, "item": "Salbei"}], "cost": 2.8}'::jsonb,17),
('recipe','{"name": "Bandagen", "yield": 1, "ingredients": [{"qty": 2, "item": "Stoff"}], "cost": 6.0}'::jsonb,18),
('recipe','{"name": "Hustensaft", "yield": 1, "ingredients": [{"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 2, "item": "Kamille"}, {"qty": 1, "item": "Fenchel"}, {"qty": 1, "item": "Salbei"}, {"qty": 2, "item": "Wilde Minze"}], "cost": 3.25}'::jsonb,19),
('recipe','{"name": "Medizin", "yield": 1, "ingredients": [{"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 2, "item": "Agave"}, {"qty": 2, "item": "Salbei"}], "cost": 2.45}'::jsonb,20),
('recipe','{"name": "Sauberes Trinkwasser", "yield": 1, "ingredients": [{"qty": 1, "item": "Leere Flasche"}, {"qty": 1, "item": "Wasser"}], "cost": 0.65}'::jsonb,21)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='recipe');

-- ===== v22 =====
-- ÄRR Portal – Version 22
-- • Standardrolle automatisch beim Aktivieren eines Einladungslinks
-- • Herstellen (Rezept → Lager) und Verkauf mit Preisliste (Lager + Kassenbuch)
-- • Dienststatistik (Recht duty_stats)
-- • Sicherheit/Leistung: interne Hilfsfunktion gesperrt, fehlende Indizes ergänzt
-- Nach rights_v21.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats'
  ]::text[]
$$;

-- 1) Standardrolle beim Aktivieren (eingeladen → aktiv)
create or replace function public.arr_give_default_role()
returns trigger language plpgsql security definer set search_path = '' as $$
declare rid uuid;
begin
  if old.status = 'invited' and new.status = 'active' and not exists (select 1 from public.arr_member_roles where user_id = new.id) then
    select id into rid from public.arr_roles where is_default limit 1;
    if rid is not null then insert into public.arr_member_roles(user_id, role_id) values (new.id, rid) on conflict do nothing; end if;
  end if;
  return new;
end;
$$;
revoke all on function public.arr_give_default_role() from public, anon, authenticated;
drop trigger if exists arr_profiles_default_role on public.arr_profiles;
create trigger arr_profiles_default_role after update of status on public.arr_profiles
for each row execute function public.arr_give_default_role();
-- Mitarbeiter als Standardrolle, falls noch keine festgelegt ist
update public.arr_roles set is_default = true where name = 'Mitarbeiter' and not exists (select 1 from public.arr_roles where is_default);

-- Hilfen für Lager
create or replace function public.arr_norm(p text) returns text language sql immutable set search_path = '' as $$
  select regexp_replace(lower(coalesce(p, '')), '[^a-z0-9äöüß]', '', 'g')
$$;
create or replace function public.arr_num(p text) returns numeric language sql immutable set search_path = '' as $$
  select case when replace(trim(coalesce(p, '')), ',', '.') ~ '^-?[0-9]+(\.[0-9]+)?$' then replace(trim(p), ',', '.')::numeric end
$$;
create or replace function public.arr_fmt_num(n numeric) returns text language sql immutable set search_path = '' as $$
  select case when n = trunc(n) then trunc(n)::text else replace(trim(to_char(n, 'FM999999990.##')), '.', ',') end
$$;

-- 3) Herstellen: Zutaten vom Lager abziehen, Produkt dazubuchen
create or replace function public.arr_produce(p_recipe uuid, p_times int, p_force boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.arr_records; ing jsonb; st public.arr_records; have numeric; need numeric; short text[] := '{}'; used text[] := '{}'; skipped text[] := '{}';
  out_n numeric; prod public.arr_records; me text;
begin
  if not public.arr_can('pharma_produce') then raise exception 'Dir fehlt das Recht „Herstellen (Lager buchen)“.'; end if;
  if p_times is null or p_times < 1 or p_times > 10000 then raise exception 'Bitte eine Anzahl von 1 bis 10000 angeben.'; end if;
  select * into r from public.arr_records where id = p_recipe and kind = 'recipe';
  if not found then raise exception 'Rezept nicht gefunden – bitte neu laden.'; end if;
  -- Prüfen
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    need := coalesce((ing->>'qty')::numeric, 1) * p_times;
    select * into st from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(ing->>'item') limit 1;
    have := public.arr_num(st.data->>'amount');
    if st.id is null or have is null then skipped := skipped || (ing->>'item'); continue; end if;
    if have < need then short := short || (ing->>'item' || ' (' || public.arr_fmt_num(have) || ' von ' || public.arr_fmt_num(need) || ')'); end if;
  end loop;
  if cardinality(short) > 0 and not coalesce(p_force, false) then
    return jsonb_build_object('ok', false, 'short', to_jsonb(short));
  end if;
  -- Buchen
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    need := coalesce((ing->>'qty')::numeric, 1) * p_times;
    select * into st from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(ing->>'item') limit 1 for update;
    have := public.arr_num(st.data->>'amount');
    if st.id is null or have is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - need, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
    used := used || (public.arr_fmt_num(need) || '× ' || (ing->>'item'));
  end loop;
  out_n := coalesce((r.data->>'yield')::numeric, 1) * p_times;
  select * into prod from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(r.data->>'name') limit 1 for update;
  if prod.id is null then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_stock', jsonb_build_object('name', r.data->>'name', 'amount', public.arr_fmt_num(out_n)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_stock'), 0) + 1, auth.uid(), auth.uid());
  else
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(coalesce(public.arr_num(prod.data->>'amount'), 0) + out_n)), updated_at = now(), updated_by = auth.uid() where id = prod.id;
  end if;
  perform public.arr_log_add('hat hergestellt:', null, public.arr_fmt_num(out_n) || '× ' || (r.data->>'name'));
  return jsonb_build_object('ok', true, 'made', out_n, 'used', to_jsonb(used), 'skipped', to_jsonb(skipped), 'short', to_jsonb(short));
end;
$$;

-- 4) Verkauf mit Preisliste: Verkauf eintragen, Lager abziehen, Kassenbuch buchen
create or replace function public.arr_sell(p_price uuid, p_qty int, p_buyer text, p_stock uuid, p_cash boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare pr public.arr_records; st public.arr_records; total numeric; have numeric; me text; d text := to_char(now() at time zone 'Europe/Berlin', 'DD.MM.'); new_amount text;
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  if p_qty is null or p_qty < 1 or p_qty > 10000 then raise exception 'Bitte eine Menge von 1 bis 10000 angeben.'; end if;
  select * into pr from public.arr_records where id = p_price and kind = 'price';
  if not found then raise exception 'Preis nicht gefunden – bitte neu laden.'; end if;
  if coalesce(p_cash, false) and not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  if p_stock is not null and not public.arr_can('pstock_edit') then raise exception 'Dir fehlt das Recht „Bestand bearbeiten“.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  total := round(coalesce((pr.data->>'price')::numeric, 0) * p_qty, 2);
  insert into public.arr_records(kind, data, sort, created_by, updated_by)
  values ('pharma_sale', jsonb_strip_nulls(jsonb_build_object('date', d, 'product', pr.data->>'name', 'qty', p_qty::text, 'buyer', nullif(left(trim(coalesce(p_buyer, '')), 80), ''), 'doctor', me, 'total', total)),
    coalesce((select max(sort) from public.arr_records where kind = 'pharma_sale'), 0) + 1, auth.uid(), auth.uid());
  if p_stock is not null then
    select * into st from public.arr_records where id = p_stock and kind = 'pharma_stock' for update;
    have := public.arr_num(st.data->>'amount');
    if st.id is not null and have is not null then
      new_amount := public.arr_fmt_num(greatest(have - p_qty, 0));
      update public.arr_records set data = data || jsonb_build_object('amount', new_amount), updated_at = now(), updated_by = auth.uid() where id = st.id;
    end if;
  end if;
  if coalesce(p_cash, false) and total > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('date', d, 'staff', me, 'party', nullif(left(trim(coalesce(p_buyer, '')), 80), ''), 'accepted', me,
      'item', p_qty || 'x ' || (pr.data->>'name') || ' (Verkauf)', 'delivered', true, 'paid', true, 'income', total)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid());
  end if;
  return jsonb_build_object('total', total, 'stock', st.data->>'name', 'new_amount', new_amount);
end;
$$;

-- 5) Dienststatistik
create or replace function public.arr_duty_stats(p_from timestamptz, p_to timestamptz)
returns table(user_id uuid, seconds bigint, shifts int, last_duty timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id,
    coalesce(sum(extract(epoch from (least(coalesce(d.ended_at, now()), p_to) - greatest(d.started_at, p_from))))
      filter (where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from), 0)::bigint,
    count(d.id) filter (where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from)::int,
    max(coalesce(d.ended_at, now()))
  from public.arr_profiles p left join public.arr_duty d on d.user_id = p.id
  where public.arr_can('duty_stats') and p.status = 'active'
  group by p.id
$$;

do $$ declare f text; begin
  foreach f in array array['arr_produce(uuid,int,boolean)','arr_sell(uuid,int,text,uuid,boolean)','arr_duty_stats(timestamptz,timestamptz)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.arr_norm(text), public.arr_num(text), public.arr_fmt_num(numeric) from public, anon;
grant execute on function public.arr_norm(text), public.arr_num(text), public.arr_fmt_num(numeric) to authenticated;

-- Rechte verteilen
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['pharma_produce']) x) where 'pstock_edit' = any(perms) and 'precipe_view' = any(perms) and not 'pharma_produce' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['duty_stats']) x) where 'duty_log' = any(perms) and not 'duty_stats' = any(perms);

-- 10) Sicherheit & Leistung
revoke execute on function public.arr_absence_check(uuid) from authenticated;
create index if not exists arr_duty_city_idx on public.arr_duty(city_id);
create index if not exists arr_duty_user_time_idx on public.arr_duty(user_id, started_at);
create index if not exists arr_absences_created_by_idx on public.arr_absences(created_by);
create index if not exists arr_access_links_created_by_idx on public.arr_access_links(created_by);
create index if not exists arr_book_entries_updated_by_idx on public.arr_book_entries(updated_by);
create index if not exists arr_medications_updated_by_idx on public.arr_medications(updated_by);
create index if not exists arr_records_created_by_idx on public.arr_records(created_by);
create index if not exists arr_records_updated_by_idx on public.arr_records(updated_by);

-- ===== v23 =====
-- ÄRR Portal – Version 23: automatische Hinweise, Monatsbericht. Nach rights_v22.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf'
  ]::text[]
$$;

alter table public.arr_settings add column if not exists alert_stock boolean not null default true;
alter table public.arr_settings add column if not exists alert_absence boolean not null default true;
alter table public.arr_settings add column if not exists alert_staff_min int not null default 30;
alter table public.arr_settings drop constraint if exists arr_settings_alert_staff_min_check;
alter table public.arr_settings add constraint arr_settings_alert_staff_min_check check (alert_staff_min between 0 and 600);

-- Empfänger der Hinweise
create or replace function public.arr_alert_users(p_except uuid default null)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(p.id), '{}') from public.arr_profiles p
  where p.status = 'active' and p.id is distinct from p_except and (p.is_owner or 'alerts_receive' = any(public.arr_perms_of(p.id)))
$$;
create or replace function public.arr_alert(p_title text, p_body text, p_link text, p_except uuid default null)
returns void language sql security definer set search_path = '' as $$
  select public.arr_notify_users(public.arr_alert_users(p_except), 'alert', p_title, p_body, p_link)
$$;
revoke all on function public.arr_alert_users(uuid), public.arr_alert(text, text, text, uuid) from public, anon, authenticated;

-- a) Lager unter Soll
create or replace function public.arr_stock_alert()
returns trigger language plpgsql security definer set search_path = '' as $$
declare t numeric := public.arr_num(new.data->>'target'); a numeric := public.arr_num(new.data->>'amount'); oa numeric;
begin
  if new.kind <> 'pharma_stock' or t is null or a is null or a >= t then return new; end if;
  if not coalesce((select alert_stock from public.arr_settings where id = 1), true) then return new; end if;
  if tg_op = 'UPDATE' then
    oa := public.arr_num(old.data->>'amount');
    if oa is not null and oa < coalesce(public.arr_num(old.data->>'target'), t) then return new; end if;
  end if;
  perform public.arr_alert('Lager unter Soll: ' || (new.data->>'name'),
    'Bestand ' || public.arr_fmt_num(a) || ' von ' || public.arr_fmt_num(t) || ' – bitte nachbestellen.', 'pharma', null);
  return new;
end;
$$;
revoke all on function public.arr_stock_alert() from public, anon, authenticated;
drop trigger if exists arr_records_stock_alert on public.arr_records;
create trigger arr_records_stock_alert after insert or update of data on public.arr_records
for each row execute function public.arr_stock_alert();

-- b) Abmeldung eingetragen
create or replace function public.arr_absence_alert()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not coalesce((select alert_absence from public.arr_settings where id = 1), true) then return new; end if;
  perform public.arr_alert('Abmeldung: ' || coalesce((select display_name from public.arr_profiles where id = new.user_id), 'Mitglied'),
    to_char(new.date_from, 'DD.MM.') || ' – ' || to_char(new.date_until, 'DD.MM.YYYY') || coalesce(' · ' || new.reason, ''), 'absences', new.user_id);
  return new;
end;
$$;
revoke all on function public.arr_absence_alert() from public, anon, authenticated;
drop trigger if exists arr_absences_alert on public.arr_absences;
create trigger arr_absences_alert after insert on public.arr_absences
for each row execute function public.arr_absence_alert();

-- c) Praxis unterbesetzt (Prüfung jede Minute)
create table if not exists public.arr_city_alerts (
  city_id uuid primary key references public.arr_cities(id) on delete cascade,
  under_since timestamptz not null default now(),
  notified boolean not null default false
);
alter table public.arr_city_alerts enable row level security;
revoke all on public.arr_city_alerts from anon, authenticated;

create or replace function public.arr_staff_check()
returns void language plpgsql security definer set search_path = '' as $$
declare lim int := coalesce((select alert_staff_min from public.arr_settings where id = 1), 30); c record;
begin
  -- Städte, die (wieder) ausreichend besetzt sind oder keine Vorgabe haben, zurücksetzen
  delete from public.arr_city_alerts a using public.arr_cities ci
  where ci.id = a.city_id and (ci.min_staff = 0 or (select count(*) from public.arr_duty d where d.city_id = ci.id and d.ended_at is null) >= ci.min_staff);
  for c in select ci.id, ci.name, ci.min_staff, (select count(*) from public.arr_duty d where d.city_id = ci.id and d.ended_at is null) n
           from public.arr_cities ci where ci.min_staff > 0 loop
    if c.n >= c.min_staff then continue; end if;
    insert into public.arr_city_alerts(city_id) values (c.id) on conflict do nothing;
    if lim > 0 and exists (select 1 from public.arr_city_alerts where city_id = c.id and not notified and under_since <= now() - make_interval(mins => lim)) then
      update public.arr_city_alerts set notified = true where city_id = c.id;
      perform public.arr_alert('Praxis unterbesetzt: ' || c.name,
        c.n || ' von ' || c.min_staff || ' im Dienst – seit über ' || lim || ' Minuten.', 'overview', null);
    end if;
  end loop;
end;
$$;
revoke all on function public.arr_staff_check() from public, anon, authenticated;
do $$ begin
  if exists (select 1 from cron.job where jobname = 'arr-staff-check') then perform cron.unschedule('arr-staff-check'); end if;
  perform cron.schedule('arr-staff-check', '* * * * *', 'select public.arr_staff_check()');
end $$;

create or replace function public.arr_save_alert_settings(p_stock boolean, p_absence boolean, p_staff_min int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('alerts_settings') then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  if p_staff_min is null or p_staff_min < 0 or p_staff_min > 600 then raise exception 'Bitte 0 bis 600 Minuten angeben.'; end if;
  update public.arr_settings set alert_stock = coalesce(p_stock, true), alert_absence = coalesce(p_absence, true), alert_staff_min = p_staff_min where id = 1;
  perform public.arr_log_add('hat die automatischen Hinweise eingestellt', null, null);
end;
$$;

-- Monatsbericht: Herstellungen aus dem Protokoll
create or replace function public.arr_report_production(p_from timestamptz, p_to timestamptz)
returns table(created_at timestamptz, actor text, detail text)
language sql stable security definer set search_path = '' as $$
  select l.created_at, coalesce(p.display_name, '–'), l.detail from public.arr_log l left join public.arr_profiles p on p.id = l.actor
  where public.arr_can('report_pdf') and l.action = 'hat hergestellt:' and l.created_at >= p_from and l.created_at < p_to
  order by l.created_at
$$;

-- Dienststatistik auch für den Monatsbericht
create or replace function public.arr_duty_stats(p_from timestamptz, p_to timestamptz)
returns table(user_id uuid, seconds bigint, shifts int, last_duty timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id,
    coalesce(sum(extract(epoch from (least(coalesce(d.ended_at, now()), p_to) - greatest(d.started_at, p_from))))
      filter (where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from), 0)::bigint,
    count(d.id) filter (where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from)::int,
    max(coalesce(d.ended_at, now()))
  from public.arr_profiles p left join public.arr_duty d on d.user_id = p.id
  where (public.arr_can('duty_stats') or public.arr_can('report_pdf')) and p.status = 'active'
  group by p.id
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_alert_settings(boolean,boolean,int)','arr_report_production(timestamptz,timestamptz)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

update public.arr_roles set perms = array(select distinct x from unnest(perms || array['alerts_receive','alerts_settings','report_pdf']) x)
where 'manage_roles' = any(perms) and 'duty_log' = any(perms);

-- ===== v24 =====
-- ÄRR Portal – Version 24: eigene Übersicht je Benutzer (Kachel-Layout). Nach rights_v23.sql ausführen.
alter table public.arr_profiles add column if not exists dashboard jsonb;
alter table public.arr_profiles drop constraint if exists arr_profiles_dashboard_check;
alter table public.arr_profiles add constraint arr_profiles_dashboard_check check (dashboard is null or (jsonb_typeof(dashboard) = 'array' and pg_column_size(dashboard) < 6000));
create or replace function public.arr_save_dashboard(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if p is not null and (jsonb_typeof(p) <> 'array' or jsonb_array_length(p) > 40 or pg_column_size(p) >= 6000) then raise exception 'Ungültiges Layout.'; end if;
  update public.arr_profiles set dashboard = p where id = auth.uid();
end;
$$;
revoke all on function public.arr_save_dashboard(jsonb) from public, anon;
grant execute on function public.arr_save_dashboard(jsonb) to authenticated;

-- ===== v25 =====
-- ÄRR Portal – Version 25: Notizzettel, Geburtstage und letzte Herstellungen für die Übersichts-Kacheln. Nach rights_v24.sql ausführen.
create table if not exists public.arr_notes (
  user_id uuid primary key references public.arr_profiles(id) on delete cascade,
  body text not null default '' check (char_length(body) <= 4000),
  updated_at timestamptz not null default now()
);
alter table public.arr_notes enable row level security;
revoke all on public.arr_notes from anon, authenticated;
grant select on public.arr_notes to authenticated;
drop policy if exists arr_notes_own on public.arr_notes;
create policy arr_notes_own on public.arr_notes for select to authenticated using (user_id = (select auth.uid()));

create or replace function public.arr_save_note(p_body text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if char_length(coalesce(p_body, '')) > 4000 then raise exception 'Die Notiz ist zu lang (max. 4000 Zeichen).'; end if;
  insert into public.arr_notes(user_id, body, updated_at) values (auth.uid(), coalesce(p_body, ''), now())
  on conflict (user_id) do update set body = excluded.body, updated_at = now();
end;
$$;

create or replace function public.arr_birthdays()
returns table(user_id uuid, day int, month int)
language sql stable security definer set search_path = '' as $$
  select d.user_id, extract(day from d.birthday)::int, extract(month from d.birthday)::int
  from public.arr_member_admin_details d join public.arr_profiles p on p.id = d.user_id and p.status = 'active'
  where public.arr_can('members_view') and d.birthday is not null
$$;

create or replace function public.arr_recent_production(p_limit int default 6)
returns table(created_at timestamptz, actor text, detail text)
language sql stable security definer set search_path = '' as $$
  select l.created_at, coalesce(p.display_name, '–'), l.detail from public.arr_log l left join public.arr_profiles p on p.id = l.actor
  where (public.arr_can('pstock_view') or public.arr_can('pharma_produce')) and l.action = 'hat hergestellt:'
  order by l.created_at desc limit least(greatest(coalesce(p_limit, 6), 1), 20)
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_note(text)','arr_birthdays()','arr_recent_production(int)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;


-- ÄRR Portal – Version 26: Notizzettel/Geburtstage/Herstellungen (aus v25), Wichtige Hinweise, wiederkehrende Besprechungen. Nach rights_v24.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit'
  ]::text[]
$$;

create table if not exists public.arr_notes (
  user_id uuid primary key references public.arr_profiles(id) on delete cascade,
  body text not null default '' check (char_length(body) <= 4000),
  updated_at timestamptz not null default now()
);
alter table public.arr_notes enable row level security;
revoke all on public.arr_notes from anon, authenticated;
grant select on public.arr_notes to authenticated;
drop policy if exists arr_notes_own on public.arr_notes;
create policy arr_notes_own on public.arr_notes for select to authenticated using (user_id = (select auth.uid()));

create or replace function public.arr_save_note(p_body text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if char_length(coalesce(p_body, '')) > 4000 then raise exception 'Die Notiz ist zu lang (max. 4000 Zeichen).'; end if;
  insert into public.arr_notes(user_id, body, updated_at) values (auth.uid(), coalesce(p_body, ''), now())
  on conflict (user_id) do update set body = excluded.body, updated_at = now();
end;
$$;

create or replace function public.arr_birthdays()
returns table(user_id uuid, day int, month int)
language sql stable security definer set search_path = '' as $$
  select d.user_id, extract(day from d.birthday)::int, extract(month from d.birthday)::int
  from public.arr_member_admin_details d join public.arr_profiles p on p.id = d.user_id and p.status = 'active'
  where public.arr_can('members_view') and d.birthday is not null
$$;

create or replace function public.arr_recent_production(p_limit int default 6)
returns table(created_at timestamptz, actor text, detail text)
language sql stable security definer set search_path = '' as $$
  select l.created_at, coalesce(p.display_name, '–'), l.detail from public.arr_log l left join public.arr_profiles p on p.id = l.actor
  where (public.arr_can('pstock_view') or public.arr_can('pharma_produce')) and l.action = 'hat hergestellt:'
  order by l.created_at desc limit least(greatest(coalesce(p_limit, 6), 1), 20)
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_note(text)','arr_birthdays()','arr_recent_production(int)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;


-- Wichtige Hinweise (Datensatz-Art „notice“)
alter table public.arr_records drop constraint if exists arr_records_kind_check;
alter table public.arr_records add constraint arr_records_kind_check check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon','price','recipe','notice'));

create or replace function public.arr_record_can(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select case p_kind
    when 'contact' then public.arr_can(case when p_write then 'contacts_edit' else 'contacts_view' end)
    when 'partner' then public.arr_can(case when p_write then 'partners_edit' else 'partners_view' end)
    when 'applicant' then public.arr_can(case when p_write then 'applicants_edit' else 'applicants_view' end)
    when 'resignation' then public.arr_can(case when p_write then 'resign_edit' else 'resign_view' end)
    when 'pharma_stock' then public.arr_can(case when p_write then 'pstock_edit' else 'pstock_view' end)
    when 'pharma_sale' then public.arr_can(case when p_write then 'psale_edit' else 'psale_view' end)
    when 'pharma_cash' then public.arr_can(case when p_write then 'pcash_edit' else 'pcash_view' end)
    when 'pharma_collect' then public.arr_can(case when p_write then 'pcollect_edit' else 'pcollect_view' end)
    when 'horse' then public.arr_can(case when p_write then 'horses_edit' else 'horses_view' end)
    when 'carriage' then public.arr_can(case when p_write then 'carriages_edit' else 'carriages_view' end)
    when 'weapon' then public.arr_can(case when p_write then 'weapons_edit' else 'weapons_view' end)
    when 'recipe' then public.arr_can(case when p_write then 'precipe_edit' else 'precipe_view' end)
    when 'notice' then public.arr_can(case when p_write then 'notice_edit' else 'notice_view' end)
    when 'price' then public.arr_can(case when p_write then 'prices_edit' else 'prices_view' end)
    else false end
$$;

update public.arr_roles set perms = array(select distinct x from unnest(perms || array['notice_view']) x) where ('profile_edit' = any(perms) or 'members_view' = any(perms)) and not 'notice_view' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['notice_edit']) x) where 'manage_roles' = any(perms) and not 'notice_edit' = any(perms);

insert into public.arr_records(kind,data,sort) select * from (values
('notice','{"title": "Feldübungen", "text": "Nur wenn mindestens 3 Ärzte im Dienst sind!"}'::jsonb,1),
('notice','{"title": "Natives", "text": "Nicht mit einer Spritze aufwecken, sondern mit Riechsalz. Allgemein keine Medikation mit Alkohol, sondern zurück auf Kräutermedizin."}'::jsonb,2),
('notice','{"title": "Sheriff-Patrouillen", "text": "Sind möglich – dafür kann auch die Praxis geschlossen sein."}'::jsonb,3),
('notice','{"title": "Patrouillen", "text": "Sind in jeder Praxis möglich mit der Ärztekutsche. Die Kutsche ist bei den Oberärzten, diese leiten die Patrouillen."}'::jsonb,4),
('notice','{"title": "Gebiete", "text": "Die Gebiete für die jeweiligen Patrouillen sind bei den Oberärzten bekannt zu geben."}'::jsonb,5)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='notice');

-- Wiederkehrende Termine (n-ter Wochentag im Monat)
create table if not exists public.arr_event_series (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 120),
  nth smallint not null check (nth between 1 and 5),
  weekday smallint not null check (weekday between 0 and 6),
  at_time time not null,
  duration_min int not null default 60 check (duration_min between 0 and 1440),
  location text check (location is null or char_length(location) <= 120),
  description text check (description is null or char_length(description) <= 3000),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.arr_event_series enable row level security;
revoke all on public.arr_event_series from anon, authenticated;
alter table public.arr_events add column if not exists series_id uuid references public.arr_event_series(id) on delete cascade;
create unique index if not exists arr_events_series_start_idx on public.arr_events(series_id, starts_at) where series_id is not null;

create or replace function public.arr_fill_series()
returns int language plpgsql security definer set search_path = '' as $$
declare s record; m int; d1 date; d date; st timestamptz; n int := 0;
begin
  for s in select * from public.arr_event_series where active loop
    for m in 0..12 loop
      d1 := (date_trunc('month', (now() at time zone 'Europe/Berlin')) + make_interval(months => m))::date;
      d := d1 + ((s.weekday - extract(dow from d1)::int + 7) % 7) + 7 * (s.nth - 1);
      if extract(month from d) <> extract(month from d1) then continue; end if;
      st := (d + s.at_time) at time zone 'Europe/Berlin';
      if st < now() - interval '1 day' then continue; end if;
      insert into public.arr_events(title, description, location, starts_at, ends_at, series_id)
      values (s.title, s.description, s.location, st, case when s.duration_min > 0 then st + make_interval(mins => s.duration_min) end, s.id)
      on conflict do nothing;
      if found then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end;
$$;
revoke all on function public.arr_fill_series() from public, anon, authenticated;

insert into public.arr_event_series(title, nth, weekday, at_time, duration_min, description)
select * from (values
  ('Oberarzt-Besprechung', 1::smallint, 0::smallint, '19:00'::time, 60, 'Feste Besprechung der Oberärzte – jeden 1. Sonntag im Monat.'),
  ('Ärztebesprechung', 2::smallint, 0::smallint, '20:00'::time, 60, 'Feste Besprechung aller Ärzte – jeden 2. Sonntag im Monat.')
) v(title, nth, weekday, at_time, duration_min, description)
where not exists (select 1 from public.arr_event_series);

select public.arr_fill_series();
do $$ begin
  if exists (select 1 from cron.job where jobname = 'arr-fill-series') then perform cron.unschedule('arr-fill-series'); end if;
  perform cron.schedule('arr-fill-series', '7 3 * * *', 'select public.arr_fill_series()');
end $$;


-- ÄRR Portal – Version 27: Personalakte, Termin-Erinnerungen, Push-Mitteilungen. Nach rights_v26.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit'
  ]::text[]
$$;

-- Personalakte
create table if not exists public.arr_staff_notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  kind text not null default 'note' check (kind in ('note','praise','criticism','promotion','talk')),
  body text not null check (char_length(body) between 1 and 2000),
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists arr_staff_notes_user_idx on public.arr_staff_notes(user_id, created_at desc);
alter table public.arr_staff_notes enable row level security;
revoke all on public.arr_staff_notes from anon, authenticated;

create or replace function public.arr_staff_file(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r jsonb;
begin
  if not public.arr_can('file_view') then raise exception 'Dir fehlt das Recht „Personalakte ansehen“.'; end if;
  select jsonb_build_object(
    'joined', p.created_at, 'last_seen', p.last_seen_at,
    'duty', (select jsonb_build_object(
        'd7', coalesce(sum(extract(epoch from (least(coalesce(d.ended_at, now()), now()) - greatest(d.started_at, now() - interval '7 days')))) filter (where coalesce(d.ended_at, now()) > now() - interval '7 days'), 0)::bigint,
        'd30', coalesce(sum(extract(epoch from (least(coalesce(d.ended_at, now()), now()) - greatest(d.started_at, now() - interval '30 days')))) filter (where coalesce(d.ended_at, now()) > now() - interval '30 days'), 0)::bigint,
        'total', coalesce(sum(extract(epoch from (coalesce(d.ended_at, now()) - d.started_at))), 0)::bigint,
        'count', count(*), 'last', max(d.started_at))
      from public.arr_duty d where d.user_id = p.id),
    'cities', coalesce((select jsonb_agg(x order by x->>'secs' desc) from (select jsonb_build_object('name', d.city_name, 'secs', sum(extract(epoch from (coalesce(d.ended_at, now()) - d.started_at)))::bigint) x from public.arr_duty d where d.user_id = p.id group by d.city_name order by 1 limit 5) s), '[]'::jsonb),
    'warnings', coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'reason', w.reason, 'by', coalesce(b.display_name, '–'), 'at', w.created_at) order by w.created_at desc) from public.arr_warnings w left join public.arr_profiles b on b.id = w.by_id where w.target = p.id), '[]'::jsonb),
    'absences', coalesce((select jsonb_agg(jsonb_build_object('from', a.date_from, 'until', a.date_until, 'reason', a.reason) order by a.date_from desc) from (select * from public.arr_absences where user_id = p.id order by date_from desc limit 30) a), '[]'::jsonb),
    'history', coalesce((select jsonb_agg(jsonb_build_object('at', l.created_at, 'by', coalesce(b.display_name, 'System'), 'action', l.action, 'detail', l.detail) order by l.created_at desc) from (select * from public.arr_log where target = p.id order by created_at desc limit 80) l left join public.arr_profiles b on b.id = l.actor), '[]'::jsonb),
    'notes', coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'kind', n.kind, 'body', n.body, 'by', coalesce(b.display_name, '–'), 'by_id', n.created_by, 'at', n.created_at) order by n.created_at desc) from public.arr_staff_notes n left join public.arr_profiles b on b.id = n.created_by where n.user_id = p.id), '[]'::jsonb)
  ) into r from public.arr_profiles p where p.id = p_user;
  if r is null then raise exception 'Mitglied nicht gefunden.'; end if;
  return r;
end;
$$;

create or replace function public.arr_staff_note_add(p_user uuid, p_kind text, p_body text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v uuid; n text;
begin
  if not public.arr_can('file_edit') then raise exception 'Dir fehlt das Recht „Personalakte bearbeiten“.'; end if;
  if p_kind not in ('note','praise','criticism','promotion','talk') then raise exception 'Ungültige Art.'; end if;
  if char_length(trim(coalesce(p_body, ''))) < 1 or char_length(p_body) > 2000 then raise exception 'Bitte einen Text (max. 2000 Zeichen) eingeben.'; end if;
  select display_name into n from public.arr_profiles where id = p_user;
  if n is null then raise exception 'Mitglied nicht gefunden.'; end if;
  insert into public.arr_staff_notes(user_id, kind, body, created_by) values (p_user, p_kind, trim(p_body), auth.uid()) returning id into v;
  perform public.arr_log_add('hat einen Eintrag in die Personalakte geschrieben:', p_user, n);
  return v;
end;
$$;

create or replace function public.arr_staff_note_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare u uuid;
begin
  if not public.arr_can('file_edit') then raise exception 'Dir fehlt das Recht „Personalakte bearbeiten“.'; end if;
  delete from public.arr_staff_notes where id = p_id returning user_id into u;
  if u is null then raise exception 'Eintrag nicht gefunden.'; end if;
  perform public.arr_log_add('hat einen Eintrag aus der Personalakte gelöscht:', u, (select display_name from public.arr_profiles where id = u));
end;
$$;

update public.arr_roles set perms = array(select distinct x from unnest(perms || array['file_view','file_edit']) x) where 'manage_roles' = any(perms) and not 'file_view' = any(perms);

-- Termin-Erinnerungen
alter table public.arr_settings add column if not exists event_remind_min int not null default 60 check (event_remind_min between 0 and 1440);
alter table public.arr_events add column if not exists reminded_at timestamptz;
update public.arr_events set reminded_at = now() where starts_at < now();

create or replace function public.arr_event_reminders()
returns int language plpgsql security definer set search_path = '' as $$
declare m int; e record; n int := 0; us uuid[]; un uuid[];
begin
  select event_remind_min into m from public.arr_settings where id = 1;
  if coalesce(m, 0) = 0 then return 0; end if;
  for e in select * from public.arr_events where reminded_at is null and starts_at > now() and starts_at <= now() + make_interval(mins => m) order by starts_at loop
    update public.arr_events set reminded_at = now() where id = e.id;
    select array_agg(p.id) into us from public.arr_profiles p
      where p.status = 'active' and (p.is_owner or 'events_view' = any(public.arr_perms_of(p.id)))
        and not exists (select 1 from public.arr_rsvps r where r.event_id = e.id and r.user_id = p.id and r.status = 'no');
    if us is null then continue; end if;
    select array_agg(u) into un from unnest(us) u where not exists (select 1 from public.arr_rsvps r where r.event_id = e.id and r.user_id = u);
    perform public.arr_notify_users(array(select u from unnest(us) u where not (u = any(coalesce(un, '{}')))), 'event', 'Gleich: ' || e.title,
      'Beginnt um ' || to_char(e.starts_at at time zone 'Europe/Berlin', 'HH24:MI') || ' Uhr' || coalesce(' · ' || e.location, '') || '.', '#calendar');
    if un is not null then
      perform public.arr_notify_users(un, 'event', 'Gleich: ' || e.title,
        'Beginnt um ' || to_char(e.starts_at at time zone 'Europe/Berlin', 'HH24:MI') || ' Uhr' || coalesce(' · ' || e.location, '') || '. Du hast noch nicht zu- oder abgesagt.', '#calendar');
    end if;
    n := n + 1;
  end loop;
  return n;
end;
$$;
revoke all on function public.arr_event_reminders() from public, anon, authenticated;

create or replace function public.arr_save_remind(p_min int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('alerts_settings') then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  if p_min is null or p_min < 0 or p_min > 1440 then raise exception 'Bitte 0 bis 1440 Minuten angeben.'; end if;
  update public.arr_settings set event_remind_min = p_min where id = 1;
  perform public.arr_log_add('hat die Termin-Erinnerung eingestellt:', null, case when p_min = 0 then 'aus' else p_min || ' Min. vorher' end);
end;
$$;

-- Push-Mitteilungen
create table if not exists public.arr_push_subs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  endpoint text not null unique check (char_length(endpoint) <= 1000 and endpoint ~ '^https://'),
  p256dh text not null check (char_length(p256dh) <= 200),
  auth text not null check (char_length(auth) <= 100),
  label text check (label is null or char_length(label) <= 80),
  created_at timestamptz not null default now()
);
create index if not exists arr_push_subs_user_idx on public.arr_push_subs(user_id);
alter table public.arr_push_subs enable row level security;
revoke all on public.arr_push_subs from anon, authenticated;

create or replace function public.arr_push_subscribe(p_endpoint text, p_p256dh text, p_auth text, p_label text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  insert into public.arr_push_subs(user_id, endpoint, p256dh, auth, label) values (auth.uid(), p_endpoint, p_p256dh, p_auth, left(p_label, 80))
  on conflict (endpoint) do update set user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth, label = excluded.label, created_at = now();
end;
$$;
create or replace function public.arr_push_unsubscribe(p_endpoint text)
returns void language sql security definer set search_path = '' as $$
  delete from public.arr_push_subs where endpoint = p_endpoint and user_id = (select auth.uid())
$$;

do $$ begin
  if not exists (select 1 from vault.secrets where name = 'arr_push_secret') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(24), 'hex'), 'arr_push_secret', 'Geheimnis zwischen Datenbank und Push-Funktion');
  end if;
end $$;

create or replace function public.arr_push_dispatch()
returns trigger language plpgsql security definer set search_path = '' as $$
declare ids uuid[]; sec text;
begin
  select array_agg(n.id) into ids from new_rows n where exists (select 1 from public.arr_push_subs s where s.user_id = n.user_id);
  if ids is null then return null; end if;
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'arr_push_secret';
  perform net.http_post(
    url := 'https://wlnimmedzesyddaunahm.supabase.co/functions/v1/arr-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-arr-secret', sec),
    body := jsonb_build_object('ids', to_jsonb(ids)),
    timeout_milliseconds := 8000);
  return null;
exception when others then return null;
end;
$$;
revoke all on function public.arr_push_dispatch() from public, anon, authenticated;
drop trigger if exists arr_push_on_notify on public.arr_notifications;
create trigger arr_push_on_notify after insert on public.arr_notifications referencing new table as new_rows for each statement execute function public.arr_push_dispatch();

do $$ declare f text; begin
  foreach f in array array['arr_staff_file(uuid)','arr_staff_note_add(uuid,text,text)','arr_staff_note_delete(uuid)','arr_save_remind(int)','arr_push_subscribe(text,text,text,text)','arr_push_unsubscribe(text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if exists (select 1 from cron.job where jobname = 'arr-event-remind') then perform cron.unschedule('arr-event-remind'); end if;
  perform cron.schedule('arr-event-remind', '* * * * *', 'select public.arr_event_reminders()');
end $$;

-- Hilfsfunktionen für die Edge Function „arr-push“ (nur service_role).
-- Die VAPID-Schlüssel liegen im Supabase Vault unter arr_vapid_private / arr_vapid_public (nicht im Repo!).
create or replace function public.arr_push_config()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_object_agg(name, decrypted_secret) from vault.decrypted_secrets where name in ('arr_push_secret','arr_vapid_private','arr_vapid_public')
$$;
revoke all on function public.arr_push_config() from public, anon, authenticated;
grant execute on function public.arr_push_config() to service_role;
create or replace function public.arr_push_targets(p_ids uuid[])
returns table(sub_id uuid, endpoint text, p256dh text, auth text, title text, body text, link text, kind text, nid uuid)
language sql stable security definer set search_path = '' as $$
  select s.id, s.endpoint, s.p256dh, s.auth, n.title, n.body, n.link, n.kind, n.id
  from public.arr_notifications n join public.arr_push_subs s on s.user_id = n.user_id where n.id = any(p_ids)
$$;
revoke all on function public.arr_push_targets(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_push_targets(uuid[]) to service_role;
create or replace function public.arr_push_drop(p_ids uuid[])
returns void language sql security definer set search_path = '' as $$ delete from public.arr_push_subs where id = any(p_ids) $$;
revoke all on function public.arr_push_drop(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_push_drop(uuid[]) to service_role;


-- ÄRR Portal – Version 28: Blacklist mit Vorschlägen und Freigabe. Nach rights_v27.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit'
  ]::text[]
$$;

create table if not exists public.arr_blacklist (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  reason text not null check (char_length(reason) between 3 and 1500),
  level text not null default 'no_treat' check (level in ('no_treat','prepay','caution')),
  features text check (features is null or char_length(features) <= 500),
  valid_until date,
  status text not null default 'active' check (status in ('active','pending','rejected')),
  decision_note text check (decision_note is null or char_length(decision_note) <= 500),
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  decided_by uuid references public.arr_profiles(id) on delete set null,
  decided_at timestamptz,
  updated_at timestamptz not null default now()
);
create index if not exists arr_blacklist_status_idx on public.arr_blacklist(status, created_at desc);
create index if not exists arr_blacklist_created_by_idx on public.arr_blacklist(created_by);
alter table public.arr_blacklist enable row level security;
revoke all on public.arr_blacklist from anon, authenticated;
grant select on public.arr_blacklist to authenticated;
drop policy if exists arr_blacklist_read on public.arr_blacklist;
create policy arr_blacklist_read on public.arr_blacklist for select to authenticated using (
  (status = 'active' and (select public.arr_can('blacklist_view')))
  or (select public.arr_can('blacklist_edit'))
  or created_by = (select auth.uid())
);

create or replace function public.arr_blacklist_save(p_id uuid, p_name text, p_reason text, p_level text, p_features text, p_until date)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v uuid; ed boolean := public.arr_can('blacklist_edit'); eds uuid[]; me text;
begin
  if not ed and not public.arr_can('blacklist_suggest') then raise exception 'Dir fehlt das Recht, Einträge für die Blacklist anzulegen oder vorzuschlagen.'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'Bitte einen Namen angeben.'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Bitte einen Grund angeben.'; end if;
  if p_level not in ('no_treat','prepay','caution') then raise exception 'Ungültige Stufe.'; end if;
  if p_id is not null then
    if not ed then raise exception 'Nur wer das Recht „Blacklist bearbeiten“ hat, kann Einträge ändern.'; end if;
    update public.arr_blacklist set name = trim(p_name), reason = trim(p_reason), level = p_level, features = nullif(trim(coalesce(p_features, '')), ''), valid_until = p_until, updated_at = now() where id = p_id returning id into v;
    if v is null then raise exception 'Eintrag nicht gefunden.'; end if;
    perform public.arr_log_add('hat einen Blacklist-Eintrag geändert:', null, trim(p_name));
    return v;
  end if;
  insert into public.arr_blacklist(name, reason, level, features, valid_until, status, created_by, decided_by, decided_at)
  values (trim(p_name), trim(p_reason), p_level, nullif(trim(coalesce(p_features, '')), ''), p_until, case when ed then 'active' else 'pending' end, auth.uid(), case when ed then auth.uid() end, case when ed then now() end)
  returning id into v;
  if ed then
    perform public.arr_log_add('hat auf die Blacklist gesetzt:', null, trim(p_name));
  else
    perform public.arr_log_add('hat für die Blacklist vorgeschlagen:', null, trim(p_name));
    select display_name into me from public.arr_profiles where id = auth.uid();
    select array_agg(p.id) into eds from public.arr_profiles p where p.status = 'active' and p.id <> auth.uid() and (p.is_owner or 'blacklist_edit' = any(public.arr_perms_of(p.id)));
    if eds is not null then
      perform public.arr_notify_users(eds, 'alert', 'Blacklist-Vorschlag: ' || trim(p_name), coalesce(me, 'Jemand') || ' schlägt vor: ' || left(trim(p_reason), 200), '#blacklist');
    end if;
  end if;
  return v;
end;
$$;

create or replace function public.arr_blacklist_decide(p_id uuid, p_approve boolean, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.arr_blacklist;
begin
  if not public.arr_can('blacklist_edit') then raise exception 'Dir fehlt das Recht „Blacklist bearbeiten“.'; end if;
  select * into r from public.arr_blacklist where id = p_id;
  if r.id is null then raise exception 'Vorschlag nicht gefunden.'; end if;
  if r.status <> 'pending' then raise exception 'Über diesen Vorschlag wurde schon entschieden.'; end if;
  update public.arr_blacklist set status = case when p_approve then 'active' else 'rejected' end, decided_by = auth.uid(), decided_at = now(),
    decision_note = nullif(left(trim(coalesce(p_note, '')), 500), ''), updated_at = now() where id = p_id;
  perform public.arr_log_add(case when p_approve then 'hat einen Blacklist-Vorschlag freigegeben:' else 'hat einen Blacklist-Vorschlag abgelehnt:' end, r.created_by, r.name);
  if r.created_by is not null and r.created_by <> auth.uid() then
    perform public.arr_notify_users(array[r.created_by], 'alert',
      case when p_approve then 'Vorschlag freigegeben: ' else 'Vorschlag abgelehnt: ' end || r.name,
      case when p_approve then 'Dein Vorschlag steht jetzt auf der Blacklist.' else 'Dein Vorschlag wurde nicht übernommen.' end || coalesce(' Begründung: ' || nullif(trim(coalesce(p_note, '')), ''), ''), '#blacklist');
  end if;
end;
$$;

create or replace function public.arr_blacklist_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.arr_blacklist;
begin
  select * into r from public.arr_blacklist where id = p_id;
  if r.id is null then raise exception 'Eintrag nicht gefunden.'; end if;
  if not (public.arr_can('blacklist_edit') or (r.status = 'pending' and r.created_by = auth.uid())) then raise exception 'Dir fehlt das Recht „Blacklist bearbeiten“.'; end if;
  delete from public.arr_blacklist where id = p_id;
  perform public.arr_log_add(case when r.status = 'pending' then 'hat einen Blacklist-Vorschlag zurückgezogen/gelöscht:' else 'hat von der Blacklist entfernt:' end, null, r.name);
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_blacklist_save(uuid,text,text,text,text,date)','arr_blacklist_decide(uuid,boolean,text)','arr_blacklist_delete(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

update public.arr_roles set perms = array(select distinct x from unnest(perms || array['blacklist_view','blacklist_suggest']) x) where ('profile_edit' = any(perms) or 'members_view' = any(perms)) and not 'blacklist_view' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['blacklist_edit']) x) where 'manage_roles' = any(perms) and not 'blacklist_edit' = any(perms);

do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_blacklist') then
    execute 'alter publication supabase_realtime add table public.arr_blacklist';
  end if;
end $$;


-- ÄRR Portal – Version 29: Blacklist um optionale TG-Nummer erweitert. Nach rights_v28.sql ausführen.
alter table public.arr_blacklist add column if not exists tg text check (tg is null or char_length(tg) <= 20);
drop function if exists public.arr_blacklist_save(uuid, text, text, text, text, date);
CREATE OR REPLACE FUNCTION public.arr_blacklist_save(p_id uuid, p_name text, p_reason text, p_level text, p_features text, p_until date, p_tg text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v uuid; ed boolean := public.arr_can('blacklist_edit'); eds uuid[]; me text; t text := nullif(trim(coalesce(p_tg, '')), '');
begin
  if not ed and not public.arr_can('blacklist_suggest') then raise exception 'Dir fehlt das Recht, Einträge für die Blacklist anzulegen oder vorzuschlagen.'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'Bitte einen Namen angeben.'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Bitte einen Grund angeben.'; end if;
  if p_level not in ('no_treat','prepay','caution') then raise exception 'Ungültige Stufe.'; end if;
  if t is not null and char_length(t) > 20 then raise exception 'Die TG-Nummer ist zu lang (max. 20 Zeichen).'; end if;
  if p_id is not null then
    if not ed then raise exception 'Nur wer das Recht „Blacklist bearbeiten“ hat, kann Einträge ändern.'; end if;
    update public.arr_blacklist set name = trim(p_name), reason = trim(p_reason), level = p_level, features = nullif(trim(coalesce(p_features, '')), ''), valid_until = p_until, tg = t, updated_at = now() where id = p_id returning id into v;
    if v is null then raise exception 'Eintrag nicht gefunden.'; end if;
    perform public.arr_log_add('hat einen Blacklist-Eintrag geändert:', null, trim(p_name));
    return v;
  end if;
  insert into public.arr_blacklist(name, reason, level, features, valid_until, tg, status, created_by, decided_by, decided_at)
  values (trim(p_name), trim(p_reason), p_level, nullif(trim(coalesce(p_features, '')), ''), p_until, t, case when ed then 'active' else 'pending' end, auth.uid(), case when ed then auth.uid() end, case when ed then now() end)
  returning id into v;
  if ed then
    perform public.arr_log_add('hat auf die Blacklist gesetzt:', null, trim(p_name));
  else
    perform public.arr_log_add('hat für die Blacklist vorgeschlagen:', null, trim(p_name));
    select display_name into me from public.arr_profiles where id = auth.uid();
    select array_agg(p.id) into eds from public.arr_profiles p where p.status = 'active' and p.id <> auth.uid() and (p.is_owner or 'blacklist_edit' = any(public.arr_perms_of(p.id)));
    if eds is not null then
      perform public.arr_notify_users(eds, 'alert', 'Blacklist-Vorschlag: ' || trim(p_name), coalesce(me, 'Jemand') || ' schlägt vor: ' || left(trim(p_reason), 200), '#blacklist');
    end if;
  end if;
  return v;
end;
$function$;
revoke all on function public.arr_blacklist_save(uuid,text,text,text,text,date,text) from public, anon;
grant execute on function public.arr_blacklist_save(uuid,text,text,text,text,date,text) to authenticated;


-- ÄRR Portal – Version 30: Datensicherung, Wochenrückblick, Lesebestätigung, Umfragen, Aktivitäts-Warnung, Urkunden, Inventur, Charakterbild. Nach rights_v29.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory'
  ]::text[]
$$;

-- ═══ Einstellungen ═══
alter table public.arr_settings add column if not exists inactive_days int not null default 14 check (inactive_days between 1 and 365);
alter table public.arr_settings add column if not exists weekly_post boolean not null default false;

-- ═══ Aktivitäts-Warnung ═══
create or replace function public.arr_inactive_list()
returns table(user_id uuid, name text, last_duty timestamptz, days int)
language sql stable security definer set search_path = '' as $$
  with lim as (select inactive_days d from public.arr_settings where id = 1),
  base as (
    select p.id, p.display_name, (select max(coalesce(d.ended_at, d.started_at)) from public.arr_duty d where d.user_id = p.id) last, p.created_at
    from public.arr_profiles p
    where p.status = 'active'
      and not (coalesce(p.absent_until, '1900-01-01') >= current_date)
      and not exists (select 1 from public.arr_absences a where a.user_id = p.id and current_date between a.date_from and a.date_until)
      and not exists (select 1 from public.arr_duty d where d.user_id = p.id and d.ended_at is null))
  select b.id, b.display_name, b.last, (current_date - (coalesce(b.last, b.created_at) at time zone 'Europe/Berlin')::date)::int
  from base b, lim where (current_date - (coalesce(b.last, b.created_at) at time zone 'Europe/Berlin')::date) >= lim.d
  order by 4 desc
$$;
revoke all on function public.arr_inactive_list() from public, anon, authenticated;
create or replace function public.arr_inactive_members()
returns table(user_id uuid, name text, last_duty timestamptz, days int)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('activity_view') then raise exception 'Dir fehlt das Recht „Aktivitäts-Warnung sehen“.'; end if;
  return query select * from public.arr_inactive_list();
end;
$$;
create or replace function public.arr_save_inactive_days(p_days int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not (public.arr_can('alerts_settings') or public.arr_can('activity_view') and public.arr_can('duty_settings')) then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  if p_days is null or p_days < 1 or p_days > 365 then raise exception 'Bitte 1 bis 365 Tage angeben.'; end if;
  update public.arr_settings set inactive_days = p_days where id = 1;
  perform public.arr_log_add('hat die Aktivitäts-Warnung eingestellt:', null, p_days || ' Tage');
end;
$$;

-- ═══ Wochenrückblick ═══
create table if not exists public.arr_weekly (
  id uuid primary key default gen_random_uuid(),
  week_start date not null unique,
  week_end date not null,
  data jsonb not null,
  created_at timestamptz not null default now()
);
alter table public.arr_weekly enable row level security;
revoke all on public.arr_weekly from anon, authenticated;
grant select on public.arr_weekly to authenticated;
drop policy if exists arr_weekly_read on public.arr_weekly;
create policy arr_weekly_read on public.arr_weekly for select to authenticated using ((select public.arr_can('weekly_receive')));

create or replace function public.arr_weekly_compute(p_from timestamptz, p_to timestamptz)
returns jsonb language sql stable security definer set search_path = '' as $$
  with du as (
    select d.user_id, sum(extract(epoch from (least(coalesce(d.ended_at, now()), p_to) - greatest(d.started_at, p_from)))) secs, count(*) n
    from public.arr_duty d where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from group by d.user_id),
  cash as (select r.* from public.arr_records r where r.kind = 'pharma_cash' and r.created_at >= p_from and r.created_at < p_to)
  select jsonb_build_object(
    'from', p_from, 'to', p_to,
    'duty_total', coalesce((select sum(secs) from du), 0)::bigint,
    'duty_count', coalesce((select sum(n) from du), 0)::int,
    'duty', coalesce((select jsonb_agg(jsonb_build_object('id', du.user_id, 'name', p.display_name, 'secs', du.secs::bigint, 'count', du.n) order by du.secs desc) from du join public.arr_profiles p on p.id = du.user_id), '[]'::jsonb),
    'income', coalesce((select sum(coalesce(public.arr_num(c.data->>'income'), 0)) from cash c), 0),
    'expense', coalesce((select sum(coalesce(public.arr_num(c.data->>'expense'), 0)) from cash c), 0),
    'cash_count', (select count(*) from cash),
    'low_stock', coalesce((select jsonb_agg(jsonb_build_object('name', r.data->>'name', 'amount', r.data->>'amount', 'target', r.data->>'target') order by r.data->>'name') from public.arr_records r where r.kind = 'pharma_stock' and public.arr_num(r.data->>'target') > 0 and coalesce(public.arr_num(r.data->>'amount'), 0) < public.arr_num(r.data->>'target')), '[]'::jsonb),
    'production', coalesce((select jsonb_agg(jsonb_build_object('at', l.created_at, 'by', coalesce(p.display_name, '–'), 'detail', l.detail) order by l.created_at desc) from public.arr_log l left join public.arr_profiles p on p.id = l.actor where l.action = 'hat hergestellt:' and l.created_at >= p_from and l.created_at < p_to), '[]'::jsonb),
    'new_members', coalesce((select jsonb_agg(distinct l.detail) from public.arr_log l where l.action in ('hat freigeschaltet:') and l.created_at >= p_from and l.created_at < p_to), '[]'::jsonb),
    'absences', coalesce((select jsonb_agg(jsonb_build_object('name', p.display_name, 'from', a.date_from, 'until', a.date_until, 'reason', a.reason) order by a.date_from) from public.arr_absences a join public.arr_profiles p on p.id = a.user_id where a.date_until >= (p_from at time zone 'Europe/Berlin')::date and a.date_from <= ((p_to at time zone 'Europe/Berlin')::date + 7)), '[]'::jsonb),
    'blacklist', coalesce((select jsonb_agg(jsonb_build_object('name', b.name, 'level', b.level)) from public.arr_blacklist b where b.status = 'active' and coalesce(b.decided_at, b.created_at) >= p_from and coalesce(b.decided_at, b.created_at) < p_to), '[]'::jsonb),
    'pending_blacklist', (select count(*) from public.arr_blacklist where status = 'pending'),
    'events', coalesce((select jsonb_agg(jsonb_build_object('title', e.title, 'starts_at', e.starts_at) order by e.starts_at) from public.arr_events e where e.starts_at >= p_to and e.starts_at < p_to + interval '7 days'), '[]'::jsonb),
    'inactive', coalesce((select jsonb_agg(jsonb_build_object('name', i.name, 'days', i.days)) from public.arr_inactive_list() i), '[]'::jsonb)
  )
$$;
revoke all on function public.arr_weekly_compute(timestamptz, timestamptz) from public, anon, authenticated;

create or replace function public.arr_weekly_preview()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('weekly_receive') then raise exception 'Dir fehlt das Recht „Wochenrückblick erhalten“.'; end if;
  return public.arr_weekly_compute(now() - interval '7 days', now());
end;
$$;

create or replace function public.arr_weekly_run()
returns uuid language plpgsql security definer set search_path = '' as $$
declare f timestamptz; t timestamptz := now(); d jsonb; v uuid; us uuid[]; body text; owner uuid; wp boolean; h numeric;
begin
  f := t - interval '7 days';
  d := public.arr_weekly_compute(f, t);
  insert into public.arr_weekly(week_start, week_end, data) values ((f at time zone 'Europe/Berlin')::date, (t at time zone 'Europe/Berlin')::date, d)
  on conflict (week_start) do update set data = excluded.data, week_end = excluded.week_end, created_at = now() returning id into v;
  h := round((d->>'duty_total')::numeric / 3600, 1);
  body := h || ' Dienststunden von ' || jsonb_array_length(d->'duty') || ' Ärzten'
    || coalesce(' · Top: ' || (d->'duty'->0->>'name'), '')
    || ' · Einnahmen ' || to_char((d->>'income')::numeric, 'FM999G999G990') || ' $ / Ausgaben ' || to_char((d->>'expense')::numeric, 'FM999G999G990') || ' $'
    || case when jsonb_array_length(d->'low_stock') > 0 then ' · ' || jsonb_array_length(d->'low_stock') || ' Artikel unter Soll' else '' end
    || case when jsonb_array_length(d->'inactive') > 0 then ' · ' || jsonb_array_length(d->'inactive') || ' länger nicht im Dienst' else '' end;
  select array_agg(p.id) into us from public.arr_profiles p where p.status = 'active' and (p.is_owner or 'weekly_receive' = any(public.arr_perms_of(p.id)));
  if us is not null then perform public.arr_notify_users(us, 'alert', 'Wochenrückblick ' || to_char(f at time zone 'Europe/Berlin', 'DD.MM.') || '–' || to_char(t at time zone 'Europe/Berlin', 'DD.MM.YYYY'), body, '#admin'); end if;
  select weekly_post into wp from public.arr_settings where id = 1;
  if wp then
    select id into owner from public.arr_profiles where is_owner and status = 'active' order by created_at limit 1;
    if owner is not null then
      insert into public.arr_posts(title, body, category, author_id) values (
        'Wochenrückblick ' || to_char(f at time zone 'Europe/Berlin', 'DD.MM.') || '–' || to_char(t at time zone 'Europe/Berlin', 'DD.MM.YYYY'),
        'Unsere Woche in Zahlen:' || chr(10) || chr(10) || '• ' || h || ' Dienststunden, ' || (d->>'duty_count') || ' Dienste' || chr(10)
        || coalesce((select '• Fleißigste Ärzte: ' || string_agg((x->>'name') || ' (' || round((x->>'secs')::numeric / 3600, 1) || ' Std.)', ', ') from (select x from jsonb_array_elements(d->'duty') x limit 3) s) || chr(10), '')
        || '• Herstellungen: ' || jsonb_array_length(d->'production') || chr(10)
        || coalesce((select '• Termine nächste Woche: ' || string_agg((e->>'title') || ' (' || to_char((e->>'starts_at')::timestamptz at time zone 'Europe/Berlin', 'DD.MM. HH24:MI') || ')', ', ') from jsonb_array_elements(d->'events') e) || chr(10), '')
        || chr(10) || 'Danke an alle für euren Einsatz!', 'general', owner);
    end if;
  end if;
  return v;
end;
$$;
revoke all on function public.arr_weekly_run() from public, anon, authenticated;
create or replace function public.arr_weekly_now()
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  if not (public.arr_can('weekly_receive') and public.arr_can('alerts_settings')) then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  return public.arr_weekly_run();
end;
$$;
create or replace function public.arr_save_weekly_post(p_on boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('alerts_settings') then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  update public.arr_settings set weekly_post = coalesce(p_on, false) where id = 1;
  perform public.arr_log_add('hat den Wochenrückblick im Schwarzen Brett ' || case when p_on then 'eingeschaltet' else 'ausgeschaltet' end, null, null);
end;
$$;

-- ═══ Lesebestätigung ═══
alter table public.arr_posts add column if not exists must_read boolean not null default false;
alter table public.arr_posts add column if not exists read_reminded_at timestamptz;
create table if not exists public.arr_post_reads (
  post_id uuid not null references public.arr_posts(id) on delete cascade,
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (post_id, user_id)
);
create index if not exists arr_post_reads_user_idx on public.arr_post_reads(user_id);
alter table public.arr_post_reads enable row level security;
revoke all on public.arr_post_reads from anon, authenticated;
grant select on public.arr_post_reads to authenticated;
drop policy if exists arr_post_reads_own on public.arr_post_reads;
create policy arr_post_reads_own on public.arr_post_reads for select to authenticated using (user_id = (select auth.uid()));

create or replace function public.arr_posts_must_read_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.must_read and (tg_op = 'INSERT' or not old.must_read) and auth.uid() is not null and not public.arr_can('must_read') then
    raise exception 'Dir fehlt das Recht „Pflicht-Lektüre festlegen“.';
  end if;
  if tg_op = 'UPDATE' and old.must_read and not new.must_read and auth.uid() is not null and not public.arr_can('must_read') then
    new.must_read := true;
  end if;
  return new;
end;
$$;
drop trigger if exists arr_posts_must_read on public.arr_posts;
create trigger arr_posts_must_read before insert or update on public.arr_posts for each row execute function public.arr_posts_must_read_guard();

create or replace function public.arr_posts_must_read_notify()
returns trigger language plpgsql security definer set search_path = '' as $$
declare us uuid[];
begin
  if new.must_read and (tg_op = 'INSERT' or not old.must_read) then
    select array_agg(p.id) into us from public.arr_profiles p where p.status = 'active' and p.id is distinct from new.author_id and (p.is_owner or 'forum_read' = any(public.arr_perms_of(p.id)));
    if us is not null then perform public.arr_notify_users(us, 'post', 'Pflicht-Lektüre: ' || new.title, 'Bitte lesen und mit „Gelesen ✓“ bestätigen.', '#post/' || new.id); end if;
  end if;
  return null;
end;
$$;
drop trigger if exists arr_posts_must_read_n on public.arr_posts;
create trigger arr_posts_must_read_n after insert or update of must_read on public.arr_posts for each row execute function public.arr_posts_must_read_notify();

create or replace function public.arr_post_confirm(p_post uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('forum_read') then raise exception 'Kein Zugriff.'; end if;
  insert into public.arr_post_reads(post_id, user_id) values (p_post, auth.uid()) on conflict do nothing;
end;
$$;
create or replace function public.arr_post_readers(p_post uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare a uuid;
begin
  select author_id into a from public.arr_posts where id = p_post;
  if not (public.arr_can('reads_view') or (a = auth.uid() and public.arr_can('must_read'))) then raise exception 'Dir fehlt das Recht „Lesebestätigungen einsehen“.'; end if;
  return jsonb_build_object(
    'read', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.display_name, 'at', r.read_at) order by r.read_at) from public.arr_post_reads r join public.arr_profiles p on p.id = r.user_id where r.post_id = p_post), '[]'::jsonb),
    'missing', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.display_name) order by p.display_name) from public.arr_profiles p where p.status = 'active' and p.id is distinct from a and (p.is_owner or 'forum_read' = any(public.arr_perms_of(p.id))) and not exists (select 1 from public.arr_post_reads r where r.post_id = p_post and r.user_id = p.id)), '[]'::jsonb));
end;
$$;
create or replace function public.arr_post_reminders()
returns int language plpgsql security definer set search_path = '' as $$
declare r record; us uuid[]; n int := 0;
begin
  for r in select * from public.arr_posts where must_read and created_at < now() - interval '20 hours' and created_at > now() - interval '8 days' and (read_reminded_at is null or read_reminded_at < now() - interval '23 hours') loop
    select array_agg(p.id) into us from public.arr_profiles p where p.status = 'active' and p.id is distinct from r.author_id and (p.is_owner or 'forum_read' = any(public.arr_perms_of(p.id)))
      and not exists (select 1 from public.arr_post_reads x where x.post_id = r.id and x.user_id = p.id);
    update public.arr_posts set read_reminded_at = now() where id = r.id;
    if us is not null then perform public.arr_notify_users(us, 'post', 'Erinnerung: ' || r.title, 'Dieser Beitrag ist Pflicht-Lektüre. Bitte lesen und bestätigen.', '#post/' || r.id); n := n + 1; end if;
  end loop;
  return n;
end;
$$;
revoke all on function public.arr_post_reminders() from public, anon, authenticated;

-- ═══ Umfragen ═══
create table if not exists public.arr_polls (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null unique references public.arr_posts(id) on delete cascade,
  question text not null check (char_length(question) between 3 and 200),
  options jsonb not null check (jsonb_typeof(options) = 'array' and jsonb_array_length(options) between 2 and 10),
  multi boolean not null default false,
  anonymous boolean not null default false,
  ends_at timestamptz,
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.arr_polls enable row level security;
revoke all on public.arr_polls from anon, authenticated;
grant select on public.arr_polls to authenticated;
drop policy if exists arr_polls_read on public.arr_polls;
create policy arr_polls_read on public.arr_polls for select to authenticated using ((select public.arr_can('forum_read')));
create table if not exists public.arr_poll_votes (
  poll_id uuid not null references public.arr_polls(id) on delete cascade,
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  option_idx int not null check (option_idx between 0 and 9),
  created_at timestamptz not null default now(),
  primary key (poll_id, user_id, option_idx)
);
alter table public.arr_poll_votes enable row level security;
revoke all on public.arr_poll_votes from anon, authenticated;

create or replace function public.arr_poll_create(p_post uuid, p_question text, p_options text[], p_multi boolean, p_anon boolean, p_ends timestamptz)
returns uuid language plpgsql security definer set search_path = '' as $$
declare a uuid; v uuid; opts text[];
begin
  if not public.arr_can('polls_create') then raise exception 'Dir fehlt das Recht „Umfragen erstellen“.'; end if;
  select author_id into a from public.arr_posts where id = p_post;
  if not found then raise exception 'Beitrag nicht gefunden.'; end if;
  if a is distinct from auth.uid() and not public.arr_can('moderate') then raise exception 'Nur der Verfasser kann eine Umfrage anhängen.'; end if;
  select array_agg(left(trim(o), 120)) into opts from unnest(p_options) o where trim(coalesce(o, '')) <> '';
  if coalesce(array_length(opts, 1), 0) < 2 or array_length(opts, 1) > 10 then raise exception 'Bitte 2 bis 10 Antwortmöglichkeiten angeben.'; end if;
  if char_length(trim(coalesce(p_question, ''))) < 3 then raise exception 'Bitte eine Frage eingeben.'; end if;
  insert into public.arr_polls(post_id, question, options, multi, anonymous, ends_at, created_by)
  values (p_post, left(trim(p_question), 200), to_jsonb(opts), coalesce(p_multi, false), coalesce(p_anon, false), p_ends, auth.uid()) returning id into v;
  return v;
end;
$$;
create or replace function public.arr_poll_vote(p_poll uuid, p_options int[])
returns void language plpgsql security definer set search_path = '' as $$
declare pl public.arr_polls; o int[];
begin
  if not public.arr_can('forum_read') then raise exception 'Kein Zugriff.'; end if;
  select * into pl from public.arr_polls where id = p_poll;
  if pl.id is null then raise exception 'Umfrage nicht gefunden.'; end if;
  if pl.ends_at is not null and pl.ends_at < now() then raise exception 'Die Umfrage ist bereits beendet.'; end if;
  select array_agg(distinct x) into o from unnest(coalesce(p_options, '{}')) x where x between 0 and jsonb_array_length(pl.options) - 1;
  if not pl.multi and coalesce(array_length(o, 1), 0) > 1 then raise exception 'Hier ist nur eine Antwort möglich.'; end if;
  delete from public.arr_poll_votes where poll_id = p_poll and user_id = auth.uid();
  insert into public.arr_poll_votes(poll_id, user_id, option_idx) select p_poll, auth.uid(), x from unnest(coalesce(o, '{}')) x;
end;
$$;
create or replace function public.arr_poll_get(p_post uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare pl public.arr_polls;
begin
  if not public.arr_can('forum_read') then raise exception 'Kein Zugriff.'; end if;
  select * into pl from public.arr_polls where post_id = p_post;
  if pl.id is null then return null; end if;
  return jsonb_build_object('id', pl.id, 'question', pl.question, 'options', pl.options, 'multi', pl.multi, 'anonymous', pl.anonymous, 'ends_at', pl.ends_at,
    'closed', pl.ends_at is not null and pl.ends_at < now(), 'created_by', pl.created_by,
    'counts', (select jsonb_agg((select count(*) from public.arr_poll_votes v where v.poll_id = pl.id and v.option_idx = i) order by i) from generate_series(0, jsonb_array_length(pl.options) - 1) i),
    'voters', (select count(distinct user_id) from public.arr_poll_votes where poll_id = pl.id),
    'mine', coalesce((select jsonb_agg(option_idx) from public.arr_poll_votes where poll_id = pl.id and user_id = auth.uid()), '[]'::jsonb),
    'names', case when pl.anonymous then null else (select jsonb_agg(coalesce((select jsonb_agg(p.display_name order by p.display_name) from public.arr_poll_votes v join public.arr_profiles p on p.id = v.user_id where v.poll_id = pl.id and v.option_idx = i), '[]'::jsonb) order by i) from generate_series(0, jsonb_array_length(pl.options) - 1) i) end);
end;
$$;
create or replace function public.arr_poll_delete(p_poll uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare pl public.arr_polls;
begin
  select * into pl from public.arr_polls where id = p_poll;
  if pl.id is null then raise exception 'Umfrage nicht gefunden.'; end if;
  if pl.created_by is distinct from auth.uid() and not public.arr_can('moderate') then raise exception 'Nur der Ersteller oder die Moderation kann die Umfrage löschen.'; end if;
  delete from public.arr_polls where id = p_poll;
end;
$$;
create or replace function public.arr_poll_close(p_poll uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare pl public.arr_polls;
begin
  select * into pl from public.arr_polls where id = p_poll;
  if pl.id is null then raise exception 'Umfrage nicht gefunden.'; end if;
  if pl.created_by is distinct from auth.uid() and not public.arr_can('moderate') then raise exception 'Nur der Ersteller oder die Moderation kann die Umfrage beenden.'; end if;
  update public.arr_polls set ends_at = now() where id = p_poll;
end;
$$;

-- ═══ Urkunden ═══
create or replace function public.arr_cert_log(p_user uuid, p_title text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('cert_create') then raise exception 'Dir fehlt das Recht „Urkunden erstellen“.'; end if;
  perform public.arr_log_add('hat eine Urkunde erstellt:', p_user, left(coalesce(p_title, ''), 200));
end;
$$;

-- ═══ Inventur ═══
create table if not exists public.arr_inventories (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  note text check (note is null or char_length(note) <= 500),
  items jsonb not null
);
alter table public.arr_inventories enable row level security;
revoke all on public.arr_inventories from anon, authenticated;
grant select on public.arr_inventories to authenticated;
drop policy if exists arr_inventories_read on public.arr_inventories;
create policy arr_inventories_read on public.arr_inventories for select to authenticated using ((select public.arr_can('pstock_view')) or (select public.arr_can('inventory')));

create or replace function public.arr_inventory_save(p_items jsonb, p_note text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare it jsonb; r public.arr_records; res jsonb := '[]'::jsonb; c text; nd int := 0; v uuid;
begin
  if not public.arr_can('inventory') then raise exception 'Dir fehlt das Recht „Inventur durchführen“.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Bitte mindestens einen Artikel zählen.'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    c := trim(coalesce(it->>'counted', ''));
    if c = '' then continue; end if;
    if public.arr_num(c) is null then raise exception 'Ungültige Zahl: %', c; end if;
    select * into r from public.arr_records where id = (it->>'id')::uuid and kind = 'pharma_stock' for update;
    if r.id is null then continue; end if;
    res := res || jsonb_build_object('id', r.id, 'name', r.data->>'name', 'before', r.data->>'amount', 'counted', c, 'target', r.data->>'target',
      'diff', public.arr_num(c) - coalesce(public.arr_num(r.data->>'amount'), 0));
    if public.arr_num(c) is distinct from public.arr_num(r.data->>'amount') then nd := nd + 1; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', c), updated_at = now(), updated_by = auth.uid() where id = r.id;
  end loop;
  if jsonb_array_length(res) = 0 then raise exception 'Bitte mindestens einen Artikel zählen.'; end if;
  insert into public.arr_inventories(created_by, note, items) values (auth.uid(), nullif(left(trim(coalesce(p_note, '')), 500), ''), res) returning id into v;
  perform public.arr_log_add('hat eine Inventur durchgeführt:', null, jsonb_array_length(res) || ' Artikel gezählt, ' || nd || ' Abweichungen');
  return v;
end;
$$;

-- ═══ Charakterbild ═══
alter table public.arr_profiles add column if not exists avatar_url text check (avatar_url is null or (char_length(avatar_url) <= 300 and avatar_url like 'https://wlnimmedzesyddaunahm.supabase.co/storage/v1/object/public/arr-avatars/%'));
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('arr-avatars', 'arr-avatars', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 2097152, allowed_mime_types = array['image/jpeg','image/png','image/webp'];
drop policy if exists arr_avatars_insert on storage.objects;
create policy arr_avatars_insert on storage.objects for insert to authenticated with check (bucket_id = 'arr-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text and (select public.arr_is_active()));
drop policy if exists arr_avatars_update on storage.objects;
create policy arr_avatars_update on storage.objects for update to authenticated using (bucket_id = 'arr-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists arr_avatars_delete on storage.objects;
create policy arr_avatars_delete on storage.objects for delete to authenticated using (bucket_id = 'arr-avatars' and ((storage.foldername(name))[1] = (select auth.uid())::text or (select public.arr_can('users_edit'))));
create or replace function public.arr_set_avatar(p_url text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if p_url is not null and p_url not like 'https://wlnimmedzesyddaunahm.supabase.co/storage/v1/object/public/arr-avatars/' || auth.uid()::text || '/%' then raise exception 'Ungültige Bild-Adresse.'; end if;
  update public.arr_profiles set avatar_url = p_url where id = auth.uid();
end;
$$;
create or replace function public.arr_remove_avatar(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user is distinct from auth.uid() and not public.arr_can('users_edit') then raise exception 'Dir fehlt das Recht, Bilder anderer zu entfernen.'; end if;
  update public.arr_profiles set avatar_url = null where id = p_user;
  if p_user is distinct from auth.uid() then perform public.arr_log_add('hat das Charakterbild entfernt von', p_user, (select display_name from public.arr_profiles where id = p_user)); end if;
end;
$$;

-- ═══ Datensicherung ═══
insert into storage.buckets(id, name, public, file_size_limit) values ('arr-backups', 'arr-backups', false, 52428800)
on conflict (id) do update set public = false;
drop policy if exists arr_backups_read on storage.objects;
create policy arr_backups_read on storage.objects for select to authenticated using (bucket_id = 'arr-backups' and (select public.arr_can('backup_view')));

create or replace function public.arr_backup_data()
returns jsonb language sql stable security definer set search_path = '' as $$
select jsonb_build_object(
'Mitglieder', (select coalesce(jsonb_agg(to_jsonb(t) - 'dashboard' order by t.display_name),'[]') from public.arr_profiles t),
'Mitglieder-Details', (select coalesce(jsonb_agg(t),'[]') from public.arr_member_admin_details t),
'Ränge', (select coalesce(jsonb_agg(t order by t.number desc),'[]') from public.arr_ranks t),
'Rollen', (select coalesce(jsonb_agg(t order by t.rank),'[]') from public.arr_roles t),
'Rollen-Zuweisung', (select coalesce(jsonb_agg(t),'[]') from public.arr_member_roles t),
'Abmeldungen', (select coalesce(jsonb_agg(t order by t.date_from desc),'[]') from public.arr_absences t),
'Dienstzeiten', (select coalesce(jsonb_agg(t order by t.started_at desc),'[]') from public.arr_duty t),
'Städte', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_cities t),
'Termine', (select coalesce(jsonb_agg(t order by t.starts_at),'[]') from public.arr_events t),
'Termin-Serien', (select coalesce(jsonb_agg(t),'[]') from public.arr_event_series t),
'Zusagen', (select coalesce(jsonb_agg(t),'[]') from public.arr_rsvps t),
'Beiträge', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_posts t),
'Antworten', (select coalesce(jsonb_agg(t order by t.created_at),'[]') from public.arr_replies t),
'Umfragen', (select coalesce(jsonb_agg(t),'[]') from public.arr_polls t),
'Medikamente', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_medications t),
'Lehrbuch-Kapitel', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_book_chapters t),
'Lehrbuch-Einträge', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_book_entries t),
'Zuständigkeiten', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_responsibilities t),
'Datensätze', (select coalesce(jsonb_agg(t order by t.kind, t.sort),'[]') from public.arr_records t),
'Inventuren', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_inventories t),
'Verwarnungen', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_warnings t),
'Personalakte', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_staff_notes t),
'Blacklist', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_blacklist t),
'Wochenrückblicke', (select coalesce(jsonb_agg(t order by t.week_start desc),'[]') from public.arr_weekly t),
'Einstellungen', (select coalesce(jsonb_agg(t),'[]') from public.arr_settings t),
'Protokoll', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from (select * from public.arr_log order by created_at desc limit 5000) t))
$$;
revoke all on function public.arr_backup_data() from public, anon, authenticated;
grant execute on function public.arr_backup_data() to service_role;
create or replace function public.arr_backup_log(p_user uuid, p_name text)
returns void language sql security definer set search_path = '' as $$
  insert into public.arr_log(actor, action, target, detail) values (p_user, 'hat eine Datensicherung erstellt:', null, p_name)
$$;
revoke all on function public.arr_backup_log(uuid, text) from public, anon, authenticated;
grant execute on function public.arr_backup_log(uuid, text) to service_role;

-- ═══ Rechte vergeben ═══
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory']) x) where 'manage_roles' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['inventory']) x) where 'pstock_edit' = any(perms);

do $$ declare f text; begin
  foreach f in array array['arr_inactive_members()','arr_save_inactive_days(int)','arr_weekly_preview()','arr_weekly_now()','arr_save_weekly_post(boolean)','arr_post_confirm(uuid)','arr_post_readers(uuid)','arr_poll_create(uuid,text,text[],boolean,boolean,timestamptz)','arr_poll_vote(uuid,int[])','arr_poll_get(uuid)','arr_poll_delete(uuid)','arr_poll_close(uuid)','arr_cert_log(uuid,text)','arr_inventory_save(jsonb,text)','arr_set_avatar(text)','arr_remove_avatar(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_post_reads') then execute 'alter publication supabase_realtime add table public.arr_post_reads'; end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_polls') then execute 'alter publication supabase_realtime add table public.arr_polls'; end if;
end $$;

-- ═══ Zeitpläne (UTC) ═══
do $$ begin
  if exists (select 1 from cron.job where jobname = 'arr-weekly') then perform cron.unschedule('arr-weekly'); end if;
  perform cron.schedule('arr-weekly', '0 19 * * 0', 'select public.arr_weekly_run()');
  if exists (select 1 from cron.job where jobname = 'arr-post-remind') then perform cron.unschedule('arr-post-remind'); end if;
  perform cron.schedule('arr-post-remind', '0 17 * * *', 'select public.arr_post_reminders()');
  if exists (select 1 from cron.job where jobname = 'arr-backup') then perform cron.unschedule('arr-backup'); end if;
  perform cron.schedule('arr-backup', '0 2 * * 0', $cmd$select net.http_post(url := 'https://wlnimmedzesyddaunahm.supabase.co/functions/v1/arr-backup', headers := jsonb_build_object('Content-Type','application/json','x-arr-secret',(select decrypted_secret from vault.decrypted_secrets where name = 'arr_push_secret')), body := '{"source":"cron"}'::jsonb, timeout_milliseconds := 60000)$cmd$);
end $$;


-- ÄRR Portal – Version 31: Dokumente (Verwaltung → Berichte → Dokumente). Nach rights_v30.sql ausführen.
-- Neue Rechte docs_view / docs_edit (arr_all_perms um diese ergänzt), Datensatz-Art „document“, Changelog-Link als erster Eintrag.
alter table public.arr_records drop constraint if exists arr_records_kind_check;
alter table public.arr_records add constraint arr_records_kind_check check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon','price','recipe','notice','document'));
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['docs_view','docs_edit']) x) where 'manage_roles' = any(perms);
insert into public.arr_records(kind, data, sort)
select 'document', '{"title":"RR Ärzte Changelog","url":"https://docs.google.com/document/d/17q3tMlZB6iEh85VGgCwfHPsh9zKeM-2y2eeoZX-5sHE/view","note":"Alle Änderungen an der Webseite mit Datum (Ansicht)"}'::jsonb, 1
where not exists (select 1 from public.arr_records where kind = 'document');
-- arr_record_can: Zweig „when 'document' then arr_can(docs_edit|docs_view)“ ergänzt (siehe Migration arr_v31_documents).
revoke all on function public.arr_posts_must_read_notify() from public, anon, authenticated;
revoke all on function public.arr_posts_must_read_guard() from public, anon, authenticated;


-- ÄRR Portal – Version 32: Diagnose-Hilfe (Dringlichkeit, Wortliste). Nach rights_v31.sql ausführen.
alter table public.arr_book_entries add column if not exists urgency text check (urgency is null or urgency in ('high','mid','low'));
alter table public.arr_settings add column if not exists diag_synonyms jsonb not null default '[]'::jsonb check (jsonb_typeof(diag_synonyms) = 'array' and pg_column_size(diag_synonyms) < 20000);
-- arr_save_synonyms(p jsonb) (Recht book_edit) und arr_save_book_entry mit Feld „urgency“: siehe Migration arr_v32_diagnosis.


-- ÄRR Portal – Version 33: Testkonten mit Rückgängig-Funktion. Nach rights_v32.sql ausführen.
-- Nur der Owner kann ein Konto als Testkonto markieren. Alles, was ein Testkonto ändert,
-- wird mit dem vorherigen Stand protokolliert und kann je Aktion oder komplett zurückgenommen werden.

alter table public.arr_profiles add column if not exists is_test boolean not null default false;

create or replace function public.arr_all_perms() returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo'
  ]::text[]
$$;

create table if not exists public.arr_undo_log (
  id bigserial primary key,
  at timestamptz not null default now(),
  tx bigint not null,
  actor uuid not null,
  tbl text not null,
  op text not null check (op in ('INSERT','UPDATE','DELETE')),
  pk jsonb not null,
  old_row jsonb,
  new_row jsonb,
  undone_at timestamptz,
  undone_by uuid,
  conflict text
);
create index if not exists arr_undo_log_tx on public.arr_undo_log(actor, tx);
alter table public.arr_undo_log enable row level security;
revoke all on public.arr_undo_log from anon, authenticated;

-- Schutz: is_test darf nur über arr_test_set geändert werden
create or replace function public.arr_profiles_test_guard() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.is_test is distinct from old.is_test and coalesce(current_setting('arr.allow_test', true), '') <> '1' then
    raise exception 'Testkonten kann nur der Owner festlegen.';
  end if;
  return new;
end $$;
drop trigger if exists arr_profiles_test_guard on public.arr_profiles;
create trigger arr_profiles_test_guard before update on public.arr_profiles for each row execute function public.arr_profiles_test_guard();
revoke all on function public.arr_profiles_test_guard() from public, anon, authenticated;

-- Aufzeichnung (TG_ARGV = Primärschlüssel-Spalten)
create or replace function public.arr_undo_capture() returns trigger language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); o jsonb; n jsonb; k jsonb := '{}'; c text; src jsonb;
begin
  if uid is null or coalesce(current_setting('arr.undoing', true), '') = '1' then return null; end if;
  if not exists (select 1 from public.arr_profiles where id = uid and is_test) then return null; end if;
  if tg_op <> 'INSERT' then o := to_jsonb(old); end if;
  if tg_op <> 'DELETE' then n := to_jsonb(new); end if;
  if tg_op = 'UPDATE' and (o - 'last_seen_at' - 'updated_at') = (n - 'last_seen_at' - 'updated_at') then return null; end if;
  src := coalesce(o, n);
  foreach c in array tg_argv loop k := k || jsonb_build_object(c, src -> c); end loop;
  insert into public.arr_undo_log(tx, actor, tbl, op, pk, old_row, new_row) values (txid_current(), uid, tg_table_name, tg_op, k, o, n);
  return null;
end $$;
revoke all on function public.arr_undo_capture() from public, anon, authenticated;

-- Trigger an alle Portal-Tabellen hängen (auch für spätere Tabellen erneut aufrufbar)
create or replace function public.arr_undo_attach_all() returns int language plpgsql security definer set search_path = '' as $$
declare r record; cnt int := 0;
begin
  for r in
    select c.relname, (select string_agg(quote_literal(a.attname), ',' order by array_position(i.indkey::int2[], a.attnum))
                       from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
                       where i.indrelid = c.oid and i.indisprimary) pk
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname like 'arr\_%'
      and c.relname not in ('arr_undo_log', 'arr_duty_seen', 'arr_push_subs')
  loop
    if r.pk is null then continue; end if;
    execute format('drop trigger if exists arr_undo_capture on public.%I', r.relname);
    execute format('create trigger arr_undo_capture after insert or update or delete on public.%I for each row execute function public.arr_undo_capture(%s)', r.relname, r.pk);
    cnt := cnt + 1;
  end loop;
  return cnt;
end $$;
revoke all on function public.arr_undo_attach_all() from public, anon, authenticated;
select public.arr_undo_attach_all();

-- Owner: Testkonto an/aus
create or replace function public.arr_test_set(p_user uuid, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false) then raise exception 'Nur der Owner kann Testkonten festlegen.'; end if;
  if (select is_owner from public.arr_profiles where id = p_user) then raise exception 'Der Owner kann kein Testkonto sein.'; end if;
  perform set_config('arr.allow_test', '1', true);
  update public.arr_profiles set is_test = coalesce(p_on, false) where id = p_user;
  if not found then raise exception 'Mitglied nicht gefunden.'; end if;
  perform public.arr_log_add(case when p_on then 'Als Testkonto markiert' else 'Testkonto aufgehoben' end, p_user, null::text);
end $$;
revoke all on function public.arr_test_set(uuid, boolean) from public, anon; grant execute on function public.arr_test_set(uuid, boolean) to authenticated;

-- Liste der Aktionen (gruppiert je Vorgang)
create or replace function public.arr_undo_list(p_limit int default 150) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('test_undo') then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(g order by g->>'at' desc) from (
    select jsonb_build_object('tx', l.tx, 'actor', l.actor, 'at', min(l.at), 'count', count(*),
      'undone', bool_and(l.undone_at is not null), 'undone_at', max(l.undone_at), 'conflict', max(l.conflict),
      'items', jsonb_agg(jsonb_build_object('id', l.id, 'tbl', l.tbl, 'op', l.op,
        'label', coalesce(coalesce(l.new_row, l.old_row)->>'title', coalesce(l.new_row, l.old_row)->>'name', coalesce(l.new_row, l.old_row)->'data'->>'name', coalesce(l.new_row, l.old_row)->>'display_name', coalesce(l.new_row, l.old_row)->>'action', coalesce(l.new_row, l.old_row)->>'body'),
        'kind', coalesce(l.new_row, l.old_row)->>'kind',
        'changed', case when l.op = 'UPDATE' then (select jsonb_agg(e.key) from jsonb_each(l.new_row) e where e.value is distinct from l.old_row->e.key and e.key not in ('updated_at','last_seen_at')) end,
        'undone', l.undone_at is not null) order by l.id)) g
    from public.arr_undo_log l group by l.tx, l.actor order by min(l.at) desc limit greatest(1, least(p_limit, 500))) s), '[]'::jsonb);
end $$;
revoke all on function public.arr_undo_list(int) from public, anon; grant execute on function public.arr_undo_list(int) to authenticated;

-- Eine Aktion zurücknehmen (intern)
create or replace function public.arr_undo_tx_internal(p_tx bigint, p_actor uuid) returns text language plpgsql security definer set search_path = '' as $$
declare l record; cur jsonb; w text; cols text; kc text;
begin
  perform set_config('arr.undoing', '1', true);
  set local session_replication_role = replica;
  for l in select * from public.arr_undo_log where tx = p_tx and actor = p_actor and undone_at is null order by id desc loop
    select string_agg(format('%I = (%L::jsonb ->> %L)::%s', e.key, l.pk, e.key, format_type(a.atttypid, a.atttypmod)), ' and ') into w
      from jsonb_each(l.pk) e join pg_attribute a on a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attname = e.key;
    execute format('select to_jsonb(t) from public.%I t where %s', l.tbl, w) into cur;
    if l.op = 'INSERT' then
      if cur is not null and (cur - 'last_seen_at' - 'updated_at') <> (l.new_row - 'last_seen_at' - 'updated_at') then
        raise exception 'conflict:%', l.tbl;
      end if;
      if cur is not null then execute format('delete from public.%I where %s', l.tbl, w); end if;
    elsif l.op = 'UPDATE' then
      if cur is null then raise exception 'conflict:%', l.tbl; end if;
      if (cur - 'last_seen_at' - 'updated_at') <> (l.new_row - 'last_seen_at' - 'updated_at') then raise exception 'conflict:%', l.tbl; end if;
      select string_agg(format('%I', a.attname), ',') into cols from pg_attribute a
        where a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attnum > 0 and not a.attisdropped and l.old_row ? a.attname;
      execute format('update public.%I t set (%s) = (select %s from jsonb_populate_record(null::public.%I, %L::jsonb)) where %s', l.tbl, cols, cols, l.tbl, l.old_row, w);
    else
      if cur is not null then
        if (cur - 'last_seen_at' - 'updated_at') = (l.old_row - 'last_seen_at' - 'updated_at') then null; else raise exception 'conflict:%', l.tbl; end if;
      else
        select string_agg(format('%I', a.attname), ',') into cols from pg_attribute a
          where a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attnum > 0 and not a.attisdropped and l.old_row ? a.attname;
        execute format('insert into public.%I (%s) select %s from jsonb_populate_record(null::public.%I, %L::jsonb)', l.tbl, cols, cols, l.tbl, l.old_row);
      end if;
    end if;
  end loop;
  update public.arr_undo_log set undone_at = now(), undone_by = auth.uid(), conflict = null where tx = p_tx and actor = p_actor and undone_at is null;
  set local session_replication_role = origin;
  return 'ok';
end $$;
revoke all on function public.arr_undo_tx_internal(bigint, uuid) from public, anon, authenticated;

create or replace function public.arr_undo_tx(p_tx bigint, p_actor uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare msg text;
begin
  if not public.arr_can('test_undo') then raise exception 'Keine Berechtigung.'; end if;
  begin
    perform public.arr_undo_tx_internal(p_tx, p_actor);
  exception when others then
    msg := sqlerrm;
    set local session_replication_role = origin;
    if msg like 'conflict:%' then
      update public.arr_undo_log set conflict = 'Eintrag wurde danach von jemand anderem geändert' where tx = p_tx and actor = p_actor and undone_at is null;
      return jsonb_build_object('ok', false, 'conflict', true);
    end if;
    raise;
  end;
  perform public.arr_log_add('Teständerung rückgängig gemacht', p_actor, null::text);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.arr_undo_tx(bigint, uuid) from public, anon; grant execute on function public.arr_undo_tx(bigint, uuid) to authenticated;

create or replace function public.arr_undo_all(p_actor uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare t record; ok int := 0; bad int := 0;
begin
  if not public.arr_can('test_undo') then raise exception 'Keine Berechtigung.'; end if;
  for t in select tx, max(id) mx from public.arr_undo_log where actor = p_actor and undone_at is null group by tx order by mx desc loop
    begin
      perform public.arr_undo_tx_internal(t.tx, p_actor); ok := ok + 1;
    exception when others then
      set local session_replication_role = origin;
      if sqlerrm not like 'conflict:%' then raise; end if;
      update public.arr_undo_log set conflict = 'Eintrag wurde danach von jemand anderem geändert' where tx = t.tx and actor = p_actor and undone_at is null;
      bad := bad + 1;
    end;
  end loop;
  perform public.arr_log_add('Alle Teständerungen rückgängig gemacht', p_actor, ok || ' Aktionen' || case when bad > 0 then ', ' || bad || ' Konflikte' else '' end);
  return jsonb_build_object('ok', ok, 'conflicts', bad);
end $$;
revoke all on function public.arr_undo_all(uuid) from public, anon; grant execute on function public.arr_undo_all(uuid) to authenticated;

-- Erledigte Einträge aufräumen
create or replace function public.arr_undo_clear(p_actor uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('test_undo') then raise exception 'Keine Berechtigung.'; end if;
  delete from public.arr_undo_log where actor = p_actor and undone_at is not null;
end $$;
revoke all on function public.arr_undo_clear(uuid) from public, anon; grant execute on function public.arr_undo_clear(uuid) to authenticated;


-- v33 Nachtrag: Gelesen-Status zählt nicht als Konflikt
create or replace function public.arr_undo_tx_internal(p_tx bigint, p_actor uuid) returns text language plpgsql security definer set search_path = '' as $$
declare l record; cur jsonb; w text; cols text; kc text;
begin
  perform set_config('arr.undoing', '1', true);
  set local session_replication_role = replica;
  for l in select * from public.arr_undo_log where tx = p_tx and actor = p_actor and undone_at is null order by id desc loop
    select string_agg(format('%I = (%L::jsonb ->> %L)::%s', e.key, l.pk, e.key, format_type(a.atttypid, a.atttypmod)), ' and ') into w
      from jsonb_each(l.pk) e join pg_attribute a on a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attname = e.key;
    execute format('select to_jsonb(t) from public.%I t where %s', l.tbl, w) into cur;
    if l.op = 'INSERT' then
      if cur is not null and (cur - 'last_seen_at' - 'updated_at' - 'read') <> (l.new_row - 'last_seen_at' - 'updated_at' - 'read') then
        raise exception 'conflict:%', l.tbl;
      end if;
      if cur is not null then execute format('delete from public.%I where %s', l.tbl, w); end if;
    elsif l.op = 'UPDATE' then
      if cur is null then raise exception 'conflict:%', l.tbl; end if;
      if (cur - 'last_seen_at' - 'updated_at' - 'read') <> (l.new_row - 'last_seen_at' - 'updated_at' - 'read') then raise exception 'conflict:%', l.tbl; end if;
      select string_agg(format('%I', a.attname), ',') into cols from pg_attribute a
        where a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attnum > 0 and not a.attisdropped and l.old_row ? a.attname;
      execute format('update public.%I t set (%s) = (select %s from jsonb_populate_record(null::public.%I, %L::jsonb)) where %s', l.tbl, cols, cols, l.tbl, l.old_row, w);
    else
      if cur is not null then
        if (cur - 'last_seen_at' - 'updated_at' - 'read') = (l.old_row - 'last_seen_at' - 'updated_at' - 'read') then null; else raise exception 'conflict:%', l.tbl; end if;
      else
        select string_agg(format('%I', a.attname), ',') into cols from pg_attribute a
          where a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attnum > 0 and not a.attisdropped and l.old_row ? a.attname;
        execute format('insert into public.%I (%s) select %s from jsonb_populate_record(null::public.%I, %L::jsonb)', l.tbl, cols, cols, l.tbl, l.old_row);
      end if;
    end if;
  end loop;
  update public.arr_undo_log set undone_at = now(), undone_by = auth.uid(), conflict = null where tx = p_tx and actor = p_actor and undone_at is null;
  set local session_replication_role = origin;
  return 'ok';
end $$;

-- ÄRR Portal – Version 34: Versionen im Lehrbuch. Nach rights_v33.sql ausführen.
create table if not exists public.arr_book_versions (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null,
  snapshot jsonb not null,
  version_at timestamptz,
  version_by uuid,
  replaced_at timestamptz not null default now(),
  replaced_by uuid
);
create index if not exists arr_book_versions_entry on public.arr_book_versions(entry_id, replaced_at desc);
alter table public.arr_book_versions enable row level security;
revoke all on public.arr_book_versions from anon, authenticated;

create or replace function public.arr_book_version_save() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (old.title, old.symptoms, old.treatment, old.aftercare, old.urgency, old.chapter_id) is not distinct from (new.title, new.symptoms, new.treatment, new.aftercare, new.urgency, new.chapter_id) then return new; end if;
  insert into public.arr_book_versions(entry_id, snapshot, version_at, version_by, replaced_by)
    values (old.id, jsonb_build_object('title', old.title, 'symptoms', old.symptoms, 'treatment', old.treatment, 'aftercare', old.aftercare, 'urgency', old.urgency, 'chapter_id', old.chapter_id), old.updated_at, old.updated_by, auth.uid());
  delete from public.arr_book_versions where entry_id = old.id and id not in (select id from public.arr_book_versions where entry_id = old.id order by replaced_at desc limit 30);
  new.updated_at := now(); new.updated_by := coalesce(auth.uid(), new.updated_by);
  return new;
end $$;
revoke all on function public.arr_book_version_save() from public, anon, authenticated;
drop trigger if exists arr_book_version_save on public.arr_book_entries;
create trigger arr_book_version_save before update on public.arr_book_entries for each row execute function public.arr_book_version_save();

create or replace function public.arr_book_versions_of(p_entry uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('book_view') then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'snapshot', v.snapshot, 'version_at', v.version_at, 'version_by', v.version_by, 'replaced_at', v.replaced_at, 'replaced_by', v.replaced_by) order by v.replaced_at desc)
    from public.arr_book_versions v where v.entry_id = p_entry), '[]'::jsonb);
end $$;
revoke all on function public.arr_book_versions_of(uuid) from public, anon; grant execute on function public.arr_book_versions_of(uuid) to authenticated;

create or replace function public.arr_book_restore(p_version uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v public.arr_book_versions;
begin
  if not public.arr_can('book_edit') then raise exception 'Keine Berechtigung.'; end if;
  select * into v from public.arr_book_versions where id = p_version;
  if v.id is null then raise exception 'Version nicht gefunden.'; end if;
  update public.arr_book_entries set title = v.snapshot->>'title', symptoms = v.snapshot->>'symptoms', treatment = v.snapshot->>'treatment', aftercare = v.snapshot->>'aftercare', urgency = v.snapshot->>'urgency',
    chapter_id = coalesce((select c.id from public.arr_book_chapters c where c.id = (v.snapshot->>'chapter_id')::uuid), chapter_id)
    where id = v.entry_id;
  if not found then raise exception 'Der Eintrag existiert nicht mehr.'; end if;
  perform public.arr_log_add('Lehrbuch-Version wiederhergestellt', null::uuid, v.snapshot->>'title');
end $$;
revoke all on function public.arr_book_restore(uuid) from public, anon; grant execute on function public.arr_book_restore(uuid) to authenticated;

select public.arr_undo_attach_all();


-- ÄRR Portal – Version 35: Pharmazie-Paket. Nach rights_v34.sql ausführen.
-- Feste Verknüpfungen (Preis/Rezept → Lagerartikel), Warenkorb-Verkauf mit Rabatt & Bestandsprüfung,
-- Storno, Bestandsverlauf, Kassenprüfung, einheitliches Datum, Kassenbuch-Archiv.

alter table public.arr_settings add column if not exists cash_archive_days int not null default 14 check (cash_archive_days between 1 and 365);

create or replace function public.arr_save_cash_archive(p int) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  if p is null or p < 1 or p > 365 then raise exception 'Bitte 1 bis 365 Tage angeben.'; end if;
  update public.arr_settings set cash_archive_days = p where id = 1;
end $$;
revoke all on function public.arr_save_cash_archive(int) from public, anon; grant execute on function public.arr_save_cash_archive(int) to authenticated;

-- ── Einheitliches Datum (TT.MM.JJJJ) + Zeitstempel ts für Kassenbuch & Verkäufe
create or replace function public.arr_records_date_norm() returns trigger language plpgsql set search_path = '' as $$
declare d text; m text[]; dd int; mm int; yy int; nd text; od text; base timestamptz;
begin
  if new.kind not in ('pharma_cash', 'pharma_sale') then return new; end if;
  d := trim(coalesce(new.data->>'date', ''));
  od := case when tg_op = 'UPDATE' then trim(coalesce(old.data->>'date', '')) else null end;
  base := coalesce(new.created_at, now());
  if d = '' then
    if tg_op = 'INSERT' then
      new.data := new.data || jsonb_build_object('date', to_char(now() at time zone 'Europe/Berlin', 'DD.MM.YYYY'), 'ts', coalesce(new.data->>'ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF')));
    elsif new.data->>'ts' is null then
      new.data := new.data || jsonb_build_object('ts', to_char(base, 'YYYY-MM-DD"T"HH24:MI:SSOF'));
    end if;
    return new;
  end if;
  m := regexp_match(d, '^(\d{1,2})\.(\d{1,2})\.?(\d{2}|\d{4})?$');
  if m is null then
    if new.data->>'ts' is null then new.data := new.data || jsonb_build_object('ts', to_char(base, 'YYYY-MM-DD"T"HH24:MI:SSOF')); end if;
    return new;
  end if;
  dd := m[1]::int; mm := m[2]::int;
  if dd < 1 or dd > 31 or mm < 1 or mm > 12 then return new; end if;
  if m[3] is not null then yy := m[3]::int; if yy < 100 then yy := yy + 2000; end if;
  else
    yy := extract(year from (case when new.data->>'ts' is not null and d = od then (new.data->>'ts')::timestamptz else base end) at time zone 'Europe/Berlin')::int;
    begin
      if make_date(yy, mm, dd) > (base at time zone 'Europe/Berlin')::date + 2 then yy := yy - 1; end if;
    exception when others then null; end;
  end if;
  begin
    nd := to_char(make_date(yy, mm, dd), 'DD.MM.YYYY');
  exception when others then return new; end;
  new.data := new.data || jsonb_build_object('date', nd);
  if new.data->>'ts' is null or (tg_op = 'UPDATE' and od is distinct from d and od is distinct from nd)
     or to_char(((new.data->>'ts')::timestamptz) at time zone 'Europe/Berlin', 'DD.MM.YYYY') <> nd then
    new.data := new.data || jsonb_build_object('ts', to_char(make_timestamptz(yy, mm, dd, 12, 0, 0, 'Europe/Berlin'), 'YYYY-MM-DD"T"HH24:MI:SSOF'));
  end if;
  return new;
end $$;
revoke all on function public.arr_records_date_norm() from public, anon, authenticated;
drop trigger if exists arr_records_date_norm on public.arr_records;
create trigger arr_records_date_norm before insert or update on public.arr_records for each row execute function public.arr_records_date_norm();

-- ── Bestandsverlauf
create table if not exists public.arr_stock_moves (
  id bigserial primary key,
  stock_id uuid not null,
  at timestamptz not null default now(),
  by uuid,
  delta numeric,
  new_amount text,
  reason text
);
create index if not exists arr_stock_moves_stock on public.arr_stock_moves(stock_id, at desc);
alter table public.arr_stock_moves enable row level security;
revoke all on public.arr_stock_moves from anon, authenticated;

create or replace function public.arr_stock_move_log() returns trigger language plpgsql security definer set search_path = '' as $$
declare a numeric; b numeric; why text := nullif(current_setting('arr.move_reason', true), '');
begin
  if new.kind <> 'pharma_stock' then return null; end if;
  a := public.arr_num(new.data->>'amount');
  if tg_op = 'UPDATE' then
    b := public.arr_num(old.data->>'amount');
    if (new.data->>'amount') is not distinct from (old.data->>'amount') then return null; end if;
  end if;
  insert into public.arr_stock_moves(stock_id, by, delta, new_amount, reason)
    values (new.id, auth.uid(), case when tg_op = 'INSERT' then a else a - coalesce(b, 0) end, new.data->>'amount',
      coalesce(why, case when tg_op = 'INSERT' then 'Artikel angelegt' else 'Von Hand geändert' end));
  delete from public.arr_stock_moves where stock_id = new.id and id not in (select id from public.arr_stock_moves where stock_id = new.id order by id desc limit 300);
  return null;
end $$;
revoke all on function public.arr_stock_move_log() from public, anon, authenticated;
drop trigger if exists arr_stock_move_log on public.arr_records;
create trigger arr_stock_move_log after insert or update on public.arr_records for each row execute function public.arr_stock_move_log();

create or replace function public.arr_stock_moves_of(p_stock uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('pstock_view') then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('at', m.at, 'by', m.by, 'delta', m.delta, 'amount', m.new_amount, 'reason', m.reason) order by m.id desc)
    from (select * from public.arr_stock_moves where stock_id = p_stock order by id desc limit 150) m), '[]'::jsonb);
end $$;
revoke all on function public.arr_stock_moves_of(uuid) from public, anon; grant execute on function public.arr_stock_moves_of(uuid) to authenticated;

-- Lager auffüllen (Einkaufsliste „Eingekauft“)
create or replace function public.arr_stock_add(p_stock uuid, p_qty numeric, p_reason text) returns text language plpgsql security definer set search_path = '' as $$
declare st public.arr_records; n text;
begin
  if not public.arr_can('pstock_edit') then raise exception 'Dir fehlt das Recht „Bestand bearbeiten“.'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 1000000 then raise exception 'Bitte eine gültige Menge angeben.'; end if;
  select * into st from public.arr_records where id = p_stock and kind = 'pharma_stock' for update;
  if st.id is null then raise exception 'Lagerartikel nicht gefunden – bitte neu laden.'; end if;
  perform set_config('arr.move_reason', left(coalesce(nullif(trim(p_reason), ''), 'Eingekauft'), 120), true);
  n := public.arr_fmt_num(coalesce(public.arr_num(st.data->>'amount'), 0) + p_qty);
  update public.arr_records set data = (data - 'buyer') || jsonb_build_object('amount', n), updated_at = now(), updated_by = auth.uid() where id = st.id;
  perform set_config('arr.move_reason', '', true);
  return n;
end $$;
revoke all on function public.arr_stock_add(uuid, numeric, text) from public, anon; grant execute on function public.arr_stock_add(uuid, numeric, text) to authenticated;

-- ── Inventur mit Verlaufs-Grund
create or replace function public.arr_inventory_save(p_items jsonb, p_note text) returns uuid language plpgsql security definer set search_path = '' as $$
declare it jsonb; r public.arr_records; res jsonb := '[]'::jsonb; c text; nd int := 0; v uuid;
begin
  if not public.arr_can('inventory') then raise exception 'Dir fehlt das Recht „Inventur durchführen“.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Bitte mindestens einen Artikel zählen.'; end if;
  perform set_config('arr.move_reason', 'Inventur', true);
  for it in select * from jsonb_array_elements(p_items) loop
    c := trim(coalesce(it->>'counted', ''));
    if c = '' then continue; end if;
    if public.arr_num(c) is null then raise exception 'Ungültige Zahl: %', c; end if;
    select * into r from public.arr_records where id = (it->>'id')::uuid and kind = 'pharma_stock' for update;
    if r.id is null then continue; end if;
    res := res || jsonb_build_object('id', r.id, 'name', r.data->>'name', 'before', r.data->>'amount', 'counted', c, 'target', r.data->>'target',
      'diff', public.arr_num(c) - coalesce(public.arr_num(r.data->>'amount'), 0));
    if public.arr_num(c) is distinct from public.arr_num(r.data->>'amount') then nd := nd + 1; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', c), updated_at = now(), updated_by = auth.uid() where id = r.id;
  end loop;
  perform set_config('arr.move_reason', '', true);
  if jsonb_array_length(res) = 0 then raise exception 'Bitte mindestens einen Artikel zählen.'; end if;
  insert into public.arr_inventories(created_by, note, items) values (auth.uid(), nullif(left(trim(coalesce(p_note, '')), 500), ''), res) returning id into v;
  perform public.arr_log_add('hat eine Inventur durchgeführt:', null, jsonb_array_length(res) || ' Artikel gezählt, ' || nd || ' Abweichungen');
  return v;
end $$;

-- ── Herstellen: feste Verknüpfung Rezept → Lagerartikel + Verlauf
create or replace function public.arr_produce(p_recipe uuid, p_times integer, p_force boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.arr_records; ing jsonb; st public.arr_records; have numeric; need numeric; short text[] := '{}'; used text[] := '{}'; skipped text[] := '{}';
  out_n numeric; prod public.arr_records; link uuid;
begin
  if not public.arr_can('pharma_produce') then raise exception 'Dir fehlt das Recht „Herstellen (Lager buchen)“.'; end if;
  if p_times is null or p_times < 1 or p_times > 10000 then raise exception 'Bitte eine Anzahl von 1 bis 10000 angeben.'; end if;
  select * into r from public.arr_records where id = p_recipe and kind = 'recipe';
  if not found then raise exception 'Rezept nicht gefunden – bitte neu laden.'; end if;
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    need := coalesce((ing->>'qty')::numeric, 1) * p_times;
    select * into st from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(ing->>'item') limit 1;
    have := public.arr_num(st.data->>'amount');
    if st.id is null or have is null then skipped := skipped || (ing->>'item'); continue; end if;
    if have < need then short := short || (ing->>'item' || ' (' || public.arr_fmt_num(have) || ' von ' || public.arr_fmt_num(need) || ')'); end if;
  end loop;
  if cardinality(short) > 0 and not coalesce(p_force, false) then
    return jsonb_build_object('ok', false, 'short', to_jsonb(short));
  end if;
  out_n := coalesce((r.data->>'yield')::numeric, 1) * p_times;
  perform set_config('arr.move_reason', 'Herstellung: ' || public.arr_fmt_num(out_n) || '× ' || (r.data->>'name'), true);
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    need := coalesce((ing->>'qty')::numeric, 1) * p_times;
    select * into st from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(ing->>'item') limit 1 for update;
    have := public.arr_num(st.data->>'amount');
    if st.id is null or have is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - need, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
    used := used || (public.arr_fmt_num(need) || '× ' || (ing->>'item'));
  end loop;
  begin link := nullif(r.data->>'stock_id', '')::uuid; exception when others then link := null; end;
  if link is not null then select * into prod from public.arr_records where id = link and kind = 'pharma_stock' for update; end if;
  if prod.id is null then
    select * into prod from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(r.data->>'name') limit 1 for update;
  end if;
  if prod.id is null then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_stock', jsonb_build_object('name', r.data->>'name', 'amount', public.arr_fmt_num(out_n)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_stock'), 0) + 1, auth.uid(), auth.uid()) returning * into prod;
    update public.arr_records set data = data || jsonb_build_object('stock_id', prod.id) where id = r.id;
  else
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(coalesce(public.arr_num(prod.data->>'amount'), 0) + out_n)), updated_at = now(), updated_by = auth.uid() where id = prod.id;
  end if;
  perform set_config('arr.move_reason', '', true);
  perform public.arr_log_add('hat hergestellt:', null, public.arr_fmt_num(out_n) || '× ' || (r.data->>'name'));
  return jsonb_build_object('ok', true, 'made', out_n, 'used', to_jsonb(used), 'skipped', to_jsonb(skipped), 'short', to_jsonb(short), 'into', prod.data->>'name');
end $$;

-- ── Warenkorb-Verkauf
-- p_items: [{price: uuid, qty: int, stock?: uuid|null}]  (stock fehlt → Verknüpfung aus der Preisliste)
create or replace function public.arr_sell_cart(p_items jsonb, p_buyer text, p_partner uuid, p_cash boolean, p_force boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare it jsonb; pr public.arr_records; st public.arr_records; pa public.arr_records; q int; sid uuid; link uuid; lines jsonb := '[]'::jsonb; ln jsonb;
  sub numeric := 0; pct numeric := 0; total numeric; me text; buyer text; short text[] := '{}'; changes jsonb := '[]'::jsonb; need jsonb := '{}'::jsonb;
  cash_id uuid; sale_id uuid; names text; qty_sum int := 0; have numeric; k text;
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Bitte mindestens eine Position angeben.'; end if;
  if jsonb_array_length(p_items) > 30 then raise exception 'Höchstens 30 Positionen auf einmal.'; end if;
  if coalesce(p_cash, false) and not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  buyer := nullif(left(trim(coalesce(p_buyer, '')), 80), '');
  if p_partner is not null then
    select * into pa from public.arr_records where id = p_partner and kind = 'partner';
    if pa.id is null then raise exception 'Partner nicht gefunden – bitte neu laden.'; end if;
    pct := least(greatest(coalesce(public.arr_num(pa.data->>'discount'), 0), 0), 100);
    buyer := coalesce(buyer, pa.data->>'company');
  end if;
  -- Positionen prüfen
  for it in select * from jsonb_array_elements(p_items) loop
    q := floor(coalesce((it->>'qty')::numeric, 0));
    if q < 1 or q > 10000 then raise exception 'Bitte Mengen von 1 bis 10000 angeben.'; end if;
    select * into pr from public.arr_records where id = (it->>'price')::uuid and kind = 'price';
    if pr.id is null then raise exception 'Preis nicht gefunden – bitte neu laden.'; end if;
    begin link := nullif(pr.data->>'stock_id', '')::uuid; exception when others then link := null; end;
    if it ? 'stock' then
      sid := nullif(it->>'stock', '')::uuid;
      if sid is distinct from link and not public.arr_can('pstock_edit') then raise exception 'Dir fehlt das Recht „Bestand bearbeiten“, um einen anderen Lagerartikel zu wählen.'; end if;
    else sid := link; end if;
    st := null;
    if sid is not null then select * into st from public.arr_records where id = sid and kind = 'pharma_stock'; end if;
    lines := lines || jsonb_strip_nulls(jsonb_build_object('price_id', pr.id, 'name', pr.data->>'name', 'qty', q, 'unit', coalesce(public.arr_num(pr.data->>'price'), 0),
      'stock_id', st.id, 'stock_name', st.data->>'name'));
    sub := sub + coalesce(public.arr_num(pr.data->>'price'), 0) * q; qty_sum := qty_sum + q;
    if st.id is not null then need := need || jsonb_build_object(st.id::text, coalesce((need->>st.id::text)::numeric, 0) + q); end if;
  end loop;
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid;
    have := public.arr_num(st.data->>'amount');
    if have is not null and have < (need->>k)::numeric then short := short || (st.data->>'name' || ' (' || public.arr_fmt_num(have) || ' da, ' || (need->>k) || ' nötig)'); end if;
  end loop;
  if cardinality(short) > 0 and not coalesce(p_force, false) then return jsonb_build_object('ok', false, 'short', to_jsonb(short)); end if;
  total := round(sub * (1 - pct / 100), 2);
  select string_agg((l->>'qty') || 'x ' || (l->>'name'), ', ') into names from jsonb_array_elements(lines) l;
  -- Kassenbuch
  if coalesce(p_cash, false) and total > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'staff', me, 'party', buyer, 'accepted', me,
      'item', left(names || ' (Verkauf' || case when pct > 0 then ', ' || public.arr_fmt_num(pct) || ' % Rabatt' else '' end || ')', 1400), 'delivered', true, 'paid', true, 'income', total)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid()) returning id into cash_id;
  end if;
  -- Lager abziehen
  perform set_config('arr.move_reason', left('Verkauf' || coalesce(' an ' || buyer, ''), 120), true);
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := public.arr_num(st.data->>'amount');
    if have is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - (need->>k)::numeric, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
    changes := changes || jsonb_build_object('name', st.data->>'name', 'amount', public.arr_fmt_num(greatest(have - (need->>k)::numeric, 0)), 'taken', least(have, (need->>k)::numeric));
  end loop;
  perform set_config('arr.move_reason', '', true);
  -- tatsächlich abgezogene Mengen je Position merken (für Storno)
  select coalesce(jsonb_agg(case when l ? 'stock_id' then l || jsonb_build_object('taken', l->'qty') else l end), '[]'::jsonb) into lines from jsonb_array_elements(lines) l;
  insert into public.arr_records(kind, data, sort, created_by, updated_by)
  values ('pharma_sale', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'product', left(names, 600), 'qty', qty_sum::text, 'buyer', buyer, 'doctor', me,
    'total', total, 'subtotal', case when pct > 0 then round(sub, 2) end, 'discount', case when pct > 0 then pct end, 'partner', pa.data->>'company', 'items', lines, 'cash_id', cash_id)),
    coalesce((select max(sort) from public.arr_records where kind = 'pharma_sale'), 0) + 1, auth.uid(), auth.uid()) returning id into sale_id;
  perform public.arr_log_add('hat verkauft:', null, left(names || ' · ' || public.arr_fmt_num(total) || ' $', 300));
  return jsonb_build_object('ok', true, 'total', total, 'subtotal', round(sub, 2), 'discount', pct, 'sale', sale_id, 'changes', changes, 'short', to_jsonb(short));
end $$;
revoke all on function public.arr_sell_cart(jsonb, text, uuid, boolean, boolean) from public, anon; grant execute on function public.arr_sell_cart(jsonb, text, uuid, boolean, boolean) to authenticated;

-- ── Storno
create or replace function public.arr_sale_cancel(p_sale uuid, p_reason text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.arr_records; l jsonb; st public.arr_records; me text; back int := 0; cash public.arr_records; tot numeric;
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  select * into s from public.arr_records where id = p_sale and kind = 'pharma_sale' for update;
  if s.id is null then raise exception 'Verkauf nicht gefunden – bitte neu laden.'; end if;
  if (s.data->>'cancelled')::boolean is true then raise exception 'Dieser Verkauf ist bereits storniert.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  perform set_config('arr.move_reason', left('Storno' || coalesce(': ' || nullif(trim(p_reason), ''), ''), 120), true);
  for l in select * from jsonb_array_elements(coalesce(s.data->'items', '[]')) loop
    if l->>'stock_id' is null or coalesce((l->>'taken')::numeric, 0) <= 0 then continue; end if;
    select * into st from public.arr_records where id = (l->>'stock_id')::uuid and kind = 'pharma_stock' for update;
    if st.id is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(coalesce(public.arr_num(st.data->>'amount'), 0) + (l->>'taken')::numeric)), updated_at = now(), updated_by = auth.uid() where id = st.id;
    back := back + 1;
  end loop;
  perform set_config('arr.move_reason', '', true);
  tot := coalesce(public.arr_num(s.data->>'total'), 0);
  if s.data->>'cash_id' is not null then select * into cash from public.arr_records where id = (s.data->>'cash_id')::uuid and kind = 'pharma_cash'; end if;
  if cash.id is not null and tot > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'staff', me, 'party', s.data->>'buyer', 'accepted', me,
      'item', left('Storno: ' || coalesce(s.data->>'product', 'Verkauf') || coalesce(' – ' || nullif(trim(p_reason), ''), ''), 1400), 'delivered', true, 'paid', true, 'expense', tot, 'storno_of', s.id)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid());
  end if;
  update public.arr_records set data = data || jsonb_strip_nulls(jsonb_build_object('cancelled', true, 'cancelled_by', me, 'cancelled_at', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'cancel_reason', nullif(left(trim(coalesce(p_reason, '')), 200), ''))), updated_at = now(), updated_by = auth.uid() where id = s.id;
  perform public.arr_log_add('hat einen Verkauf storniert:', null, left(coalesce(s.data->>'product', '') || ' · ' || public.arr_fmt_num(tot) || ' $', 300));
  return jsonb_build_object('ok', true, 'stock_back', back, 'cash', cash.id is not null and tot > 0);
end $$;
revoke all on function public.arr_sale_cancel(uuid, text) from public, anon; grant execute on function public.arr_sale_cancel(uuid, text) to authenticated;

-- ── Kassenprüfung
create table if not exists public.arr_cash_checks (
  id uuid primary key default gen_random_uuid(),
  at timestamptz not null default now(),
  by uuid,
  counted numeric not null,
  expected numeric not null,
  diff numeric not null,
  note text
);
alter table public.arr_cash_checks enable row level security;
revoke all on public.arr_cash_checks from anon, authenticated;

create or replace function public.arr_cash_balance() returns numeric language sql stable security definer set search_path = '' as $$
  select round(coalesce(sum(coalesce(public.arr_num(data->>'income'), 0) - coalesce(public.arr_num(data->>'expense'), 0)), 0), 2) from public.arr_records where kind = 'pharma_cash'
$$;
revoke all on function public.arr_cash_balance() from public, anon, authenticated;

create or replace function public.arr_cash_check_add(p_counted numeric, p_note text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare e numeric := public.arr_cash_balance(); d numeric;
begin
  if not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  if p_counted is null or p_counted < -1000000 or p_counted > 100000000 then raise exception 'Bitte einen gültigen Betrag angeben.'; end if;
  d := round(p_counted - e, 2);
  insert into public.arr_cash_checks(by, counted, expected, diff, note) values (auth.uid(), round(p_counted, 2), e, d, nullif(left(trim(coalesce(p_note, '')), 300), ''));
  perform public.arr_log_add('hat die Kasse geprüft:', null, 'gezählt ' || public.arr_fmt_num(round(p_counted, 2)) || ' $, Differenz ' || public.arr_fmt_num(d) || ' $');
  return jsonb_build_object('expected', e, 'diff', d);
end $$;
revoke all on function public.arr_cash_check_add(numeric, text) from public, anon; grant execute on function public.arr_cash_check_add(numeric, text) to authenticated;

create or replace function public.arr_cash_checks_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('pcash_view') then raise exception 'Keine Berechtigung.'; end if;
  return jsonb_build_object('balance', public.arr_cash_balance(), 'checks', coalesce((select jsonb_agg(jsonb_build_object('at', c.at, 'by', c.by, 'counted', c.counted, 'expected', c.expected, 'diff', c.diff, 'note', c.note) order by c.at desc)
    from (select * from public.arr_cash_checks order by at desc limit 50) c), '[]'::jsonb));
end $$;
revoke all on function public.arr_cash_checks_list() from public, anon; grant execute on function public.arr_cash_checks_list() to authenticated;

select public.arr_undo_attach_all();


-- ÄRR Portal – Version 36: Archiv für Verkäufe. Nach rights_v35.sql ausführen.
alter table public.arr_settings add column if not exists sale_archive_days int not null default 7 check (sale_archive_days between 1 and 365);
create or replace function public.arr_save_sale_archive(p int) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  if p is null or p < 1 or p > 365 then raise exception 'Bitte 1 bis 365 Tage angeben.'; end if;
  update public.arr_settings set sale_archive_days = p where id = 1;
end $$;
revoke all on function public.arr_save_sale_archive(int) from public, anon; grant execute on function public.arr_save_sale_archive(int) to authenticated;


-- ÄRR Portal – Version 37: Fehlerberichte & automatisches Aufräumen. Nach rights_v36.sql ausführen.
create or replace function public.arr_all_perms() returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view'
  ]::text[]
$$;

create table if not exists public.arr_client_errors (
  id uuid primary key default gen_random_uuid(),
  first_at timestamptz not null default now(),
  last_at timestamptz not null default now(),
  user_id uuid,
  fp text not null,
  msg text not null,
  stack text,
  page text,
  ua text,
  version text,
  count int not null default 1
);
create unique index if not exists arr_client_errors_fp on public.arr_client_errors(user_id, fp);
alter table public.arr_client_errors enable row level security;
revoke all on public.arr_client_errors from anon, authenticated;

create or replace function public.arr_report_error(p_msg text, p_stack text, p_page text, p_ua text, p_version text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); m text := left(coalesce(nullif(trim(p_msg), ''), 'Unbekannter Fehler'), 500); f text;
begin
  if uid is null then return; end if;
  if (select count(*) from public.arr_client_errors where user_id = uid and last_at > now() - interval '1 hour') >= 30 then return; end if;
  f := md5(m || '|' || coalesce(left(p_page, 60), ''));
  insert into public.arr_client_errors(user_id, fp, msg, stack, page, ua, version)
    values (uid, f, m, left(p_stack, 2000), left(p_page, 120), left(p_ua, 300), left(p_version, 40))
  on conflict (user_id, fp) do update set count = public.arr_client_errors.count + 1, last_at = now(), stack = coalesce(excluded.stack, public.arr_client_errors.stack), ua = excluded.ua, version = excluded.version;
end $$;
revoke all on function public.arr_report_error(text, text, text, text, text) from public, anon; grant execute on function public.arr_report_error(text, text, text, text, text) to authenticated;

create or replace function public.arr_errors_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('errors_view') then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'first_at', e.first_at, 'last_at', e.last_at, 'user_id', e.user_id, 'msg', e.msg, 'stack', e.stack, 'page', e.page, 'ua', e.ua, 'version', e.version, 'count', e.count) order by e.last_at desc)
    from (select * from public.arr_client_errors order by last_at desc limit 200) e), '[]'::jsonb);
end $$;
revoke all on function public.arr_errors_list() from public, anon; grant execute on function public.arr_errors_list() to authenticated;

create or replace function public.arr_errors_clear(p_ids uuid[]) returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('errors_view') then raise exception 'Keine Berechtigung.'; end if;
  if p_ids is null then delete from public.arr_client_errors; else delete from public.arr_client_errors where id = any(p_ids); end if;
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.arr_errors_clear(uuid[]) from public, anon; grant execute on function public.arr_errors_clear(uuid[]) to authenticated;

-- Automatisches Aufräumen (täglich 04:17)
create or replace function public.arr_cleanup() returns jsonb language plpgsql security definer set search_path = '' as $$
declare a int; b int; c int; d int;
begin
  delete from public.arr_notifications where created_at < now() - interval '60 days'; get diagnostics a = row_count;
  delete from public.arr_log where created_at < now() - interval '180 days'; get diagnostics b = row_count;
  delete from public.arr_client_errors where last_at < now() - interval '30 days'; get diagnostics c = row_count;
  delete from public.arr_undo_log where undone_at is not null and undone_at < now() - interval '30 days'; get diagnostics d = row_count;
  return jsonb_build_object('notifications', a, 'log', b, 'errors', c, 'undo', d);
end $$;
revoke all on function public.arr_cleanup() from public, anon, authenticated;
select cron.unschedule('arr-cleanup') where exists (select 1 from cron.job where jobname = 'arr-cleanup');
select cron.schedule('arr-cleanup', '17 4 * * *', 'select public.arr_cleanup()');

-- Fehlerberichte nicht in die Testkonto-Aufzeichnung aufnehmen
create or replace function public.arr_undo_attach_all() returns int language plpgsql security definer set search_path = '' as $$
declare r record; cnt int := 0;
begin
  for r in
    select c.relname, (select string_agg(quote_literal(a.attname), ',' order by array_position(i.indkey::int2[], a.attnum))
                       from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
                       where i.indrelid = c.oid and i.indisprimary) pk
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname like 'arr\_%'
      and c.relname not in ('arr_undo_log', 'arr_duty_seen', 'arr_push_subs', 'arr_client_errors')
  loop
    if r.pk is null then continue; end if;
    execute format('drop trigger if exists arr_undo_capture on public.%I', r.relname);
    execute format('create trigger arr_undo_capture after insert or update or delete on public.%I for each row execute function public.arr_undo_capture(%s)', r.relname, r.pk);
    cnt := cnt + 1;
  end loop;
  return cnt;
end $$;
revoke all on function public.arr_undo_attach_all() from public, anon, authenticated;


-- ÄRR Portal – Version 38: IT-Anliegen (Vorschläge & Änderungswünsche). Nach rights_v37.sql ausführen.
create or replace function public.arr_all_perms() returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status'
  ]::text[]
$$;

create table if not exists public.arr_it_tickets (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 2 and 140),
  kind text not null default 'idea' check (kind in ('idea', 'change', 'bug')),
  body text check (char_length(body) <= 4000),
  prio text not null default 'normal' check (prio in ('low', 'normal', 'high')),
  in_progress boolean not null default false,
  done boolean not null default false,
  status_note text check (char_length(status_note) <= 500),
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid,
  status_by uuid,
  status_at timestamptz,
  done_at timestamptz
);
create index if not exists arr_it_tickets_created on public.arr_it_tickets(created_at desc);
alter table public.arr_it_tickets enable row level security;
revoke all on public.arr_it_tickets from anon, authenticated;

create or replace function public.arr_it_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not (public.arr_can('it_create') or public.arr_can('it_edit') or public.arr_can('it_status')) then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(to_jsonb(t) order by t.done, t.created_at desc) from public.arr_it_tickets t), '[]'::jsonb);
end $$;
revoke all on function public.arr_it_list() from public, anon; grant execute on function public.arr_it_list() to authenticated;

create or replace function public.arr_it_save(p_id uuid, p jsonb) returns uuid language plpgsql security definer set search_path = '' as $$
declare rid uuid; t text := trim(coalesce(p->>'title', '')); b text := nullif(trim(coalesce(p->>'body', '')), ''); k text := coalesce(nullif(p->>'kind', ''), 'idea'); pr text := coalesce(nullif(p->>'prio', ''), 'normal');
  who text; stat uuid[];
begin
  if char_length(t) < 2 then raise exception 'Bitte einen Titel angeben.'; end if;
  if p_id is null then
    if not public.arr_can('it_create') then raise exception 'Dir fehlt das Recht „IT-Anliegen erstellen“.'; end if;
    insert into public.arr_it_tickets(title, kind, body, prio, created_by, updated_by) values (left(t, 140), k, left(b, 4000), pr, auth.uid(), auth.uid()) returning id into rid;
    select display_name into who from public.arr_profiles where id = auth.uid();
    select array_agg(p2.id) into stat from public.arr_profiles p2 where p2.status = 'active' and p2.id <> auth.uid() and (p2.is_owner or 'it_status' = any(public.arr_perms_of(p2.id)));
    if stat is not null then perform public.arr_notify_users(stat, 'admin', 'Neues IT-Anliegen', coalesce(who, 'Jemand') || ': ' || left(t, 120), 'admin:it'); end if;
    perform public.arr_log_add('hat ein IT-Anliegen eröffnet:', null::uuid, left(t, 140));
  else
    if not public.arr_can('it_edit') then raise exception 'Dir fehlt das Recht „IT-Anliegen bearbeiten“.'; end if;
    update public.arr_it_tickets set title = left(t, 140), kind = k, body = left(b, 4000), prio = pr, updated_at = now(), updated_by = auth.uid() where id = p_id returning id into rid;
    if rid is null then raise exception 'Dieses Anliegen gibt es nicht mehr – bitte neu laden.'; end if;
  end if;
  return rid;
end $$;
revoke all on function public.arr_it_save(uuid, jsonb) from public, anon; grant execute on function public.arr_it_save(uuid, jsonb) to authenticated;

create or replace function public.arr_it_status(p_id uuid, p_in_progress boolean, p_done boolean, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare t public.arr_it_tickets;
begin
  if not public.arr_can('it_status') then raise exception 'Dir fehlt das Recht „IT-Anliegen: Status abhaken“.'; end if;
  select * into t from public.arr_it_tickets where id = p_id for update;
  if t.id is null then raise exception 'Dieses Anliegen gibt es nicht mehr – bitte neu laden.'; end if;
  update public.arr_it_tickets set in_progress = coalesce(p_in_progress, in_progress) and not coalesce(p_done, done), done = coalesce(p_done, done),
    status_note = case when p_note is null then status_note else nullif(left(trim(p_note), 500), '') end,
    status_by = auth.uid(), status_at = now(), done_at = case when coalesce(p_done, done) and not t.done then now() when not coalesce(p_done, done) then null else done_at end
  where id = p_id;
  if coalesce(p_done, false) and not t.done and t.created_by is not null and t.created_by <> auth.uid() then
    perform public.arr_notify_users(array[t.created_by], 'admin', 'IT-Anliegen erledigt ✓', left(t.title, 140), 'admin:it');
  elsif coalesce(p_in_progress, false) and not t.in_progress and not coalesce(p_done, t.done) and t.created_by is not null and t.created_by <> auth.uid() then
    perform public.arr_notify_users(array[t.created_by], 'admin', 'IT-Anliegen in Bearbeitung', left(t.title, 140), 'admin:it');
  end if;
end $$;
revoke all on function public.arr_it_status(uuid, boolean, boolean, text) from public, anon; grant execute on function public.arr_it_status(uuid, boolean, boolean, text) to authenticated;

create or replace function public.arr_it_delete(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  if not public.arr_can('it_edit') then raise exception 'Dir fehlt das Recht „IT-Anliegen bearbeiten“.'; end if;
  delete from public.arr_it_tickets where id = p_id returning title into t;
  if t is not null then perform public.arr_log_add('hat ein IT-Anliegen gelöscht:', null::uuid, t); end if;
end $$;
revoke all on function public.arr_it_delete(uuid) from public, anon; grant execute on function public.arr_it_delete(uuid) to authenticated;

-- Rechte: Leitung & Administrator dürfen erstellen und bearbeiten; Status abhaken zunächst nur der Owner
update public.arr_roles set perms = (select array_agg(distinct x) from unnest(perms || array['it_create', 'it_edit']) x) where name in ('Leitung', 'Administrator');

select public.arr_undo_attach_all();


-- ÄRR Portal – Version 39: Dateien (z. B. PDFs) unter Verwaltung → Dokumente hochladen. Nach rights_v38.sql ausführen.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('arr-docs', 'arr-docs', false, 26214400, array[
  'application/pdf', 'image/png', 'image/jpeg', 'image/webp', 'image/gif', 'text/plain', 'text/csv',
  'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint', 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'application/vnd.oasis.opendocument.text', 'application/vnd.oasis.opendocument.spreadsheet', 'application/zip'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists arr_docs_read on storage.objects;
create policy arr_docs_read on storage.objects for select to authenticated using (bucket_id = 'arr-docs' and (select public.arr_can('docs_view')));
drop policy if exists arr_docs_insert on storage.objects;
create policy arr_docs_insert on storage.objects for insert to authenticated with check (bucket_id = 'arr-docs' and (select public.arr_can('docs_edit')));
drop policy if exists arr_docs_delete on storage.objects;
create policy arr_docs_delete on storage.objects for delete to authenticated using (bucket_id = 'arr-docs' and (select public.arr_can('docs_edit')));


-- ÄRR Portal – Version 40: Archiv für Dokumente (mit eigenen Rechten). Nach rights_v39.sql ausführen.
create or replace function public.arr_all_perms() returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status','docs_archive','docs_archive_view'
  ]::text[]
$$;

-- Archivierte Dokumente sehen nur Mitglieder mit „Dokumenten-Archiv ansehen“
drop policy if exists arr_records_read on public.arr_records;
create policy arr_records_read on public.arr_records for select to authenticated using (
  public.arr_record_can(kind, false)
  and (kind <> 'document' or coalesce((data->>'archived')::boolean, false) = false or public.arr_can('docs_archive_view'))
);

-- Archiv-Status kann nur über arr_doc_archive geändert werden
create or replace function public.arr_doc_archive_guard() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.kind = 'document' and coalesce(current_setting('arr.doc_archive', true), '') <> '1' then
    if tg_op = 'INSERT' then
      new.data := new.data - 'archived' - 'archived_at' - 'archived_by';
    elsif (old.data->'archived') is distinct from (new.data->'archived') or (old.data->'archived_at') is distinct from (new.data->'archived_at') then
      new.data := (new.data - 'archived' - 'archived_at' - 'archived_by') || jsonb_strip_nulls(jsonb_build_object('archived', old.data->'archived', 'archived_at', old.data->'archived_at', 'archived_by', old.data->'archived_by'));
    end if;
  end if;
  return new;
end $$;
revoke all on function public.arr_doc_archive_guard() from public, anon, authenticated;
drop trigger if exists arr_doc_archive_guard on public.arr_records;
create trigger arr_doc_archive_guard before insert or update on public.arr_records for each row execute function public.arr_doc_archive_guard();

create or replace function public.arr_doc_archive(p_id uuid, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare r public.arr_records; me text;
begin
  if not public.arr_can('docs_archive') then raise exception 'Dir fehlt das Recht „Dokumente archivieren & zurückholen“.'; end if;
  select * into r from public.arr_records where id = p_id and kind = 'document' for update;
  if r.id is null then raise exception 'Dokument nicht gefunden – bitte neu laden.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  perform set_config('arr.doc_archive', '1', true);
  if coalesce(p_on, false) then
    update public.arr_records set data = data || jsonb_build_object('archived', true, 'archived_at', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'archived_by', me), updated_at = now(), updated_by = auth.uid() where id = p_id;
  else
    update public.arr_records set data = data - 'archived' - 'archived_at' - 'archived_by', updated_at = now(), updated_by = auth.uid() where id = p_id;
  end if;
  perform set_config('arr.doc_archive', '', true);
  perform public.arr_log_add(case when p_on then 'hat ein Dokument archiviert:' else 'hat ein Dokument aus dem Archiv geholt:' end, null::uuid, r.data->>'title');
end $$;
revoke all on function public.arr_doc_archive(uuid, boolean) from public, anon; grant execute on function public.arr_doc_archive(uuid, boolean) to authenticated;

-- Wer Dokumente bearbeiten darf, bekommt zunächst auch die Archiv-Rechte
update public.arr_roles set perms = (select array_agg(distinct x) from unnest(perms || array['docs_archive', 'docs_archive_view']) x) where 'docs_edit' = any(perms);


-- v41: arr_profiles in die Realtime-Publikation (sonst schlägt das Live-Abo fehl)
alter publication supabase_realtime add table public.arr_profiles;

-- ===================== rights_v42.sql =====================
-- ÄRR Portal – Version 42: Kündigen aus der Verwaltung, Live-Aktualisierung für Rollen/Umfragen/IT-Anliegen. Nach rights_v41 ausführen.
create or replace function public.arr_all_perms() returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status','docs_archive','docs_archive_view','members_dismiss'
  ]::text[]
$$;

alter table public.arr_profiles add column if not exists left_at timestamptz;
alter table public.arr_profiles add column if not exists left_reason text check (char_length(left_reason) <= 500);

drop function if exists public.arr_dismiss_member(uuid, text, text, boolean);
create or replace function public.arr_dismiss_member(p_user uuid, p_reason text, p_date text, p_notes text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare tgt public.arr_profiles; owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  rk text; roles text; d text := nullif(left(trim(coalesce(p_date, '')), 20), ''); rsn text := nullif(left(trim(coalesce(p_reason, '')), 500), '');
  nts text := nullif(left(trim(coalesce(p_notes, '')), 2000), ''); rid uuid;
begin
  if not public.arr_can('members_dismiss') then raise exception 'Dir fehlt das Recht „Mitarbeiter kündigen“.'; end if;
  select * into tgt from public.arr_profiles where id = p_user for update;
  if tgt.id is null then raise exception 'Mitglied nicht gefunden.'; end if;
  if p_user = auth.uid() then raise exception 'Du kannst dich nicht selbst kündigen.'; end if;
  if tgt.is_owner then raise exception 'Der Owner kann nicht gekündigt werden.'; end if;
  if tgt.status = 'blocked' then raise exception 'Dieses Mitglied ist bereits im Archiv.'; end if;
  if not owner and not public.arr_outranks(p_user) then raise exception 'Gleicher oder höherer Rang – nicht änderbar.'; end if;
  select name into rk from public.arr_ranks where id = tgt.rank_id;
  select string_agg(r.name, ', ') into roles from public.arr_member_roles m join public.arr_roles r on r.id = m.role_id where m.user_id = p_user;
  delete from public.arr_member_roles where user_id = p_user;
  update public.arr_profiles set status = 'blocked', rank_id = null, left_at = now(), left_reason = rsn, updated_at = now() where id = p_user;
  update public.arr_duty set ended_at = now() where user_id = p_user and ended_at is null;
  insert into public.arr_records(kind, data, sort, created_by, updated_by)
  values ('resignation', jsonb_strip_nulls(jsonb_build_object('date', coalesce(d, to_char(now() at time zone 'Europe/Berlin', 'DD.MM.YYYY')), 'name', tgt.display_name, 'rank', rk, 'reason', rsn, 'notes', nts, 'roles', roles, 'user_id', tgt.id, 'by', (select display_name from public.arr_profiles where id = auth.uid()))),
    coalesce((select max(sort) from public.arr_records where kind = 'resignation'), 0) + 1, auth.uid(), auth.uid()) returning id into rid;
  perform public.arr_log_add('hat gekündigt:', p_user, concat_ws(' · ', rk, case when roles is not null then 'Rollen entzogen: ' || roles end, rsn));
  return jsonb_build_object('rank', rk, 'roles', roles, 'record', rid);
end $$;
revoke all on function public.arr_dismiss_member(uuid, text, text, text) from public, anon; grant execute on function public.arr_dismiss_member(uuid, text, text, text) to authenticated;

update public.arr_roles set perms = (select array_agg(distinct x) from unnest(perms || array['members_dismiss']) x) where 'remove_members' = any(perms);


create or replace function public.arr_left_info() returns table(id uuid, left_at timestamptz, left_reason text) language sql stable security definer set search_path = '' as $$
  select p.id, p.left_at, p.left_reason from public.arr_profiles p where p.status = 'blocked' and public.arr_can('users_view');
$$;
revoke all on function public.arr_left_info() from public, anon; grant execute on function public.arr_left_info() to authenticated;

-- Live-Aktualisierung: Umfrage-Stimmen und IT-Anliegen
do $$ declare t text; begin
  foreach t in array array['arr_poll_votes', 'arr_it_tickets'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ===================== rights_v43.sql =====================
-- ÄRR Portal – Version 43: Feste Termine verwalten (Serien anlegen, ändern, pausieren, löschen, einzelne Tage absagen). Nach rights_v42 ausführen.
create or replace function public.arr_all_perms() returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status','docs_archive','docs_archive_view','members_dismiss','series_edit'
  ]::text[]
$$;

-- Rhythmus erweitern: nth 1–5 = n-ter Wochentag, 0 = jede Woche, -1 = letzter Wochentag im Monat
alter table public.arr_event_series drop constraint if exists arr_event_series_nth_check;
alter table public.arr_event_series add constraint arr_event_series_nth_check check (nth between -1 and 5);
alter table public.arr_event_series add column if not exists updated_at timestamptz;

-- Abgesagte Einzeltermine (werden nachts nicht neu angelegt)
create table if not exists public.arr_series_skips (
  series_id uuid not null,
  starts_at timestamptz not null,
  created_at timestamptz not null default now(),
  primary key (series_id, starts_at)
);
alter table public.arr_series_skips enable row level security;
revoke all on public.arr_series_skips from anon, authenticated;

create or replace function public.arr_series_skip_on_delete() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.series_id is not null and coalesce(current_setting('arr.series_sync', true), '') <> '1'
     and exists (select 1 from public.arr_event_series where id = old.series_id) then
    insert into public.arr_series_skips(series_id, starts_at) values (old.series_id, old.starts_at) on conflict do nothing;
  end if;
  return old;
end $$;
drop trigger if exists arr_series_skip_on_delete on public.arr_events;
create trigger arr_series_skip_on_delete after delete on public.arr_events for each row execute function public.arr_series_skip_on_delete();

create or replace function public.arr_fill_series()
returns int language plpgsql security definer set search_path = '' as $$
declare s record; m int; d1 date; d date; st timestamptz; n int := 0; today date := (now() at time zone 'Europe/Berlin')::date;
begin
  for s in select * from public.arr_event_series where active loop
    if s.nth = 0 then
      for m in 0..12 loop
        d := today + ((s.weekday - extract(dow from today)::int + 7) % 7) + 7 * m;
        st := (d + s.at_time) at time zone 'Europe/Berlin';
        if st < now() - interval '1 day' then continue; end if;
        if exists (select 1 from public.arr_series_skips k where k.series_id = s.id and k.starts_at = st) then continue; end if;
        insert into public.arr_events(title, description, location, starts_at, ends_at, series_id)
        values (s.title, s.description, s.location, st, case when s.duration_min > 0 then st + make_interval(mins => s.duration_min) end, s.id)
        on conflict do nothing;
        if found then n := n + 1; end if;
      end loop;
    else
      for m in 0..12 loop
        d1 := (date_trunc('month', (now() at time zone 'Europe/Berlin')) + make_interval(months => m))::date;
        if s.nth = -1 then
          d := (d1 + interval '1 month')::date - 1;
          d := d - ((extract(dow from d)::int - s.weekday + 7) % 7);
        else
          d := d1 + ((s.weekday - extract(dow from d1)::int + 7) % 7) + 7 * (s.nth - 1);
          if extract(month from d) <> extract(month from d1) then continue; end if;
        end if;
        st := (d + s.at_time) at time zone 'Europe/Berlin';
        if st < now() - interval '1 day' then continue; end if;
        if exists (select 1 from public.arr_series_skips k where k.series_id = s.id and k.starts_at = st) then continue; end if;
        insert into public.arr_events(title, description, location, starts_at, ends_at, series_id)
        values (s.title, s.description, s.location, st, case when s.duration_min > 0 then st + make_interval(mins => s.duration_min) end, s.id)
        on conflict do nothing;
        if found then n := n + 1; end if;
      end loop;
    end if;
  end loop;
  return n;
end;
$$;
revoke all on function public.arr_fill_series() from public, anon, authenticated;

create or replace function public.arr_series_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('events_view') then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'title', s.title, 'nth', s.nth, 'weekday', s.weekday, 'at_time', to_char(s.at_time, 'HH24:MI'),
    'duration_min', s.duration_min, 'location', s.location, 'description', s.description, 'active', s.active,
    'next', (select min(e.starts_at) from public.arr_events e where e.series_id = s.id and e.starts_at > now()),
    'skips', (select count(*) from public.arr_series_skips k where k.series_id = s.id and k.starts_at > now())) order by s.weekday, s.nth, s.at_time)
    from public.arr_event_series s), '[]'::jsonb);
end $$;
revoke all on function public.arr_series_list() from public, anon; grant execute on function public.arr_series_list() to authenticated;

create or replace function public.arr_series_save(p_id uuid, p_data jsonb) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := p_id; old public.arr_event_series; v_title text := trim(coalesce(p_data->>'title', '')); v_nth int := (p_data->>'nth')::int;
  v_wd int := (p_data->>'weekday')::int; v_time time := (p_data->>'at_time')::time; v_dur int := coalesce(nullif(p_data->>'duration_min', '')::int, 60);
  v_loc text := nullif(trim(coalesce(p_data->>'location', '')), ''); v_desc text := nullif(trim(coalesce(p_data->>'description', '')), '');
  rule_changed boolean := true;
begin
  if not public.arr_can('series_edit') then raise exception 'Dir fehlt das Recht „Feste Termine verwalten“.'; end if;
  if char_length(v_title) < 3 then raise exception 'Der Titel braucht mindestens 3 Zeichen.'; end if;
  if v_nth is null or v_nth not between -1 and 5 or v_wd is null or v_wd not between 0 and 6 or v_time is null then raise exception 'Bitte Rhythmus, Wochentag und Uhrzeit angeben.'; end if;
  if v_id is null then
    insert into public.arr_event_series(title, nth, weekday, at_time, duration_min, location, description)
    values (v_title, v_nth, v_wd, v_time, v_dur, v_loc, v_desc) returning id into v_id;
    perform public.arr_log_add('hat einen festen Termin angelegt:', null::uuid, v_title);
  else
    select * into old from public.arr_event_series where id = v_id for update;
    if old.id is null then raise exception 'Fester Termin nicht gefunden.'; end if;
    rule_changed := old.nth <> v_nth or old.weekday <> v_wd or old.at_time <> v_time;
    update public.arr_event_series set title = v_title, nth = v_nth, weekday = v_wd, at_time = v_time, duration_min = v_dur, location = v_loc, description = v_desc, updated_at = now() where id = v_id;
    perform set_config('arr.series_sync', '1', true);
    if rule_changed then
      delete from public.arr_events where series_id = v_id and starts_at > now();
      delete from public.arr_series_skips where series_id = v_id;
    else
      update public.arr_events set title = v_title, location = v_loc, description = v_desc,
        ends_at = case when v_dur > 0 then starts_at + make_interval(mins => v_dur) end
      where series_id = v_id and starts_at > now();
    end if;
    perform set_config('arr.series_sync', '', true);
    perform public.arr_log_add('hat einen festen Termin geändert:', null::uuid, v_title);
  end if;
  perform public.arr_fill_series();
  return v_id;
end $$;
revoke all on function public.arr_series_save(uuid, jsonb) from public, anon; grant execute on function public.arr_series_save(uuid, jsonb) to authenticated;

create or replace function public.arr_series_active(p_id uuid, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  if not public.arr_can('series_edit') then raise exception 'Dir fehlt das Recht „Feste Termine verwalten“.'; end if;
  update public.arr_event_series set active = p_on, updated_at = now() where id = p_id returning title into t;
  if t is null then raise exception 'Fester Termin nicht gefunden.'; end if;
  if p_on then perform public.arr_fill_series();
  else
    perform set_config('arr.series_sync', '1', true);
    delete from public.arr_events where series_id = p_id and starts_at > now();
    perform set_config('arr.series_sync', '', true);
  end if;
  perform public.arr_log_add(case when p_on then 'hat einen festen Termin fortgesetzt:' else 'hat einen festen Termin pausiert:' end, null::uuid, t);
end $$;
revoke all on function public.arr_series_active(uuid, boolean) from public, anon; grant execute on function public.arr_series_active(uuid, boolean) to authenticated;

create or replace function public.arr_series_delete(p_id uuid, p_remove_future boolean) returns void language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  if not public.arr_can('series_edit') then raise exception 'Dir fehlt das Recht „Feste Termine verwalten“.'; end if;
  select title into t from public.arr_event_series where id = p_id for update;
  if t is null then raise exception 'Fester Termin nicht gefunden.'; end if;
  perform set_config('arr.series_sync', '1', true);
  if p_remove_future then delete from public.arr_events where series_id = p_id and starts_at > now(); end if;
  update public.arr_events set series_id = null where series_id = p_id;
  delete from public.arr_series_skips where series_id = p_id;
  delete from public.arr_event_series where id = p_id;
  perform set_config('arr.series_sync', '', true);
  perform public.arr_log_add('hat einen festen Termin gelöscht:', null::uuid, t || case when p_remove_future then ' (kommende Termine entfernt)' else ' (kommende Termine bleiben als normale Termine)' end);
end $$;
revoke all on function public.arr_series_delete(uuid, boolean) from public, anon; grant execute on function public.arr_series_delete(uuid, boolean) to authenticated;

update public.arr_roles set perms = (select array_agg(distinct x) from unnest(perms || array['series_edit']) x) where 'events_edit' = any(perms);

-- ===================== rights_v44.sql =====================
-- ÄRR Portal – Version 44: Pharmazie-Logik – Zutaten fest verknüpft, Herstellen ohne Lagerartikel nur nach Bestätigung,
-- Bedarf je Lagerartikel zusammengerechnet, Storno bucht nur tatsächlich Abgezogenes zurück, Verkäufe & Kassenbuchungen aus
-- Verkäufen gegen Löschen/Ändern geschützt, Kassenstand zählt nur Bezahltes. Nach rights_v43 ausführen.

-- Zutat → Lagerartikel auflösen (feste Verknüpfung zuerst, sonst Name)
create or replace function public.arr_ing_stock(p_ing jsonb) returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v uuid;
begin
  begin v := nullif(p_ing->>'stock_id', '')::uuid; exception when others then v := null; end;
  if v is not null and exists (select 1 from public.arr_records where id = v and kind = 'pharma_stock') then return v; end if;
  select id into v from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(p_ing->>'item') order by sort limit 1;
  return v;
end $$;
revoke all on function public.arr_ing_stock(jsonb) from public, anon, authenticated;

create or replace function public.arr_produce(p_recipe uuid, p_times integer, p_force boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.arr_records; ing jsonb; st public.arr_records; have numeric; sid uuid; need jsonb := '{}'::jsonb; k text;
  short text[] := '{}'; used text[] := '{}'; missing text[] := '{}'; out_n numeric; prod public.arr_records; link uuid; q numeric;
begin
  if not public.arr_can('pharma_produce') then raise exception 'Dir fehlt das Recht „Herstellen (Lager buchen)“.'; end if;
  if p_times is null or p_times < 1 or p_times > 10000 then raise exception 'Bitte eine Anzahl von 1 bis 10000 angeben.'; end if;
  select * into r from public.arr_records where id = p_recipe and kind = 'recipe';
  if not found then raise exception 'Rezept nicht gefunden – bitte neu laden.'; end if;
  -- Bedarf je Lagerartikel zusammenrechnen
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    q := coalesce(public.arr_num(ing->>'qty'), 1) * p_times;
    if q <= 0 then continue; end if;
    sid := public.arr_ing_stock(ing);
    if sid is null then missing := missing || (ing->>'item'); continue; end if;
    need := need || jsonb_build_object(sid::text, coalesce((need->>sid::text)::numeric, 0) + q);
  end loop;
  -- prüfen (mit Sperre, damit gleichzeitiges Herstellen nicht doppelt durchrutscht)
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := coalesce(public.arr_num(st.data->>'amount'), 0);
    if have < (need->>k)::numeric then short := short || (st.data->>'name' || ' (' || public.arr_fmt_num(have) || ' von ' || public.arr_fmt_num((need->>k)::numeric) || ')'); end if;
  end loop;
  if (cardinality(short) > 0 or cardinality(missing) > 0) and not coalesce(p_force, false) then
    return jsonb_build_object('ok', false, 'short', to_jsonb(short), 'missing', to_jsonb(missing));
  end if;
  out_n := coalesce(public.arr_num(r.data->>'yield'), 1) * p_times;
  perform set_config('arr.move_reason', left('Herstellung: ' || public.arr_fmt_num(out_n) || '× ' || (r.data->>'name'), 120), true);
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := coalesce(public.arr_num(st.data->>'amount'), 0);
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - (need->>k)::numeric, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
    used := used || (public.arr_fmt_num(least(have, (need->>k)::numeric)) || '× ' || (st.data->>'name')
      || case when have < (need->>k)::numeric then ' (' || public.arr_fmt_num((need->>k)::numeric - have) || ' fehlten)' else '' end);
  end loop;
  begin link := nullif(r.data->>'stock_id', '')::uuid; exception when others then link := null; end;
  if link is not null then select * into prod from public.arr_records where id = link and kind = 'pharma_stock' for update; end if;
  if prod.id is null then
    select * into prod from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(r.data->>'name') limit 1 for update;
  end if;
  if prod.id is null then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_stock', jsonb_build_object('name', r.data->>'name', 'amount', public.arr_fmt_num(out_n)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_stock'), 0) + 1, auth.uid(), auth.uid()) returning * into prod;
    update public.arr_records set data = data || jsonb_build_object('stock_id', prod.id) where id = r.id;
  else
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(coalesce(public.arr_num(prod.data->>'amount'), 0) + out_n)), updated_at = now(), updated_by = auth.uid() where id = prod.id;
  end if;
  perform set_config('arr.move_reason', '', true);
  perform public.arr_log_add('hat hergestellt:', null::uuid, left(public.arr_fmt_num(out_n) || '× ' || (r.data->>'name')
    || case when cardinality(missing) > 0 then ' · ohne Lagerartikel: ' || array_to_string(missing, ', ') else '' end
    || case when cardinality(short) > 0 then ' · trotz Engpass: ' || array_to_string(short, ', ') else '' end, 300));
  return jsonb_build_object('ok', true, 'made', out_n, 'used', to_jsonb(used), 'skipped', to_jsonb(missing), 'short', to_jsonb(short), 'into', prod.data->>'name');
end $$;
revoke all on function public.arr_produce(uuid, integer, boolean) from public, anon; grant execute on function public.arr_produce(uuid, integer, boolean) to authenticated;

-- Verkauf: tatsächlich abgezogene Menge je Position merken
create or replace function public.arr_sell_cart(p_items jsonb, p_buyer text, p_partner uuid, p_cash boolean, p_force boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare it jsonb; pr public.arr_records; st public.arr_records; pa public.arr_records; q int; sid uuid; link uuid; lines jsonb := '[]'::jsonb; l jsonb;
  sub numeric := 0; pct numeric := 0; total numeric; me text; buyer text; short text[] := '{}'; changes jsonb := '[]'::jsonb; need jsonb := '{}'::jsonb;
  left_ jsonb := '{}'::jsonb; cash_id uuid; sale_id uuid; names text; qty_sum int := 0; have numeric; k text; t numeric; rest numeric;
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Bitte mindestens eine Position angeben.'; end if;
  if jsonb_array_length(p_items) > 30 then raise exception 'Höchstens 30 Positionen auf einmal.'; end if;
  if coalesce(p_cash, false) and not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  buyer := nullif(left(trim(coalesce(p_buyer, '')), 80), '');
  if p_partner is not null then
    select * into pa from public.arr_records where id = p_partner and kind = 'partner';
    if pa.id is null then raise exception 'Partner nicht gefunden – bitte neu laden.'; end if;
    pct := least(greatest(coalesce(public.arr_num(pa.data->>'discount'), 0), 0), 100);
    buyer := coalesce(buyer, pa.data->>'company');
  end if;
  for it in select * from jsonb_array_elements(p_items) loop
    q := floor(coalesce((it->>'qty')::numeric, 0));
    if q < 1 or q > 10000 then raise exception 'Bitte Mengen von 1 bis 10000 angeben.'; end if;
    select * into pr from public.arr_records where id = (it->>'price')::uuid and kind = 'price';
    if pr.id is null then raise exception 'Preis nicht gefunden – bitte neu laden.'; end if;
    begin link := nullif(pr.data->>'stock_id', '')::uuid; exception when others then link := null; end;
    if it ? 'stock' then
      sid := nullif(it->>'stock', '')::uuid;
      if sid is distinct from link and not public.arr_can('pstock_edit') then raise exception 'Dir fehlt das Recht „Bestand bearbeiten“, um einen anderen Lagerartikel zu wählen.'; end if;
    else sid := link; end if;
    st := null;
    if sid is not null then select * into st from public.arr_records where id = sid and kind = 'pharma_stock'; end if;
    lines := lines || jsonb_strip_nulls(jsonb_build_object('price_id', pr.id, 'name', pr.data->>'name', 'qty', q, 'unit', coalesce(public.arr_num(pr.data->>'price'), 0),
      'stock_id', st.id, 'stock_name', st.data->>'name'));
    sub := sub + coalesce(public.arr_num(pr.data->>'price'), 0) * q; qty_sum := qty_sum + q;
    if st.id is not null then need := need || jsonb_build_object(st.id::text, coalesce((need->>st.id::text)::numeric, 0) + q); end if;
  end loop;
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := public.arr_num(st.data->>'amount');
    if have is not null and have < (need->>k)::numeric then short := short || (st.data->>'name' || ' (' || public.arr_fmt_num(have) || ' da, ' || (need->>k) || ' nötig)'); end if;
  end loop;
  if cardinality(short) > 0 and not coalesce(p_force, false) then return jsonb_build_object('ok', false, 'short', to_jsonb(short)); end if;
  total := round(sub * (1 - pct / 100), 2);
  select string_agg((x->>'qty') || 'x ' || (x->>'name'), ', ') into names from jsonb_array_elements(lines) x;
  if coalesce(p_cash, false) and total > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'staff', me, 'party', buyer, 'accepted', me,
      'item', left(names || ' (Verkauf' || case when pct > 0 then ', ' || public.arr_fmt_num(pct) || ' % Rabatt' else '' end || ')', 1400), 'delivered', true, 'paid', true, 'income', total)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid()) returning id into cash_id;
  end if;
  perform set_config('arr.move_reason', left('Verkauf' || coalesce(' an ' || buyer, ''), 120), true);
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := public.arr_num(st.data->>'amount');
    if have is null then left_ := left_ || jsonb_build_object(k, 0); continue; end if;
    left_ := left_ || jsonb_build_object(k, least(have, (need->>k)::numeric));
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - (need->>k)::numeric, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
  end loop;
  perform set_config('arr.move_reason', '', true);
  -- abgezogene Menge auf die Positionen verteilen (für Storno)
  for l in select * from jsonb_array_elements(lines) loop
    if l ? 'stock_id' then
      rest := coalesce((left_->>(l->>'stock_id'))::numeric, 0);
      t := least((l->>'qty')::numeric, rest);
      left_ := left_ || jsonb_build_object(l->>'stock_id', rest - t);
      l := l || jsonb_build_object('taken', t);
    end if;
    changes := changes || l;
  end loop;
  lines := changes;
  insert into public.arr_records(kind, data, sort, created_by, updated_by)
  values ('pharma_sale', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'product', left(names, 600), 'qty', qty_sum::text, 'buyer', buyer, 'doctor', me,
    'total', total, 'subtotal', case when pct > 0 then round(sub, 2) end, 'discount', case when pct > 0 then pct end, 'partner', pa.data->>'company', 'items', lines, 'cash_id', cash_id)),
    coalesce((select max(sort) from public.arr_records where kind = 'pharma_sale'), 0) + 1, auth.uid(), auth.uid()) returning id into sale_id;
  perform public.arr_log_add('hat verkauft:', null::uuid, left(names || ' · ' || public.arr_fmt_num(total) || ' $', 300));
  return jsonb_build_object('ok', true, 'total', total, 'subtotal', round(sub, 2), 'discount', pct, 'sale', sale_id,
    'changes', (select coalesce(jsonb_agg(jsonb_build_object('name', x->>'stock_name', 'taken', x->'taken')), '[]'::jsonb) from jsonb_array_elements(lines) x where x ? 'stock_id'), 'short', to_jsonb(short));
end $$;
revoke all on function public.arr_sell_cart(jsonb, text, uuid, boolean, boolean) from public, anon; grant execute on function public.arr_sell_cart(jsonb, text, uuid, boolean, boolean) to authenticated;

-- Schutz: Verkäufe aus dem Verkaufsfenster und zugehörige Kassenbuchungen nur über Storno ändern
create or replace function public.arr_pharma_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare o jsonb := old.data; n jsonb; linked boolean;
begin
  if coalesce(current_setting('arr.sale_sync', true), '') = '1' then return case when tg_op = 'DELETE' then old else new end; end if;
  if old.kind = 'pharma_sale' and (o ? 'items' or o ? 'cash_id') then
    if tg_op = 'DELETE' then
      if (o->>'cancelled')::boolean is true then return old; end if;
      raise exception 'Verkäufe aus dem Verkaufsfenster lassen sich nicht löschen – bitte mit ↩ stornieren, dann werden Lager und Kassenbuch korrigiert.';
    end if;
    n := new.data;
    if (n->'items') is distinct from (o->'items') or (n->'total') is distinct from (o->'total') or (n->'qty') is distinct from (o->'qty')
       or (n->'product') is distinct from (o->'product') or (n->'cash_id') is distinct from (o->'cash_id') or (n->'cancelled') is distinct from (o->'cancelled')
       or (n->'subtotal') is distinct from (o->'subtotal') or (n->'discount') is distinct from (o->'discount') then
      raise exception 'Produkt, Menge und Betrag eines Verkaufs lassen sich nicht ändern – bitte stornieren und neu verkaufen. Käufer, Datum und Verkäufer kannst du anpassen.';
    end if;
    return new;
  end if;
  if old.kind = 'pharma_cash' then
    linked := o ? 'storno_of' or exists (select 1 from public.arr_records s where s.kind = 'pharma_sale' and s.data->>'cash_id' = old.id::text);
    if not linked then return case when tg_op = 'DELETE' then old else new end; end if;
    if tg_op = 'DELETE' then raise exception 'Diese Buchung gehört zu einem Verkauf und lässt sich nicht löschen – bitte den Verkauf stornieren.'; end if;
    n := new.data;
    if (n->'income') is distinct from (o->'income') or (n->'expense') is distinct from (o->'expense') or (n->'paid') is distinct from (o->'paid') then
      raise exception 'Betrag und „Bezahlt“ dieser Buchung kommen aus einem Verkauf – bitte den Verkauf stornieren statt die Buchung zu ändern.';
    end if;
    return new;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
drop trigger if exists arr_pharma_guard on public.arr_records;
create trigger arr_pharma_guard before update or delete on public.arr_records for each row when (old.kind in ('pharma_sale', 'pharma_cash')) execute function public.arr_pharma_guard();

-- Storno darf den Verkauf als storniert markieren
create or replace function public.arr_sale_cancel(p_sale uuid, p_reason text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.arr_records; l jsonb; st public.arr_records; me text; back int := 0; cash public.arr_records; tot numeric;
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  select * into s from public.arr_records where id = p_sale and kind = 'pharma_sale' for update;
  if s.id is null then raise exception 'Verkauf nicht gefunden – bitte neu laden.'; end if;
  if (s.data->>'cancelled')::boolean is true then raise exception 'Dieser Verkauf ist bereits storniert.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  perform set_config('arr.move_reason', left('Storno' || coalesce(': ' || nullif(trim(p_reason), ''), ''), 120), true);
  for l in select * from jsonb_array_elements(coalesce(s.data->'items', '[]')) loop
    if l->>'stock_id' is null or coalesce((l->>'taken')::numeric, 0) <= 0 then continue; end if;
    select * into st from public.arr_records where id = (l->>'stock_id')::uuid and kind = 'pharma_stock' for update;
    if st.id is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(coalesce(public.arr_num(st.data->>'amount'), 0) + (l->>'taken')::numeric)), updated_at = now(), updated_by = auth.uid() where id = st.id;
    back := back + 1;
  end loop;
  perform set_config('arr.move_reason', '', true);
  tot := coalesce(public.arr_num(s.data->>'total'), 0);
  if s.data->>'cash_id' is not null then select * into cash from public.arr_records where id = (s.data->>'cash_id')::uuid and kind = 'pharma_cash'; end if;
  if cash.id is not null and tot > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'staff', me, 'party', s.data->>'buyer', 'accepted', me,
      'item', left('Storno: ' || coalesce(s.data->>'product', 'Verkauf') || coalesce(' – ' || nullif(trim(p_reason), ''), ''), 1400), 'delivered', true, 'paid', true, 'expense', tot, 'storno_of', s.id)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid());
  end if;
  perform set_config('arr.sale_sync', '1', true);
  update public.arr_records set data = data || jsonb_strip_nulls(jsonb_build_object('cancelled', true, 'cancelled_by', me, 'cancelled_at', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'cancel_reason', nullif(left(trim(coalesce(p_reason, '')), 200), ''))), updated_at = now(), updated_by = auth.uid() where id = s.id;
  perform set_config('arr.sale_sync', '', true);
  perform public.arr_log_add('hat einen Verkauf storniert:', null::uuid, left(coalesce(s.data->>'product', '') || ' · ' || public.arr_fmt_num(tot) || ' $', 300));
  return jsonb_build_object('ok', true, 'stock_back', back, 'cash', cash.id is not null and tot > 0);
end $$;
revoke all on function public.arr_sale_cancel(uuid, text) from public, anon; grant execute on function public.arr_sale_cancel(uuid, text) to authenticated;

-- Kassenstand: nur bezahlte Buchungen
create or replace function public.arr_cash_balance() returns numeric language sql stable security definer set search_path = '' as $$
  select round(coalesce(sum(coalesce(public.arr_num(data->>'income'), 0) - coalesce(public.arr_num(data->>'expense'), 0)), 0), 2)
  from public.arr_records where kind = 'pharma_cash' and (data->>'paid')::boolean is true
$$;
revoke all on function public.arr_cash_balance() from public, anon, authenticated;

-- Bestehende Zutaten fest mit dem Lager verknüpfen (über den Namen)
update public.arr_records r set data = jsonb_set(r.data, '{ingredients}', (
  select coalesce(jsonb_agg(case when public.arr_ing_stock(i) is not null then i || jsonb_build_object('stock_id', public.arr_ing_stock(i)) else i end order by o), '[]'::jsonb)
  from jsonb_array_elements(r.data->'ingredients') with ordinality x(i, o)))
where r.kind = 'recipe' and jsonb_typeof(r.data->'ingredients') = 'array';

-- ===================== rights_v45.sql (inkl. v46: Archiv ab 10 Tagen) =====================
-- ÄRR Portal – Version 45/46: Dienstprotokoll-Archiv. Beendete Dienstzeiten, die länger als 10 Tage zurückliegen, werden archiviert (Zeile bleibt erhalten). Gezieltes Löschen der angezeigten Einträge über arr_duty_clear_ids. Nach rights_v44 ausführen.
alter table public.arr_duty add column if not exists archived_at timestamptz;
create index if not exists arr_duty_archived_idx on public.arr_duty (archived_at) where archived_at is not null;

create or replace function public.arr_duty_archive()
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.arr_duty
     set archived_at = now()
   where archived_at is null
     and ended_at is not null
     and started_at < now() - interval '10 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.arr_duty_archive() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'arr-duty-archive') then perform cron.unschedule('arr-duty-archive'); end if;
  perform cron.schedule('arr-duty-archive', '25 3 * * *', 'select public.arr_duty_archive()');
end $$;

select public.arr_duty_archive();

create or replace function public.arr_duty_clear_ids(p_ids uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('duty_delete_log') then raise exception 'Dir fehlt das Recht „Dienstprotokoll löschen“.'; end if;
  delete from public.arr_duty where ended_at is not null and id = any(p_ids);
  get diagnostics n = row_count;
  perform public.arr_log_add('hat Dienstzeiten aus dem Dienstprotokoll gelöscht:', null, n || ' Einträge');
  return n;
end;
$$;
revoke all on function public.arr_duty_clear_ids(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_duty_clear_ids(uuid[]) to authenticated;

-- ===================== rights_v47.sql =====================
-- v47: Dienst-Archiv – Einträge zurück ins Protokoll holen
-- keep_visible = true: der Eintrag bleibt im Hauptprotokoll, auch wenn er älter als 10 Tage ist.

alter table public.arr_duty add column if not exists keep_visible boolean not null default false;

create or replace function public.arr_duty_archive()
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.arr_duty
     set archived_at = now()
   where archived_at is null
     and not keep_visible
     and ended_at is not null
     and started_at < now() - interval '10 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.arr_duty_archive() from public, anon, authenticated;

create or replace function public.arr_duty_unarchive(p_ids uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('duty_log') then raise exception 'Dir fehlt das Recht „Dienstprotokoll ansehen“.'; end if;
  update public.arr_duty set archived_at = null, keep_visible = true
   where archived_at is not null and id = any(p_ids);
  get diagnostics n = row_count;
  perform public.arr_log_add('hat Dienstzeiten aus dem Archiv zurückgeholt:', null, n || ' Einträge');
  return n;
end;
$$;
revoke all on function public.arr_duty_unarchive(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_duty_unarchive(uuid[]) to authenticated;

-- ===================== rights_v48.sql =====================
-- v48: Bewerber eintragen als eigenes Recht (applicants_add), ansehen = applicants_view, bearbeiten = applicants_edit

create or replace function public.arr_all_perms() returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_view','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast','manage_nav',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_add','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status','docs_archive','docs_archive_view','members_dismiss','series_edit'
  ]::text[]
$$;

-- Rollen, die Bewerbungen bearbeiten dürfen, dürfen sie ab jetzt auch eintragen
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['applicants_add']) x)
 where 'applicants_edit' = any(perms);

create or replace function public.arr_save_record(p_kind text, p_id uuid, p_data jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare rid uuid; d jsonb;
begin
  -- neue Bewerbung: eigenes Recht „eintragen“; ändern/löschen braucht „bearbeiten“
  if p_kind = 'applicant' and p_id is null then
    if not public.arr_can('applicants_add') then raise exception 'Dazu fehlt dir das Recht.'; end if;
  elsif not public.arr_record_can(p_kind, true) then raise exception 'Dazu fehlt dir das Recht.'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'Ungültige Daten.'; end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into d from jsonb_each(p_data)
  where value <> 'null'::jsonb and value <> '""'::jsonb;
  if pg_column_size(d) >= 8000 then raise exception 'Der Eintrag ist zu lang.'; end if;
  if p_id is null then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values (p_kind, d, coalesce((select max(sort) from public.arr_records where kind = p_kind), 0) + 1, auth.uid(), auth.uid()) returning id into rid;
  else
    update public.arr_records set data = d, updated_at = now(), updated_by = auth.uid() where id = p_id and kind = p_kind returning id into rid;
    if rid is null then raise exception 'Dieser Eintrag existiert nicht mehr – bitte neu laden.'; end if;
  end if;
  return rid;
end;
$$;

-- ===== v49 =====
-- v49: Standardrolle (is_default) darf Bewerber eintragen (applicants_add)
update public.arr_roles
   set perms = perms || array['applicants_add']
 where is_default and not ('applicants_add' = any(perms));
