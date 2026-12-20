-- ÄRR Portal – Version 4: Ränge + Rollen getrennt
-- • Jeder Benutzer hat genau EINEN Rang (Name, Nummer, Farbe, Grundrechte). Die Nummer bestimmt die Rangordnung.
-- • Zusätzlich beliebig viele ROLLEN (einzeln angelegt, jede mit eigenen Rechten).
-- • Rechte eines Benutzers = Rechte seines Rangs + Rechte aller seiner Rollen. Der Owner hat alle Rechte.
-- Nach schema.sql, rights_v2.sql und rights_v3.sql ausführen. Kann mehrfach ausgeführt werden.

create or replace function public.arr_all_perms()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'forum_read','forum_new','forum_reply','forum_edit_own','forum_delete_own','announce',
    'events_view','events_create','events_edit_own','events_rsvp','events_rsvp_view',
    'members_view','members_lastseen','profile_edit',
    'pin','edit_others','moderate','events_edit','events_delete','timeout','warns_view','warn','warns_delete',
    'approve_members','assign_ranks','assign_roles','remove_members','manage_ranks','manage_roles',
    'users_view','users_edit','invite','warn_settings','view_log','broadcast'
  ]::text[]
$$;

create table if not exists public.arr_ranks (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 40),
  number int not null default 1 check (number between 0 and 99),
  color text not null default '#a78bfa' check (color ~ '^#[0-9a-fA-F]{6}$'),
  perms text[] not null default '{}' check (perms <@ public.arr_all_perms()),
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);
create unique index if not exists arr_ranks_one_default on public.arr_ranks (is_default) where is_default;
create unique index if not exists arr_ranks_name_key on public.arr_ranks (lower(name));

create table if not exists public.arr_member_roles (
  user_id uuid not null references public.arr_profiles(id) on delete cascade,
  role_id uuid not null references public.arr_roles(id) on delete cascade,
  assigned_by uuid references public.arr_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (user_id, role_id)
);
create index if not exists arr_member_roles_role_idx on public.arr_member_roles(role_id);
create index if not exists arr_member_roles_by_idx on public.arr_member_roles(assigned_by);

alter table public.arr_profiles add column if not exists rank_id uuid references public.arr_ranks(id) on delete set null;
create index if not exists arr_profiles_rank_idx on public.arr_profiles(rank_id);

-- Einmalige Umstellung: bisherige "Rollen" werden zu Rängen (gleiche Rechte), die Rollenliste startet leer
do $$ begin
  if not exists (select 1 from public.arr_ranks) then
    insert into public.arr_ranks(name, number, color, perms, is_default, created_at)
    select name,
           (count(*) over () - row_number() over (order by rank desc, created_at) + 1)::int,
           color,
           array(select distinct x from unnest(perms
             || case when 'assign_roles' = any(perms) then array['assign_ranks'] else '{}' end
             || case when 'manage_roles' = any(perms) then array['manage_ranks'] else '{}' end) x where x = any(public.arr_all_perms())),
           is_default, created_at
    from public.arr_roles;
    update public.arr_profiles p set rank_id = k.id
      from public.arr_roles r join public.arr_ranks k on k.name = r.name where p.role_id = r.id;
    update public.arr_profiles set role_id = null where role_id is not null;
    delete from public.arr_roles;
  end if;
  if not exists (select 1 from public.arr_ranks where is_default) then
    update public.arr_ranks set is_default = true where id = (select id from public.arr_ranks order by number asc, created_at desc limit 1);
  end if;
end $$;
update public.arr_roles set is_default = false where is_default;

-- ───────── Rechte & Rangordnung ─────────
create or replace function public.arr_default_rank()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.arr_ranks where is_default limit 1
$$;
create or replace function public.arr_default_role()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.arr_ranks where is_default limit 1
$$;

