-- v48: Bewerber eintragen als eigenes Recht (applicants_add), ansehen = applicants_view, bearbeiten = applicants_edit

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
    'applicants_view','applicants_add','applicants_edit','resign_view','resign_edit',
    'pstock_view','pstock_edit','psale_view','psale_edit','pcash_view','pcash_edit','pcollect_view','pcollect_edit',
    'horses_view','horses_edit','carriages_view','carriages_edit','weapons_view','weapons_edit',
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status','docs_archive','docs_archive_view','members_dismiss','series_edit'
  ]::text[]
$$;

-- Rollen, die Bewerbungen bearbeiten dürfen, dürfen sie ab jetzt auch eintragen
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['applicants_add']) x)
 where 'applicants_edit' = any(perms);

create or replace function public.arr_save_record(p_kind text, p_id uuid, p_data jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare rid uuid; d jsonb;
begin
  -- neue Bewerbung: eigenes Recht „eintragen“; ändern/löschen braucht „bearbeiten“
  if p_kind = 'applicant' and p_id is null then
    if not public.arr_can('applicants_add') then raise exception 'Dazu fehlt dir das Recht.'; end if;
  elsif not public.arr_record_can(p_kind, true) then raise exception 'Dazu fehlt dir das Recht.'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'Ungültige Daten.'; end if;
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
