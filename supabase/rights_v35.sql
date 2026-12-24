-- ÄRR Portal – Version 35: Pharmazie-Paket. Nach rights_v34.sql ausführen.
-- Feste Verknüpfungen (Preis/Rezept → Lagerartikel), Warenkorb-Verkauf mit Rabatt & Bestandsprüfung,
-- Storno, Bestandsverlauf, Kassenprüfung, einheitliches Datum, Kassenbuch-Archiv.

alter table public.arr_settings add column if not exists cash_archive_days int not null default 14 check (cash_archive_days between 1 and 365);

create or replace function public.arr_save_cash_archive(p int) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  if p is null or p < 1 or p > 365 then raise exception 'Bitte 1 bis 365 Tage angeben.'; end if;
  update public.arr_settings set cash_archive_days = p where id = 1;
end $$;
revoke all on function public.arr_save_cash_archive(int) from public, anon; grant execute on function public.arr_save_cash_archive(int) to authenticated;

-- ── Einheitliches Datum (TT.MM.JJJJ) + Zeitstempel ts für Kassenbuch & Verkäufe
create or replace function public.arr_records_date_norm() returns trigger language plpgsql set search_path = '' as $$
declare d text; m text[]; dd int; mm int; yy int; nd text; od text; base timestamptz;
begin
  if new.kind not in ('pharma_cash', 'pharma_sale') then return new; end if;
  d := trim(coalesce(new.data->>'date', ''));
  od := case when tg_op = 'UPDATE' then trim(coalesce(old.data->>'date', '')) else null end;
  base := coalesce(new.created_at, now());
  if d = '' then
    if tg_op = 'INSERT' then
      new.data := new.data || jsonb_build_object('date', to_char(now() at time zone 'Europe/Berlin', 'DD.MM.YYYY'), 'ts', coalesce(new.data->>'ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF')));
    elsif new.data->>'ts' is null then
      new.data := new.data || jsonb_build_object('ts', to_char(base, 'YYYY-MM-DD"T"HH24:MI:SSOF'));
    end if;
    return new;
  end if;
  m := regexp_match(d, '^(\d{1,2})\.(\d{1,2})\.?(\d{2}|\d{4})?$');
  if m is null then
    if new.data->>'ts' is null then new.data := new.data || jsonb_build_object('ts', to_char(base, 'YYYY-MM-DD"T"HH24:MI:SSOF')); end if;
    return new;
  end if;
  dd := m[1]::int; mm := m[2]::int;
  if dd < 1 or dd > 31 or mm < 1 or mm > 12 then return new; end if;
  if m[3] is not null then yy := m[3]::int; if yy < 100 then yy := yy + 2000; end if;
  else
    yy := extract(year from (case when new.data->>'ts' is not null and d = od then (new.data->>'ts')::timestamptz else base end) at time zone 'Europe/Berlin')::int;
    begin
      if make_date(yy, mm, dd) > (base at time zone 'Europe/Berlin')::date + 2 then yy := yy - 1; end if;
    exception when others then null; end;
  end if;
  begin
    nd := to_char(make_date(yy, mm, dd), 'DD.MM.YYYY');
  exception when others then return new; end;
  new.data := new.data || jsonb_build_object('date', nd);
  if new.data->>'ts' is null or (tg_op = 'UPDATE' and od is distinct from d and od is distinct from nd)
     or to_char(((new.data->>'ts')::timestamptz) at time zone 'Europe/Berlin', 'DD.MM.YYYY') <> nd then
    new.data := new.data || jsonb_build_object('ts', to_char(make_timestamptz(yy, mm, dd, 12, 0, 0, 'Europe/Berlin'), 'YYYY-MM-DD"T"HH24:MI:SSOF'));
  end if;
  return new;
end $$;
revoke all on function public.arr_records_date_norm() from public, anon, authenticated;
drop trigger if exists arr_records_date_norm on public.arr_records;
create trigger arr_records_date_norm before insert or update on public.arr_records for each row execute function public.arr_records_date_norm();

