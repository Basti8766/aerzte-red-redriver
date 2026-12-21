-- ÄRR Portal – Version 17: Preisliste (Rechte prices_view / prices_edit)
-- Nach rights_v16.sql ausführen. Kann mehrfach ausgeführt werden.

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
    'resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit','quals_view','prices_view','prices_edit'
  ]::text[]
$$;

alter table public.arr_records drop constraint if exists arr_records_kind_check;
alter table public.arr_records add constraint arr_records_kind_check check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon','price'));

create or replace function public.arr_record_can(p_kind text, p_write boolean)
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when p_kind in ('contact','partner') then public.arr_can(case when p_write then 'contacts_edit' else 'contacts_view' end)
    when p_kind = 'applicant' then public.arr_can(case when p_write then 'applicants_edit' else 'applicants_view' end)
    when p_kind = 'resignation' then public.arr_can('resign_manage')
    when p_kind = 'pharma_cash' then public.arr_can('pharma_cash') and (not p_write or public.arr_can('pharma_edit'))
    when p_kind in ('pharma_stock','pharma_sale','pharma_collect') then public.arr_can(case when p_write then 'pharma_edit' else 'pharma_view' end)
    when p_kind in ('horse','carriage','weapon') then public.arr_can(case when p_write then 'equip_edit' else 'equip_view' end)
    when p_kind = 'price' then public.arr_can(case when p_write then 'prices_edit' else 'prices_view' end)
    else false end
$$;

-- Administrator & Leitung (alle anderen Rechte) bekommen die neuen Rechte
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['prices_view','prices_edit']) x)
where 'quals_view' = any(perms) and 'pharma_cash' = any(perms) and 'equip_edit' = any(perms) and 'contacts_edit' = any(perms);

-- Preise aus dem Dienstblatt (nur wenn noch leer)
insert into public.arr_records(kind,data,sort) select * from (values
('price','{"section": "Verkauf", "name": "Tabletten ASS", "price": 5}'::jsonb,1),
('price','{"section": "Verkauf", "name": "Medizinischer Honig", "price": 18, "note": "wie Druckverband"}'::jsonb,2),
('price','{"section": "Verkauf", "name": "Antidot", "price": 8}'::jsonb,3),
('price','{"section": "Verkauf", "name": "Medizin", "price": 20}'::jsonb,4),
('price','{"section": "Verkauf", "name": "Tee", "price": 3}'::jsonb,5),
('price','{"section": "Verkauf", "name": "Zigaretten Med. / Hustensaft / Gute Laune Tee", "price": 5}'::jsonb,6),
('price','{"section": "Verkauf", "name": "Seife", "price": 1.75}'::jsonb,7),
('price','{"section": "Verkauf", "name": "Aufbautonikum", "price": 40}'::jsonb,8),
('price','{"section": "Verkauf", "name": "Vitaminspritze", "price": 20}'::jsonb,9),
('price','{"section": "Verkauf", "name": "Immunspritze", "price": 15}'::jsonb,10),
('price','{"section": "Verkauf", "name": "Tierverband", "price": 18, "note": "Nur von Tierärzten"}'::jsonb,11),
('price','{"section": "Verkauf", "name": "Tierfutter & Trinken", "price": 3, "note": "Nur von Tierärzten"}'::jsonb,12),
('price','{"section": "Verkauf", "name": "Schafgarbensalbe", "price": 19, "note": "wie Heilsalbe"}'::jsonb,13),
('price','{"section": "Behandlung", "name": "Spritze & Bandage", "price": 40, "note": "bei Bewusstlosigkeit"}'::jsonb,14),
('price','{"section": "Behandlung", "name": "Behandlung mit Bandage", "price": 30}'::jsonb,15),
('price','{"section": "Einkauf", "name": "Agave", "price": 0.35}'::jsonb,16),
('price','{"section": "Einkauf", "name": "Baumwolle", "price": 0.55}'::jsonb,17),
('price','{"section": "Einkauf", "name": "Bienenhonig", "price": 1.5}'::jsonb,18),
('price','{"section": "Einkauf", "name": "Cannabis", "price": 0.4}'::jsonb,19),
('price','{"section": "Einkauf", "name": "Fenchel", "price": 0.4}'::jsonb,20),
('price','{"section": "Einkauf", "name": "Heidelbeere", "price": 0.35}'::jsonb,21),
('price','{"section": "Einkauf", "name": "Kaktuspulver", "price": 1}'::jsonb,22),
('price','{"section": "Einkauf", "name": "Kamille", "price": 0.4}'::jsonb,23),
('price','{"section": "Einkauf", "name": "Kokablatt", "price": 0.2}'::jsonb,24),
('price','{"section": "Einkauf", "name": "Mais", "price": 0.4}'::jsonb,25),
('price','{"section": "Einkauf", "name": "Nitrite", "price": 0.3}'::jsonb,26),
('price','{"section": "Einkauf", "name": "Salbei", "price": 0.35}'::jsonb,27),
('price','{"section": "Einkauf", "name": "Salz", "price": 0.7}'::jsonb,28),
('price','{"section": "Einkauf", "name": "Schlangengift", "price": 1}'::jsonb,29),
('price','{"section": "Einkauf", "name": "Schwefel", "price": 0.8}'::jsonb,30),
('price','{"section": "Einkauf", "name": "Stoff", "price": 3}'::jsonb,31),
('price','{"section": "Einkauf", "name": "Weintraube", "price": 0.4}'::jsonb,32),
('price','{"section": "Einkauf", "name": "Wilde Minze", "price": 0.4}'::jsonb,33),
('price','{"section": "Einkauf", "name": "Wildfleisch", "price": 0.3}'::jsonb,34),
('price','{"section": "Einkauf", "name": "Zigaretten", "price": 1.25}'::jsonb,35),
('price','{"section": "Einkauf", "name": "Zitrone", "price": 0.4}'::jsonb,36)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='price');
