-- ÄRR Portal – Version 15: Abwesenheiten & Fachbereiche, Adressbuch, Bewerbungen, Kündigungen, Pharmazie, Ausrüstung
-- Nach rights_v14.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast',
    'manage_cities','duty_log','duty_edit','duty_delete_log','password_links',
    'users_delete','meds_view','meds_edit','book_view','book_edit','resp_view','resp_edit',
    'absence_others','quals_edit','contacts_view','contacts_edit','applicants_view','applicants_edit',
    'resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit'
  ]::text[]
$$;

-- ───────── Abwesenheit & Fachbereiche ─────────
alter table public.arr_profiles add column if not exists absent_until date;
alter table public.arr_profiles add column if not exists absent_reason text check (absent_reason is null or char_length(absent_reason) <= 200);
alter table public.arr_profiles add column if not exists qual_vet boolean not null default false;
alter table public.arr_profiles add column if not exists qual_aus boolean not null default false;
alter table public.arr_profiles add column if not exists qual_pha boolean not null default false;
alter table public.arr_profiles add column if not exists oath boolean not null default false;

create or replace function public.arr_set_absence(p_user uuid, p_until date, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user = auth.uid() then
    if not public.arr_can('profile_edit') then raise exception 'Dir fehlt das Recht „Eigenes Profil bearbeiten“.'; end if;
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

create or replace function public.arr_set_quals(p_user uuid, p_vet boolean, p_aus boolean, p_pha boolean, p_oath boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('quals_edit') then raise exception 'Dir fehlt das Recht „Fachbereiche & Eid vergeben“.'; end if;
  if p_user <> auth.uid() and not public.arr_outranks(p_user) then raise exception 'Du kannst nur Benutzer unter deinem eigenen Rang bearbeiten.'; end if;
  update public.arr_profiles set qual_vet = coalesce(p_vet, false), qual_aus = coalesce(p_aus, false), qual_pha = coalesce(p_pha, false), oath = coalesce(p_oath, false)
  where id = p_user;
  if not found then raise exception 'Benutzer wurde nicht gefunden.'; end if;
  perform public.arr_log_add('hat Fachbereiche/Eid geändert für', p_user,
    concat_ws(', ', case when p_vet then 'Vet.' end, case when p_aus then 'Aus.' end, case when p_pha then 'Pha.' end, case when p_oath then 'Eid' end));
end;
$$;

-- ───────── Allgemeine Datensätze (Adressbuch, Bewerbungen, Kündigungen, Pharmazie, Ausrüstung) ─────────
create table if not exists public.arr_records (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon')),
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 8000),
  sort int not null default 0,
  created_at timestamptz not null default now(),
  created_by uuid references public.arr_profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.arr_profiles(id) on delete set null
);
create index if not exists arr_records_kind_idx on public.arr_records(kind, sort);

create or replace function public.arr_record_can(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when p_kind in ('contact','partner') then public.arr_can(case when p_write then 'contacts_edit' else 'contacts_view' end)
    when p_kind = 'applicant' then public.arr_can(case when p_write then 'applicants_edit' else 'applicants_view' end)
    when p_kind = 'resignation' then public.arr_can('resign_manage')
    when p_kind = 'pharma_cash' then public.arr_can('pharma_cash') and (not p_write or public.arr_can('pharma_edit'))
    when p_kind in ('pharma_stock','pharma_sale','pharma_collect') then public.arr_can(case when p_write then 'pharma_edit' else 'pharma_view' end)
    when p_kind in ('horse','carriage','weapon') then public.arr_can(case when p_write then 'equip_edit' else 'equip_view' end)
    else false end
$$;

alter table public.arr_records enable row level security;
revoke all on public.arr_records from anon, authenticated;
grant select on public.arr_records to authenticated;
drop policy if exists arr_records_read on public.arr_records;
create policy arr_records_read on public.arr_records for select to authenticated using (public.arr_record_can(kind, false));

create or replace function public.arr_save_record(p_kind text, p_id uuid, p_data jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare rid uuid; d jsonb;
begin
  if not public.arr_record_can(p_kind, true) then raise exception 'Dazu fehlt dir das Recht.'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'Ungültige Daten.'; end if;
  -- leere Felder entfernen
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into d from jsonb_each(p_data)
  where value <> 'null'::jsonb and value <> '""'::jsonb;
  if pg_column_size(d) >= 8000 then raise exception 'Der Eintrag ist zu lang.'; end if;
  if p_id is null then
    insert into public.arr_records(kind, data, sort, created_by, updated_by)
    values (p_kind, d, coalesce((select max(sort) from public.arr_records where kind = p_kind), 0) + 1, auth.uid(), auth.uid()) returning id into rid;
  else
    update public.arr_records set data = d, updated_at = now(), updated_by = auth.uid() where id = p_id and kind = p_kind returning id into rid;
    if rid is null then raise exception 'Dieser Eintrag existiert nicht mehr – bitte neu laden.'; end if;
  end if;
  return rid;
end;
$$;

create or replace function public.arr_delete_record(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  select kind into k from public.arr_records where id = p_id;
  if k is null then raise exception 'Dieser Eintrag existiert nicht mehr.'; end if;
  if not public.arr_record_can(k, true) then raise exception 'Dazu fehlt dir das Recht.'; end if;
  delete from public.arr_records where id = p_id;
end;
$$;

create or replace function public.arr_reorder_records(p_kind text, p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[];
begin
  if not public.arr_record_can(p_kind, true) then raise exception 'Dazu fehlt dir das Recht.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_records where kind = p_kind;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Liste ist nicht mehr aktuell – bitte neu laden.'; end if;
  for i in 1..cardinality(p_ids) loop update public.arr_records set sort = i where id = p_ids[i]; end loop;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_set_absence(uuid,date,text)','arr_set_quals(uuid,boolean,boolean,boolean,boolean)',
    'arr_save_record(text,uuid,jsonb)','arr_delete_record(uuid)','arr_reorder_records(text,uuid[])','arr_record_can(text,boolean)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_records') then
    alter publication supabase_realtime add table public.arr_records;
  end if;
end $$;

-- Rollen mit allen bisherigen Rechten bekommen die neuen dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['absence_others','quals_edit','contacts_view','contacts_edit','applicants_view','applicants_edit','resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit']) x)
where cardinality(array(select x from unnest(perms) x where x not in ('absence_others','quals_edit','contacts_view','contacts_edit','applicants_view','applicants_edit','resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit'))) >= 47;

-- Aus dem Dienstblatt: Eid von Ducky Woodman
update public.arr_profiles set oath = true where username = 'ducky.woodman';

-- Startdaten aus dem Dienstblatt (nur wenn noch leer)
insert into public.arr_records(kind,data,sort) select * from (values
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "General", "name": "Benjamin Hopkins", "tg": "4890", "prio": true}'::jsonb,1),
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "Lieutenant General", "name": "Skinny Mc Coy", "tg": "4537", "prio": true}'::jsonb,2),
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "Lieutenant General", "name": "Hermann McClane", "tg": "8943", "prio": true}'::jsonb,3),
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "Lieutenant General", "name": "Jongo Mahoan", "tg": "12915", "prio": true}'::jsonb,4),
('contact','{"group": "Army of the United States", "sub": "Leitung Army", "rank": "Major General", "name": "Frank Hunt", "tg": "7432", "prio": true}'::jsonb,5),
('contact','{"group": "Army of the United States", "sub": "Fort Wallace", "rank": "Colonel", "name": "Josie Roberts", "tg": "13038", "prio": true}'::jsonb,6),
('contact','{"group": "Army of the United States", "sub": "Fort Wallace", "rank": "Lieutenant Colonel", "name": "Maverick Smith", "tg": "5313", "prio": true}'::jsonb,7),
('contact','{"group": "Army of the United States", "sub": "Fort Wallace", "rank": "Major", "name": "Jolene Monroe", "tg": "18703", "prio": true}'::jsonb,8),
('contact','{"group": "Army of the United States", "sub": "Fort Wallace", "rank": "1st Lieutenant", "name": "Danny Wolf", "tg": "29699", "prio": true}'::jsonb,9),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Colonel", "name": "Phil Tinamou", "tg": "603", "prio": true}'::jsonb,10),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Lieutenant Colonel", "name": "Johnathan McManus", "tg": "14743", "prio": true}'::jsonb,11),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Lieutenant Colonel", "name": "Shawn Kenway", "tg": "26076", "prio": true}'::jsonb,12),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Major", "name": "Nic West", "tg": "9926", "prio": true}'::jsonb,13),
('contact','{"group": "Army of the United States", "sub": "Fort Mercer", "rank": "Captain", "name": "Erik Clinton", "tg": "8951", "prio": true}'::jsonb,14),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "Colonel", "name": "Walter Bishop", "tg": "2853", "prio": true}'::jsonb,15),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "Lieutenant Colonel", "name": "Michael Steel", "tg": "18298", "prio": true}'::jsonb,16),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "Captain", "name": "Dusty Finster", "tg": "21574", "prio": true}'::jsonb,17),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "Captain", "name": "Bob Brown", "tg": "22044"}'::jsonb,18),
('contact','{"group": "Army of the United States", "sub": "Fort Brennand", "rank": "1st Lieutenant", "name": "Volker Rosenbaum", "tg": "18117"}'::jsonb,19),
('contact','{"group": "Army of the United States", "sub": "Ärzteschutz", "rank": "Corporal", "name": "Jack Blackwood", "tg": "29798", "prio": true}'::jsonb,20),
('contact','{"group": "Army of the United States", "sub": "Ärzteschutz", "rank": "Corporal", "name": "Merlin Salzmann", "tg": "20314", "prio": true}'::jsonb,21),
('contact','{"group": "Marshals & Sheriffs", "sub": "U.S. Marshals", "rank": "Marshal Direktor", "name": "Charles Barrington", "tg": "113"}'::jsonb,22),
('contact','{"group": "Marshals & Sheriffs", "sub": "U.S. Marshals", "rank": "Marshal Stv. Direktor", "name": "Elaine Bancock", "tg": "28762"}'::jsonb,23),
('contact','{"group": "Marshals & Sheriffs", "sub": "U.S. Marshals", "rank": "Federal Marshal", "name": "Willy Turner"}'::jsonb,24),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Valentine", "rank": "Town Sheriff Valentine", "name": "Garry Galway", "tg": "18783", "prio": true}'::jsonb,25),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Valentine", "rank": "Senior Deputy", "name": "Astrid Nyström", "tg": "25861"}'::jsonb,26),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Rhodes", "rank": "Town Sheriff Rhodes", "name": "Emma Kid", "tg": "25407", "prio": true}'::jsonb,27),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Rhodes", "rank": "Deputy Lieutenant", "name": "Johnsen Wood", "tg": "11773"}'::jsonb,28),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Rhodes", "rank": "Deputy Sergeant", "name": "Charles Lancaster", "tg": "22626"}'::jsonb,29),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff St. Denis", "rank": "Town Sheriff St.Denis", "name": "Igor Nedozorova", "tg": "12844", "prio": true}'::jsonb,30),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff St. Denis", "rank": "Deputy Sergeant", "name": "John Redfield", "tg": "471"}'::jsonb,31),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Strawberry", "rank": "Town Sheriff Strawberry", "name": "Bill Bankock", "tg": "21901", "prio": true}'::jsonb,32),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Blackwater", "rank": "Town Sheriff Blackwater", "name": "David Nyström", "tg": "17963", "prio": true}'::jsonb,33),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Blackwater", "rank": "Deputy Sergeant", "name": "Ennis Nelson", "tg": "20129"}'::jsonb,34),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Armadillo", "rank": "Town Sheriff Armadillo", "name": "Collin Kid", "tg": "26274", "prio": true}'::jsonb,35),
('contact','{"group": "Marshals & Sheriffs", "sub": "Sheriff Armadillo", "rank": "Deputy Sergeant", "name": "James Parker", "tg": "24611"}'::jsonb,36),
('contact','{"group": "Justiz", "rank": "Justiz Minister", "name": "Seppel Forcher", "tg": "31141"}'::jsonb,37),
('contact','{"group": "Justiz", "rank": "Richter", "name": "Katelyn Collins", "tg": "26308", "prio": true}'::jsonb,38),
('contact','{"group": "Justiz", "rank": "Richter", "name": "May Ashbringer", "tg": "24444", "prio": true}'::jsonb,39),
('contact','{"group": "Justiz", "rank": "Staatsanwalt", "name": "Sherok Rodrigez", "tg": "19694"}'::jsonb,40),
('contact','{"group": "Justiz", "rank": "Staatsanwalt", "name": "David Carpazo", "tg": "22932"}'::jsonb,41),
('contact','{"group": "Regierung & Sonstiges", "rank": "Regierung – Gouverneur", "name": "Jack Johnson", "tg": "11382"}'::jsonb,42)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='contact');

