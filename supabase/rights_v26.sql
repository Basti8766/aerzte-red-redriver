-- ÄRR Portal – Version 26: Notizzettel/Geburtstage/Herstellungen (aus v25), Wichtige Hinweise, wiederkehrende Besprechungen. Nach rights_v24.sql ausführen.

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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit'
  ]::text[]
$$;

create table if not exists public.arr_notes (
  user_id uuid primary key references public.arr_profiles(id) on delete cascade,
  body text not null default '' check (char_length(body) <= 4000),
  updated_at timestamptz not null default now()
);
alter table public.arr_notes enable row level security;
revoke all on public.arr_notes from anon, authenticated;
grant select on public.arr_notes to authenticated;
drop policy if exists arr_notes_own on public.arr_notes;
create policy arr_notes_own on public.arr_notes for select to authenticated using (user_id = (select auth.uid()));

create or replace function public.arr_save_note(p_body text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if char_length(coalesce(p_body, '')) > 4000 then raise exception 'Die Notiz ist zu lang (max. 4000 Zeichen).'; end if;
  insert into public.arr_notes(user_id, body, updated_at) values (auth.uid(), coalesce(p_body, ''), now())
  on conflict (user_id) do update set body = excluded.body, updated_at = now();
end;
$$;

create or replace function public.arr_birthdays()
returns table(user_id uuid, day int, month int)
language sql stable security definer set search_path = '' as $$
  select d.user_id, extract(day from d.birthday)::int, extract(month from d.birthday)::int
  from public.arr_member_admin_details d join public.arr_profiles p on p.id = d.user_id and p.status = 'active'
  where public.arr_can('members_view') and d.birthday is not null
$$;

create or replace function public.arr_recent_production(p_limit int default 6)
returns table(created_at timestamptz, actor text, detail text)
language sql stable security definer set search_path = '' as $$
  select l.created_at, coalesce(p.display_name, '–'), l.detail from public.arr_log l left join public.arr_profiles p on p.id = l.actor
  where (public.arr_can('pstock_view') or public.arr_can('pharma_produce')) and l.action = 'hat hergestellt:'
  order by l.created_at desc limit least(greatest(coalesce(p_limit, 6), 1), 20)
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_note(text)','arr_birthdays()','arr_recent_production(int)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;


-- Wichtige Hinweise (Datensatz-Art „notice“)
alter table public.arr_records drop constraint if exists arr_records_kind_check;
alter table public.arr_records add constraint arr_records_kind_check check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon','price','recipe','notice'));

create or replace function public.arr_record_can(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select case p_kind
    when 'contact' then public.arr_can(case when p_write then 'contacts_edit' else 'contacts_view' end)
    when 'partner' then public.arr_can(case when p_write then 'partners_edit' else 'partners_view' end)
    when 'applicant' then public.arr_can(case when p_write then 'applicants_edit' else 'applicants_view' end)
    when 'resignation' then public.arr_can(case when p_write then 'resign_edit' else 'resign_view' end)
    when 'pharma_stock' then public.arr_can(case when p_write then 'pstock_edit' else 'pstock_view' end)
    when 'pharma_sale' then public.arr_can(case when p_write then 'psale_edit' else 'psale_view' end)
    when 'pharma_cash' then public.arr_can(case when p_write then 'pcash_edit' else 'pcash_view' end)
    when 'pharma_collect' then public.arr_can(case when p_write then 'pcollect_edit' else 'pcollect_view' end)
    when 'horse' then public.arr_can(case when p_write then 'horses_edit' else 'horses_view' end)
    when 'carriage' then public.arr_can(case when p_write then 'carriages_edit' else 'carriages_view' end)
    when 'weapon' then public.arr_can(case when p_write then 'weapons_edit' else 'weapons_view' end)
    when 'recipe' then public.arr_can(case when p_write then 'precipe_edit' else 'precipe_view' end)
    when 'notice' then public.arr_can(case when p_write then 'notice_edit' else 'notice_view' end)
    when 'price' then public.arr_can(case when p_write then 'prices_edit' else 'prices_view' end)
    else false end
$$;

update public.arr_roles set perms = array(select distinct x from unnest(perms || array['notice_view']) x) where ('profile_edit' = any(perms) or 'members_view' = any(perms)) and not 'notice_view' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['notice_edit']) x) where 'manage_roles' = any(perms) and not 'notice_edit' = any(perms);

