-- v47: Dienst-Archiv – Einträge zurück ins Protokoll holen
-- keep_visible = true: der Eintrag bleibt im Hauptprotokoll, auch wenn er älter als 10 Tage ist.

alter table public.arr_duty add column if not exists keep_visible boolean not null default false;

create or replace function public.arr_duty_archive()
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.arr_duty
     set archived_at = now()
   where archived_at is null
     and not keep_visible
     and ended_at is not null
     and started_at < now() - interval '10 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.arr_duty_archive() from public, anon, authenticated;

create or replace function public.arr_duty_unarchive(p_ids uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('duty_log') then raise exception 'Dir fehlt das Recht „Dienstprotokoll ansehen“.'; end if;
  update public.arr_duty set archived_at = null, keep_visible = true
   where archived_at is not null and id = any(p_ids);
  get diagnostics n = row_count;
  perform public.arr_log_add('hat Dienstzeiten aus dem Archiv zurückgeholt:', null, n || ' Einträge');
  return n;
end;
$$;
revoke all on function public.arr_duty_unarchive(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_duty_unarchive(uuid[]) to authenticated;