-- Alle Rechte einer Person (Rang + Rollen); null, wenn nicht freigeschaltet
create or replace function public.arr_perms_of(p_user uuid)
returns text[] language sql stable security definer set search_path = '' as $$
  select case when m.is_owner then public.arr_all_perms() else array(
    select distinct x from (
      select unnest(k.perms) x from public.arr_ranks k where k.id = coalesce(m.rank_id, (select id from public.arr_ranks where is_default limit 1))
      union all
      select unnest(r.perms) from public.arr_member_roles mr join public.arr_roles r on r.id = mr.role_id where mr.user_id = m.id
    ) s) end
  from public.arr_profiles m where m.id = p_user and m.status = 'active'
$$;

create or replace function public.arr_can(p text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((
    select m.is_owner or (p = any(public.arr_perms_of(m.id))
      and not (p in ('forum_new','forum_reply','events_create') and coalesce(m.timeout_until, '-infinity') > now()))
    from public.arr_profiles m where m.id = (select auth.uid()) and m.status = 'active'), false)
$$;

create or replace function public.arr_rank_of(p_user uuid)
returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select case when m.is_owner then 1000 else coalesce(k.number, 0) end
    from public.arr_profiles m
    left join public.arr_ranks k on k.id = coalesce(m.rank_id, (select id from public.arr_ranks where is_default limit 1))
    where m.id = p_user), -1)
$$;