insert into public.arr_records(kind,data,sort) select * from (values
('partner','{"company": "Holy Gun", "contact": "Thomas von Duckstein", "tg": "22264", "benefits": "Munition 29$, Waffenöl 23$, Waffen sind auch reduziert – nachfragen (nur Bargeld)"}'::jsonb,1)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='partner');

insert into public.arr_records(kind,data,sort) select * from (values
('applicant','{"name": "Barry Smith", "date": "01.11.", "by": "W.W", "tg": "10393", "info": "Kein wunsch, Kein Stationierungs wunsch -- bitte in VT einstellen --- Kontaktiert, Motz, 14/11", "reminded": true}'::jsonb,1),
('applicant','{"name": "Emillia Mason", "date": "07.11.", "by": "M.A", "tg": "35330", "info": "Kein wunsch, Kein Stationierungs wunsch --- Kontaktiert, Motz, 14/11", "reminded": true}'::jsonb,2),
('applicant','{"name": "Scarlett Sinclaire", "date": "16.11.", "by": "K.B.", "tg": "35435", "info": "Keine Wunschstationierung, Führungszeugnis da", "reminded": true}'::jsonb,3),
('applicant','{"name": "Bruce Hunter", "date": "30.11.", "by": "J.M.", "tg": "33311", "info": "Keine Wunschstationierung", "reminded": true}'::jsonb,4),
('applicant','{"name": "Josephine Calloway", "date": "19.11", "by": "P.H.", "tg": "34248", "info": "Klaerung wird noch erfolgt wegen eh. Zugehörigkeit - Kann am morgen 22.11 um 20:00 Uhr eingestellt werden. Kate", "reminded": true}'::jsonb,5),
('applicant','{"name": "Edward Schneider", "date": "09.07", "tg": "33857", "info": "Aus der Abgleichliste (früher eingetragen)"}'::jsonb,6),
('applicant','{"name": "Maverick McCall", "tg": "24524", "info": "Aus der Abgleichliste (früher eingetragen)"}'::jsonb,7)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='applicant');

