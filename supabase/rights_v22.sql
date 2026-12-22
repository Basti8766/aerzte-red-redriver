-- ÄRR Portal – Version 22
-- • Standardrolle automatisch beim Aktivieren eines Einladungslinks
-- • Herstellen (Rezept → Lager) und Verkauf mit Preisliste (Lager + Kassenbuch)
-- • Dienststatistik (Recht duty_stats)
-- • Sicherheit/Leistung: interne Hilfsfunktion gesperrt, fehlende Indizes ergänzt
-- Nach rights_v21.sql ausführen.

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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats'
  ]::text[]
$$;

-- 1) Standardrolle beim Aktivieren (eingeladen → aktiv)
create or replace function public.arr_give_default_role()
returns trigger language plpgsql security definer set search_path = '' as $$
declare rid uuid;
begin
  if old.status = 'invited' and new.status = 'active' and not exists (select 1 from public.arr_member_roles where user_id = new.id) then
    select id into rid from public.arr_roles where is_default limit 1;
    if rid is not null then insert into public.arr_member_roles(user_id, role_id) values (new.id, rid) on conflict do nothing; end if;
  end if;
  return new;
end;
$$;
revoke all on function public.arr_give_default_role() from public, anon, authenticated;
drop trigger if exists arr_profiles_default_role on public.arr_profiles;
create trigger arr_profiles_default_role after update of status on public.arr_profiles
for each row execute function public.arr_give_default_role();
-- Mitarbeiter als Standardrolle, falls noch keine festgelegt ist
update public.arr_roles set is_default = true where name = 'Mitarbeiter' and not exists (select 1 from public.arr_roles where is_default);

-- Hilfen für Lager
create or replace function public.arr_norm(p text) returns text language sql immutable set search_path = '' as $$
  select regexp_replace(lower(coalesce(p, '')), '[^a-z0-9äöüß]', '', 'g')
$$;
create or replace function public.arr_num(p text) returns numeric language sql immutable set search_path = '' as $$
  select case when replace(trim(coalesce(p, '')), ',', '.') ~ '^-?[0-9]+(\.[0-9]+)?$' then replace(trim(p), ',', '.')::numeric end
$$;
create or replace function public.arr_fmt_num(n numeric) returns text language sql immutable set search_path = '' as $$
  select case when n = trunc(n) then trunc(n)::text else replace(trim(to_char(n, 'FM999999990.##')), '.', ',') end
$$;

-- 3) Herstellen: Zutaten vom Lager abziehen, Produkt dazubuchen
create or replace function public.arr_produce(p_recipe uuid, p_times int, p_force boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.arr_records; ing jsonb; st public.arr_records; have numeric; need numeric; short text[] := '{}'; used text[] := '{}'; skipped text[] := '{}';
  out_n numeric; prod public.arr_records; me text;
begin
  if not public.arr_can('pharma_produce') then raise exception 'Dir fehlt das Recht „Herstellen (Lager buchen)“.'; end if;
  if p_times is null or p_times < 1 or p_times > 10000 then raise exception 'Bitte eine Anzahl von 1 bis 10000 angeben.'; end if;
  select * into r from public.arr_records where id = p_recipe and kind = 'recipe';
  if not found then raise exception 'Rezept nicht gefunden – bitte neu laden.'; end if;
  -- Prüfen
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    need := coalesce((ing->>'qty')::numeric, 1) * p_times;
    select * into st from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(ing->>'item') limit 1;
    have := public.arr_num(st.data->>'amount');
    if st.id is null or have is null then skipped := skipped || (ing->>'item'); continue; end if;
    if have < need then short := short || (ing->>'item' || ' (' || public.arr_fmt_num(have) || ' von ' || public.arr_fmt_num(need) || ')'); end if;
  end loop;
  if cardinality(short) > 0 and not coalesce(p_force, false) then
    return jsonb_build_object('ok', false, 'short', to_jsonb(short));
  end if;
  -- Buchen
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    need := coalesce((ing->>'qty')::numeric, 1) * p_times;
    select * into st from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(ing->>'item') limit 1 for update;
    have := public.arr_num(st.data->>'amount');
    if st.id is null or have is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - need, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
    used := used || (public.arr_fmt_num(need) || '× ' || (ing->>'item'));
  end loop;
  out_n := coalesce((r.data->>'yield')::numeric, 1) * p_times;
  select * into prod from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(r.data->>'name') limit 1 for update;
  if prod.id is null then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_stock', jsonb_build_object('name', r.data->>'name', 'amount', public.arr_fmt_num(out_n)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_stock'), 0) + 1, auth.uid(), auth.uid());
  else
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(coalesce(public.arr_num(prod.data->>'amount'), 0) + out_n)), updated_at = now(), updated_by = auth.uid() where id = prod.id;
  end if;
  perform public.arr_log_add('hat hergestellt:', null, public.arr_fmt_num(out_n) || '× ' || (r.data->>'name'));
  return jsonb_build_object('ok', true, 'made', out_n, 'used', to_jsonb(used), 'skipped', to_jsonb(skipped), 'short', to_jsonb(short));
