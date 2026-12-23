-- ÄRR Portal – Version 28: Blacklist mit Vorschlägen und Freigabe. Nach rights_v27.sql ausführen.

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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit'
  ]::text[]
$$;

create table if not exists public.arr_blacklist (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  reason text not null check (char_length(reason) between 3 and 1500),
  level text not null default 'no_treat' check (level in ('no_treat','prepay','caution')),
  features text check (features is null or char_length(features) <= 500),
  valid_until date,
  status text not null default 'active' check (status in ('active','pending','rejected')),
  decision_note text check (decision_note is null or char_length(decision_note) <= 500),
  created_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  decided_by uuid references public.arr_profiles(id) on delete set null,
  decided_at timestamptz,
  updated_at timestamptz not null default now()
);
create index if not exists arr_blacklist_status_idx on public.arr_blacklist(status, created_at desc);
create index if not exists arr_blacklist_created_by_idx on public.arr_blacklist(created_by);
alter table public.arr_blacklist enable row level security;
revoke all on public.arr_blacklist from anon, authenticated;
grant select on public.arr_blacklist to authenticated;
drop policy if exists arr_blacklist_read on public.arr_blacklist;
create policy arr_blacklist_read on public.arr_blacklist for select to authenticated using (
  (status = 'active' and (select public.arr_can('blacklist_view')))
  or (select public.arr_can('blacklist_edit'))
  or created_by = (select auth.uid())
);

create or replace function public.arr_blacklist_save(p_id uuid, p_name text, p_reason text, p_level text, p_features text, p_until date)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v uuid; ed boolean := public.arr_can('blacklist_edit'); eds uuid[]; me text;
begin
  if not ed and not public.arr_can('blacklist_suggest') then raise exception 'Dir fehlt das Recht, Einträge für die Blacklist anzulegen oder vorzuschlagen.'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'Bitte einen Namen angeben.'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Bitte einen Grund angeben.'; end if;
  if p_level not in ('no_treat','prepay','caution') then raise exception 'Ungültige Stufe.'; end if;
  if p_id is not null then
    if not ed then raise exception 'Nur wer das Recht „Blacklist bearbeiten“ hat, kann Einträge ändern.'; end if;
    update public.arr_blacklist set name = trim(p_name), reason = trim(p_reason), level = p_level, features = nullif(trim(coalesce(p_features, '')), ''), valid_until = p_until, updated_at = now() where id = p_id returning id into v;
    if v is null then raise exception 'Eintrag nicht gefunden.'; end if;
    perform public.arr_log_add('hat einen Blacklist-Eintrag geändert:', null, trim(p_name));
    return v;
  end if;
  insert into public.arr_blacklist(name, reason, level, features, valid_until, status, created_by, decided_by, decided_at)
  values (trim(p_name), trim(p_reason), p_level, nullif(trim(coalesce(p_features, '')), ''), p_until, case when ed then 'active' else 'pending' end, auth.uid(), case when ed then auth.uid() end, case when ed then now() end)
  returning id into v;
  if ed then
    perform public.arr_log_add('hat auf die Blacklist gesetzt:', null, trim(p_name));
  else
    perform public.arr_log_add('hat für die Blacklist vorgeschlagen:', null, trim(p_name));
    select display_name into me from public.arr_profiles where id = auth.uid();
    select array_agg(p.id) into eds from public.arr_profiles p where p.status = 'active' and p.id <> auth.uid() and (p.is_owner or 'blacklist_edit' = any(public.arr_perms_of(p.id)));
    if eds is not null then
      perform public.arr_notify_users(eds, 'alert', 'Blacklist-Vorschlag: ' || trim(p_name), coalesce(me, 'Jemand') || ' schlägt vor: ' || left(trim(p_reason), 200), '#blacklist');
    end if;
  end if;
  return v;
end;
$$;

create or replace function public.arr_blacklist_decide(p_id uuid, p_approve boolean, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.arr_blacklist;
begin
  if not public.arr_can('blacklist_edit') then raise exception 'Dir fehlt das Recht „Blacklist bearbeiten“.'; end if;
  select * into r from public.arr_blacklist where id = p_id;
  if r.id is null then raise exception 'Vorschlag nicht gefunden.'; end if;
  if r.status <> 'pending' then raise exception 'Über diesen Vorschlag wurde schon entschieden.'; end if;
  update public.arr_blacklist set status = case when p_approve then 'active' else 'rejected' end, decided_by = auth.uid(), decided_at = now(),
    decision_note = nullif(left(trim(coalesce(p_note, '')), 500), ''), updated_at = now() where id = p_id;
  perform public.arr_log_add(case when p_approve then 'hat einen Blacklist-Vorschlag freigegeben:' else 'hat einen Blacklist-Vorschlag abgelehnt:' end, r.created_by, r.name);
  if r.created_by is not null and r.created_by <> auth.uid() then
    perform public.arr_notify_users(array[r.created_by], 'alert',
      case when p_approve then 'Vorschlag freigegeben: ' else 'Vorschlag abgelehnt: ' end || r.name,
      case when p_approve then 'Dein Vorschlag steht jetzt auf der Blacklist.' else 'Dein Vorschlag wurde nicht übernommen.' end || coalesce(' Begründung: ' || nullif(trim(coalesce(p_note, '')), ''), ''), '#blacklist');
  end if;
end;
$$;

create or replace function public.arr_blacklist_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.arr_blacklist;
begin
  select * into r from public.arr_blacklist where id = p_id;
  if r.id is null then raise exception 'Eintrag nicht gefunden.'; end if;
  if not (public.arr_can('blacklist_edit') or (r.status = 'pending' and r.created_by = auth.uid())) then raise exception 'Dir fehlt das Recht „Blacklist bearbeiten“.'; end if;
  delete from public.arr_blacklist where id = p_id;
  perform public.arr_log_add(case when r.status = 'pending' then 'hat einen Blacklist-Vorschlag zurückgezogen/gelöscht:' else 'hat von der Blacklist entfernt:' end, null, r.name);
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_blacklist_save(uuid,text,text,text,text,date)','arr_blacklist_decide(uuid,boolean,text)','arr_blacklist_delete(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

update public.arr_roles set perms = array(select distinct x from unnest(perms || array['blacklist_view','blacklist_suggest']) x) where ('profile_edit' = any(perms) or 'members_view' = any(perms)) and not 'blacklist_view' = any(perms);
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['blacklist_edit']) x) where 'manage_roles' = any(perms) and not 'blacklist_edit' = any(perms);

do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'arr_blacklist') then
    execute 'alter publication supabase_realtime add table public.arr_blacklist';
  end if;
end $$;