insert into public.arr_records(kind,data,sort) select * from (values
('pharma_stock','{"name": "Bandagen", "amount": "3171"}'::jsonb,1),
('pharma_stock','{"name": "Spritzen", "amount": "2545"}'::jsonb,2),
('pharma_stock','{"name": "Morphintabletten", "amount": "494"}'::jsonb,3),
('pharma_stock','{"name": "ASS-Tabletten", "amount": "213"}'::jsonb,4),
('pharma_stock','{"name": "Druckverband", "amount": "19"}'::jsonb,5),
('pharma_stock','{"name": "Schlangenantidot", "amount": "395"}'::jsonb,6),
('pharma_stock','{"name": "Aloeveragel", "amount": "71"}'::jsonb,7),
('pharma_stock','{"name": "Medizin", "amount": "320"}'::jsonb,8),
('pharma_stock','{"name": "Mesklaintee", "amount": "95"}'::jsonb,9),
('pharma_stock','{"name": "Heilsalbe", "amount": "0"}'::jsonb,10),
('pharma_stock','{"name": "Hustensaft", "amount": "65"}'::jsonb,11),
('pharma_stock','{"name": "Medizin Zigarette", "amount": "388"}'::jsonb,12),
('pharma_stock','{"name": "Seife", "amount": "58"}'::jsonb,13),
('pharma_stock','{"name": "Ärztedokument", "amount": "35"}'::jsonb,14),
('pharma_stock','{"name": "Minzetee", "amount": "365"}'::jsonb,15),
('pharma_stock','{"name": "Fenchelsalbeitee", "amount": "332"}'::jsonb,16),
('pharma_stock','{"name": "Kamilletee", "amount": "247"}'::jsonb,17),
('pharma_stock','{"name": "Aufbautonikum / beides", "target": "300", "amount": "293"}'::jsonb,18),
('pharma_stock','{"name": "Vitamin-Serum / Ausdauer", "target": "300", "amount": "200"}'::jsonb,19),
('pharma_stock','{"name": "Immuntonikum / Leben", "amount": "315"}'::jsonb,20),
('pharma_stock','{"name": "Verbandskit für Hunde", "target": "300", "amount": "272"}'::jsonb,21),
('pharma_stock','{"name": "Tierwasser", "amount": "273"}'::jsonb,22),
('pharma_stock','{"name": "Tierfutter", "amount": "302"}'::jsonb,23),
('pharma_stock','{"name": "Sauberes Trinkwasser", "amount": "2277"}'::jsonb,24),
('pharma_stock','{"name": "Stoff", "amount": "6101"}'::jsonb,25),
('pharma_stock','{"name": "Schlangengift", "amount": "1172"}'::jsonb,26),
('pharma_stock','{"name": "Wildfleisch", "amount": "597"}'::jsonb,27),
('pharma_stock','{"name": "Zigaretten", "amount": "2136"}'::jsonb,28),
('pharma_stock','{"name": "Bienenhonig", "amount": "4139"}'::jsonb,29),
('pharma_stock','{"name": "Salbei", "amount": "1330"}'::jsonb,30),
('pharma_stock','{"name": "Kamille", "amount": "1266"}'::jsonb,31),
('pharma_stock','{"name": "Agave", "amount": "2052"}'::jsonb,32),
('pharma_stock','{"name": "Kaktuspulver", "amount": "6282"}'::jsonb,33),
('pharma_stock','{"name": "Kokablatt", "amount": "1258"}'::jsonb,34),
('pharma_stock','{"name": "Fenchel", "amount": "1345"}'::jsonb,35),
('pharma_stock','{"name": "Wilde Minze", "amount": "1165"}'::jsonb,36),
('pharma_stock','{"name": "Indianer Seide", "amount": "587"}'::jsonb,37),
('pharma_stock','{"name": "Schlafmohn", "amount": "1238"}'::jsonb,38),
('pharma_stock','{"name": "Heidelbeere", "amount": "2610"}'::jsonb,39),
('pharma_stock','{"name": "Mais", "amount": "1110"}'::jsonb,40),
('pharma_stock','{"name": "Schwefelpulver", "amount": "5525"}'::jsonb,41),
('pharma_stock','{"name": "Nitrit Pulver", "amount": "2023"}'::jsonb,42),
('pharma_stock','{"name": "Cannabis", "amount": "949"}'::jsonb,43),
('pharma_stock','{"name": "Speisesalz", "amount": "1660"}'::jsonb,44),
('pharma_stock','{"name": "Eimer", "amount": "50"}'::jsonb,45)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='pharma_stock');

