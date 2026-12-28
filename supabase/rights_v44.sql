-- ÄRR Portal – Version 44: Pharmazie-Logik – Zutaten fest verknüpft, Herstellen ohne Lagerartikel nur nach Bestätigung,
-- Bedarf je Lagerartikel zusammengerechnet, Storno bucht nur tatsächlich Abgezogenes zurück, Verkäufe & Kassenbuchungen aus
-- Verkäufen gegen Löschen/Ändern geschützt, Kassenstand zählt nur Bezahltes. Nach rights_v43 ausführen.

-- Zutat → Lagerartikel auflösen (feste Verknüpfung zuerst, sonst Name)
create or replace function public.arr_ing_stock(p_ing jsonb) returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v uuid;
begin
  begin v := nullif(p_ing->>'stock_id', '')::uuid; exception when others then v := null; end;
  if v is not null and exists (select 1 from public.arr_records where id = v and kind = 'pharma_stock') then return v; end if;
  select id into v from public.arr_records where kind = 'pharma_stock' and public.arr_norm(data->>'name') = public.arr_norm(p_ing->>'item') order by sort limit 1;
  return v;
end $$;
revoke all on function public.arr_ing_stock(jsonb) from public, anon, authenticated;

create or replace function public.arr_produce(p_recipe uuid, p_times integer, p_force boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.arr_records; ing jsonb; st public.arr_records; have numeric; sid uuid; need jsonb := '{}'::jsonb; k text;
  short text[] := '{}'; used text[] := '{}'; missing text[] := '{}'; out_n numeric; prod public.arr_records; link uuid; q numeric;
begin
  if not public.arr_can('pharma_produce') then raise exception 'Dir fehlt das Recht „Herstellen (Lager buchen)“.'; end if;
  if p_times is null or p_times < 1 or p_times > 10000 then raise exception 'Bitte eine Anzahl von 1 bis 10000 angeben.'; end if;
  select * into r from public.arr_records where id = p_recipe and kind = 'recipe';
  if not found then raise exception 'Rezept nicht gefunden – bitte neu laden.'; end if;
  -- Bedarf je Lagerartikel zusammenrechnen
  for ing in select * from jsonb_array_elements(coalesce(r.data->'ingredients', '[]')) loop
    q := coalesce(public.arr_num(ing->>'qty'), 1) * p_times;
    if q <= 0 then continue; end if;
    sid := public.arr_ing_stock(ing);
    if sid is null then missing := missing || (ing->>'item'); continue; end if;
    need := need || jsonb_build_object(sid::text, coalesce((need->>sid::text)::numeric, 0) + q);
  end loop;
  -- prüfen (mit Sperre, damit gleichzeitiges Herstellen nicht doppelt durchrutscht)
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := coalesce(public.arr_num(st.data->>'amount'), 0);
    if have < (need->>k)::numeric then short := short || (st.data->>'name' || ' (' || public.arr_fmt_num(have) || ' von ' || public.arr_fmt_num((need->>k)::numeric) || ')'); end if;
  end loop;
  if (cardinality(short) > 0 or cardinality(missing) > 0) and not coalesce(p_force, false) then
    return jsonb_build_object('ok', false, 'short', to_jsonb(short), 'missing', to_jsonb(missing));
  end if;
  out_n := coalesce(public.arr_num(r.data->>'yield'), 1) * p_times;
  perform set_config('arr.move_reason', left('Herstellung: ' || public.arr_fmt_num(out_n) || '× ' || (r.data->>'name'), 120), true);
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := coalesce(public.arr_num(st.data->>'amount'), 0);
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - (need->>k)::numeric, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
    used := used || (public.arr_fmt_num(least(have, (need->>k)::numeric)) || '× ' || (st.data->>'name')
      || case when have < (need->>k)::numeric then ' (' || public.arr_fmt_num((need->>k)::numeric - have) || ' fehlten)' else '' end);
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
  perform public.arr_log_add('hat hergestellt:', null::uuid, left(public.arr_fmt_num(out_n) || '× ' || (r.data->>'name')
    || case when cardinality(missing) > 0 then ' · ohne Lagerartikel: ' || array_to_string(missing, ', ') else '' end
    || case when cardinality(short) > 0 then ' · trotz Engpass: ' || array_to_string(short, ', ') else '' end, 300));
  return jsonb_build_object('ok', true, 'made', out_n, 'used', to_jsonb(used), 'skipped', to_jsonb(missing), 'short', to_jsonb(short), 'into', prod.data->>'name');
end $$;
revoke all on function public.arr_produce(uuid, integer, boolean) from public, anon; grant execute on function public.arr_produce(uuid, integer, boolean) to authenticated;

-- Verkauf: tatsächlich abgezogene Menge je Position merken
create or replace function public.arr_sell_cart(p_items jsonb, p_buyer text, p_partner uuid, p_cash boolean, p_force boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare it jsonb; pr public.arr_records; st public.arr_records; pa public.arr_records; q int; sid uuid; link uuid; lines jsonb := '[]'::jsonb; l jsonb;
  sub numeric := 0; pct numeric := 0; total numeric; me text; buyer text; short text[] := '{}'; changes jsonb := '[]'::jsonb; need jsonb := '{}'::jsonb;
  left_ jsonb := '{}'::jsonb; cash_id uuid; sale_id uuid; names text; qty_sum int := 0; have numeric; k text; t numeric; rest numeric;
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
    select * into st from public.arr_records where id = k::uuid for update;
    have := public.arr_num(st.data->>'amount');
    if have is not null and have < (need->>k)::numeric then short := short || (st.data->>'name' || ' (' || public.arr_fmt_num(have) || ' da, ' || (need->>k) || ' nötig)'); end if;
  end loop;
  if cardinality(short) > 0 and not coalesce(p_force, false) then return jsonb_build_object('ok', false, 'short', to_jsonb(short)); end if;
  total := round(sub * (1 - pct / 100), 2);
  select string_agg((x->>'qty') || 'x ' || (x->>'name'), ', ') into names from jsonb_array_elements(lines) x;
  if coalesce(p_cash, false) and total > 0 then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values ('pharma_cash', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'staff', me, 'party', buyer, 'accepted', me,
      'item', left(names || ' (Verkauf' || case when pct > 0 then ', ' || public.arr_fmt_num(pct) || ' % Rabatt' else '' end || ')', 1400), 'delivered', true, 'paid', true, 'income', total)),
      coalesce((select max(sort) from public.arr_records where kind = 'pharma_cash'), 0) + 1, auth.uid(), auth.uid()) returning id into cash_id;
  end if;
  perform set_config('arr.move_reason', left('Verkauf' || coalesce(' an ' || buyer, ''), 120), true);
  for k in select jsonb_object_keys(need) loop
    select * into st from public.arr_records where id = k::uuid for update;
    have := public.arr_num(st.data->>'amount');
    if have is null then left_ := left_ || jsonb_build_object(k, 0); continue; end if;
    left_ := left_ || jsonb_build_object(k, least(have, (need->>k)::numeric));
    update public.arr_records set data = data || jsonb_build_object('amount', public.arr_fmt_num(greatest(have - (need->>k)::numeric, 0))), updated_at = now(), updated_by = auth.uid() where id = st.id;
  end loop;
  perform set_config('arr.move_reason', '', true);
  -- abgezogene Menge auf die Positionen verteilen (für Storno)
  for l in select * from jsonb_array_elements(lines) loop
    if l ? 'stock_id' then
      rest := coalesce((left_->>(l->>'stock_id'))::numeric, 0);
      t := least((l->>'qty')::numeric, rest);
      left_ := left_ || jsonb_build_object(l->>'stock_id', rest - t);
      l := l || jsonb_build_object('taken', t);
    end if;
    changes := changes || l;
  end loop;
  lines := changes;
  insert into public.arr_records(kind, data, sort, created_by, updated_by)
  values ('pharma_sale', jsonb_strip_nulls(jsonb_build_object('ts', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'product', left(names, 600), 'qty', qty_sum::text, 'buyer', buyer, 'doctor', me,
    'total', total, 'subtotal', case when pct > 0 then round(sub, 2) end, 'discount', case when pct > 0 then pct end, 'partner', pa.data->>'company', 'items', lines, 'cash_id', cash_id)),
    coalesce((select max(sort) from public.arr_records where kind = 'pharma_sale'), 0) + 1, auth.uid(), auth.uid()) returning id into sale_id;
  perform public.arr_log_add('hat verkauft:', null::uuid, left(names || ' · ' || public.arr_fmt_num(total) || ' $', 300));
  return jsonb_build_object('ok', true, 'total', total, 'subtotal', round(sub, 2), 'discount', pct, 'sale', sale_id,
    'changes', (select coalesce(jsonb_agg(jsonb_build_object('name', x->>'stock_name', 'taken', x->'taken')), '[]'::jsonb) from jsonb_array_elements(lines) x where x ? 'stock_id'), 'short', to_jsonb(short));
