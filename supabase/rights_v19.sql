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
