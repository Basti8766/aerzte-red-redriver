-- ÄRR Portal – Version 18: feinere Rechte
-- • Dienst: Ein-/Ausstempeln (duty_clock), „Wer ist im Dienst“ sehen (duty_board), automatische Abmeldung einstellen (duty_settings)
-- • Profil: sich selbst abmelden (absence_self)
-- • Adressbuch: Kooperationen getrennt (partners_view/edit)
-- • Pharmazie: Bestand, Verkäufe, Kassenbuch, Sammelliste je einzeln ansehen/bearbeiten
-- • Ausrüstung: Pferde, Kutschen, Waffen je einzeln ansehen/verwalten
-- • Kündigungen: ansehen und bearbeiten getrennt
-- Bestehende Rollen werden automatisch umgestellt (niemand verliert etwas). Nach rights_v17.sql ausführen.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit','absence_self',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'duty_clock','duty_board','duty_settings','manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_view','quals_edit','contacts_view','contacts_edit','partners_view','partners_edit',
    'applicants_view','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit'
  ]::text[]
$$;

-- Rollen umstellen: alte Sammelrechte → neue Einzelrechte
do $$
declare r record; p text[]; n text[];
begin
  for r in select id, perms from public.arr_roles loop
    p := r.perms; n := p;
    if 'pharma_view' = any(p) then n := n || array['pstock_view','psale_view','pcollect_view']; end if;
    if 'pharma_edit' = any(p) then n := n || array['pstock_edit','psale_edit','pcollect_edit']; end if;
    if 'pharma_cash' = any(p) then n := n || array['pcash_view']; end if;
    if 'pharma_cash' = any(p) and 'pharma_edit' = any(p) then n := n || array['pcash_edit']; end if;
    if 'equip_view' = any(p) then n := n || array['horses_view','carriages_view','weapons_view']; end if;
    if 'equip_edit' = any(p) then n := n || array['horses_edit','carriages_edit','weapons_edit']; end if;
    if 'resign_manage' = any(p) then n := n || array['resign_view','resign_edit']; end if;
    if 'contacts_view' = any(p) then n := n || array['partners_view']; end if;
    if 'contacts_edit' = any(p) then n := n || array['partners_edit']; end if;
    if 'manage_cities' = any(p) then n := n || array['duty_settings']; end if;
    if 'profile_edit' = any(p) then n := n || array['duty_clock','duty_board','absence_self']; end if;
    n := array(select distinct x from unnest(n) x where x = any(public.arr_all_perms()));
    update public.arr_roles set perms = n where id = r.id;
  end loop;
end $$;

-- Datensätze: Rechte je Art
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
    when 'price' then public.arr_can(case when p_write then 'prices_edit' else 'prices_view' end)
    else false end
$$;

-- Einstempeln nur mit Recht (Ausstempeln geht immer, damit niemand im Dienst „hängen“ bleibt)
create or replace function public.arr_duty_start(p_city uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.arr_cities; did uuid;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if not public.arr_can('duty_clock') then raise exception 'Dir fehlt das Recht „Ein- und ausstempeln“.'; end if;
  select * into c from public.arr_cities where id = p_city;
  if not found then raise exception 'Diese Stadt gibt es nicht mehr – bitte neu laden.'; end if;
  update public.arr_duty set ended_at = now() where user_id = auth.uid() and ended_at is null;
  insert into public.arr_duty(user_id, city_id, city_name) values (auth.uid(), c.id, c.name) returning id into did;
  insert into public.arr_duty_seen(user_id, seen_at) values (auth.uid(), now())
  on conflict (user_id) do update set seen_at = excluded.seen_at;
  return did;
end;
$$;

-- Wer im Dienst ist, sieht nur, wer „duty_board“ hat (den eigenen Dienst sieht man immer)
drop policy if exists arr_duty_read on public.arr_duty;
create policy arr_duty_read on public.arr_duty for select to authenticated using (
  user_id = (select auth.uid())
  or ((select public.arr_is_active()) and (select public.arr_can('duty_board')) and ended_at is null)
  or (select public.arr_can('duty_log'))
);

create or replace function public.arr_save_duty_settings(p_on boolean, p_minutes int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('duty_settings') then raise exception 'Dir fehlt das Recht „Automatische Abmeldung einstellen“.'; end if;
  if p_minutes not in (5, 10, 15, 20) then raise exception 'Bitte 5, 10, 15 oder 20 Minuten wählen.'; end if;
  update public.arr_settings set duty_auto_off = coalesce(p_on, true), duty_timeout_min = p_minutes where id = 1;
  perform public.arr_log_add(case when coalesce(p_on, true) then 'hat die automatische Dienst-Abmeldung eingestellt:' else 'hat die automatische Dienst-Abmeldung ausgeschaltet' end,
    null, case when coalesce(p_on, true) then p_minutes || ' Minuten' end);
end;
$$;

create or replace function public.arr_set_absence(p_user uuid, p_until date, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user = auth.uid() then
    if not public.arr_can('absence_self') then raise exception 'Dir fehlt das Recht „Sich selbst abmelden“.'; end if;
  else
    if not public.arr_can('absence_others') then raise exception 'Dir fehlt das Recht „Abwesenheiten anderer setzen“.'; end if;
    if not public.arr_outranks(p_user) then raise exception 'Du kannst nur Benutzer unter deinem eigenen Rang bearbeiten.'; end if;
  end if;
  if p_until is not null and p_until > current_date + 365 then raise exception 'Bitte ein Datum innerhalb eines Jahres wählen.'; end if;
  update public.arr_profiles set absent_until = p_until,
    absent_reason = case when p_until is null then null else left(nullif(trim(coalesce(p_reason, '')), ''), 200) end
  where id = p_user;
  if not found then raise exception 'Benutzer wurde nicht gefunden.'; end if;
end;
$$;
