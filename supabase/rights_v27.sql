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