-- ── Bestandsverlauf
create table if not exists public.arr_stock_moves (
  id bigserial primary key,
  stock_id uuid not null,
  at timestamptz not null default now(),
  by uuid,
  delta numeric,
  new_amount text,
  reason text
);
create index if not exists arr_stock_moves_stock on public.arr_stock_moves(stock_id, at desc);
alter table public.arr_stock_moves enable row level security;
revoke all on public.arr_stock_moves from anon, authenticated;

create or replace function public.arr_stock_move_log() returns trigger language plpgsql security definer set search_path = '' as $$
declare a numeric; b numeric; why text := nullif(current_setting('arr.move_reason', true), '');
begin
  if new.kind <> 'pharma_stock' then return null; end if;
  a := public.arr_num(new.data->>'amount');
  if tg_op = 'UPDATE' then
    b := public.arr_num(old.data->>'amount');
    if (new.data->>'amount') is not distinct from (old.data->>'amount') then return null; end if;
  end if;
  insert into public.arr_stock_moves(stock_id, by, delta, new_amount, reason)
    values (new.id, auth.uid(), case when tg_op = 'INSERT' then a else a - coalesce(b, 0) end, new.data->>'amount',
      coalesce(why, case when tg_op = 'INSERT' then 'Artikel angelegt' else 'Von Hand geändert' end));
  delete from public.arr_stock_moves where stock_id = new.id and id not in (select id from public.arr_stock_moves where stock_id = new.id order by id desc limit 300);
  return null;
end $$;
revoke all on function public.arr_stock_move_log() from public, anon, authenticated;
drop trigger if exists arr_stock_move_log on public.arr_records;
create trigger arr_stock_move_log after insert or update on public.arr_records for each row execute function public.arr_stock_move_log();

create or replace function public.arr_stock_moves_of(p_stock uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('pstock_view') then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('at', m.at, 'by', m.by, 'delta', m.delta, 'amount', m.new_amount, 'reason', m.reason) order by m.id desc)
    from (select * from public.arr_stock_moves where stock_id = p_stock order by id desc limit 150) m), '[]'::jsonb);
end $$;
revoke all on function public.arr_stock_moves_of(uuid) from public, anon; grant execute on function public.arr_stock_moves_of(uuid) to authenticated;

-- Lager auffüllen (Einkaufsliste „Eingekauft“)
create or replace function public.arr_stock_add(p_stock uuid, p_qty numeric, p_reason text) returns text language plpgsql security definer set search_path = '' as $$
declare st public.arr_records; n text;
begin
  if not public.arr_can('pstock_edit') then raise exception 'Dir fehlt das Recht „Bestand bearbeiten“.'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 1000000 then raise exception 'Bitte eine gültige Menge angeben.'; end if;
  select * into st from public.arr_records where id = p_stock and kind = 'pharma_stock' for update;
  if st.id is null then raise exception 'Lagerartikel nicht gefunden – bitte neu laden.'; end if;
  perform set_config('arr.move_reason', left(coalesce(nullif(trim(p_reason), ''), 'Eingekauft'), 120), true);
  n := public.arr_fmt_num(coalesce(public.arr_num(st.data->>'amount'), 0) + p_qty);
  update public.arr_records set data = (data - 'buyer') || jsonb_build_object('amount', n), updated_at = now(), updated_by = auth.uid() where id = st.id;
  perform set_config('arr.move_reason', '', true);
  return n;
end $$;
revoke all on function public.arr_stock_add(uuid, numeric, text) from public, anon; grant execute on function public.arr_stock_add(uuid, numeric, text) to authenticated;

