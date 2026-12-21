-- ÄRR Portal – Version 7: automatische Abmeldung aus dem Dienst
-- • Offene Seiten melden sich jede Minute (arr_duty_ping). Kommt zu lange kein Lebenszeichen,
--   wird der Dienst beendet – als Ende gilt das letzte Lebenszeichen.
-- • In der Verwaltung ein- und ausschaltbar, Wartezeit 5 / 10 / 15 / 20 Minuten (Recht „Städte verwalten“).
-- • Läuft jede Minute per pg_cron (falls vorhanden) und zusätzlich bei jedem Lebenszeichen.
-- Nach rights_v6.sql ausführen. Kann mehrfach ausgeführt werden.

alter table public.arr_settings add column if not exists duty_auto_off boolean not null default true;
alter table public.arr_settings add column if not exists duty_timeout_min int not null default 10;
alter table public.arr_settings drop constraint if exists arr_settings_duty_timeout_check;
alter table public.arr_settings add constraint arr_settings_duty_timeout_check check (duty_timeout_min in (5, 10, 15, 20));

alter table public.arr_duty add column if not exists auto_ended boolean not null default false;

-- Lebenszeichen getrennt speichern (nicht in Live-Updates, damit nicht jede Minute alle Seiten neu laden)
create table if not exists public.arr_duty_seen (
  user_id uuid primary key references public.arr_profiles(id) on delete cascade,
  seen_at timestamptz not null default now()
);
alter table public.arr_duty_seen enable row level security;
revoke all on public.arr_duty_seen from anon, authenticated;
insert into public.arr_duty_seen(user_id, seen_at) select user_id, now() from public.arr_duty where ended_at is null
on conflict (user_id) do update set seen_at = excluded.seen_at;

-- Abgelaufene Dienste beenden
create or replace function public.arr_duty_sweep()
returns int language plpgsql security definer set search_path = '' as $$
declare s public.arr_settings; n int;
begin
  select * into s from public.arr_settings where id = 1;
  if not found or not s.duty_auto_off then return 0; end if;
  update public.arr_duty d set ended_at = greatest(coalesce(x.seen_at, d.started_at), d.started_at), auto_ended = true
  from public.arr_duty d2 left join public.arr_duty_seen x on x.user_id = d2.user_id
  where d.id = d2.id and d.ended_at is null
    and greatest(coalesce(x.seen_at, d.started_at), d.started_at) < now() - make_interval(mins => s.duty_timeout_min);
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Lebenszeichen der offenen Seite; gibt zurück, ob man (noch) im Dienst ist
create or replace function public.arr_duty_ping()
returns boolean language plpgsql security definer set search_path = '' as $$
declare on_duty boolean;
begin
  if auth.uid() is null then return false; end if;
  perform public.arr_duty_sweep();
  insert into public.arr_duty_seen(user_id, seen_at) values (auth.uid(), now())
  on conflict (user_id) do update set seen_at = excluded.seen_at;
  select exists (select 1 from public.arr_duty where user_id = auth.uid() and ended_at is null) into on_duty;
  return on_duty;
end;
$$;

create or replace function public.arr_duty_start(p_city uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.arr_cities; did uuid;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  select * into c from public.arr_cities where id = p_city;
  if not found then raise exception 'Diese Stadt gibt es nicht mehr – bitte neu laden.'; end if;
  update public.arr_duty set ended_at = now() where user_id = auth.uid() and ended_at is null;
  insert into public.arr_duty(user_id, city_id, city_name) values (auth.uid(), c.id, c.name) returning id into did;
  insert into public.arr_duty_seen(user_id, seen_at) values (auth.uid(), now())
  on conflict (user_id) do update set seen_at = excluded.seen_at;
  return did;
end;
$$;

create or replace function public.arr_save_duty_settings(p_on boolean, p_minutes int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('manage_cities') then raise exception 'Dir fehlt das Recht „Städte verwalten“.'; end if;
  if p_minutes not in (5, 10, 15, 20) then raise exception 'Bitte 5, 10, 15 oder 20 Minuten wählen.'; end if;
  update public.arr_settings set duty_auto_off = coalesce(p_on, true), duty_timeout_min = p_minutes where id = 1;
  perform public.arr_log_add(case when coalesce(p_on, true) then 'hat die automatische Dienst-Abmeldung eingestellt:' else 'hat die automatische Dienst-Abmeldung ausgeschaltet' end,
    null, case when coalesce(p_on, true) then p_minutes || ' Minuten' end);
end;
$$;

revoke all on function public.arr_duty_sweep() from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['arr_duty_ping()','arr_duty_start(uuid)','arr_save_duty_settings(boolean,int)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- Jede Minute aufräumen (nur wenn pg_cron installiert ist)
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'arr-duty-sweep';
    perform cron.schedule('arr-duty-sweep', '* * * * *', 'select public.arr_duty_sweep()');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_settings') then
    alter publication supabase_realtime add table public.arr_settings;
  end if;
end $$;
