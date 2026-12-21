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