-- ───────── Freischalten / Rang zuweisen / entziehen / entfernen ─────────
drop function if exists public.arr_set_member(uuid, text, uuid);
create or replace function public.arr_set_member(p_user uuid, p_status text, p_rank uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  tgt public.arr_profiles;
  my_rank int := public.arr_rank_of(auth.uid());
  new_rank uuid := p_rank;
  new_num int;
  rank_name text;
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  select * into tgt from public.arr_profiles where id = p_user for update;
  if not found then raise exception 'Mitglied nicht gefunden.'; end if;
  if p_user = auth.uid() then raise exception 'Den eigenen Rang kann nur der Owner ändern.'; end if;
  if tgt.is_owner then raise exception 'Der Owner kann nicht geändert werden.'; end if;
  if p_status not in ('pending','active','blocked') then raise exception 'Ungültiger Status.'; end if;
  if public.arr_rank_of(p_user) >= my_rank then raise exception 'Gleicher oder höherer Rang – nicht änderbar.'; end if;

  if p_status = 'blocked' or tgt.status = 'blocked' then
    if not public.arr_can('remove_members') then raise exception 'Dir fehlt das Recht „Mitglieder entfernen“.'; end if;
  elsif tgt.status = 'pending' and p_status = 'active' then
    if not public.arr_can('approve_members') then raise exception 'Dir fehlt das Recht „Mitglieder freischalten“.'; end if;
    if p_rank is not null and p_rank is distinct from public.arr_default_rank() and not public.arr_can('assign_ranks') then
      raise exception 'Ohne „Ränge zuweisen“ kannst du nur mit dem Standardrang freischalten.'; end if;
  elsif tgt.status = 'active' and p_status = 'pending' then
    if not public.arr_can('approve_members') then raise exception 'Dir fehlt das Recht „Mitglieder freischalten“.'; end if;
  elsif not public.arr_can('assign_ranks') then
    raise exception 'Dir fehlt das Recht „Ränge zuweisen“.';
  end if;

  if p_status = 'active' then
    new_rank := coalesce(new_rank, public.arr_default_rank());
    select number, name into new_num, rank_name from public.arr_ranks where id = new_rank;
    if not found then raise exception 'Rang nicht gefunden.'; end if;
    if new_num >= my_rank then raise exception 'Du kannst nur Ränge unterhalb deines eigenen vergeben.'; end if;
  else
    new_rank := tgt.rank_id;
  end if;

  update public.arr_profiles set status = p_status, rank_id = new_rank, updated_at = now() where id = p_user;
  if p_status = 'pending' then delete from public.arr_member_roles where user_id = p_user; end if;

  if tgt.status <> 'active' and p_status = 'active' then
    perform public.arr_log_add(case when tgt.status = 'blocked' then 'hat wieder aufgenommen:' else 'hat freigeschaltet:' end, p_user, '→ ' || rank_name);
    perform public.arr_notify_users(array[p_user], 'member', 'Zugang freigeschaltet',
      'Willkommen bei den Ärzten Red Redriver! Dein Rang: ' || rank_name || '.', 'overview');
  elsif p_status = 'active' and new_rank is distinct from tgt.rank_id then
    perform public.arr_log_add('hat einen Rang zugewiesen:', p_user, '→ ' || rank_name);
    perform public.arr_notify_users(array[p_user], 'member', 'Neuer Rang', 'Dein Rang ist jetzt ' || rank_name || '.', 'profile');
  elsif p_status = 'pending' and tgt.status = 'active' then
    perform public.arr_log_add('hat die Freischaltung entzogen:', p_user, null);
  elsif p_status = 'pending' and tgt.status = 'blocked' then
    perform public.arr_log_add('hat zurück in die Anfragen gesetzt:', p_user, null);
  elsif p_status = 'blocked' and tgt.status <> 'blocked' then
    perform public.arr_log_add(case when tgt.status = 'pending' then 'hat die Anfrage abgelehnt:' else 'hat entfernt:' end, p_user, null);
  end if;
end;
$$;

-- ───────── Rollen eines Benutzers festlegen ─────────
create or replace function public.arr_set_member_roles(p_user uuid, p_roles uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  my_perms text[] := coalesce(public.arr_perms_of(auth.uid()), '{}');
  tgt public.arr_profiles;
  cur uuid[]; want uuid[]; bad text; added text; removed text;
begin
  if not public.arr_can('assign_roles') then raise exception 'Dir fehlt das Recht „Rollen zuweisen“.'; end if;
  select * into tgt from public.arr_profiles where id = p_user;
  if not found then raise exception 'Mitglied nicht gefunden.'; end if;
  if tgt.status <> 'active' then raise exception 'Rollen gibt es erst nach der Freischaltung.'; end if;
  if not owner and not public.arr_outranks(p_user) then raise exception 'Gleicher oder höherer Rang – nicht änderbar.'; end if;
  want := array(select distinct x from unnest(coalesce(p_roles, '{}')) x where exists (select 1 from public.arr_roles r where r.id = x));
  select coalesce(array_agg(role_id), '{}') into cur from public.arr_member_roles where user_id = p_user;
  if not owner then
    select string_agg(r.name, ', ') into bad from public.arr_roles r
      where ((r.id = any(want)) <> (r.id = any(cur))) and not (r.perms <@ my_perms);
    if bad is not null then raise exception 'Diese Rolle hat Rechte, die du selbst nicht hast: %', bad; end if;
  end if;
  select string_agg(name, ', ') into added from public.arr_roles where id = any(want) and not (id = any(cur));
  select string_agg(name, ', ') into removed from public.arr_roles where id = any(cur) and not (id = any(want));
  delete from public.arr_member_roles where user_id = p_user and not (role_id = any(want));
  insert into public.arr_member_roles(user_id, role_id, assigned_by)
    select p_user, x, me from unnest(want) x on conflict do nothing;
  if added is not null then
    perform public.arr_log_add('hat Rollen gegeben:', p_user, added);
    perform public.arr_notify_users(array[p_user], 'member', 'Neue Rolle', 'Du hast jetzt: ' || added || '.', 'profile');
  end if;
  if removed is not null then perform public.arr_log_add('hat Rollen entzogen:', p_user, removed); end if;
end;
$$;

-- ───────── Ränge verwalten ─────────
create or replace function public.arr_save_rank(p_id uuid, p_name text, p_number int, p_color text, p_perms text[], p_default boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  my_perms text[] := coalesce(public.arr_perms_of(auth.uid()), '{}');
  o public.arr_ranks; rid uuid; v_perms text[];
begin
  if not public.arr_can('manage_ranks') then raise exception 'Dir fehlt das Recht „Ränge bearbeiten“.'; end if;
  if char_length(trim(coalesce(p_name, ''))) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  if p_number is null or p_number < 0 or p_number > 99 then raise exception 'Die Nummer muss zwischen 0 und 99 liegen.'; end if;
  v_perms := array(select distinct x from unnest(coalesce(p_perms, '{}')) x where x = any(public.arr_all_perms()));
  if p_id is not null then select * into o from public.arr_ranks where id = p_id for update; if not found then raise exception 'Rang nicht gefunden.'; end if; end if;
  if not owner then
    if p_number >= my_rank then raise exception 'Die Nummer muss unter deiner eigenen (%) liegen.', my_rank; end if;
    if o.id is not null and o.number >= my_rank then raise exception 'Dieser Rang steht gleich oder über deinem.'; end if;
    if not (v_perms <@ (my_perms || coalesce(o.perms, '{}'))) then raise exception 'Du kannst nur Rechte vergeben, die du selbst hast.'; end if;
  end if;
  if o.id is not null and o.is_default and not coalesce(p_default, false) then
    raise exception 'Es muss immer einen Standardrang geben – lege dafür einen anderen Rang als Standard fest.'; end if;
  if coalesce(p_default, false) then update public.arr_ranks set is_default = false where is_default and id is distinct from p_id; end if;
  if o.id is null then
    insert into public.arr_ranks(name, number, color, perms, is_default) values (trim(p_name), p_number, coalesce(nullif(p_color, ''), '#a78bfa'), v_perms, coalesce(p_default, false)) returning id into rid;
    perform public.arr_log_add('hat einen Rang angelegt:', null, trim(p_name) || ' (' || p_number || ')');
  else
    update public.arr_ranks set name = trim(p_name), number = p_number, color = coalesce(nullif(p_color, ''), color), perms = v_perms, is_default = coalesce(p_default, false) where id = p_id returning id into rid;
    perform public.arr_log_add('hat einen Rang bearbeitet:', null, trim(p_name) || ' (' || p_number || ')');
  end if;
  return rid;
end;
$$;

create or replace function public.arr_delete_rank(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare o public.arr_ranks;
begin
  if not public.arr_can('manage_ranks') then raise exception 'Dir fehlt das Recht „Ränge bearbeiten“.'; end if;
  select * into o from public.arr_ranks where id = p_id;
  if not found then return; end if;
  if o.is_default then raise exception 'Der Standardrang kann nicht gelöscht werden.'; end if;
  if o.number >= public.arr_rank_of(auth.uid()) then raise exception 'Dieser Rang steht gleich oder über deinem.'; end if;
  delete from public.arr_ranks where id = p_id;
  perform public.arr_log_add('hat einen Rang gelöscht:', null, o.name);
end;
$$;

-- ───────── Rollen verwalten ─────────
drop function if exists public.arr_save_roles(jsonb, int);
create or replace function public.arr_save_role(p_id uuid, p_name text, p_color text, p_perms text[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  my_perms text[] := coalesce(public.arr_perms_of(auth.uid()), '{}');
  o public.arr_roles; rid uuid; v_perms text[];
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen bearbeiten“.'; end if;
  if char_length(trim(coalesce(p_name, ''))) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  v_perms := array(select distinct x from unnest(coalesce(p_perms, '{}')) x where x = any(public.arr_all_perms()));
  if p_id is not null then select * into o from public.arr_roles where id = p_id for update; if not found then raise exception 'Rolle nicht gefunden.'; end if; end if;
  if not owner then
    if o.id is not null and not (o.perms <@ my_perms) then raise exception 'Diese Rolle hat Rechte, die du selbst nicht hast.'; end if;
    if not (v_perms <@ my_perms) then raise exception 'Du kannst nur Rechte vergeben, die du selbst hast.'; end if;
  end if;
  if o.id is null then
    insert into public.arr_roles(name, color, rank, perms) values (trim(p_name), coalesce(nullif(p_color, ''), '#a78bfa'), 0, v_perms) returning id into rid;
    perform public.arr_log_add('hat eine Rolle angelegt:', null, trim(p_name));
  else
    update public.arr_roles set name = trim(p_name), color = coalesce(nullif(p_color, ''), color), perms = v_perms where id = p_id returning id into rid;
    perform public.arr_log_add('hat eine Rolle bearbeitet:', null, trim(p_name));
  end if;
  return rid;
end;
$$;

create or replace function public.arr_delete_role(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare o public.arr_roles;
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen bearbeiten“.'; end if;
  select * into o from public.arr_roles where id = p_id;
  if not found then return; end if;
  if not coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false) and not (o.perms <@ coalesce(public.arr_perms_of(auth.uid()), '{}')) then
    raise exception 'Diese Rolle hat Rechte, die du selbst nicht hast.'; end if;
  delete from public.arr_roles where id = p_id;
  perform public.arr_log_add('hat eine Rolle gelöscht:', null, o.name);
end;
$$;

-- Erste Anmeldung: Owner mit dem höchsten Rang; danach Benachrichtigung an alle, die freischalten dürfen
create or replace function public.arr_join(p_name text default null)
returns public.arr_profiles language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid(); u auth.users; prof public.arr_profiles; first_one boolean; top_rank uuid; nm text; disc text;
begin
  if uid is null then raise exception 'Nicht angemeldet.'; end if;
  select * into prof from public.arr_profiles where id = uid;
  if found then return prof; end if;
  select * into u from auth.users where id = uid;
  nm := left(coalesce(nullif(trim(p_name), ''), nullif(u.raw_user_meta_data ->> 'display_name', ''),
    nullif(u.raw_user_meta_data -> 'custom_claims' ->> 'global_name', ''), nullif(u.raw_user_meta_data ->> 'full_name', ''),
    nullif(split_part(u.email, '@', 1), ''), 'Mitglied'), 40);
  if u.raw_app_meta_data ->> 'provider' = 'discord' then
    disc := left(coalesce(u.raw_user_meta_data ->> 'full_name', u.raw_user_meta_data ->> 'name'), 40);
  end if;
  perform pg_advisory_xact_lock(hashtext('arr_join'));
  first_one := not exists (select 1 from public.arr_profiles where is_owner);
  select id into top_rank from public.arr_ranks order by number desc, created_at limit 1;
  insert into public.arr_profiles(id, display_name, discord_name, status, is_owner, rank_id)
  values (uid, nm, disc, case when first_one then 'active' else 'pending' end, first_one, case when first_one then top_rank end)
  returning * into prof;
  if not first_one then
    perform public.arr_notify_users(array(
      select m.id from public.arr_profiles m where m.status = 'active' and 'approve_members' = any(coalesce(public.arr_perms_of(m.id), '{}'))),
      'member', 'Neue Anmeldung', nm || ' wartet auf Freischaltung.', 'admin');
  end if;
  return prof;
end;
$$;

-- ───────── Zugriffsrechte ─────────
alter table public.arr_ranks enable row level security;
alter table public.arr_member_roles enable row level security;
revoke all on public.arr_ranks, public.arr_member_roles from anon, authenticated;
grant select on public.arr_ranks, public.arr_member_roles to authenticated;
drop policy if exists arr_ranks_read on public.arr_ranks;
create policy arr_ranks_read on public.arr_ranks for select to authenticated using (true);
drop policy if exists arr_member_roles_read on public.arr_member_roles;
create policy arr_member_roles_read on public.arr_member_roles for select to authenticated
using (user_id = (select auth.uid()) or (select public.arr_is_active()));

drop policy if exists arr_profiles_read on public.arr_profiles;
create policy arr_profiles_read on public.arr_profiles for select to authenticated using (
  id = (select auth.uid())
  or ((select public.arr_is_active()) and (status = 'active'
      or (select public.arr_can('approve_members')) or (select public.arr_can('assign_ranks'))
      or (select public.arr_can('remove_members')) or (select public.arr_can('users_view')))));

do $$ declare f text; begin
  foreach f in array array['arr_default_rank()','arr_perms_of(uuid)','arr_set_member(uuid,text,uuid)','arr_set_member_roles(uuid,uuid[])',
    'arr_save_rank(uuid,text,int,text,text[],boolean)','arr_delete_rank(uuid)','arr_save_role(uuid,text,text,text[])','arr_delete_role(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ declare t text; begin
  foreach t in array array['arr_member_roles','arr_ranks'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ───────── Ränge sortieren (▲ ▼ / Ziehen): Nummern werden nach der Reihenfolge neu vergeben ─────────
create or replace function public.arr_reorder_ranks(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  cur_ids uuid[]; locked uuid[]; movable uuid[]; k int; m int;
begin
  if not public.arr_can('manage_ranks') then raise exception 'Dir fehlt das Recht „Ränge bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_ranks;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Rangliste ist nicht mehr aktuell – bitte neu laden.'; end if;
  if owner then locked := '{}';
  else select coalesce(array_agg(id), '{}') into locked from public.arr_ranks where number >= my_rank; end if;
  k := cardinality(locked);
  if k > 0 and not (p_ids[1:k] @> locked and locked @> p_ids[1:k]) then
    raise exception 'Ränge auf oder über deiner Stufe kannst du nicht verschieben.'; end if;
  movable := p_ids[k + 1 : cardinality(p_ids)];
  m := cardinality(movable);
  if m = 0 then return; end if;
  if m > 99 or (not owner and m >= my_rank) then raise exception 'Zu viele Ränge unter deiner Stufe zum Durchnummerieren.'; end if;
  for i in 1..m loop
    update public.arr_ranks set number = m - i + 1 where id = movable[i];
  end loop;
  perform public.arr_log_add('hat die Rang-Reihenfolge geändert', null, null);
end;
$$;
revoke all on function public.arr_reorder_ranks(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_reorder_ranks(uuid[]) to authenticated;

-- ───────── Rollen sortieren (▲ ▼ / Ziehen): nur Anzeige-Reihenfolge, Spalte rank = Position ─────────
create or replace function public.arr_reorder_roles(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[]; n int;
begin
  if not public.arr_can('manage_roles') then raise exception 'Dir fehlt das Recht „Rollen bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_roles;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Rollenliste ist nicht mehr aktuell – bitte neu laden.'; end if;
  n := cardinality(p_ids);
  if n > 999 then raise exception 'Zu viele Rollen.'; end if;
  for i in 1..n loop
    update public.arr_roles set rank = n - i + 1 where id = p_ids[i];
  end loop;
  perform public.arr_log_add('hat die Rollen-Reihenfolge geändert', null, null);
end;
$$;
revoke all on function public.arr_reorder_roles(uuid[]) from public, anon, authenticated;
grant execute on function public.arr_reorder_roles(uuid[]) to authenticated;

-- ───────── Dienstnummern für die Mitgliederübersicht (nur DN, sonst nichts aus den privaten Zusatzdaten) ─────────
create or replace function public.arr_service_numbers()
returns table(user_id uuid, service_number text) language sql stable security definer set search_path = '' as $$
  select d.user_id, d.service_number from public.arr_member_admin_details d
  join public.arr_profiles p on p.id = d.user_id and p.status = 'active'
  where public.arr_is_active() and d.service_number is not null
$$;
revoke all on function public.arr_service_numbers() from public, anon, authenticated;
grant execute on function public.arr_service_numbers() to authenticated;
