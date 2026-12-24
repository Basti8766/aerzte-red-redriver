-- ÄRR Portal – Version 30: Datensicherung, Wochenrückblick, Lesebestätigung, Umfragen, Aktivitäts-Warnung, Urkunden, Inventur, Charakterbild. Nach rights_v29.sql ausführen.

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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory'
  ]::text[]
$$;

-- ═══ Einstellungen ═══
alter table public.arr_settings add column if not exists inactive_days int not null default 14 check (inactive_days between 1 and 365);
alter table public.arr_settings add column if not exists weekly_post boolean not null default false;

-- ═══ Aktivitäts-Warnung ═══
create or replace function public.arr_inactive_list()
returns table(user_id uuid, name text, last_duty timestamptz, days int)
language sql stable security definer set search_path = '' as $$
  with lim as (select inactive_days d from public.arr_settings where id = 1),
  base as (
    select p.id, p.display_name, (select max(coalesce(d.ended_at, d.started_at)) from public.arr_duty d where d.user_id = p.id) last, p.created_at
    from public.arr_profiles p
    where p.status = 'active'
      and not (coalesce(p.absent_until, '1900-01-01') >= current_date)
      and not exists (select 1 from public.arr_absences a where a.user_id = p.id and current_date between a.date_from and a.date_until)
      and not exists (select 1 from public.arr_duty d where d.user_id = p.id and d.ended_at is null))
  select b.id, b.display_name, b.last, (current_date - (coalesce(b.last, b.created_at) at time zone 'Europe/Berlin')::date)::int
  from base b, lim where (current_date - (coalesce(b.last, b.created_at) at time zone 'Europe/Berlin')::date) >= lim.d
  order by 4 desc
$$;
revoke all on function public.arr_inactive_list() from public, anon, authenticated;
create or replace function public.arr_inactive_members()
returns table(user_id uuid, name text, last_duty timestamptz, days int)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('activity_view') then raise exception 'Dir fehlt das Recht „Aktivitäts-Warnung sehen“.'; end if;
  return query select * from public.arr_inactive_list();
