-- ÄRR Portal – Version 21: Pharmazie-Rezepte (precipe_view/edit) und Praxis-Mindestbesetzung je Stadt. Nach rights_v20.sql ausführen.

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
    'prices_view','prices_edit','precipe_view','precipe_edit'
  ]::text[]
$$;

alter table public.arr_records drop constraint if exists arr_records_kind_check;
alter table public.arr_records add constraint arr_records_kind_check check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon','price','recipe'));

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
    when 'recipe' then public.arr_can(case when p_write then 'precipe_edit' else 'precipe_view' end)
    when 'price' then public.arr_can(case when p_write then 'prices_edit' else 'prices_view' end)
    else false end
$$;

-- Wer den Pharmazie-Bestand sehen/bearbeiten darf, bekommt die Rezepte dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['precipe_view']) x) where 'pstock_view' = any(perms) and not 'precipe_view' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['precipe_edit']) x) where 'pstock_edit' = any(perms) and not 'precipe_edit' = any(perms);

-- Mindestbesetzung je Stadt
alter table public.arr_cities add column if not exists min_staff int not null default 0;
alter table public.arr_cities drop constraint if exists arr_cities_min_staff_check;
alter table public.arr_cities add constraint arr_cities_min_staff_check check (min_staff between 0 and 20);
create or replace function public.arr_set_city_min(p_id uuid, p_min int)
returns void language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.arr_can('manage_cities') then raise exception 'Dir fehlt das Recht „Städte verwalten“.'; end if;
  if p_min is null or p_min < 0 or p_min > 20 then raise exception 'Bitte eine Zahl von 0 bis 20 angeben.'; end if;
  update public.arr_cities set min_staff = p_min where id = p_id returning name into n;
  if n is null then raise exception 'Diese Stadt gibt es nicht mehr – bitte neu laden.'; end if;
  perform public.arr_log_add('hat die Mindestbesetzung geändert:', null, n || ' → ' || p_min);
end;
$$;
revoke all on function public.arr_set_city_min(uuid, int) from public, anon;
grant execute on function public.arr_set_city_min(uuid, int) to authenticated;