end $$;
revoke all on function public.arr_sell_cart(jsonb, text, uuid, boolean, boolean) from public, anon; grant execute on function public.arr_sell_cart(jsonb, text, uuid, boolean, boolean) to authenticated;

-- Schutz: Verkäufe aus dem Verkaufsfenster und zugehörige Kassenbuchungen nur über Storno ändern
create or replace function public.arr_pharma_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare o jsonb := old.data; n jsonb; linked boolean;
begin
  if coalesce(current_setting('arr.sale_sync', true), '') = '1' then return case when tg_op = 'DELETE' then old else new end; end if;
  if old.kind = 'pharma_sale' and (o ? 'items' or o ? 'cash_id') then
    if tg_op = 'DELETE' then
      if (o->>'cancelled')::boolean is true then return old; end if;
      raise exception 'Verkäufe aus dem Verkaufsfenster lassen sich nicht löschen – bitte mit ↩ stornieren, dann werden Lager und Kassenbuch korrigiert.';
    end if;
    n := new.data;
    if (n->'items') is distinct from (o->'items') or (n->'total') is distinct from (o->'total') or (n->'qty') is distinct from (o->'qty')
       or (n->'product') is distinct from (o->'product') or (n->'cash_id') is distinct from (o->'cash_id') or (n->'cancelled') is distinct from (o->'cancelled')
       or (n->'subtotal') is distinct from (o->'subtotal') or (n->'discount') is distinct from (o->'discount') then
      raise exception 'Produkt, Menge und Betrag eines Verkaufs lassen sich nicht ändern – bitte stornieren und neu verkaufen. Käufer, Datum und Verkäufer kannst du anpassen.';
    end if;
    return new;
  end if;
  if old.kind = 'pharma_cash' then
    linked := o ? 'storno_of' or exists (select 1 from public.arr_records s where s.kind = 'pharma_sale' and s.data->>'cash_id' = old.id::text);
    if not linked then return case when tg_op = 'DELETE' then old else new end; end if;
    if tg_op = 'DELETE' then raise exception 'Diese Buchung gehört zu einem Verkauf und lässt sich nicht löschen – bitte den Verkauf stornieren.'; end if;
    n := new.data;
    if (n->'income') is distinct from (o->'income') or (n->'expense') is distinct from (o->'expense') or (n->'paid') is distinct from (o->'paid') then
      raise exception 'Betrag und „Bezahlt“ dieser Buchung kommen aus einem Verkauf – bitte den Verkauf stornieren statt die Buchung zu ändern.';
    end if;
    return new;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
