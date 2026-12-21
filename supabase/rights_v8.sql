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