insert into public.arr_records(kind,data,sort) select * from (values
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Sophia Clark", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,1),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Sophia Clark", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,2),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Alfred Carter", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,3),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Alfred Carter", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,4),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Mia Flower", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,5),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Mia Flower", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,6),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Clay Mason", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,7),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Clay Mason", "date": "10.11", "doctor": "J. Hunter"}'::jsonb,8),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "Jack Walker", "date": "10.11", "doctor": "J. Baker"}'::jsonb,9),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Jack Walker", "date": "10.11", "doctor": "J. Baker"}'::jsonb,10),
('pharma_sale','{"product": "Tierverbände", "qty": "5", "buyer": "Yakari Tsitaga", "date": "11.11", "doctor": "L. Mason"}'::jsonb,11),
('pharma_sale','{"product": "Medizin", "qty": "1", "buyer": "Jack West", "date": "11.11", "doctor": "L. Mason"}'::jsonb,12),
('pharma_sale','{"product": "Tierverbände", "qty": "5", "buyer": "Virgina Hudson", "date": "11.11", "doctor": "L. Black"}'::jsonb,13),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "Igor Nedozorova", "date": "11.11", "doctor": "J. Hunter"}'::jsonb,14),
('pharma_sale','{"product": "Aufbauspritze", "qty": "5", "buyer": "jack walker", "date": "11.11", "doctor": "L. Black"}'::jsonb,15),
('pharma_sale','{"product": "Vitaminspritze", "qty": "5", "buyer": "jack walker", "date": "11.11", "doctor": "L. Black"}'::jsonb,16),
('pharma_sale','{"product": "Antidot", "qty": "5", "buyer": "Charles Blackfield", "date": "11.11", "doctor": "J. Baker"}'::jsonb,17),
('pharma_sale','{"product": "Tierverbände", "qty": "2", "buyer": "Jessica Johnes", "date": "11.11", "doctor": "L. Black"}'::jsonb,18),
('pharma_sale','{"product": "Tierfutter", "qty": "2", "buyer": "Jessica Johnes", "date": "11.11", "doctor": "L. Black"}'::jsonb,19),
('pharma_sale','{"product": "Medizin Zigarette", "qty": "5", "buyer": "Skinny McCoy", "date": "12.11", "doctor": "R. Springs"}'::jsonb,20),
('pharma_sale','{"product": "Tierfutter", "qty": "5", "buyer": "Skinny McCoy", "date": "12.11", "doctor": "R. Springs"}'::jsonb,21),
('pharma_sale','{"product": "Tierverbände", "qty": "5", "buyer": "James Hunter", "date": "12.11", "doctor": "J. Hunter"}'::jsonb,22),
('pharma_sale','{"product": "Medizin Zigarette", "qty": "5", "buyer": "Skinny McCoy", "date": "14.11", "doctor": "R. Claymore"}'::jsonb,23),
('pharma_sale','{"product": "Medizin", "qty": "1", "buyer": "Loreen Black", "date": "14.11", "doctor": "R. Bolt"}'::jsonb,24)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='pharma_sale');
insert into public.arr_records(kind,data,sort) select * from (values
('pharma_cash','{"date": "03.07", "staff": "Eisenhauer", "item": "Verkauf von Vitaminspritzen an das Sheriff Dep.", "income": 2000.0}'::jsonb,1),
('pharma_cash','{"date": "03.07", "staff": "Eisenhauer", "item": "Ankauf Baumwolle Garcia Farm", "expense": 1920.0}'::jsonb,2),
('pharma_cash','{"date": "03.07", "staff": "Eisenhauer", "item": "Übertrag in die Apotheke Valentine", "expense": 5000.0}'::jsonb,3),
('pharma_cash','{"date": "03.07", "staff": "Finch", "item": "Dienstwaffen Lemat 25 Stk.", "expense": 11000.0}'::jsonb,4),
('pharma_cash','{"date": "04.07", "staff": "Eisenhauer", "item": "Ankauf Goldkutsche - 3200 Stauraum", "expense": 2000.0}'::jsonb,5),
('pharma_cash','{"date": "06.07", "staff": "Eisenhauer", "item": "Ankauf Baumwolle Carolines Farm", "expense": 660.0}'::jsonb,6),
('pharma_cash','{"date": "08.07", "staff": "Braun", "item": "Apotheke Verkauf", "income": 2500.0}'::jsonb,7),
('pharma_cash','{"date": "09.07", "staff": "Braun", "item": "Ankauf Stoff Garcia Farm", "expense": 1500.0}'::jsonb,8),
('pharma_cash','{"date": "13.07.", "staff": "Ming", "item": "Kauf 4 Lampen für Ärztehaus", "expense": 300.0}'::jsonb,9),
('pharma_cash','{"date": "14.07", "staff": "Eisenhauer", "item": "Ankauf Schwefel", "expense": 800.0}'::jsonb,10),
('pharma_cash','{"date": "15.07", "staff": "Slim", "item": "Einkauf Essen & Trinken", "expense": 495.0}'::jsonb,11),
('pharma_cash','{"date": "15.07", "staff": "Slim", "item": "Ankauf Baumwolle Garcia Farm", "expense": 360.0}'::jsonb,12),
('pharma_cash','{"date": "16.07", "staff": "Slim", "item": "Ankauf Nitrite Mine Annesburg", "expense": 300.0}'::jsonb,13),
('pharma_cash','{"date": "18.07", "staff": "Eisenhauer", "item": "Ankauf Zigaretten Teddy Tabacco", "expense": 450.0}'::jsonb,14),
('pharma_cash','{"date": "18.07", "staff": "Eisenhauer", "item": "Verkauf Weintrauben", "income": 125.0}'::jsonb,15),
('pharma_cash','{"date": "19.07", "staff": "Braun", "item": "Ärztedokumente 50x", "expense": 120.0}'::jsonb,16),
('pharma_cash','{"date": "19.07.", "staff": "Braun", "item": "Indianer-Seidenpflanze alte bestellung", "expense": 400.0}'::jsonb,17),
('pharma_cash','{"date": "19.07", "staff": "Braun", "item": "Apotheke Verkauf", "income": 3000.0}'::jsonb,18),
('pharma_cash','{"date": "21.07", "staff": "Slim", "item": "Wildfleisch Ankauf Hunting West", "expense": 220.0}'::jsonb,19),
('pharma_cash','{"date": "22.07", "staff": "Eisenhauer", "item": "Ankauf Flaschen", "expense": 325.0}'::jsonb,20),
('pharma_cash','{"date": "23.07", "staff": "Braun", "item": "Apotheke Verkauf", "income": 1800.0}'::jsonb,21),
('pharma_cash','{"date": "24.07", "staff": "Slim", "item": "Ankauf Heidelbeeren + Cannabis", "expense": 400.0}'::jsonb,22),
('pharma_cash','{"date": "26.07", "staff": "Slim", "item": "Ankauf Stoff - Privatverkauf", "expense": 756.0}'::jsonb,23),
('pharma_cash','{"date": "27.07", "staff": "Eisenhauer", "item": "Ankauf Stoff - Privatverkauf", "expense": 750.0}'::jsonb,24),
('pharma_cash','{"date": "27.07", "staff": "Eisenhauer", "item": "Ankauf Minze - Privatankauf", "expense": 2.0}'::jsonb,25),
('pharma_cash','{"date": "27.07", "staff": "Eisenhauer", "item": "Ankauf Baumwolle - O''Neils Farm", "expense": 1100.0}'::jsonb,26),
('pharma_cash','{"date": "14.07", "item": "Zigaretten / Teddy Tabacco", "delivery_date": "14.07", "stored": true}'::jsonb,27),
('pharma_cash','{"date": "14.07", "item": "Schwefel / Annesberg Mining Company", "delivery_date": "14.07", "stored": true}'::jsonb,28),
('pharma_cash','{"date": "15.07", "item": "Tacos / Saloon Armadillo", "delivery_date": "15.07", "stored": true, "expense": 110.0}'::jsonb,29),
('pharma_cash','{"date": "15.07", "item": "Sommersalat / Saloon Armadillo", "delivery_date": "15.07", "stored": true, "expense": 80.0}'::jsonb,30),
('pharma_cash','{"date": "15.07", "item": "Apfelsaft / Rauchels Weinstübchen", "delivery_date": "15.07", "stored": true, "expense": 70.0}'::jsonb,31),
('pharma_cash','{"date": "15.07", "item": "Mehrfruchtsaft / Devil Drinks", "delivery_date": "15.07", "stored": true, "expense": 60.0}'::jsonb,32),
('pharma_cash','{"date": "15.07", "item": "Honigrippchen / Onkelchens Bienenstock", "delivery_date": "15.07", "stored": true, "expense": 100.0}'::jsonb,33),
('pharma_cash','{"date": "15.07", "item": "Honigrippchen / Onkelchens Bienenstock", "delivery_date": "15.07", "stored": true, "expense": 75.0}'::jsonb,34),
('pharma_cash','{"date": "15.07", "item": "Baumwolle / Carolines Farm", "delivery_date": "15.07", "stored": true, "expense": 360.0}'::jsonb,35),
('pharma_cash','{"item": "Salbei / Carolines Farm", "stored": true}'::jsonb,36),
('pharma_cash','{"item": "Mais / Carolines Farm", "stored": true}'::jsonb,37),
('pharma_cash','{"date": "22.07", "item": "Agave / Carolines Farm", "delivery_date": "23.07", "stored": true, "expense": 600.0}'::jsonb,38),
('pharma_cash','{"item": "Cannabis / Carolines Farm", "stored": true}'::jsonb,39),
('pharma_cash','{"date": "24.07", "item": "Heidelbeere / Carolines Farm", "delivery_date": "26.07", "stored": true, "expense": 400.0}'::jsonb,40),
('pharma_cash','{"date": "26.07", "item": "Stoff / Privatverkauf", "stored": true, "expense": 756.0}'::jsonb,41),
('pharma_cash','{"date": "27.07", "item": "Baumwolle / O''Neil", "delivery_date": "27.07", "stored": true, "expense": 1100.0}'::jsonb,42),
('pharma_cash','{"date": "27.07", "item": "Stoff / Privatverkauf", "delivery_date": "27.07", "stored": true, "expense": 750.0}'::jsonb,43),
('pharma_cash','{"date": "08.11", "staff": "James Hunter", "party": "Kashanti White 8139 (Versorgung für ärzte)", "accepted": "James Hunter", "item": "Abverkauif von Bäckerei", "stored": true, "paid": true, "expense": 970.0}'::jsonb,44),
('pharma_cash','{"date": "08.11", "staff": "James Hunter", "party": "Lucky Horse Ranch", "accepted": "James Hunter", "item": "50x Tierwasser, 50x Tierfutter", "delivered": true, "paid": true, "income": 300.0}'::jsonb,45),
('pharma_cash','{"date": "08.11", "staff": "James Hunter", "party": "Lakota Stamm", "accepted": "James Hunter", "item": "100x Meskalintee", "ordered": true, "order_date": "08.11", "delivered": true, "delivery_date": "08.11", "stored": true, "paid": true, "expense": 1500.0}'::jsonb,46),
('pharma_cash','{"date": "09.11", "staff": "James Hunter", "party": "Valentine Gemischtwarenladen", "accepted": "James Hunter", "item": "1x 150kg Rucksack", "paid": true, "expense": 1700.0}'::jsonb,47),
('pharma_cash','{"date": "09.11.", "staff": "Rose Claymore", "party": "Spiritus Salutis", "accepted": "Rose Claymore", "item": "100x Aloevera Gel", "delivered": true, "delivery_date": "9.11", "stored": true, "paid": true, "expense": 1000.0}'::jsonb,48),
('pharma_cash','{"date": "09.11.", "staff": "Rose Claymore", "party": "Garcia Farm", "accepted": "Rose Claymore", "item": "2000x Stoff, 500x Mais, 500x Fenchel", "ordered": true, "order_date": "9.11", "delivered": true, "delivery_date": "10.11", "stored": true, "paid": true}'::jsonb,49),
('pharma_cash','{"date": "09.11", "staff": "James Hunter", "party": "Privatankauf Stoff", "accepted": "James Hunter", "item": "333x Stoff", "stored": true, "paid": true, "expense": 999.0}'::jsonb,50),
('pharma_cash','{"date": "10.11", "staff": "James Hunter", "party": "Garcia Farm", "accepted": "James Hunter", "item": "50x Tierwasser, 50x Tierfutter", "paid": true, "income": 300.0}'::jsonb,51),
('pharma_cash','{"date": "11.11.", "staff": "James Hunter", "party": "Celtic Harvest Tobacco/ 4454", "accepted": "Rose Claymore", "item": "1000x Zigaretten", "ordered": true, "order_date": "11.11", "delivered": true, "delivery_date": "11.11", "stored": true, "paid": true, "expense": 1250.0}'::jsonb,52),
('pharma_cash','{"date": "12.11.", "staff": "James Hunter", "party": "Teddy Tobacco /  10966", "accepted": "James Hunter", "item": "1000x Zigaretten ( Hat erst nach 4 Tagen geantwortet aber schon prodziert, daher Annahme)", "ordered": true, "order_date": "06.11", "delivered": true, "delivery_date": "12.11", "stored": true, "paid": true, "expense": 1500.0}'::jsonb,53),
('pharma_cash','{"date": "12.11", "staff": "James Hunter", "party": "Brieftaubenzucht", "accepted": "James Hunter", "item": "1x Adler", "paid": true, "expense": 1000.0}'::jsonb,54),
('pharma_cash','{"date": "12.11.", "staff": "James Hunter", "party": "Schreibwarenladen", "accepted": "James Hunter", "item": "100x Telegrammpapier", "paid": true, "expense": 80.0}'::jsonb,55),
('pharma_cash','{"date": "12.11", "staff": "Rose Claymore", "party": "Katelyn Slade", "accepted": "Rose Claymore", "item": "2000x Schwefel", "ordered": true, "order_date": "12.11", "delivered": true, "delivery_date": "12.11", "stored": true, "paid": true, "expense": 1200.0}'::jsonb,56),
('pharma_cash','{"date": "12.11", "staff": "James Hunter", "party": "Paradise Drinks", "accepted": "Rose Claymore", "item": "300x Getränke in 5 Varianten", "delivered": true, "stored": true, "paid": true, "expense": 950.0}'::jsonb,57),
('pharma_cash','{"date": "12.11.", "staff": "James Hunter", "party": "Army / Benjamin Hopkins", "accepted": "James Hunter", "item": "200x Medizinische Zigaretten", "delivered": true, "delivery_date": "12.11"}'::jsonb,58),
('pharma_cash','{"date": "13.11", "staff": "Loreen Black", "party": "Igor Nedozorova", "accepted": "Loreen Black", "item": "5x Vitaminserum", "delivery_date": "13.11", "paid": true, "income": 50.0}'::jsonb,59),
('pharma_cash','{"date": "13.11", "staff": "Loreen Black", "party": "Billy Mason", "accepted": "Loreen Black", "item": "5x Verbandskit", "delivery_date": "13.11", "paid": true, "income": 50.0}'::jsonb,60),
('pharma_cash','{"date": "13.11", "staff": "James Hunter", "party": "Süße Versuchung", "accepted": "Rose Claymore", "item": "300xSüssigkeiten in 3  Varianten", "ordered": true, "order_date": "13.11", "stored": true, "paid": true, "expense": 570.0}'::jsonb,61),
('pharma_cash','{"date": "13.11", "staff": "Evelyn Clark", "party": "Auslage Ärztehaus + Auffüllen Auslage", "accepted": "Evelyn Clark", "item": "4500 $, 50x Medizin, 50x Tierverbände/Tierwasser/Tierfutter, 50x Antidot, 50x Seife, 20x Med Zigaretten", "income": 4500.0}'::jsonb,62),
('pharma_cash','{"date": "14.11", "staff": "James Hunter", "party": "Auslage Valentine", "accepted": "James Hunter", "item": "450x Auslagenslot und Steuer", "paid": true, "expense": 4550.0}'::jsonb,63),
('pharma_cash','{"date": "14.11", "staff": "Rose Claymore", "party": "Privatankauf StoffJems King", "accepted": "Rose Claymore", "item": "200x Stoff", "delivery_date": "14.11", "stored": true, "expense": 600.0}'::jsonb,64),
('pharma_cash','{"date": "14.11.", "staff": "James Hunter", "party": "Privatankauf Stoff", "accepted": "James Hunter", "item": "350x Stoff", "delivered": true, "delivery_date": "14.11", "stored": true, "paid": true, "expense": 1050.0}'::jsonb,65),
('pharma_cash','{"date": "15.11.", "staff": "James Hunter", "party": "Privatankauf Stoff", "accepted": "James Hunter", "item": "50x Stoff", "stored": true, "paid": true, "expense": 150.0}'::jsonb,66),
('pharma_cash','{"date": "15.11", "staff": "James Hunter", "party": "Zum goldenen Hammer", "accepted": "Loreen Black", "item": "10x Eimer", "stored": true, "paid": true, "expense": 300.0}'::jsonb,67),
('pharma_cash','{"date": "15.11", "staff": "James Hunter", "party": "Liberty Druckwerk", "accepted": "James Hunter", "item": "Zeitungsartikel", "paid": true, "expense": 400.0}'::jsonb,68),
('pharma_cash','{"date": "15.11", "staff": "James Hunter", "party": "Privatankauf Stoff", "accepted": "James Hunter", "item": "50x Stoff", "stored": true, "paid": true, "expense": 150.0}'::jsonb,69),
('pharma_cash','{"date": "15.11", "staff": "James Hunter", "party": "Lucky Horse Ranch", "accepted": "James Hunter", "item": "50x Tierverband", "stored": true, "paid": true, "income": 500.0}'::jsonb,70),
('pharma_cash','{"date": "16.11", "staff": "Rose Claymore", "party": "Onkelchen", "accepted": "Rose Claymore", "item": "70x Honigrippchen", "stored": true, "paid": true, "expense": 350.0}'::jsonb,71),
('pharma_cash','{"date": "16.11", "staff": "Rose Claymore", "party": "The Blue", "accepted": "Rosie Bolt", "item": "260x Gerichte a 13 Varianten", "paid": true, "expense": 1480.0}'::jsonb,72),
('pharma_cash','{"date": "16.11", "staff": "James Hunter", "party": "Auslage Valentine", "accepted": "James Hunter", "item": "1x Steuer", "paid": true, "expense": 50.0}'::jsonb,73),
('pharma_cash','{"date": "16.11", "staff": "James Hunter", "party": "Sheriffsdepartment", "accepted": "James Hunter", "item": "200x Aloe Vera Gel", "stored": true, "paid": true, "income": 2000.0}'::jsonb,74),
('pharma_cash','{"date": "16.11", "staff": "James Hunter", "party": "Spiritus Salutis", "accepted": "James Hunter", "item": "500x Aloe Vera Gel", "stored": true, "paid": true, "expense": 5000.0}'::jsonb,75),
('pharma_cash','{"date": "16.11.", "staff": "James Hunter", "party": "Valentine Gemischtwarenladen", "accepted": "James Hunter", "item": "Schreibwaren", "paid": true, "expense": 428.22}'::jsonb,76),
('pharma_cash','{"date": "16.11.", "staff": "James Hunter", "party": "June Coldeman", "accepted": "James Hunter", "item": "Entwurf für Zeitungsartikel", "paid": true, "expense": 400.0}'::jsonb,77),
('pharma_cash','{"date": "16.11", "staff": "James Hunter", "party": "Liberty Druckwerk", "accepted": "James Hunter", "item": "Zeitungsartikel", "paid": true, "expense": 800.0}'::jsonb,78),
('pharma_cash','{"date": "18.11", "staff": "Evelyn Clark", "party": "Auslage Ärztehaus", "accepted": "Evelyn Clark", "item": "2300$", "income": 2300.0}'::jsonb,79),
('pharma_cash','{"date": "18.11", "staff": "Evelyn Clark", "party": "Auslage Ärztehaus", "accepted": "Evelyn Clark", "item": "25 Seife, 40 Medizin, 30 Kamillentee, 40 Minztee"}'::jsonb,80),
('pharma_cash','{"date": "19.11", "staff": "Evelyn Clark", "party": "Dienstkutsxhe, Möbel Ärztehaus", "accepted": "Evelyn Clark", "expense": 3000.0}'::jsonb,81),
('pharma_cash','{"date": "20.11", "staff": "Evelyn Clark", "party": "Auslage Ärztehaus", "accepted": "Evelyn Clark", "item": "50 Seife, 50 Tierwasser/Tierverbände/Tierfutter, 20 Med. Zigaretten"}'::jsonb,82)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='pharma_cash');