-- ── Inventur mit Verlaufs-Grund
create or replace function public.arr_inventory_save(p_items jsonb, p_note text) returns uuid language plpgsql security definer set search_path = '' as $$
declare it jsonb; r public.arr_records; res jsonb := '[]'::jsonb; c text; nd int := 0; v uuid;
begin
  if not public.arr_can('inventory') then raise exception 'Dir fehlt das Recht „Inventur durchführen“.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Bitte mindestens einen Artikel zählen.'; end if;
  perform set_config('arr.move_reason', 'Inventur', true);
  for it in select * from jsonb_array_elements(p_items) loop
    c := trim(coalesce(it->>'counted', ''));
    if c = '' then continue; end if;
    if public.arr_num(c) is null then raise exception 'Ungültige Zahl: %', c; end if;
    select * into r from public.arr_records where id = (it->>'id')::uuid and kind = 'pharma_stock' for update;
    if r.id is null then continue; end if;
    res := res || jsonb_build_object('id', r.id, 'name', r.data->>'name', 'before', r.data->>'amount', 'counted', c, 'target', r.data->>'target',
      'diff', public.arr_num(c) - coalesce(public.arr_num(r.data->>'amount'), 0));
    if public.arr_num(c) is distinct from public.arr_num(r.data->>'amount') then nd := nd + 1; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', c), updated_at = now(), updated_by = auth.uid() where id = r.id;
  end loop;
  perform set_config('arr.move_reason', '', true);
  if jsonb_array_length(res) = 0 then raise exception 'Bitte mindestens einen Artikel zählen.'; end if;
  insert into public.arr_inventories(created_by, note, items) values (auth.uid(), nullif(left(trim(coalesce(p_note, '')), 500), ''), res) returning id into v;
  perform public.arr_log_add('hat eine Inventur durchgeführt:', null, jsonb_array_length(res) || ' Artikel gezählt, ' || nd || ' Abweichungen');
  return v;
end $$;

-- ── Herstellen: feste Verknüpfung Rezept → Lagerartikel + Verlauf
create or replace function public.arr_produce(p_recipe uuid, p_times integer, p_force boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.arr_records; ing jsonb; st public.arr_records; have numeric; need numeric; short text[] := '{}'; used text[] := '{}'; skipped text[] := '{}';
  out_n numeric; prod public.arr_records; link uuid;
begin
  if not public.arr_can('pharma_produce') then raise exception 'Dir fehlt das Recht „Herstellen (Lager buchen)“.'; end if;
  if p_times is null or p_times < 1 or p_times > 10000 then raise exception 'Bitte eine Anzahl von 1 bis 10000 angeben.'; end if;
  select * into r from public.arr_records where id = p_recipe and kind = 'recipe';
  if not found then raise exception 'Rezept nicht gefunden – bitte neu laden.'; end if;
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
  out_n := coalesce((r.data->>'yield')::numeric, 1) * p_times;
  perform set_config('arr.move_reason', 'Herstellung: ' || public.arr_fmt_num(out_n) || '× ' || (r.data->>'name'), true);
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    need := coalesce((ing->>'qty')::numeric, 1) * p_times;
    select * into st from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(ing->>'item') limit 1 for update;
    have := public.arr_num(st.data->>'amount');
    if st.id is null or have is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - need, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
    used := used || (public.arr_fmt_num(need) || '× ' || (ing->>'item'));
  end loop;
  begin link := nullif(r.data->>'stock_id', '')::uuid; exception when others then link := null; end;
  if link is not null then select * into prod from public.arr_records where id = link and kind = 'pharma_stock' for update; end if;
  if prod.id is null then
    select * into prod from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(r.data->>'name') limit 1 for update;
  end if;
  if prod.id is null then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_stock', jsonb_build_object('name', r.data->>'name', 'amount', public.arr_fmt_num(out_n)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_stock'), 0) + 1, auth.uid(), auth.uid()) returning * into prod;
    update public.arr_records set data = data || jsonb_build_object('stock_id', prod.id) where id = r.id;
  else
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(coalesce(public.arr_num(prod.data->>'amount'), 0) + out_n)), updated_at = now(), updated_by = auth.uid() where id = prod.id;
  end if;
  perform set_config('arr.move_reason', '', true);
  perform public.arr_log_add('hat hergestellt:', null, public.arr_fmt_num(out_n) || '× ' || (r.data->>'name'));
  return jsonb_build_object('ok', true, 'made', out_n, 'used', to_jsonb(used), 'skipped', to_jsonb(skipped), 'short', to_jsonb(short), 'into', prod.data->>'name');
