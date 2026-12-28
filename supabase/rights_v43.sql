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