insert into public.arr_records(kind,data,sort) select * from (values
('pharma_collect','{"item": "Sand", "amount": "Alle Steine können weg", "who": "jeder der mag"}'::jsonb,1),
('pharma_collect','{"item": "Orangen", "amount": "500", "who": "Florence"}'::jsonb,2),
('pharma_collect','{"item": "Orangen", "amount": "500", "who": "Percival"}'::jsonb,3)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='pharma_collect');

insert into public.arr_records(kind,data,sort) select * from (values
('horse','{"name": "Anis", "sex": "Hengst", "stall": "46545", "status": "Im Stall", "info": "i.o. / 11 Jahre"}'::jsonb,1),
('horse','{"name": "Brombeere", "sex": "Stute", "stall": "46546", "status": "Im Stall", "info": "10 Jahre"}'::jsonb,2),
('horse','{"name": "Hagebutte", "sex": "Stute", "stall": "46553", "status": "Im Stall", "info": "6 Jahre i.o"}'::jsonb,3),
('horse','{"name": "Ingwer", "sex": "Hengst", "status": "Im Stall", "info": "15 Jahre i.o"}'::jsonb,4),
('horse','{"name": "Kamille", "sex": "Stute", "stall": "46557", "status": "Im Stall", "info": "11 Jahre i.o"}'::jsonb,5),
('horse','{"name": "Lavendel", "sex": "Stute", "stall": "46558", "status": "Im Stall", "info": "10 Jahre i.o.", "recipient": "Samantha Morgan"}'::jsonb,6),
('horse','{"name": "Malve", "sex": "Hengst", "stall": "111435", "status": "Im Stall", "info": "6 Jahre i.o."}'::jsonb,7),
('horse','{"name": "Narzisse", "sex": "Stute", "stall": "46560", "status": "Im Stall", "info": "10 Jahre i.o."}'::jsonb,8),
('horse','{"name": "Rosmarin", "sex": "Stute", "stall": "46564", "status": "Im Stall"}'::jsonb,9),
('horse','{"name": "Thymian", "sex": "Hengst", "stall": "46566", "status": "Im Stall", "info": "9 Jahre"}'::jsonb,10),
('horse','{"name": "Quitte", "sex": "Stute", "stall": "46563", "status": "Im Stall", "info": "19 Jahre"}'::jsonb,11),
('horse','{"name": "Dienstpferd 2", "sex": "Stute", "stall": "19962", "status": "Im Stall", "info": "i.o. 8"}'::jsonb,12),
('horse','{"name": "Dienstpferd 3", "sex": "Stute", "stall": "20216", "status": "Im Stall", "info": "7 Jahre i.o."}'::jsonb,13),
('horse','{"name": "Dienstpferd 4", "sex": "Stute", "stall": "19964", "status": "Im Stall", "info": "7 Jahre i.o."}'::jsonb,14),
('horse','{"name": "Dienstpferd 5", "sex": "Stute", "stall": "20023", "status": "Im Stall", "info": "7 Jahre i.o."}'::jsonb,15),
('horse','{"name": "Dienstpferd 6", "sex": "Stute", "stall": "20024", "status": "Im Stall", "info": "7 Jahre i.o."}'::jsonb,16),
('horse','{"name": "Medic4", "sex": "Stute", "stall": "30169", "status": "Im Stall", "info": "6 Jahre"}'::jsonb,17),
('horse','{"name": "Medic6", "sex": "Stute", "stall": "30171", "status": "Im Stall", "info": "6 Jahre"}'::jsonb,18),
('horse','{"name": "Medic7", "sex": "Stute", "stall": "30172", "status": "Im Stall", "info": "7 Jahre"}'::jsonb,19),
('horse','{"name": "Medic8", "sex": "Stute", "stall": "30317", "status": "Im Stall", "info": "7 Jahre"}'::jsonb,20),
('horse','{"name": "Medic9", "sex": "Stute", "stall": "31789", "status": "Im Stall", "info": "7 Jahre"}'::jsonb,21),
('horse','{"name": "Medic10", "sex": "Stute", "status": "Im Einsatz", "recipient": "Annie Colter"}'::jsonb,22),
('horse','{"name": "Morphini", "sex": "Hengst", "stall": "93321", "status": "Im Einsatz", "issued_by": "Runa", "info": "i.o.", "recipient": "Annie Colter"}'::jsonb,23),
('horse','{"name": "Diestel", "sex": "Stute", "stall": "93320", "status": "Im Einsatz", "issued_at": "11.09.1899", "issued_by": "Runa", "info": "i.o.", "recipient": "Rosie Bolt"}'::jsonb,24),
('horse','{"name": "Apfel-Zimt", "sex": "Hengst", "stall": "93322", "status": "Im Stall", "info": "10 Jahre i.o."}'::jsonb,25),
('horse','{"name": "Zimt-Zucker", "sex": "Stute", "stall": "93323", "status": "Im Stall", "info": "i.o."}'::jsonb,26),
('horse','{"name": "Rosienchen", "sex": "Stute", "stall": "93324", "status": "Im Einsatz", "issued_at": "11.09.1899", "issued_by": "Runa", "info": "i.o.", "recipient": "Walter Stone"}'::jsonb,27),
('horse','{"name": "Henry", "sex": "Hengst", "stall": "106275", "status": "Im Einsatz", "issued_at": "20.04.1899", "issued_by": "Rosie", "info": "6 Jahre  i.o.", "recipient": "Kate Brown"}'::jsonb,28)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='horse');

