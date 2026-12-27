-- ÄRR Portal – Version 38: IT-Anliegen (Vorschläge & Änderungswünsche). Nach rights_v37.sql ausführen.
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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo','errors_view','it_create','it_edit','it_status'
  ]::text[]
$$;

create table if not exists public.arr_it_tickets (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 2 and 140),
  kind text not null default 'idea' check (kind in ('idea', 'change', 'bug')),
  body text check (char_length(body) <= 4000),
  prio text not null default 'normal' check (prio in ('low', 'normal', 'high')),
  in_progress boolean not null default false,
  done boolean not null default false,
  status_note text check (char_length(status_note) <= 500),
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid,
  status_by uuid,
  status_at timestamptz,
  done_at timestamptz
);
create index if not exists arr_it_tickets_created on public.arr_it_tickets(created_at desc);
alter table public.arr_it_tickets enable row level security;
revoke all on public.arr_it_tickets from anon, authenticated;

create or replace function public.arr_it_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not (public.arr_can('it_create') or public.arr_can('it_edit') or public.arr_can('it_status')) then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(to_jsonb(t) order by t.done, t.created_at desc) from public.arr_it_tickets t), '[]'::jsonb);
end $$;
revoke all on function public.arr_it_list() from public, anon; grant execute on function public.arr_it_list() to authenticated;

create or replace function public.arr_it_save(p_id uuid, p jsonb) returns uuid language plpgsql security definer set search_path = '' as $$
declare rid uuid; t text := trim(coalesce(p->>'title', '')); b text := nullif(trim(coalesce(p->>'body', '')), ''); k text := coalesce(nullif(p->>'kind', ''), 'idea'); pr text := coalesce(nullif(p->>'prio', ''), 'normal');
  who text; stat uuid[];
begin
  if char_length(t) < 2 then raise exception 'Bitte einen Titel angeben.'; end if;
  if p_id is null then
    if not public.arr_can('it_create') then raise exception 'Dir fehlt das Recht „IT-Anliegen erstellen“.'; end if;
    insert into public.arr_it_tickets(title, kind, body, prio, created_by, updated_by) values (left(t, 140), k, left(b, 4000), pr, auth.uid(), auth.uid()) returning id into rid;
    select display_name into who from public.arr_profiles where id = auth.uid();
    select array_agg(p2.id) into stat from public.arr_profiles p2 where p2.status = 'active' and p2.id <> auth.uid() and (p2.is_owner or 'it_status' = any(public.arr_perms_of(p2.id)));
    if stat is not null then perform public.arr_notify_users(stat, 'admin', 'Neues IT-Anliegen', coalesce(who, 'Jemand') || ': ' || left(t, 120), 'admin:it'); end if;
    perform public.arr_log_add('hat ein IT-Anliegen eröffnet:', null::uuid, left(t, 140));
  else
    if not public.arr_can('it_edit') then raise exception 'Dir fehlt das Recht „IT-Anliegen bearbeiten“.'; end if;
    update public.arr_it_tickets set title = left(t, 140), kind = k, body = left(b, 4000), prio = pr, updated_at = now(), updated_by = auth.uid() where id = p_id returning id into rid;
    if rid is null then raise exception 'Dieses Anliegen gibt es nicht mehr – bitte neu laden.'; end if;
  end if;
  return rid;
end $$;
revoke all on function public.arr_it_save(uuid, jsonb) from public, anon; grant execute on function public.arr_it_save(uuid, jsonb) to authenticated;

create or replace function public.arr_it_status(p_id uuid, p_in_progress boolean, p_done boolean, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare t public.arr_it_tickets;
begin
  if not public.arr_can('it_status') then raise exception 'Dir fehlt das Recht „IT-Anliegen: Status abhaken“.'; end if;
  select * into t from public.arr_it_tickets where id = p_id for update;
  if t.id is null then raise exception 'Dieses Anliegen gibt es nicht mehr – bitte neu laden.'; end if;
  update public.arr_it_tickets set in_progress = coalesce(p_in_progress, in_progress) and not coalesce(p_done, done), done = coalesce(p_done, done),
    status_note = case when p_note is null then status_note else nullif(left(trim(p_note), 500), '') end,
    status_by = auth.uid(), status_at = now(), done_at = case when coalesce(p_done, done) and not t.done then now() when not coalesce(p_done, done) then null else done_at end
  where id = p_id;
  if coalesce(p_done, false) and not t.done and t.created_by is not null and t.created_by <> auth.uid() then
    perform public.arr_notify_users(array[t.created_by], 'admin', 'IT-Anliegen erledigt ✓', left(t.title, 140), 'admin:it');
  elsif coalesce(p_in_progress, false) and not t.in_progress and not coalesce(p_done, t.done) and t.created_by is not null and t.created_by <> auth.uid() then
    perform public.arr_notify_users(array[t.created_by], 'admin', 'IT-Anliegen in Bearbeitung', left(t.title, 140), 'admin:it');
  end if;
end $$;
revoke all on function public.arr_it_status(uuid, boolean, boolean, text) from public, anon; grant execute on function public.arr_it_status(uuid, boolean, boolean, text) to authenticated;

create or replace function public.arr_it_delete(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  if not public.arr_can('it_edit') then raise exception 'Dir fehlt das Recht „IT-Anliegen bearbeiten“.'; end if;
  delete from public.arr_it_tickets where id = p_id returning title into t;
  if t is not null then perform public.arr_log_add('hat ein IT-Anliegen gelöscht:', null::uuid, t); end if;
end $$;
revoke all on function public.arr_it_delete(uuid) from public, anon; grant execute on function public.arr_it_delete(uuid) to authenticated;

-- Rechte: Leitung & Administrator dürfen erstellen und bearbeiten; Status abhaken zunächst nur der Owner
update public.arr_roles set perms = (select array_agg(distinct x) from unnest(perms || array['it_create', 'it_edit']) x) where name in ('Leitung', 'Administrator');

select public.arr_undo_attach_all();
