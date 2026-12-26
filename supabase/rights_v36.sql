-- ÄRR Portal – Version 36: Archiv für Verkäufe. Nach rights_v35.sql ausführen.
alter table public.arr_settings add column if not exists sale_archive_days int not null default 7 check (sale_archive_days between 1 and 365);
create or replace function public.arr_save_sale_archive(p int) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  if p is null or p < 1 or p > 365 then raise exception 'Bitte 1 bis 365 Tage angeben.'; end if;
  update public.arr_settings set sale_archive_days = p where id = 1;
end $$;
revoke all on function public.arr_save_sale_archive(int) from public, anon; grant execute on function public.arr_save_sale_archive(int) to authenticated;
