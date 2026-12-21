-- ÄRR Portal – Version 14: TG-Nummer (Telegramm) im Profil
-- Nach rights_v13.sql ausführen. Kann mehrfach ausgeführt werden.
alter table public.arr_profiles add column if not exists tg text;
alter table public.arr_profiles drop constraint if exists arr_profiles_tg_check;
alter table public.arr_profiles add constraint arr_profiles_tg_check check (tg is null or tg ~ '^[0-9]{1,8}$');
grant update (tg) on public.arr_profiles to authenticated;

-- Eigene TG-Nummer (Recht „Eigenes Profil bearbeiten“) oder die eines rangniedrigeren Benutzers (Recht „Benutzerdaten bearbeiten“)
create or replace function public.arr_set_tg(p_user uuid, p_tg text)
returns void language plpgsql security definer set search_path = '' as $$
declare v text := nullif(regexp_replace(coalesce(p_tg, ''), '\s', '', 'g'), '');
begin
  if v is not null and v !~ '^[0-9]{1,8}$' then raise exception 'Die TG-Nummer darf nur aus 1 bis 8 Ziffern bestehen.'; end if;
  if p_user = auth.uid() then
    if not public.arr_can('profile_edit') then raise exception 'Dir fehlt das Recht „Eigenes Profil bearbeiten“.'; end if;
  else
    if not public.arr_can('users_edit') then raise exception 'Dir fehlt das Recht „Benutzerdaten bearbeiten“.'; end if;
    if not public.arr_outranks(p_user) then raise exception 'Du kannst nur Benutzer unter deinem eigenen Rang bearbeiten.'; end if;
  end if;
  update public.arr_profiles set tg = v where id = p_user;
  if not found then raise exception 'Benutzer wurde nicht gefunden.'; end if;
end;
$$;
revoke all on function public.arr_set_tg(uuid, text) from public, anon, authenticated;
grant execute on function public.arr_set_tg(uuid, text) to authenticated;
