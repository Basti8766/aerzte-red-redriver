-- ÄRR Portal – Version 37: Fehlerberichte & automatisches Aufräumen. Nach rights_v36.sql ausführen.
create or replace function public.arr_all_perms() returns text[] language sql immutable set search_path = '' as $$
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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view'
  ]::text[]
$$;

create table if not exists public.arr_client_errors (
  id uuid primary key default gen_random_uuid(),
  first_at timestamptz not null default now(),
  last_at timestamptz not null default now(),
  user_id uuid,
  fp text not null,
  msg text not null,
  stack text,
  page text,
  ua text,
  version text,
  count int not null default 1
);
create unique index if not exists arr_client_errors_fp on public.arr_client_errors(user_id, fp);
alter table public.arr_client_errors enable row level security;
revoke all on public.arr_client_errors from anon, authenticated;

create or replace function public.arr_report_error(p_msg text, p_stack text, p_page text, p_ua text, p_version text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); m text := left(coalesce(nullif(trim(p_msg), ''), 'Unbekannter Fehler'), 500); f text;
begin
  if uid is null then return; end if;
  if (select count(*) from public.arr_client_errors where user_id = uid and last_at > now() - interval '1 hour') >= 30 then return; end if;
  f := md5(m || '|' || coalesce(left(p_page, 60), ''));
  insert into public.arr_client_errors(user_id, fp, msg, stack, page, ua, version)
    values (uid, f, m, left(p_stack, 2000), left(p_page, 120), left(p_ua, 300), left(p_version, 40))
  on conflict (user_id, fp) do update set count = public.arr_client_errors.count + 1, last_at = now(), stack = coalesce(excluded.stack, public.arr_client_errors.stack), ua = excluded.ua, version = excluded.version;
end $$;
revoke all on function public.arr_report_error(text, text, text, text, text) from public, anon; grant execute on function public.arr_report_error(text, text, text, text, text) to authenticated;

create or replace function public.arr_errors_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('errors_view') then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'first_at', e.first_at, 'last_at', e.last_at, 'user_id', e.user_id, 'msg', e.msg, 'stack', e.stack, 'page', e.page, 'ua', e.ua, 'version', e.version, 'count', e.count) order by e.last_at desc)
    from (select * from public.arr_client_errors order by last_at desc limit 200) e), '[]'::jsonb);
end $$;
revoke all on function public.arr_errors_list() from public, anon; grant execute on function public.arr_errors_list() to authenticated;

create or replace function public.arr_errors_clear(p_ids uuid[]) returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.arr_can('errors_view') then raise exception 'Keine Berechtigung.'; end if;
  if p_ids is null then delete from public.arr_client_errors; else delete from public.arr_client_errors where id = any(p_ids); end if;
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.arr_errors_clear(uuid[]) from public, anon; grant execute on function public.arr_errors_clear(uuid[]) to authenticated;

-- Automatisches Aufräumen (täglich 04:17)
create or replace function public.arr_cleanup() returns jsonb language plpgsql security definer set search_path = '' as $$
declare a int; b int; c int; d int;
begin
  delete from public.arr_notifications where created_at < now() - interval '60 days'; get diagnostics a = row_count;
  delete from public.arr_log where created_at < now() - interval '180 days'; get diagnostics b = row_count;
  delete from public.arr_client_errors where last_at < now() - interval '30 days'; get diagnostics c = row_count;
  delete from public.arr_undo_log where undone_at is not null and undone_at < now() - interval '30 days'; get diagnostics d = row_count;
  return jsonb_build_object('notifications', a, 'log', b, 'errors', c, 'undo', d);
end $$;
revoke all on function public.arr_cleanup() from public, anon, authenticated;
select cron.unschedule('arr-cleanup') where exists (select 1 from cron.job where jobname = 'arr-cleanup');
select cron.schedule('arr-cleanup', '17 4 * * *', 'select public.arr_cleanup()');

-- Fehlerberichte nicht in die Testkonto-Aufzeichnung aufnehmen
create or replace function public.arr_undo_attach_all() returns int language plpgsql security definer set search_path = '' as $$
declare r record; cnt int := 0;
begin
  for r in
    select c.relname, (select string_agg(quote_literal(a.attname), ',' order by array_position(i.indkey::int2[], a.attnum))
                       from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
                       where i.indrelid = c.oid and i.indisprimary) pk
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname like 'arr\_%'
      and c.relname not in ('arr_undo_log', 'arr_duty_seen', 'arr_push_subs', 'arr_client_errors')
  loop
    if r.pk is null then continue; end if;
    execute format('drop trigger if exists arr_undo_capture on public.%I', r.relname);
    execute format('create trigger arr_undo_capture after insert or update or delete on public.%I for each row execute function public.arr_undo_capture(%s)', r.relname, r.pk);
    cnt := cnt + 1;
  end loop;
  return cnt;
end $$;
revoke all on function public.arr_undo_attach_all() from public, anon, authenticated;