end $$;

-- ── Warenkorb-Verkauf
-- p_items: [{price: uuid, qty: int, stock?: uuid|null}]  (stock fehlt → Verknüpfung aus der Preisliste)
create or replace function public.arr_sell_cart(p_items jsonb, p_buyer text, p_partner uuid, p_cash boolean, p_force boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare it jsonb; pr public.arr_records; st public.arr_records; pa public.arr_records; q int; sid uuid; link uuid; lines jsonb := '[]'::jsonb; ln jsonb;
  sub numeric := 0; pct numeric := 0; total numeric; me text; buyer text; short text[] := '{}'; changes jsonb := '[]'::jsonb; need jsonb := '{}'::jsonb;
  cash_id uuid; sale_id uuid; names text; qty_sum int := 0; have numeric; k text;
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Bitte mindestens eine Position angeben.'; end if;
  if jsonb_array_length(p_items) > 30 then raise exception 'Höchstens 30 Positionen auf einmal.'; end if;
  if coalesce(p_cash, false) and not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  buyer := nullif(left(trim(coalesce(p_buyer, '')), 80), '');
  if p_partner is not null then
    select * into pa from public.arr_records where id = p_partner and kind = 'partner';
    if pa.id is null then raise exception 'Partner nicht gefunden – bitte neu laden.'; end if;
    pct := least(greatest(coalesce(public.arr_num(pa.data->>'discount'), 0), 0), 100);
    buyer := coalesce(buyer, pa.data->>'company');
  end if;
  -- Positionen prüfen
  for it in select * from jsonb_array_elements(p_items) loop
    q := floor(coalesce((it->>'qty')::numeric, 0));
    if q < 1 or q > 10000 then raise exception 'Bitte Mengen von 1 bis 10000 angeben.'; end if;
    select * into pr from public.arr_records where id = (it->>'price')::uuid and kind = 'price';
    if pr.id is null then raise exception 'Preis nicht gefunden – bitte neu laden.'; end if;
    begin link := nullif(pr.data->>'stock_id', '')::uuid; exception when others then link := null; end;
    if it ? 'stock' then
      sid := nullif(it->>'stock', '')::uuid;
      if sid is distinct from link and not public.arr_can('pstock_edit') then raise exception 'Dir fehlt das Recht „Bestand bearbeiten“, um einen anderen Lagerartikel zu wählen.'; end if;
    else sid := link; end if;
    st := null;
    if sid is not null then select * into st from public.arr_records where id = sid and kind = 'pharma_stock'; end if;
    lines := lines || jsonb_strip_nulls(jsonb_build_object('price_id', pr.id, 'name', pr.data->>'name', 'qty', q, 'unit', coalesce(public.arr_num(pr.data->>'price'), 0),
      'stock_id', st.id, 'stock_name', st.data->>'name'));
    sub := sub + coalesce(public.arr_num(pr.data->>'price'), 0) * q; qty_sum := qty_sum + q;
    if st.id is not null then need := need || jsonb_build_object(st.id::text, coalesce((need->>st.id::text)::numeric, 0) + q); end if;
  end loop;
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid;
    have := public.arr_num(st.data->>'amount');
    if have is not null and have < (need->>k)::numeric then short := short || (st.data->>'name' || ' (' || public.arr_fmt_num(have) || ' da, ' || (need->>k) || ' nötig)'); end if;
  end loop;
  if cardinality(short) > 0 and not coalesce(p_force, false) then return jsonb_build_object('ok', false, 'short', to_jsonb(short)); end if;
  total := round(sub * (1 - pct / 100), 2);
  select string_agg((l->>'qty') || 'x ' || (l->>'name'), ', ') into names from jsonb_array_elements(lines) l;
  -- Kassenbuch
  if coalesce(p_cash, false) and total > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'staff', me, 'party', buyer, 'accepted', me,
      'item', left(names || ' (Verkauf' || case when pct > 0 then ', ' || public.arr_fmt_num(pct) || ' % Rabatt' else '' end || ')', 1400), 'delivered', true, 'paid', true, 'income', total)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid()) returning id into cash_id;
  end if;
  -- Lager abziehen
  perform set_config('arr.move_reason', left('Verkauf' || coalesce(' an ' || buyer, ''), 120), true);
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := public.arr_num(st.data->>'amount');
    if have is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - (need->>k)::numeric, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
    changes := changes || jsonb_build_object('name', st.data->>'name', 'amount', public.arr_fmt_num(greatest(have - (need->>k)::numeric, 0)), 'taken', least(have, (need->>k)::numeric));
  end loop;
  perform set_config('arr.move_reason', '', true);
  -- tatsächlich abgezogene Mengen je Position merken (für Storno)
  select coalesce(jsonb_agg(case when l ? 'stock_id' then l || jsonb_build_object('taken', l->'qty') else l end), '[]'::jsonb) into lines from jsonb_array_elements(lines) l;
  insert into public.arr_records(kind, data, sort, created_by, updated_by)
  values ('pharma_sale', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'product', left(names, 600), 'qty', qty_sum::text, 'buyer', buyer, 'doctor', me,
    'total', total, 'subtotal', case when pct > 0 then round(sub, 2) end, 'discount', case when pct > 0 then pct end, 'partner', pa.data->>'company', 'items', lines, 'cash_id', cash_id)),
    coalesce((select max(sort) from public.arr_records where kind = 'pharma_sale'), 0) + 1, auth.uid(), auth.uid()) returning id into sale_id;
  perform public.arr_log_add('hat verkauft:', null, left(names || ' · ' || public.arr_fmt_num(total) || ' $', 300));
  return jsonb_build_object('ok', true, 'total', total, 'subtotal', round(sub, 2), 'discount', pct, 'sale', sale_id, 'changes', changes, 'short', to_jsonb(short));
