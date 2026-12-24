-- ÄRR Portal – Version 31: Dokumente (Verwaltung → Berichte → Dokumente). Nach rights_v30.sql ausführen.
-- Neue Rechte docs_view / docs_edit (arr_all_perms um diese ergänzt), Datensatz-Art „document“, Changelog-Link als erster Eintrag.
alter table public.arr_records drop constraint if exists arr_records_kind_check;
alter table public.arr_records add constraint arr_records_kind_check check (kind in ('contact','partner','applicant','resignation','pharma_stock','pharma_sale','pharma_cash','pharma_collect','horse','carriage','weapon','price','recipe','notice','document'));
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['docs_view','docs_edit']) x) where 'manage_roles' = any(perms);
insert into public.arr_records(kind, data, sort)
select 'document', '{"title":"RR Ärzte Changelog","url":"https://docs.google.com/document/d/17q3tMlZB6iEh85VGgCwfHPsh9zKeM-2y2eeoZX-5sHE/view","note":"Alle Änderungen an der Webseite mit Datum (Ansicht)"}'::jsonb, 1
where not exists (select 1 from public.arr_records where kind = 'document');
-- arr_record_can: Zweig „when 'document' then arr_can(docs_edit|docs_view)“ ergänzt (siehe Migration arr_v31_documents).
revoke all on function public.arr_posts_must_read_notify() from public, anon, authenticated;
revoke all on function public.arr_posts_must_read_guard() from public, anon, authenticated;