-- Rezepte aus dem Dienstblatt (nur wenn noch leer)
insert into public.arr_records(kind,data,sort) select * from (values
('recipe','{"name": "Ärztedokument", "yield": 1, "ingredients": [{"qty": 1, "item": "Schreibpapier"}], "cost": 1.0, "note": "Schreibpapier im Gemischtwarenladen kaufen"}'::jsonb,1),
('recipe','{"name": "Druckverband", "yield": 1, "ingredients": [{"qty": 2, "item": "Stoff"}], "cost": 6.0}'::jsonb,2),
('recipe','{"name": "Schlangenantidot", "yield": 1, "ingredients": [{"qty": 1, "item": "Schlangengift"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 1, "item": "Kamille"}, {"qty": 1, "item": "Indianer Seide"}], "cost": 2.45}'::jsonb,3),
('recipe','{"name": "Morphintabletten", "yield": 5, "ingredients": [{"qty": 2, "item": "Schlafmohn"}, {"qty": 1, "item": "Schwefelpulver"}, {"qty": 1, "item": "Nitrit Pulver"}, {"qty": 1, "item": "Speisesalz"}], "cost": 2.0}'::jsonb,4),
('recipe','{"name": "ASS-Tabletten", "yield": 5, "ingredients": [{"qty": 1, "item": "Schwefelpulver"}, {"qty": 1, "item": "Cannabis"}, {"qty": 1, "item": "Kamille"}, {"qty": 1, "item": "Salbei"}, {"qty": 1, "item": "Nitrit Pulver"}], "cost": 2.9}'::jsonb,5),
('recipe','{"name": "Fenchelsalbeitee", "yield": 1, "ingredients": [{"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 1, "item": "Fenchel"}, {"qty": 1, "item": "Salbei"}, {"qty": 1, "item": "Bienenhonig"}], "cost": 3.15}'::jsonb,6),
('recipe','{"name": "Medizin Zigarette", "yield": 1, "ingredients": [{"qty": 1, "item": "Zigaretten"}, {"qty": 1, "item": "Kokablatt"}], "cost": 1.7}'::jsonb,7),
('recipe','{"name": "Immuntonikum", "yield": 1, "ingredients": [{"qty": 5, "item": "Schwefelpulver"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 3, "item": "Heidelbeere"}, {"qty": 1, "item": "Spritzen"}], "cost": 6.05}'::jsonb,8),
('recipe','{"name": "Vitamin-Serum", "yield": 1, "ingredients": [{"qty": 5, "item": "Schwefelpulver"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 3, "item": "Heidelbeere"}, {"qty": 1, "item": "Spritzen"}], "cost": 6.05}'::jsonb,9),
('recipe','{"name": "Aufbautonikum", "yield": 1, "ingredients": [{"qty": 5, "item": "Schwefelpulver"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 3, "item": "Heidelbeere"}, {"qty": 1, "item": "Spritzen"}], "cost": 6.05}'::jsonb,10),
('recipe','{"name": "Tierfutter", "yield": 1, "ingredients": [{"qty": 2, "item": "Mais"}, {"qty": 2, "item": "Wildfleisch"}], "cost": 0.6}'::jsonb,11),
('recipe','{"name": "Tierwasser", "yield": 1, "ingredients": [{"qty": 1, "item": "Sauberes Trinkwasser"}], "cost": 0.85}'::jsonb,12),
('recipe','{"name": "Verbandskit für Hunde", "yield": 1, "ingredients": [{"qty": 2, "item": "Bandagen"}], "cost": 12.0}'::jsonb,13),
('recipe','{"name": "Kamilletee", "yield": 1, "ingredients": [{"qty": 1, "item": "Kamille"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 1, "item": "Bienenhonig"}], "cost": 2.75}'::jsonb,14),
('recipe','{"name": "Minzetee", "yield": 1, "ingredients": [{"qty": 1, "item": "Wilde Minze"}, {"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 1, "item": "Bienenhonig"}], "cost": 2.75}'::jsonb,15),
('recipe','{"name": "Seife", "yield": 1, "ingredients": [{"qty": 1, "item": "Nitrit Pulver"}, {"qty": 1, "item": "Schwefelpulver"}, {"qty": 1, "item": "Salbei"}, {"qty": 1, "item": "Agave"}], "cost": 2.5}'::jsonb,16),
('recipe','{"name": "Heilsalbe", "yield": 1, "ingredients": [{"qty": 2, "item": "Kaktuspulver"}, {"qty": 1, "item": "Agave"}, {"qty": 1, "item": "Salbei"}], "cost": 2.8}'::jsonb,17),
('recipe','{"name": "Bandagen", "yield": 1, "ingredients": [{"qty": 2, "item": "Stoff"}], "cost": 6.0}'::jsonb,18),
('recipe','{"name": "Hustensaft", "yield": 1, "ingredients": [{"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 2, "item": "Kamille"}, {"qty": 1, "item": "Fenchel"}, {"qty": 1, "item": "Salbei"}, {"qty": 2, "item": "Wilde Minze"}], "cost": 3.25}'::jsonb,19),
('recipe','{"name": "Medizin", "yield": 1, "ingredients": [{"qty": 1, "item": "Sauberes Trinkwasser"}, {"qty": 2, "item": "Agave"}, {"qty": 2, "item": "Salbei"}], "cost": 2.45}'::jsonb,20),
('recipe','{"name": "Sauberes Trinkwasser", "yield": 1, "ingredients": [{"qty": 1, "item": "Leere Flasche"}, {"qty": 1, "item": "Wasser"}], "cost": 0.65}'::jsonb,21)
) v(kind,data,sort) where not exists (select 1 from public.arr_records where kind='recipe');
