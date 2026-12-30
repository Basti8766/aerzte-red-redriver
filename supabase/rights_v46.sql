-- v46: Dienst-Archiv ab 10 Tagen (vorher 7)
create or replace function public.arr_duty_archive()
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.arr_duty
     set archived_at = now()
   where archived_at is null
     and ended_at is not null
     and started_at < now() - interval '10 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.arr_duty_archive() from public, anon, authenticated;

-- sofort nachziehen: Einträge zwischen 7 und 10 Tagen werden wieder sichtbar im Hauptprotokoll
update public.arr_duty set archived_at = null
 where archived_at is not null and started_at >= now() - interval '10 days';