end;
$$;
create or replace function public.arr_save_inactive_days(p_days int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not (public.arr_can('alerts_settings') or public.arr_can('activity_view') and public.arr_can('duty_settings')) then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  if p_days is null or p_days < 1 or p_days > 365 then raise exception 'Bitte 1 bis 365 Tage angeben.'; end if;
  update public.arr_settings set inactive_days = p_days where id = 1;
  perform public.arr_log_add('hat die Aktivitäts-Warnung eingestellt:', null, p_days || ' Tage');
end;
$$;

-- ═══ Wochenrückblick ═══
create table if not exists public.arr_weekly (
  id uuid primary key default gen_random_uuid(),
  week_start date not null unique,
  week_end date not null,
  data jsonb not null,
  created_at timestamptz not null default now()
);
alter table public.arr_weekly enable row level security;
revoke all on public.arr_weekly from anon, authenticated;
grant select on public.arr_weekly to authenticated;
drop policy if exists arr_weekly_read on public.arr_weekly;
create policy arr_weekly_read on public.arr_weekly for select to authenticated using ((select public.arr_can('weekly_receive')));

create or replace function public.arr_weekly_compute(p_from timestamptz, p_to timestamptz)
returns jsonb language sql stable security definer set search_path = '' as $$
  with du as (
    select d.user_id, sum(extract(epoch from (least(coalesce(d.ended_at, now()), p_to) - greatest(d.started_at, p_from)))) secs, count(*) n
    from public.arr_duty d where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from group by d.user_id),
  cash as (select r.* from public.arr_records r where r.kind = 'pharma_cash' and r.created_at >= p_from and r.created_at < p_to)
  select jsonb_build_object(
    'from', p_from, 'to', p_to,
    'duty_total', coalesce((select sum(secs) from du), 0)::bigint,
    'duty_count', coalesce((select sum(n) from du), 0)::int,
    'duty', coalesce((select jsonb_agg(jsonb_build_object('id', du.user_id, 'name', p.display_name, 'secs', du.secs::bigint, 'count', du.n) order by du.secs desc) from du join public.arr_profiles p on p.id = du.user_id), '[]'::jsonb),
    'income', coalesce((select sum(coalesce(public.arr_num(c.data->>'income'), 0)) from cash c), 0),
    'expense', coalesce((select sum(coalesce(public.arr_num(c.data->>'expense'), 0)) from cash c), 0),
    'cash_count', (select count(*) from cash),
    'low_stock', coalesce((select jsonb_agg(jsonb_build_object('name', r.data->>'name', 'amount', r.data->>'amount', 'target', r.data->>'target') order by r.data->>'name') from public.arr_records r where r.kind = 'pharma_stock' and public.arr_num(r.data->>'target') > 0 and coalesce(public.arr_num(r.data->>'amount'), 0) < public.arr_num(r.data->>'target')), '[]'::jsonb),
    'production', coalesce((select jsonb_agg(jsonb_build_object('at', l.created_at, 'by', coalesce(p.display_name, '–'), 'detail', l.detail) order by l.created_at desc) from public.arr_log l left join public.arr_profiles p on p.id = l.actor where l.action = 'hat hergestellt:' and l.created_at >= p_from and l.created_at < p_to), '[]'::jsonb),
    'new_members', coalesce((select jsonb_agg(distinct l.detail) from public.arr_log l where l.action in ('hat freigeschaltet:') and l.created_at >= p_from and l.created_at < p_to), '[]'::jsonb),
    'absences', coalesce((select jsonb_agg(jsonb_build_object('name', p.display_name, 'from', a.date_from, 'until', a.date_until, 'reason', a.reason) order by a.date_from) from public.arr_absences a join public.arr_profiles p on p.id = a.user_id where a.date_until >= (p_from at time zone 'Europe/Berlin')::date and a.date_from <= ((p_to at time zone 'Europe/Berlin')::date + 7)), '[]'::jsonb),
    'blacklist', coalesce((select jsonb_agg(jsonb_build_object('name', b.name, 'level', b.level)) from public.arr_blacklist b where b.status = 'active' and coalesce(b.decided_at, b.created_at) >= p_from and coalesce(b.decided_at, b.created_at) < p_to), '[]'::jsonb),
    'pending_blacklist', (select count(*) from public.arr_blacklist where status = 'pending'),
    'events', coalesce((select jsonb_agg(jsonb_build_object('title', e.title, 'starts_at', e.starts_at) order by e.starts_at) from public.arr_events e where e.starts_at >= p_to and e.starts_at < p_to + interval '7 days'), '[]'::jsonb),
    'inactive', coalesce((select jsonb_agg(jsonb_build_object('name', i.name, 'days', i.days)) from public.arr_inactive_list() i), '[]'::jsonb)
  )
$$;
revoke all on function public.arr_weekly_compute(timestamptz, timestamptz) from public, anon, authenticated;

create or replace function public.arr_weekly_preview()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('weekly_receive') then raise exception 'Dir fehlt das Recht „Wochenrückblick erhalten“.'; end if;
  return public.arr_weekly_compute(now() - interval '7 days', now());
end;
$$;

create or replace function public.arr_weekly_run()
returns uuid language plpgsql security definer set search_path = '' as $$
declare f timestamptz; t timestamptz := now(); d jsonb; v uuid; us uuid[]; body text; owner uuid; wp boolean; h numeric;
begin
  f := t - interval '7 days';
  d := public.arr_weekly_compute(f, t);
  insert into public.arr_weekly(week_start, week_end, data) values ((f at time zone 'Europe/Berlin')::date, (t at time zone 'Europe/Berlin')::date, d)
  on conflict (week_start) do update set data = excluded.data, week_end = excluded.week_end, created_at = now() returning id into v;
  h := round((d->>'duty_total')::numeric / 3600, 1);
  body := h || ' Dienststunden von ' || jsonb_array_length(d->'duty') || ' Ärzten'
    || coalesce(' · Top: ' || (d->'duty'->0->>'name'), '')
    || ' · Einnahmen ' || to_char((d->>'income')::numeric, 'FM999G999G990') || ' $ / Ausgaben ' || to_char((d->>'expense')::numeric, 'FM999G999G990') || ' $'
    || case when jsonb_array_length(d->'low_stock') > 0 then ' · ' || jsonb_array_length(d->'low_stock') || ' Artikel unter Soll' else '' end
    || case when jsonb_array_length(d->'inactive') > 0 then ' · ' || jsonb_array_length(d->'inactive') || ' länger nicht im Dienst' else '' end;
  select array_agg(p.id) into us from public.arr_profiles p where p.status = 'active' and (p.is_owner or 'weekly_receive' = any(public.arr_perms_of(p.id)));
  if us is not null then perform public.arr_notify_users(us, 'alert', 'Wochenrückblick ' || to_char(f at time zone 'Europe/Berlin', 'DD.MM.') || '–' || to_char(t at time zone 'Europe/Berlin', 'DD.MM.YYYY'), body, '#admin'); end if;
  select weekly_post into wp from public.arr_settings where id = 1;
  if wp then
    select id into owner from public.arr_profiles where is_owner and status = 'active' order by created_at limit 1;
    if owner is not null then
      insert into public.arr_posts(title, body, category, author_id) values (
        'Wochenrückblick ' || to_char(f at time zone 'Europe/Berlin', 'DD.MM.') || '–' || to_char(t at time zone 'Europe/Berlin', 'DD.MM.YYYY'),
        'Unsere Woche in Zahlen:' || chr(10) || chr(10) || '• ' || h || ' Dienststunden, ' || (d->>'duty_count') || ' Dienste' || chr(10)
        || coalesce((select '• Fleißigste Ärzte: ' || string_agg((x->>'name') || ' (' || round((x->>'secs')::numeric / 3600, 1) || ' Std.)', ', ') from (select x from jsonb_array_elements(d->'duty') x limit 3) s) || chr(10), '')
        || '• Herstellungen: ' || jsonb_array_length(d->'production') || chr(10)
        || coalesce((select '• Termine nächste Woche: ' || string_agg((e->>'title') || ' (' || to_char((e->>'starts_at')::timestamptz at time zone 'Europe/Berlin', 'DD.MM. HH24:MI') || ')', ', ') from jsonb_array_elements(d->'events') e) || chr(10), '')
        || chr(10) || 'Danke an alle für euren Einsatz!', 'general', owner);
    end if;
  end if;
  return v;
end;
$$;
revoke all on function public.arr_weekly_run() from public, anon, authenticated;
create or replace function public.arr_weekly_now()
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  if not (public.arr_can('weekly_receive') and public.arr_can('alerts_settings')) then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  return public.arr_weekly_run();
end;
$$;
create or replace function public.arr_save_weekly_post(p_on boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('alerts_settings') then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  update public.arr_settings set weekly_post = coalesce(p_on, false) where id = 1;
  perform public.arr_log_add('hat den Wochenrückblick im Schwarzen Brett ' || case when p_on then 'eingeschaltet' else 'ausgeschaltet' end, null, null);
end;
$$;

-- ═══ Lesebestätigung ═══
alter table public.arr_posts add column if not exists must_read boolean not null default false;
alter table public.arr_posts add column if not exists read_reminded_at timestamptz;
create table if not exists public.arr_post_reads (
  post_id uuid not null references public.arr_posts(id) on delete cascade,
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (post_id, user_id)
);
create index if not exists arr_post_reads_user_idx on public.arr_post_reads(user_id);
alter table public.arr_post_reads enable row level security;
revoke all on public.arr_post_reads from anon, authenticated;
grant select on public.arr_post_reads to authenticated;
drop policy if exists arr_post_reads_own on public.arr_post_reads;
create policy arr_post_reads_own on public.arr_post_reads for select to authenticated using (user_id = (select auth.uid()));

create or replace function public.arr_posts_must_read_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.must_read and (tg_op = 'INSERT' or not old.must_read) and auth.uid() is not null and not public.arr_can('must_read') then
    raise exception 'Dir fehlt das Recht „Pflicht-Lektüre festlegen“.';
  end if;
  if tg_op = 'UPDATE' and old.must_read and not new.must_read and auth.uid() is not null and not public.arr_can('must_read') then
    new.must_read := true;
  end if;
  return new;
end;
$$;
drop trigger if exists arr_posts_must_read on public.arr_posts;
create trigger arr_posts_must_read before insert or update on public.arr_posts for each row execute function public.arr_posts_must_read_guard();

create or replace function public.arr_posts_must_read_notify()
returns trigger language plpgsql security definer set search_path = '' as $$
declare us uuid[];
begin
  if new.must_read and (tg_op = 'INSERT' or not old.must_read) then
    select array_agg(p.id) into us from public.arr_profiles p where p.status = 'active' and p.id is distinct from new.author_id and (p.is_owner or 'forum_read' = any(public.arr_perms_of(p.id)));
    if us is not null then perform public.arr_notify_users(us, 'post', 'Pflicht-Lektüre: ' || new.title, 'Bitte lesen und mit „Gelesen ✓“ bestätigen.', '#post/' || new.id); end if;
  end if;
  return null;
end;
$$;
drop trigger if exists arr_posts_must_read_n on public.arr_posts;
create trigger arr_posts_must_read_n after insert or update of must_read on public.arr_posts for each row execute function public.arr_posts_must_read_notify();

create or replace function public.arr_post_confirm(p_post uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('forum_read') then raise exception 'Kein Zugriff.'; end if;
  insert into public.arr_post_reads(post_id, user_id) values (p_post, auth.uid()) on conflict do nothing;
end;
$$;
create or replace function public.arr_post_readers(p_post uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare a uuid;
begin
  select author_id into a from public.arr_posts where id = p_post;
  if not (public.arr_can('reads_view') or (a = auth.uid() and public.arr_can('must_read'))) then raise exception 'Dir fehlt das Recht „Lesebestätigungen einsehen“.'; end if;
  return jsonb_build_object(
    'read', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.display_name, 'at', r.read_at) order by r.read_at) from public.arr_post_reads r join public.arr_profiles p on p.id = r.user_id where r.post_id = p_post), '[]'::jsonb),
    'missing', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.display_name) order by p.display_name) from public.arr_profiles p where p.status = 'active' and p.id is distinct from a and (p.is_owner or 'forum_read' = any(public.arr_perms_of(p.id))) and not exists (select 1 from public.arr_post_reads r where r.post_id = p_post and r.user_id = p.id)), '[]'::jsonb));
