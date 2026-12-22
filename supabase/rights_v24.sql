-- ÄRR Portal – Version 24: eigene Übersicht je Benutzer (Kachel-Layout). Nach rights_v23.sql ausführen.
alter table public.arr_profiles add column if not exists dashboard jsonb;
alter table public.arr_profiles drop constraint if exists arr_profiles_dashboard_check;
alter table public.arr_profiles add constraint arr_profiles_dashboard_check check (dashboard is null or (jsonb_typeof(dashboard) = 'array' and pg_column_size(dashboard) < 6000));
create or replace function public.arr_save_dashboard(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if p is not null and (jsonb_typeof(p) <> 'array' or jsonb_array_length(p) > 40 or pg_column_size(p) >= 6000) then raise exception 'Ungültiges Layout.'; end if;
  update public.arr_profiles set dashboard = p where id = auth.uid();
end;
$$;
revoke all on function public.arr_save_dashboard(jsonb) from public, anon;
grant execute on function public.arr_save_dashboard(jsonb) to authenticated;