end $$;
revoke all on function public.arr_sell_cart(jsonb, text, uuid, boolean, boolean) from public, anon; grant execute on function public.arr_sell_cart(jsonb, text, uuid, boolean, boolean) to authenticated;

-- ── Storno
create or replace function public.arr_sale_cancel(p_sale uuid, p_reason text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.arr_records; l jsonb; st public.arr_records; me text; back int := 0; cash public.arr_records; tot numeric;
begin
  if not public.arr_can('psale_edit') then raise exception 'Dir fehlt das Recht „Verkäufe eintragen & bearbeiten“.'; end if;
  select * into s from public.arr_records where id = p_sale and kind = 'pharma_sale' for update;
  if s.id is null then raise exception 'Verkauf nicht gefunden – bitte neu laden.'; end if;
  if (s.data->>'cancelled')::boolean is true then raise exception 'Dieser Verkauf ist bereits storniert.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  perform set_config('arr.move_reason', left('Storno' || coalesce(': ' || nullif(trim(p_reason), ''), ''), 120), true);
  for l in select * from jsonb_array_elements(coalesce(s.data->'items', '[]')) loop
    if l->>'stock_id' is null or coalesce((l->>'taken')::numeric, 0) <= 0 then continue; end if;
    select * into st from public.arr_records where id = (l->>'stock_id')::uuid and kind = 'pharma_stock' for update;
    if st.id is null then continue; end if;
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(coalesce(public.arr_num(st.data->>'amount'), 0) + (l->>'taken')::numeric)), updated_at = now(), updated_by = auth.uid() where id = st.id;
    back := back + 1;
  end loop;
  perform set_config('arr.move_reason', '', true);
  tot := coalesce(public.arr_num(s.data->>'total'), 0);
  if s.data->>'cash_id' is not null then select * into cash from public.arr_records where id = (s.data->>'cash_id')::uuid and kind = 'pharma_cash'; end if;
  if cash.id is not null and tot > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'staff', me, 'party', s.data->>'buyer', 'accepted', me,
      'item', left('Storno: ' || coalesce(s.data->>'product', 'Verkauf') || coalesce(' – ' || nullif(trim(p_reason), ''), ''), 1400), 'delivered', true, 'paid', true, 'expense', tot, 'storno_of', s.id)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid());
  end if;
  update public.arr_records set data = data || jsonb_strip_nulls(jsonb_build_object('cancelled', true, 'cancelled_by', me, 'cancelled_at', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'cancel_reason', nullif(left(trim(coalesce(p_reason, '')), 200), ''))), updated_at = now(), updated_by = auth.uid() where id = s.id;
  perform public.arr_log_add('hat einen Verkauf storniert:', null, left(coalesce(s.data->>'product', '') || ' · ' || public.arr_fmt_num(tot) || ' $', 300));
  return jsonb_build_object('ok', true, 'stock_back', back, 'cash', cash.id is not null and tot > 0);