drop trigger if exists arr_pharma_guard on public.arr_records;
create trigger arr_pharma_guard before update or delete on public.arr_records for each row when (old.kind in ('pharma_sale', 'pharma_cash')) execute function public.arr_pharma_guard();

-- Storno darf den Verkauf als storniert markieren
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
  perform set_config('arr.sale_sync', '1', true);
  update public.arr_records set data = data || jsonb_strip_nulls(jsonb_build_object('cancelled', true, 'cancelled_by', me, 'cancelled_at', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'cancel_reason', nullif(left(trim(coalesce(p_reason, '')), 200), ''))), updated_at = now(), updated_by = auth.uid() where id = s.id;
  perform set_config('arr.sale_sync', '', true);
  perform public.arr_log_add('hat einen Verkauf storniert:', null::uuid, left(coalesce(s.data->>'product', '') || ' · ' || public.arr_fmt_num(tot) || ' $', 300));
  return jsonb_build_object('ok', true, 'stock_back', back, 'cash', cash.id is not null and tot > 0);
end $$;
revoke all on function public.arr_sale_cancel(uuid, text) from public, anon; grant execute on function public.arr_sale_cancel(uuid, text) to authenticated;

-- Kassenstand: nur bezahlte Buchungen
create or replace function public.arr_cash_balance() returns numeric language sql stable security definer set search_path = '' as $$
  select round(coalesce(sum(coalesce(public.arr_num(data->>'income'), 0) - coalesce(public.arr_num(data->>'expense'), 0)), 0), 2)
  from public.arr_records where kind = 'pharma_cash' and (data->>'paid')::boolean is true
$$;
revoke all on function public.arr_cash_balance() from public, anon, authenticated;

-- Bestehende Zutaten fest mit dem Lager verknüpfen (über den Namen)
update public.arr_records r set data = jsonb_set(r.data, '{ingredients}', (
  select coalesce(jsonb_agg(case when public.arr_ing_stock(i) is not null then i || jsonb_build_object('stock_id', public.arr_ing_stock(i)) else i end order by o), '[]'::jsonb)
  from jsonb_array_elements(r.data->'ingredients') with ordinality x(i, o)))
where r.kind = 'recipe' and jsonb_typeof(r.data->'ingredients') = 'array';