insert into public.arr_records(kind,data,sort) select * from (values
('carriage','{"name": "Kutsche Pharmazeut 2", "status": "Bei Rosie", "recipient": "Rosie Bolt"}'::jsonb,1),
('carriage','{"name": "Kutsche Pharmazeut James Hunter", "status": "Bei Rosie"}'::jsonb,2),
('carriage','{"name": "Kutsche Ärztelager", "status": "Bei Rosie"}'::jsonb,3),
('carriage','{"name": "Berufskutsche DOC1 Handel", "status": "Bei Rosie"}'::jsonb,4),
('carriage','{"name": "Kutsche Ärztelager", "status": "Bei Rosie", "issued_at": "30.04.1899", "issued_by": "Evelyn"}'::jsonb,5),
('carriage','{"name": "Berufskutsche DOC1 Handel", "status": "Im Einsatz", "issued_at": "28.04.1899", "issued_by": "Evelyn"}'::jsonb,6),
('carriage','{"name": "Arzt Armadillo", "status": "Im Einsatz", "issued_at": "09.04.1899", "issued_by": "Rosie", "recipient": "Davin Collins"}'::jsonb,7),
('carriage','{"name": "Pharmazie 3", "status": "Im Einsatz", "issued_at": "25.07.1899", "issued_by": "Kate Brown", "recipient": "Kate Brown"}'::jsonb,8),
('carriage','{"name": "Doc 3", "status": "Bei Kate"}'::jsonb,9),
('carriage','{"name": "Praxis-Kutsche Blackwater", "status": "Im Einsatz", "issued_at": "13.04.1899", "issued_by": "Rosie", "recipient": "Walter Stone wo ist die kutsche"}'::jsonb,10),
('carriage','{"name": "Praxis-Kutsche Rhodes", "status": "Im Einsatz", "issued_at": "12.04.1899", "issued_by": "Daniel", "recipient": "Jonathan Starrk"}'::jsonb,11),
('carriage','{"name": "Praxis-Kutsche Armadillo", "status": "Im Einsatz", "issued_at": "11.04.1899", "issued_by": "Rosie", "recipient": "Davin Collins wo ist die Kutsche"}'::jsonb,12),
('carriage','{"name": "Praxis-Kutsche Valentine", "status": "Bei Kate", "issued_at": "27.06.1899", "issued_by": "Kate", "recipient": "Bei Kate"}'::jsonb,13),
('carriage','{"name": "Praxis-Kutsche Annesburg", "status": "Im Einsatz", "issued_at": "28.04.1899", "issued_by": "Daniel", "recipient": "Maria Blackwood"}'::jsonb,14),
('carriage','{"name": "Praxis-Kutsche St. Denis", "status": "Im Einsatz", "issued_at": "15.11.1899", "issued_by": "Kate", "recipient": "Karl Wilson"}'::jsonb,15),
('carriage','{"name": "Praxis-Kutsche Strawberry", "status": "Im Einsatz", "issued_at": "28.04.2026", "issued_by": "Daniel", "recipient": "Katy Hill wo ist die Kutsche"}'::jsonb,16)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='carriage');