end;
$$;

-- 4) Verkauf mit Preisliste: Verkauf eintragen, Lager abziehen, Kassenbuch buchen
create or replace function public.arr_sell(p_price uuid, p_qty int, p_buyer text, p_stock uuid, p_cash boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare pr public.arr_records; st public.arr_records; total numeric; have numeric; me text; d text := to_char(now() at time zone 'Europe/Berlin', 'DD.MM.'); new_amount text;
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  if p_qty is null or p_qty < 1 or p_qty > 10000 then raise exception 'Bitte eine Menge von 1 bis 10000 angeben.'; end if;
  select * into pr from public.arr_records where id = p_price and kind = 'price';
  if not found then raise exception 'Preis nicht gefunden – bitte neu laden.'; end if;
  if coalesce(p_cash, false) and not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  if p_stock is not null and not public.arr_can('pstock_edit') then raise exception 'Dir fehlt das Recht „Bestand bearbeiten“.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  total := round(coalesce((pr.data->>'price')::numeric, 0) * p_qty, 2);
  insert into public.arr_records(kind, data, sort, created_by, updated_by)
  values ('pharma_sale', jsonb_strip_nulls(jsonb_build_object('date', d, 'product', pr.data->>'name', 'qty', p_qty::text, 'buyer', nullif(left(trim(coalesce(p_buyer, '')), 80), ''), 'doctor', me, 'total', total)),
    coalesce((select max(sort) from public.arr_records where kind = 'pharma_sale'), 0) + 1, auth.uid(), auth.uid());
  if p_stock is not null then
    select * into st from public.arr_records where id = p_stock and kind = 'pharma_stock' for update;
    have := public.arr_num(st.data->>'amount');
    if st.id is not null and have is not null then
      new_amount := public.arr_fmt_num(greatest(have - p_qty, 0));
      update public.arr_records set data = data || jsonb_build_object('amount', new_amount), updated_at = now(), updated_by = auth.uid() where id = st.id;
    end if;
  end if;
  if coalesce(p_cash, false) and total > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('date', d, 'staff', me, 'party', nullif(left(trim(coalesce(p_buyer, '')), 80), ''), 'accepted', me,
      'item', p_qty || 'x ' || (pr.data->>'name') || ' (Verkauf)', 'delivered', true, 'paid', true, 'income', total)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid());
  end if;
  return jsonb_build_object('total', total, 'stock', st.data->>'name', 'new_amount', new_amount);
end;
$$;

-- 5) Dienststatistik
create or replace function public.arr_duty_stats(p_from timestamptz, p_to timestamptz)
returns table(user_id uuid, seconds bigint, shifts int, last_duty timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id,
    coalesce(sum(extract(epoch from (least(coalesce(d.ended_at, now()), p_to) - greatest(d.started_at, p_from))))
      filter (where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from), 0)::bigint,
    count(d.id) filter (where d.started_at < p_to and coalesce(d.ended_at, now()) > p_from)::int,
    max(coalesce(d.ended_at, now()))
  from public.arr_profiles p left join public.arr_duty d on d.user_id = p.id
  where public.arr_can('duty_stats') and p.status = 'active'
  group by p.id
$$;

do $$ declare f text; begin
  foreach f in array array['arr_produce(uuid,int,boolean)','arr_sell(uuid,int,text,uuid,boolean)','arr_duty_stats(timestamptz,timestamptz)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.arr_norm(text), public.arr_num(text), public.arr_fmt_num(numeric) from public, anon;
grant execute on function public.arr_norm(text), public.arr_num(text), public.arr_fmt_num(numeric) to authenticated;

-- Rechte verteilen
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['pharma_produce']) x) where 'pstock_edit' = any(perms) and 'precipe_view' = any(perms) and not 'pharma_produce' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['duty_stats']) x) where 'duty_log' = any(perms) and not 'duty_stats' = any(perms);

-- 10) Sicherheit & Leistung
revoke execute on function public.arr_absence_check(uuid) from authenticated;
create index if not exists arr_duty_city_idx on public.arr_duty(city_id);
create index if not exists arr_duty_user_time_idx on public.arr_duty(user_id, started_at);
create index if not exists arr_absences_created_by_idx on public.arr_absences(created_by);
create index if not exists arr_access_links_created_by_idx on public.arr_access_links(created_by);
create index if not exists arr_book_entries_updated_by_idx on public.arr_book_entries(updated_by);
create index if not exists arr_medications_updated_by_idx on public.arr_medications(updated_by);
create index if not exists arr_records_created_by_idx on public.arr_records(created_by);
create index if not exists arr_records_updated_by_idx on public.arr_records(updated_by);
