-- ÄRR Portal – Version 42: Kündigen aus der Verwaltung, Live-Aktualisierung für Rollen/Umfragen/IT-Anliegen. Nach rights_v41 ausführen.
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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status','docs_archive','docs_archive_view','members_dismiss'
  ]::text[]
$$;

alter table public.arr_profiles add column if not exists left_at timestamptz;
alter table public.arr_profiles add column if not exists left_reason text check (char_length(left_reason) <= 500);

drop function if exists public.arr_dismiss_member(uuid, text, text, boolean);
create or replace function public.arr_dismiss_member(p_user uuid, p_reason text, p_date text, p_notes text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare tgt public.arr_profiles; owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  rk text; roles text; d text := nullif(left(trim(coalesce(p_date, '')), 20), ''); rsn text := nullif(left(trim(coalesce(p_reason, '')), 500), '');
  nts text := nullif(left(trim(coalesce(p_notes, '')), 2000), ''); rid uuid;
begin
  if not public.arr_can('members_dismiss') then raise exception 'Dir fehlt das Recht „Mitarbeiter kündigen“.'; end if;
  select * into tgt from public.arr_profiles where id = p_user for update;
  if tgt.id is null then raise exception 'Mitglied nicht gefunden.'; end if;
  if p_user = auth.uid() then raise exception 'Du kannst dich nicht selbst kündigen.'; end if;
  if tgt.is_owner then raise exception 'Der Owner kann nicht gekündigt werden.'; end if;
  if tgt.status = 'blocked' then raise exception 'Dieses Mitglied ist bereits im Archiv.'; end if;
  if not owner and not public.arr_outranks(p_user) then raise exception 'Gleicher oder höherer Rang – nicht änderbar.'; end if;
  select name into rk from public.arr_ranks where id = tgt.rank_id;
  select string_agg(r.name, ', ') into roles from public.arr_member_roles m join public.arr_roles r on r.id = m.role_id where m.user_id = p_user;
  delete from public.arr_member_roles where user_id = p_user;
  update public.arr_profiles set status = 'blocked', rank_id = null, left_at = now(), left_reason = rsn, updated_at = now() where id = p_user;
  update public.arr_duty set ended_at = now() where user_id = p_user and ended_at is null;
  insert into public.arr_records(kind, data, sort, created_by, updated_by)
  values ('resignation', jsonb_strip_nulls(jsonb_build_object('date', coalesce(d, to_char(now() at time zone 'Europe/Berlin', 'DD.MM.YYYY')), 'name', tgt.display_name, 'rank', rk, 'reason', rsn, 'notes', nts, 'roles', roles, 'user_id', tgt.id, 'by', (select display_name from public.arr_profiles where id = auth.uid()))),
    coalesce((select max(sort) from public.arr_records where kind = 'resignation'), 0) + 1, auth.uid(), auth.uid()) returning id into rid;
  perform public.arr_log_add('hat gekündigt:', p_user, concat_ws(' · ', rk, case when roles is not null then 'Rollen entzogen: ' || roles end, rsn));
  return jsonb_build_object('rank', rk, 'roles', roles, 'record', rid);
end $$;
revoke all on function public.arr_dismiss_member(uuid, text, text, text) from public, anon; grant execute on function public.arr_dismiss_member(uuid, text, text, text) to authenticated;

update public.arr_roles set perms = (select array_agg(distinct x) from unnest(perms || array['members_dismiss']) x) where 'remove_members' = any(perms);


create or replace function public.arr_left_info() returns table(id uuid, left_at timestamptz, left_reason text) language sql stable security definer set search_path = '' as $$
  select p.id, p.left_at, p.left_reason from public.arr_profiles p where p.status = 'blocked' and public.arr_can('users_view');
$$;
revoke all on function public.arr_left_info() from public, anon; grant execute on function public.arr_left_info() to authenticated;

-- Live-Aktualisierung: Umfrage-Stimmen und IT-Anliegen
do $$ declare t text; begin
  foreach t in array array['arr_poll_votes', 'arr_it_tickets'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