insert into public.arr_records(kind,data,sort) select * from (values
('weapon','{"model": "Navy", "serial": "1705058675-2005", "status": "Im Lager"}'::jsonb,1),
('weapon','{"model": "Navy", "status": "Im Einsatz"}'::jsonb,2),
('weapon','{"model": "Navy", "status": "Im Einsatz", "approved_by": "Cassandra", "recipient": "Vanessa Havens"}'::jsonb,3),
('weapon','{"model": "Navy", "serial": "1705058675-6794", "status": "Im Einsatz", "approved_by": "Cassandra", "recipient": "Cassandra Jones"}'::jsonb,4),
('weapon','{"model": "Navy", "status": "Im Einsatz", "approved_by": "Eleanor", "recipient": "Eleanor Hopkins"}'::jsonb,5),
('weapon','{"model": "Navy", "serial": "1705058675-6389", "status": "Im Einsatz", "issued_at": "29.03.1899", "approved_by": "Sally", "recipient": "Shari Sanchez"}'::jsonb,6),
('weapon','{"model": "Navy", "serial": "1705058675-9588", "status": "Im Lager"}'::jsonb,7),
('weapon','{"model": "Navy", "serial": "1705058675-7697", "status": "Im Lager"}'::jsonb,8),
('weapon','{"model": "Navy", "serial": "1705058675-2937", "status": "Im Lager"}'::jsonb,9),
('weapon','{"model": "Navy", "serial": "1705058675-3069", "status": "Im Lager"}'::jsonb,10),
('weapon','{"model": "Navy", "serial": "1705058675-5403", "status": "Im Lager"}'::jsonb,11),
('weapon','{"model": "Navy", "serial": "1705058675-8994", "status": "Im Lager"}'::jsonb,12),
('weapon','{"model": "Navy", "serial": "1705058675-1338", "status": "Im Lager"}'::jsonb,13),
('weapon','{"model": "Navy", "serial": "1705058675-7885", "status": "Im Lager"}'::jsonb,14),
('weapon','{"model": "Navy", "serial": "1705058675-9106", "status": "Im Lager"}'::jsonb,15),
('weapon','{"model": "LeMat", "serial": "1707846533-3864", "status": "Im Lager"}'::jsonb,16),
('weapon','{"model": "LeMat", "serial": "1707846541-7904", "status": "Im Lager"}'::jsonb,17),
('weapon','{"model": "LeMat", "serial": "1707846509-4723", "status": "Im Lager"}'::jsonb,18),
('weapon','{"model": "LeMat", "serial": "1707849776-9774", "status": "Im Lager"}'::jsonb,19),
('weapon','{"model": "LeMat", "serial": "1707849784-7249", "status": "Im Lager"}'::jsonb,20),
('weapon','{"model": "LeMat", "serial": "1707849871-3177", "status": "Im Lager"}'::jsonb,21),
('weapon','{"model": "LeMat", "serial": "1707846463-7908", "status": "Im Lager"}'::jsonb,22),
('weapon','{"model": "LeMat", "serial": "1707846472-3527", "status": "Im Lager"}'::jsonb,23),
('weapon','{"model": "LeMat", "serial": "1707846494-3763", "status": "Im Lager"}'::jsonb,24),
('weapon','{"model": "LeMat", "serial": "1705058675-6553", "status": "Im Lager"}'::jsonb,25),
('weapon','{"model": "Navy", "serial": "1705058675-6185", "status": "Zerstört", "issued_at": "20.03.1899", "approved_by": "Cassandra", "recipient": "Bruno Rembrandt"}'::jsonb,26),
('weapon','{"model": "LeMat", "serial": "1707846487-7052", "status": "Im Einsatz", "issued_at": "20.03.1899", "approved_by": "Cassandra", "recipient": "Judith Rembrandt"}'::jsonb,27),
('weapon','{"model": "LeMat", "serial": "1707846550-2128", "status": "Im Einsatz", "issued_at": "14.04.1899", "approved_by": "Cassandra", "recipient": "Madelin Llyod"}'::jsonb,28),
('weapon','{"status": "Im Lager", "recipient": "Nancy Blackfield"}'::jsonb,29),
('weapon','{"model": "LeMat", "serial": "1707849781-2963", "status": "Im Einsatz", "approved_by": "Cassandra", "recipient": "Django Cotton"}'::jsonb,30),
('weapon','{"status": "Im Lager", "recipient": "Tom Braun"}'::jsonb,31),
('weapon','{"status": "Im Lager", "recipient": "Gregg McGoil"}'::jsonb,32),
('weapon','{"model": "Navy", "serial": "1706043469-8016", "status": "Im Einsatz", "approved_by": "Cassandra", "recipient": "Colt Graver"}'::jsonb,33)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='weapon');
