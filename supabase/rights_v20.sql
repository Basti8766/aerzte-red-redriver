-- ÄRR Portal – Version 20: Menü „Zusammenarbeit“ sortieren (Recht manage_nav). Nach rights_v19.sql ausführen.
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
    'prices_view','prices_edit'
  ]::text[]
$$;

alter table public.arr_settings add column if not exists nav_order text[] not null default '{}';
create or replace function public.arr_save_nav_order(p_order text[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('manage_nav') then raise exception 'Dir fehlt das Recht „Menü sortieren“.'; end if;
  if p_order is null or cardinality(p_order) > 40 or exists (select 1 from unnest(p_order) x where x !~ '^[a-z]{1,30}$') then
    raise exception 'Ungültige Reihenfolge.'; end if;
  update public.arr_settings set nav_order = p_order where id = 1;
  perform public.arr_log_add('hat die Reihenfolge im Menü „Zusammenarbeit“ geändert', null, null);
end;
$$;
revoke all on function public.arr_save_nav_order(text[]) from public, anon;
grant execute on function public.arr_save_nav_order(text[]) to authenticated;
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['manage_nav']) x)
where 'manage_roles' = any(perms) and not 'manage_nav' = any(perms);
