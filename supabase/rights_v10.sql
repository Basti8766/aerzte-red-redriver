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