end;
$$;
create or replace function public.arr_post_reminders()
returns int language plpgsql security definer set search_path = '' as $$
declare r record; us uuid[]; n int := 0;
begin
  for r in select * from public.arr_posts where must_read and created_at < now() - interval '20 hours' and created_at > now() - interval '8 days' and (read_reminded_at is null or read_reminded_at < now() - interval '23 hours') loop
    select array_agg(p.id) into us from public.arr_profiles p where p.status = 'active' and p.id is distinct from r.author_id and (p.is_owner or 'forum_read' = any(public.arr_perms_of(p.id)))
      and not exists (select 1 from public.arr_post_reads x where x.post_id = r.id and x.user_id = p.id);
    update public.arr_posts set read_reminded_at = now() where id = r.id;
    if us is not null then perform public.arr_notify_users(us, 'post', 'Erinnerung: ' || r.title, 'Dieser Beitrag ist Pflicht-Lektüre. Bitte lesen und bestätigen.', '#post/' || r.id); n := n + 1; end if;
  end loop;
  return n;
end;
$$;
revoke all on function public.arr_post_reminders() from public, anon, authenticated;

-- ═══ Umfragen ═══
create table if not exists public.arr_polls (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null unique references public.arr_posts(id) on delete cascade,
  question text not null check (char_length(question) between 3 and 200),
  options jsonb not null check (jsonb_typeof(options) = 'array' and jsonb_array_length(options) between 2 and 10),
  multi boolean not null default false,
  anonymous boolean not null default false,
  ends_at timestamptz,
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.arr_polls enable row level security;
revoke all on public.arr_polls from anon, authenticated;
grant select on public.arr_polls to authenticated;
drop policy if exists arr_polls_read on public.arr_polls;
create policy arr_polls_read on public.arr_polls for select to authenticated using ((select public.arr_can('forum_read')));
create table if not exists public.arr_poll_votes (
  poll_id uuid not null references public.arr_polls(id) on delete cascade,
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  option_idx int not null check (option_idx between 0 and 9),
  created_at timestamptz not null default now(),
  primary key (poll_id, user_id, option_idx)
);
alter table public.arr_poll_votes enable row level security;
revoke all on public.arr_poll_votes from anon, authenticated;

create or replace function public.arr_poll_create(p_post uuid, p_question text, p_options text[], p_multi boolean, p_anon boolean, p_ends timestamptz)
returns uuid language plpgsql security definer set search_path = '' as $$
declare a uuid; v uuid; opts text[];
begin
  if not public.arr_can('polls_create') then raise exception 'Dir fehlt das Recht „Umfragen erstellen“.'; end if;
  select author_id into a from public.arr_posts where id = p_post;
  if not found then raise exception 'Beitrag nicht gefunden.'; end if;
  if a is distinct from auth.uid() and not public.arr_can('moderate') then raise exception 'Nur der Verfasser kann eine Umfrage anhängen.'; end if;
  select array_agg(left(trim(o), 120)) into opts from unnest(p_options) o where trim(coalesce(o, '')) <> '';
  if coalesce(array_length(opts, 1), 0) < 2 or array_length(opts, 1) > 10 then raise exception 'Bitte 2 bis 10 Antwortmöglichkeiten angeben.'; end if;
  if char_length(trim(coalesce(p_question, ''))) < 3 then raise exception 'Bitte eine Frage eingeben.'; end if;
  insert into public.arr_polls(post_id, question, options, multi, anonymous, ends_at, created_by)
  values (p_post, left(trim(p_question), 200), to_jsonb(opts), coalesce(p_multi, false), coalesce(p_anon, false), p_ends, auth.uid()) returning id into v;
  return v;
end;
$$;
create or replace function public.arr_poll_vote(p_poll uuid, p_options int[])
returns void language plpgsql security definer set search_path = '' as $$
declare pl public.arr_polls; o int[];
begin
  if not public.arr_can('forum_read') then raise exception 'Kein Zugriff.'; end if;
  select * into pl from public.arr_polls where id = p_poll;
  if pl.id is null then raise exception 'Umfrage nicht gefunden.'; end if;
  if pl.ends_at is not null and pl.ends_at < now() then raise exception 'Die Umfrage ist bereits beendet.'; end if;
  select array_agg(distinct x) into o from unnest(coalesce(p_options, '{}')) x where x between 0 and jsonb_array_length(pl.options) - 1;
  if not pl.multi and coalesce(array_length(o, 1), 0) > 1 then raise exception 'Hier ist nur eine Antwort möglich.'; end if;
  delete from public.arr_poll_votes where poll_id = p_poll and user_id = auth.uid();
  insert into public.arr_poll_votes(poll_id, user_id, option_idx) select p_poll, auth.uid(), x from unnest(coalesce(o, '{}')) x;
end;
$$;
create or replace function public.arr_poll_get(p_post uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare pl public.arr_polls;
begin
  if not public.arr_can('forum_read') then raise exception 'Kein Zugriff.'; end if;
  select * into pl from public.arr_polls where post_id = p_post;
  if pl.id is null then return null; end if;
  return jsonb_build_object('id', pl.id, 'question', pl.question, 'options', pl.options, 'multi', pl.multi, 'anonymous', pl.anonymous, 'ends_at', pl.ends_at,
    'closed', pl.ends_at is not null and pl.ends_at < now(), 'created_by', pl.created_by,
    'counts', (select jsonb_agg((select count(*) from public.arr_poll_votes v where v.poll_id = pl.id and v.option_idx = i) order by i) from generate_series(0, jsonb_array_length(pl.options) - 1) i),
    'voters', (select count(distinct user_id) from public.arr_poll_votes where poll_id = pl.id),
    'mine', coalesce((select jsonb_agg(option_idx) from public.arr_poll_votes where poll_id = pl.id and user_id = auth.uid()), '[]'::jsonb),
    'names', case when pl.anonymous then null else (select jsonb_agg(coalesce((select jsonb_agg(p.display_name order by p.display_name) from public.arr_poll_votes v join public.arr_profiles p on p.id = v.user_id where v.poll_id = pl.id and v.option_idx = i), '[]'::jsonb) order by i) from generate_series(0, jsonb_array_length(pl.options) - 1) i) end);
end;
$$;
create or replace function public.arr_poll_delete(p_poll uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare pl public.arr_polls;
begin
  select * into pl from public.arr_polls where id = p_poll;
  if pl.id is null then raise exception 'Umfrage nicht gefunden.'; end if;
  if pl.created_by is distinct from auth.uid() and not public.arr_can('moderate') then raise exception 'Nur der Ersteller oder die Moderation kann die Umfrage löschen.'; end if;
  delete from public.arr_polls where id = p_poll;
end;
$$;
create or replace function public.arr_poll_close(p_poll uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare pl public.arr_polls;
begin
  select * into pl from public.arr_polls where id = p_poll;
  if pl.id is null then raise exception 'Umfrage nicht gefunden.'; end if;
  if pl.created_by is distinct from auth.uid() and not public.arr_can('moderate') then raise exception 'Nur der Ersteller oder die Moderation kann die Umfrage beenden.'; end if;
  update public.arr_polls set ends_at = now() where id = p_poll;
end;
$$;

-- ═══ Urkunden ═══
create or replace function public.arr_cert_log(p_user uuid, p_title text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('cert_create') then raise exception 'Dir fehlt das Recht „Urkunden erstellen“.'; end if;
  perform public.arr_log_add('hat eine Urkunde erstellt:', p_user, left(coalesce(p_title, ''), 200));
end;
$$;

-- ═══ Inventur ═══
create table if not exists public.arr_inventories (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  note text check (note is null or char_length(note) <= 500),
  items jsonb not null
);
alter table public.arr_inventories enable row level security;
revoke all on public.arr_inventories from anon, authenticated;
grant select on public.arr_inventories to authenticated;
drop policy if exists arr_inventories_read on public.arr_inventories;
create policy arr_inventories_read on public.arr_inventories for select to authenticated using ((select public.arr_can('pstock_view')) or (select public.arr_can('inventory')));

create or replace function public.arr_inventory_save(p_items jsonb, p_note text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare it jsonb; r public.arr_records; res jsonb := '[]'::jsonb; c text; nd int := 0; v uuid;
begin
  if not public.arr_can('inventory') then raise exception 'Dir fehlt das Recht „Inventur durchführen“.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Bitte mindestens einen Artikel zählen.'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    c := trim(coalesce(it->>'counted', ''));
    if c = '' then continue; end if;
    if public.arr_num(c) is null then raise exception 'Ungültige Zahl: %', c; end if;
    select * into r from public.arr_records where id = (it->>'id')::uuid and kind = 'pharma_stock' for update;
    if r.id is null then continue; end if;
    res := res || jsonb_build_object('id', r.id, 'name', r.data->>'name', 'before', r.data->>'amount', 'counted', c, 'target', r.data->>'target',
      'diff', public.arr_num(c) - coalesce(public.arr_num(r.data->>'amount'), 0));
    if public.arr_num(c) is distinct from public.arr_num(r.data->>'amount') then nd := nd + 1; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', c), updated_at = now(), updated_by = auth.uid() where id = r.id;
  end loop;
  if jsonb_array_length(res) = 0 then raise exception 'Bitte mindestens einen Artikel zählen.'; end if;
  insert into public.arr_inventories(created_by, note, items) values (auth.uid(), nullif(left(trim(coalesce(p_note, '')), 500), ''), res) returning id into v;
  perform public.arr_log_add('hat eine Inventur durchgeführt:', null, jsonb_array_length(res) || ' Artikel gezählt, ' || nd || ' Abweichungen');
  return v;
end;
$$;

-- ═══ Charakterbild ═══
alter table public.arr_profiles add column if not exists avatar_url text check (avatar_url is null or (char_length(avatar_url) <= 300 and avatar_url like 'https://wlnimmedzesyddaunahm.supabase.co/storage/v1/object/public/arr-avatars/%'));
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('arr-avatars', 'arr-avatars', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 2097152, allowed_mime_types = array['image/jpeg','image/png','image/webp'];
drop policy if exists arr_avatars_insert on storage.objects;
create policy arr_avatars_insert on storage.objects for insert to authenticated with check (bucket_id = 'arr-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text and (select public.arr_is_active()));
drop policy if exists arr_avatars_update on storage.objects;
create policy arr_avatars_update on storage.objects for update to authenticated using (bucket_id = 'arr-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists arr_avatars_delete on storage.objects;
create policy arr_avatars_delete on storage.objects for delete to authenticated using (bucket_id = 'arr-avatars' and ((storage.foldername(name))[1] = (select auth.uid())::text or (select public.arr_can('users_edit'))));
create or replace function public.arr_set_avatar(p_url text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if p_url is not null and p_url not like 'https://wlnimmedzesyddaunahm.supabase.co/storage/v1/object/public/arr-avatars/' || auth.uid()::text || '/%' then raise exception 'Ungültige Bild-Adresse.'; end if;
  update public.arr_profiles set avatar_url = p_url where id = auth.uid();
end;
$$;
create or replace function public.arr_remove_avatar(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user is distinct from auth.uid() and not public.arr_can('users_edit') then raise exception 'Dir fehlt das Recht, Bilder anderer zu entfernen.'; end if;
  update public.arr_profiles set avatar_url = null where id = p_user;
  if p_user is distinct from auth.uid() then perform public.arr_log_add('hat das Charakterbild entfernt von', p_user, (select display_name from public.arr_profiles where id = p_user)); end if;
end;
$$;

-- ═══ Datensicherung ═══
insert into storage.buckets(id, name, public, file_size_limit) values ('arr-backups', 'arr-backups', false, 52428800)
on conflict (id) do update set public = false;
drop policy if exists arr_backups_read on storage.objects;
create policy arr_backups_read on storage.objects for select to authenticated using (bucket_id = 'arr-backups' and (select public.arr_can('backup_view')));

create or replace function public.arr_backup_data()
returns jsonb language sql stable security definer set search_path = '' as $$
select jsonb_build_object(
'Mitglieder', (select coalesce(jsonb_agg(to_jsonb(t) - 'dashboard' order by t.display_name),'[]') from public.arr_profiles t),
'Mitglieder-Details', (select coalesce(jsonb_agg(t),'[]') from public.arr_member_admin_details t),
'Ränge', (select coalesce(jsonb_agg(t order by t.number desc),'[]') from public.arr_ranks t),
'Rollen', (select coalesce(jsonb_agg(t order by t.rank),'[]') from public.arr_roles t),
'Rollen-Zuweisung', (select coalesce(jsonb_agg(t),'[]') from public.arr_member_roles t),
'Abmeldungen', (select coalesce(jsonb_agg(t order by t.date_from desc),'[]') from public.arr_absences t),
'Dienstzeiten', (select coalesce(jsonb_agg(t order by t.started_at desc),'[]') from public.arr_duty t),
'Städte', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_cities t),
'Termine', (select coalesce(jsonb_agg(t order by t.starts_at),'[]') from public.arr_events t),
'Termin-Serien', (select coalesce(jsonb_agg(t),'[]') from public.arr_event_series t),
'Zusagen', (select coalesce(jsonb_agg(t),'[]') from public.arr_rsvps t),
'Beiträge', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_posts t),
'Antworten', (select coalesce(jsonb_agg(t order by t.created_at),'[]') from public.arr_replies t),
'Umfragen', (select coalesce(jsonb_agg(t),'[]') from public.arr_polls t),
'Medikamente', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_medications t),
'Lehrbuch-Kapitel', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_book_chapters t),
'Lehrbuch-Einträge', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_book_entries t),
'Zuständigkeiten', (select coalesce(jsonb_agg(t order by t.sort),'[]') from public.arr_responsibilities t),
'Datensätze', (select coalesce(jsonb_agg(t order by t.kind, t.sort),'[]') from public.arr_records t),
'Inventuren', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_inventories t),
'Verwarnungen', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_warnings t),
'Personalakte', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_staff_notes t),
'Blacklist', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from public.arr_blacklist t),
'Wochenrückblicke', (select coalesce(jsonb_agg(t order by t.week_start desc),'[]') from public.arr_weekly t),
'Einstellungen', (select coalesce(jsonb_agg(t),'[]') from public.arr_settings t),
'Protokoll', (select coalesce(jsonb_agg(t order by t.created_at desc),'[]') from (select * from public.arr_log order by created_at desc limit 5000) t))
$$;
revoke all on function public.arr_backup_data() from public, anon, authenticated;
grant execute on function public.arr_backup_data() to service_role;
create or replace function public.arr_backup_log(p_user uuid, p_name text)
returns void language sql security definer set search_path = '' as $$
  insert into public.arr_log(actor, action, target, detail) values (p_user, 'hat eine Datensicherung erstellt:', null, p_name)
$$;
revoke all on function public.arr_backup_log(uuid, text) from public, anon, authenticated;
grant execute on function public.arr_backup_log(uuid, text) to service_role;

-- ═══ Rechte vergeben ═══
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory']) x) where 'manage_roles' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['inventory']) x) where 'pstock_edit' = any(perms);

do $$ declare f text; begin
  foreach f in array array['arr_inactive_members()','arr_save_inactive_days(int)','arr_weekly_preview()','arr_weekly_now()','arr_save_weekly_post(boolean)','arr_post_confirm(uuid)','arr_post_readers(uuid)','arr_poll_create(uuid,text,text[],boolean,boolean,timestamptz)','arr_poll_vote(uuid,int[])','arr_poll_get(uuid)','arr_poll_delete(uuid)','arr_poll_close(uuid)','arr_cert_log(uuid,text)','arr_inventory_save(jsonb,text)','arr_set_avatar(text)','arr_remove_avatar(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_post_reads') then execute 'alter publication supabase_realtime add table public.arr_post_reads'; end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_polls') then execute 'alter publication supabase_realtime add table public.arr_polls'; end if;
end $$;

-- ═══ Zeitpläne (UTC) ═══
do $$ begin
  if exists (select 1 from cron.job where jobname = 'arr-weekly') then perform cron.unschedule('arr-weekly'); end if;
  perform cron.schedule('arr-weekly', '0 19 * * 0', 'select public.arr_weekly_run()');
  if exists (select 1 from cron.job where jobname = 'arr-post-remind') then perform cron.unschedule('arr-post-remind'); end if;
  perform cron.schedule('arr-post-remind', '0 17 * * *', 'select public.arr_post_reminders()');
  if exists (select 1 from cron.job where jobname = 'arr-backup') then perform cron.unschedule('arr-backup'); end if;
  perform cron.schedule('arr-backup', '0 2 * * 0', $cmd$select net.http_post(url := 'https://wlnimmedzesyddaunahm.supabase.co/functions/v1/arr-backup', headers := jsonb_build_object('Content-Type','application/json','x-arr-secret',(select decrypted_secret from vault.decrypted_secrets where name = 'arr_push_secret')), body := '{"source":"cron"}'::jsonb, timeout_milliseconds := 60000)$cmd$);
end $$;
