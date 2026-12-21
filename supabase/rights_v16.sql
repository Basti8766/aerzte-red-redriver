-- ÄRR Portal – Version 16: eigener Reiter „Fachbereiche“ (Recht quals_view zum Ansehen, quals_edit zum Vergeben)
-- Nach rights_v15.sql ausführen. Kann mehrfach ausgeführt werden.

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
    'resign_manage','pharma_view','pharma_edit','pharma_cash','equip_view','equip_edit','quals_view'
  ]::text[]
$$;

-- Wer Fachbereiche vergeben darf, darf sie auch sehen
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['quals_view']) x)
where 'quals_edit' = any(perms) and not 'quals_view' = any(perms);
