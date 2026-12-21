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
