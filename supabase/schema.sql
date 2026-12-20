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

-- Reihenfolge der Rollen festlegen (wie in Squad Hub: oben = höchste Rolle).
-- Rollen auf oder über der eigenen Stufe bleiben unverändert oben stehen.
create or replace function public.arr_reorder_roles(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  cur_ids uuid[];
  locked uuid[];
  movable uuid[];
  k int; m int; base int; step int;
begin
  if not public.arr_can('roles.manage') then raise exception 'Dir fehlt das Recht, Rollen zu verwalten.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_roles;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Rollenliste ist nicht mehr aktuell – bitte neu laden.'; end if;
  select coalesce(array_agg(id), '{}') into locked from public.arr_roles where rank >= my_rank;
  k := cardinality(locked);
  if k > 0 and not (p_ids[1:k] @> locked and locked @> p_ids[1:k]) then
    raise exception 'Rollen auf oder über deiner Stufe kannst du nicht verschieben.'; end if;
  movable := p_ids[k + 1 : cardinality(p_ids)];
  m := cardinality(movable);
  if m = 0 then return; end if;
  base := least(my_rank, 1000);
  step := greatest(1, least(10, base / (m + 1)));
  if base - step * m < 0 then raise exception 'Zu viele Rollen unter deiner Stufe.'; end if;
  for i in 1..m loop
    update public.arr_roles set rank = base - step * i where id = movable[i];
  end loop;
end;
$$;

-- Rolle anlegen oder ändern (Name, Farbe, Rechte). Neue Rollen kommen ganz nach unten.
create or replace function public.arr_save_role(p_id uuid, p_name text, p_color text, p_rank int, p_perms text[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  is_owner boolean := coalesce((select m.is_owner from public.arr_profiles m where m.id = auth.uid()), false);
  my_perms text[] := coalesce((select r.perms from public.arr_profiles m join public.arr_roles r on r.id = m.role_id where m.id = auth.uid()), '{}');
  old_rank int;
  rid uuid;
  ord uuid[];
begin
  if not public.arr_can('roles.manage') then raise exception 'Dir fehlt das Recht, Rollen zu verwalten.'; end if;
  if not is_owner and not (coalesce(p_perms, '{}') <@ my_perms) then
    raise exception 'Du kannst nur Rechte vergeben, die du selbst hast.'; end if;
  if p_id is null then
    insert into public.arr_roles(name, color, rank, perms) values (trim(p_name), p_color, 0, coalesce(p_perms, '{}')) returning id into rid;
    select array_agg(id order by rank desc, created_at) into ord from public.arr_roles where id <> rid;
    perform public.arr_reorder_roles(coalesce(ord, '{}') || rid);
  else
    select rank into old_rank from public.arr_roles where id = p_id for update;
    if not found then raise exception 'Rolle nicht gefunden.'; end if;
    if old_rank >= my_rank then raise exception 'Diese Rolle steht gleich oder über deiner.'; end if;
    update public.arr_roles set name = trim(p_name), color = p_color, perms = coalesce(p_perms, '{}')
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
  foreach t in array array['arr_roles','arr_profiles','arr_posts','arr_replies','arr_events','arr_rsvps','arr_notifications'] loop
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
    'arr_join(text)','arr_set_member(uuid,text,uuid)','arr_save_role(uuid,text,text,int,text[])','arr_delete_role(uuid)','arr_reorder_roles(uuid[])',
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
grant execute on function public.arr_reorder_roles(uuid[]) to authenticated;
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
