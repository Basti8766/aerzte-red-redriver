-- ÄRR Portal – Version 39: Dateien (z. B. PDFs) unter Verwaltung → Dokumente hochladen. Nach rights_v38.sql ausführen.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('arr-docs', 'arr-docs', false, 26214400, array[
  'application/pdf', 'image/png', 'image/jpeg', 'image/webp', 'image/gif', 'text/plain', 'text/csv',
  'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint', 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'application/vnd.oasis.opendocument.text', 'application/vnd.oasis.opendocument.spreadsheet', 'application/zip'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists arr_docs_read on storage.objects;
create policy arr_docs_read on storage.objects for select to authenticated using (bucket_id = 'arr-docs' and (select public.arr_can('docs_view')));
drop policy if exists arr_docs_insert on storage.objects;
create policy arr_docs_insert on storage.objects for insert to authenticated with check (bucket_id = 'arr-docs' and (select public.arr_can('docs_edit')));
drop policy if exists arr_docs_delete on storage.objects;
create policy arr_docs_delete on storage.objects for delete to authenticated using (bucket_id = 'arr-docs' and (select public.arr_can('docs_edit')));
