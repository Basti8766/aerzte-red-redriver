-- v45: Dienstprotokoll-Archiv
-- Beendete Dienstzeiten, die länger als 7 Tage zurückliegen, werden als archiviert markiert
-- (Zeile bleibt erhalten, Statistik & Wochenrückblick rechnen weiter wie bisher).

alter table public.arr_duty add column if not exists archived_at timestamptz;
create index if not exists arr_duty_archived_idx on public.arr_duty (archived_at) where archived_at is not null;

create or replace function public.arr_duty_archive()
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.arr_duty
     set archived_at = now()
   where archived_at is null
     and ended_at is not null
     and started_at < now() - interval '7 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.arr_duty_archive() from public, anon, authenticated;

-- täglich 03:25 (Cron, wie die übrigen Aufräum-Jobs)
do $$
begin
  if exists (select 1 from cron.job where jobname = 'arr-duty-archive') then perform cron.unschedule('arr-duty-archive'); end if;
  perform cron.schedule('arr-duty-archive', '25 3 * * *', 'select public.arr_duty_archive()');
end $$;

-- einmal sofort ausführen, damit bestehende alte Einträge direkt im Archiv liegen
select public.arr_duty_archive();

-- Dienstprotokoll löschen genau für die angezeigten Einträge (Filter inkl. Archiv).
-- Nur abgeschlossene Einträge; laufende Dienste bleiben.
create or replace function public.arr_duty_clear_ids(p_ids uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('duty_delete_log') then raise exception 'Dir fehlt das Recht „Dienstprotokoll löschen“.'; end if;
  delete from public.arr_duty where ended_at is not null and id = any(p_ids);
  get diagnostics n = row_count;
  perform public.arr_log_add('hat Dienstzeiten aus dem Dienstprotokoll gelöscht:', null, n || ' Einträge');
  return n;
end;
$$;
revoke all on function public.arr_duty_clear_ids(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_duty_clear_ids(uuid[]) to authenticated;
