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
