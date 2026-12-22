-- ÄRR Portal – Version 23: automatische Hinweise, Monatsbericht. Nach rights_v22.sql ausführen.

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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf'
  ]::text[]
$$;

alter table public.arr_settings add column if not exists alert_stock boolean not null default true;
alter table public.arr_settings add column if not exists alert_absence boolean not null default true;
alter table public.arr_settings add column if not exists alert_staff_min int not null default 30;
alter table public.arr_settings drop constraint if exists arr_settings_alert_staff_min_check;
alter table public.arr_settings add constraint arr_settings_alert_staff_min_check check (alert_staff_min between 0 and 600);

-- Empfänger der Hinweise
create or replace function public.arr_alert_users(p_except uuid default null)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(p.id), '{}') from public.arr_profiles p
  where p.status = 'active' and p.id is distinct from p_except and (p.is_owner or 'alerts_receive' = any(public.arr_perms_of(p.id)))
$$;
create or replace function public.arr_alert(p_title text, p_body text, p_link text, p_except uuid default null)
returns void language sql security definer set search_path = '' as $$
  select public.arr_notify_users(public.arr_alert_users(p_except), 'alert', p_title, p_body, p_link)
$$;
revoke all on function public.arr_alert_users(uuid), public.arr_alert(text, text, text, uuid) from public, anon, authenticated;

-- a) Lager unter Soll
create or replace function public.arr_stock_alert()
returns trigger language plpgsql security definer set search_path = '' as $$
declare t numeric := public.arr_num(new.data->>'target'); a numeric := public.arr_num(new.data->>'amount'); oa numeric;
begin
  if new.kind <> 'pharma_stock' or t is null or a is null or a >= t then return new; end if;
  if not coalesce((select alert_stock from public.arr_settings where id = 1), true) then return new; end if;
  if tg_op = 'UPDATE' then
    oa := public.arr_num(old.data->>'amount');
    if oa is not null and oa < coalesce(public.arr_num(old.data->>'target'), t) then return new; end if;
  end if;
  perform public.arr_alert('Lager unter Soll: ' || (new.data->>'name'),
    'Bestand ' || public.arr_fmt_num(a) || ' von ' || public.arr_fmt_num(t) || ' – bitte nachbestellen.', 'pharma', null);
  return new;
end;
$$;
revoke all on function public.arr_stock_alert() from public, anon, authenticated;
drop trigger if exists arr_records_stock_alert on public.arr_records;
create trigger arr_records_stock_alert after insert or update of data on public.arr_records
for each row execute function public.arr_stock_alert();

-- b) Abmeldung eingetragen
create or replace function public.arr_absence_alert()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not coalesce((select alert_absence from public.arr_settings where id = 1), true) then return new; end if;
  perform public.arr_alert('Abmeldung: ' || coalesce((select display_name from public.arr_profiles where id = new.user_id), 'Mitglied'),
    to_char(new.date_from, 'DD.MM.') || ' – ' || to_char(new.date_until, 'DD.MM.YYYY') || coalesce(' · ' || new.reason, ''), 'absences', new.user_id);
  return new;
end;
$$;
revoke all on function public.arr_absence_alert() from public, anon, authenticated;
drop trigger if exists arr_absences_alert on public.arr_absences;
create trigger arr_absences_alert after insert on public.arr_absences
for each row execute function public.arr_absence_alert();

-- c) Praxis unterbesetzt (Prüfung jede Minute)
create table if not exists public.arr_city_alerts (
  city_id uuid primary key references public.arr_cities(id) on delete cascade,
  under_since timestamptz not null default now(),
  notified boolean not null default false
);
alter table public.arr_city_alerts enable row level security;
revoke all on public.arr_city_alerts from anon, authenticated;

create or replace function public.arr_staff_check()
returns void language plpgsql security definer set search_path = '' as $$
declare lim int := coalesce((select alert_staff_min from public.arr_settings where id = 1), 30); c record;
begin
  -- Städte, die (wieder) ausreichend besetzt sind oder keine Vorgabe haben, zurücksetzen
  delete from public.arr_city_alerts a using public.arr_cities ci
  where ci.id = a.city_id and (ci.min_staff = 0 or (select count(*) from public.arr_duty d where d.city_id = ci.id and d.ended_at is null) >= ci.min_staff);
  for c in select ci.id, ci.name, ci.min_staff, (select count(*) from public.arr_duty d where d.city_id = ci.id and d.ended_at is null) n
           from public.arr_cities ci where ci.min_staff > 0 loop
    if c.n >= c.min_staff then continue; end if;
    insert into public.arr_city_alerts(city_id) values (c.id) on conflict do nothing;
    if lim > 0 and exists (select 1 from public.arr_city_alerts where city_id = c.id and not notified and under_since <= now() - make_interval(mins => lim)) then
      update public.arr_city_alerts set notified = true where city_id = c.id;
      perform public.arr_alert('Praxis unterbesetzt: ' || c.name,
        c.n || ' von ' || c.min_staff || ' im Dienst – seit über ' || lim || ' Minuten.', 'overview', null);
    end if;
  end loop;
end;
$$;
revoke all on function public.arr_staff_check() from public, anon, authenticated;
do $$ begin
  if exists (select 1 from cron.job where jobname = 'arr-staff-check') then perform cron.unschedule('arr-staff-check'); end if;
  perform cron.schedule('arr-staff-check', '* * * * *', 'select public.arr_staff_check()');
end $$;

create or replace function public.arr_save_alert_settings(p_stock boolean, p_absence boolean, p_staff_min int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('alerts_settings') then raise exception 'Dir fehlt das Recht „Hinweise einstellen“.'; end if;
  if p_staff_min is null or p_staff_min < 0 or p_staff_min > 600 then raise exception 'Bitte 0 bis 600 Minuten angeben.'; end if;
  update public.arr_settings set alert_stock = coalesce(p_stock, true), alert_absence = coalesce(p_absence, true), alert_staff_min = p_staff_min where id = 1;
  perform public.arr_log_add('hat die automatischen Hinweise eingestellt', null, null);
end;
$$;

-- Monatsbericht: Herstellungen aus dem Protokoll
create or replace function public.arr_report_production(p_from timestamptz, p_to timestamptz)
returns table(created_at timestamptz, actor text, detail text)
language sql stable security definer set search_path = '' as $$
  select l.created_at, coalesce(p.display_name, '–'), l.detail from public.arr_log l left join public.arr_profiles p on p.id = l.actor
  where public.arr_can('report_pdf') and l.action = 'hat hergestellt:' and l.created_at >= p_from and l.created_at < p_to
  order by l.created_at
$$;

-- Dienststatistik auch für den Monatsbericht
create or replace function public.arr_duty_stats(p_from timestamptz, p_to timestamptz)
returns table(user_id uuid, seconds bigint, shifts int, last_duty timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id,
    coalesce(sum(extract(epoch from (least(coalesce(d.ended_at, now()), p_to) - greatest(d.started_at, p_from))))
      filter (where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from), 0)::bigint,
    count(d.id) filter (where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from)::int,
    max(coalesce(d.ended_at, now()))
  from public.arr_profiles p left join public.arr_duty d on d.user_id = p.id
  where (public.arr_can('duty_stats') or public.arr_can('report_pdf')) and p.status = 'active'
  group by p.id
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_alert_settings(boolean,boolean,int)','arr_report_production(timestamptz,timestamptz)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

update public.arr_roles set perms = array(select distinct x from unnest(perms || array['alerts_receive','alerts_settings','report_pdf']) x)
where 'manage_roles' = any(perms) and 'duty_log' = any(perms);