end $$;
revoke all on function public.arr_sale_cancel(uuid, text) from public, anon; grant execute on function public.arr_sale_cancel(uuid, text) to authenticated;

-- ── Kassenprüfung
create table if not exists public.arr_cash_checks (
  id uuid primary key default gen_random_uuid(),
  at timestamptz not null default now(),
  by uuid,
  counted numeric not null,
  expected numeric not null,
  diff numeric not null,
  note text
);
alter table public.arr_cash_checks enable row level security;
revoke all on public.arr_cash_checks from anon, authenticated;

create or replace function public.arr_cash_balance() returns numeric language sql stable security definer set search_path = '' as $$
  select round(coalesce(sum(coalesce(public.arr_num(data->>'income'), 0) - coalesce(public.arr_num(data->>'expense'), 0)), 0), 2) from public.arr_records where kind = 'pharma_cash'
$$;
revoke all on function public.arr_cash_balance() from public, anon, authenticated;

create or replace function public.arr_cash_check_add(p_counted numeric, p_note text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare e numeric := public.arr_cash_balance(); d numeric;
begin
  if not public.arr_can('pcash_edit') then raise exception 'Dir fehlt das Recht „Kassenbuch führen“.'; end if;
  if p_counted is null or p_counted < -1000000 or p_counted > 100000000 then raise exception 'Bitte einen gültigen Betrag angeben.'; end if;
  d := round(p_counted - e, 2);
  insert into public.arr_cash_checks(by, counted, expected, diff, note) values (auth.uid(), round(p_counted, 2), e, d, nullif(left(trim(coalesce(p_note, '')), 300), ''));
  perform public.arr_log_add('hat die Kasse geprüft:', null, 'gezählt ' || public.arr_fmt_num(round(p_counted, 2)) || ' $, Differenz ' || public.arr_fmt_num(d) || ' $');
  return jsonb_build_object('expected', e, 'diff', d);
end $$;
revoke all on function public.arr_cash_check_add(numeric, text) from public, anon; grant execute on function public.arr_cash_check_add(numeric, text) to authenticated;

create or replace function public.arr_cash_checks_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('pcash_view') then raise exception 'Keine Berechtigung.'; end if;
  return jsonb_build_object('balance', public.arr_cash_balance(), 'checks', coalesce((select jsonb_agg(jsonb_build_object('at', c.at, 'by', c.by, 'counted', c.counted, 'expected', c.expected, 'diff', c.diff, 'note', c.note) order by c.at desc)
    from (select * from public.arr_cash_checks order by at desc limit 50) c), '[]'::jsonb));
end $$;
revoke all on function public.arr_cash_checks_list() from public, anon; grant execute on function public.arr_cash_checks_list() to authenticated;

select public.arr_undo_attach_all();
