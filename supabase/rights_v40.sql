-- ÄRR Portal – Version 40: Archiv für Dokumente (mit eigenen Rechten). Nach rights_v39.sql ausführen.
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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status','docs_archive','docs_archive_view'
  ]::text[]
$$;

-- Archivierte Dokumente sehen nur Mitglieder mit „Dokumenten-Archiv ansehen“
drop policy if exists arr_records_read on public.arr_records;
create policy arr_records_read on public.arr_records for select to authenticated using (
  public.arr_record_can(kind, false)
  and (kind <> 'document' or coalesce((data->>'archived')::boolean, false) = false or public.arr_can('docs_archive_view'))
);

-- Archiv-Status kann nur über arr_doc_archive geändert werden
create or replace function public.arr_doc_archive_guard() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.kind = 'document' and coalesce(current_setting('arr.doc_archive', true), '') <> '1' then
    if tg_op = 'INSERT' then
      new.data := new.data - 'archived' - 'archived_at' - 'archived_by';
    elsif (old.data->'archived') is distinct from (new.data->'archived') or (old.data->'archived_at') is distinct from (new.data->'archived_at') then
      new.data := (new.data - 'archived' - 'archived_at' - 'archived_by') || jsonb_strip_nulls(jsonb_build_object('archived', old.data->'archived', 'archived_at', old.data->'archived_at', 'archived_by', old.data->'archived_by'));
    end if;
  end if;
  return new;
end $$;
revoke all on function public.arr_doc_archive_guard() from public, anon, authenticated;
drop trigger if exists arr_doc_archive_guard on public.arr_records;
create trigger arr_doc_archive_guard before insert or update on public.arr_records for each row execute function public.arr_doc_archive_guard();

create or replace function public.arr_doc_archive(p_id uuid, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare r public.arr_records; me text;
begin
  if not public.arr_can('docs_archive') then raise exception 'Dir fehlt das Recht „Dokumente archivieren & zurückholen“.'; end if;
  select * into r from public.arr_records where id = p_id and kind = 'document' for update;
  if r.id is null then raise exception 'Dokument nicht gefunden – bitte neu laden.'; end if;
  select display_name into me from public.arr_profiles where id = auth.uid();
  perform set_config('arr.doc_archive', '1', true);
  if coalesce(p_on, false) then
    update public.arr_records set data = data || jsonb_build_object('archived', true, 'archived_at', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF'), 'archived_by', me), updated_at = now(), updated_by = auth.uid() where id = p_id;
  else
    update public.arr_records set data = data - 'archived' - 'archived_at' - 'archived_by', updated_at = now(), updated_by = auth.uid() where id = p_id;
  end if;
  perform set_config('arr.doc_archive', '', true);
  perform public.arr_log_add(case when p_on then 'hat ein Dokument archiviert:' else 'hat ein Dokument aus dem Archiv geholt:' end, null::uuid, r.data->>'title');
end $$;
revoke all on function public.arr_doc_archive(uuid, boolean) from public, anon; grant execute on function public.arr_doc_archive(uuid, boolean) to authenticated;

-- Wer Dokumente bearbeiten darf, bekommt zunächst auch die Archiv-Rechte
update public.arr_roles set perms = (select array_agg(distinct x) from unnest(perms || array['docs_archive', 'docs_archive_view']) x) where 'docs_edit' = any(perms);
