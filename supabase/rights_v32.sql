-- ÄRR Portal – Version 32: Diagnose-Hilfe (Dringlichkeit, Wortliste). Nach rights_v31.sql ausführen.
alter table public.arr_book_entries add column if not exists urgency text check (urgency is null or urgency in ('high','mid','low'));
alter table public.arr_settings add column if not exists diag_synonyms jsonb not null default '[]'::jsonb check (jsonb_typeof(diag_synonyms) = 'array' and pg_column_size(diag_synonyms) < 20000);
-- arr_save_synonyms(p jsonb) (Recht book_edit) und arr_save_book_entry mit Feld „urgency“: siehe Migration arr_v32_diagnosis.
