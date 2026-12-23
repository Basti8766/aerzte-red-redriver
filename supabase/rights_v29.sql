-- ÄRR Portal – Version 29: Blacklist um optionale TG-Nummer erweitert. Nach rights_v28.sql ausführen.
alter table public.arr_blacklist add column if not exists tg text check (tg is null or char_length(tg) <= 20);
drop function if exists public.arr_blacklist_save(uuid, text, text, text, text, date);
-- arr_blacklist_save(p_id, p_name, p_reason, p_level, p_features, p_until, p_tg) – siehe Migration arr_v29_blacklist_tg (gleich wie v28, zusätzlich Spalte tg).