insert into public.arr_records(kind,data,sort) select * from (values
('notice','{"title": "Feldübungen", "text": "Nur wenn mindestens 3 Ärzte im Dienst sind!"}'::jsonb,1),
('notice','{"title": "Natives", "text": "Nicht mit einer Spritze aufwecken, sondern mit Riechsalz. Allgemein keine Medikation mit Alkohol, sondern zurück auf Kräutermedizin."}'::jsonb,2),
('notice','{"title": "Sheriff-Patrouillen", "text": "Sind möglich – dafür kann auch die Praxis geschlossen sein."}'::jsonb,3),
('notice','{"title": "Patrouillen", "text": "Sind in jeder Praxis möglich mit der Ärztekutsche. Die Kutsche ist bei den Oberärzten, diese leiten die Patrouillen."}'::jsonb,4),
('notice','{"title": "Gebiete", "text": "Die Gebiete für die jeweiligen Patrouillen sind bei den Oberärzten bekannt zu geben."}'::jsonb,5)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='notice');

-- Wiederkehrende Termine (n-ter Wochentag im Monat)
create table if not exists public.arr_event_series (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 120),
  nth smallint not null check (nth between 1 and 5),
  weekday smallint not null check (weekday between 0 and 6),
  at_time time not null,
  duration_min int not null default 60 check (duration_min between 0 and 1440),
  location text check (location is null or char_length(location) <= 120),
  description text check (description is null or char_length(description) <= 3000),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.arr_event_series enable row level security;
revoke all on public.arr_event_series from anon, authenticated;
alter table public.arr_events add column if not exists series_id uuid references public.arr_event_series(id) on delete cascade;
create unique index if not exists arr_events_series_start_idx on public.arr_events(series_id, starts_at) where series_id is not null;

create or replace function public.arr_fill_series()
returns int language plpgsql security definer set search_path = '' as $$
declare s record; m int; d1 date; d date; st timestamptz; n int := 0;
begin
  for s in select * from public.arr_event_series where active loop
    for m in 0..12 loop
      d1 := (date_trunc('month', (now() at time zone 'Europe/Berlin')) + make_interval(months => m))::date;
      d := d1 + ((s.weekday - extract(dow from d1)::int + 7) % 7) + 7 * (s.nth - 1);
      if extract(month from d) <> extract(month from d1) then continue; end if;
      st := (d + s.at_time) at time zone 'Europe/Berlin';
      if st < now() - interval '1 day' then continue; end if;
      insert into public.arr_events(title, description, location, starts_at, ends_at, series_id)
      values (s.title, s.description, s.location, st, case when s.duration_min > 0 then st + make_interval(mins => s.duration_min) end, s.id)
      on conflict do nothing;
      if found then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end;
$$;
revoke all on function public.arr_fill_series() from public, anon, authenticated;

insert into public.arr_event_series(title, nth, weekday, at_time, duration_min, description)
select * from (values
  ('Oberarzt-Besprechung', 1::smallint, 0::smallint, '19:00'::time, 60, 'Feste Besprechung der Oberärzte – jeden 1. Sonntag im Monat.'),
  ('Ärztebesprechung', 2::smallint, 0::smallint, '20:00'::time, 60, 'Feste Besprechung aller Ärzte – jeden 2. Sonntag im Monat.')
) v(title, nth, weekday, at_time, duration_min, description)
where not exists (select 1 from public.arr_event_series);

select public.arr_fill_series();
do $$ begin
  if exists (select 1 from cron.job where jobname = 'arr-fill-series') then perform cron.unschedule('arr-fill-series'); end if;
  perform cron.schedule('arr-fill-series', '7 3 * * *', 'select public.arr_fill_series()');
end $$;
