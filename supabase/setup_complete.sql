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
