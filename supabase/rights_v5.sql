-- ÄRR Portal – Version 5: Rechte NUR noch über Rollen
-- • Ränge = Titel + Rangordnung (Nummer), ohne Rechte.
-- • Rechte eines Benutzers = Rechte aller seiner Rollen. Der Owner hat immer alle Rechte.
-- • Standardrolle: wird beim Freischalten/Einladen automatisch vergeben.
-- Nach rights_v4.sql ausführen. Kann mehrfach ausgeführt werden.

-- Bestehende Rechte über Ränge in Rollen umziehen (nur für Mitglieder, die sie bisher genutzt haben)
do $$ declare k record; rid uuid; begin
  for k in select * from public.arr_ranks where cardinality(perms) > 0 loop
    if exists (select 1 from public.arr_profiles p where p.status = 'active' and not p.is_owner
               and coalesce(p.rank_id, (select id from public.arr_ranks where is_default limit 1)) = k.id) then
      select id into rid from public.arr_roles where lower(name) = lower(k.name) limit 1;
      if rid is null then
        insert into public.arr_roles(name, color, rank, perms) values (k.name, k.color, 0, k.perms) returning id into rid;
      else
        update public.arr_roles set perms = array(select distinct x from unnest(perms || k.perms) x) where id = rid;
      end if;
      insert into public.arr_member_roles(user_id, role_id)
        select p.id, rid from public.arr_profiles p
        where p.status = 'active' and not p.is_owner
          and coalesce(p.rank_id, (select id from public.arr_ranks where is_default limit 1)) = k.id
        on conflict do nothing;
    end if;
  end loop;
  update public.arr_ranks set perms = '{}' where cardinality(perms) > 0;
end $$;

-- Rechte nur noch aus Rollen
create or replace function public.arr_perms_of(p_user uuid)
returns text[] language sql stable security definer set search_path = '' as $$
  select case when m.is_owner then public.arr_all_perms() else array(
    select distinct x from (
      select unnest(r.perms) x from public.arr_member_roles mr join public.arr_roles r on r.id = mr.role_id where mr.user_id = m.id
    ) s) end
  from public.arr_profiles m where m.id = p_user and m.status = 'active'
$$;

create or replace function public.arr_default_member_role()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.arr_roles where is_default limit 1
$$;

-- Freischalten: Standardrolle automatisch vergeben
create or replace function public.arr_give_default_role()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'active' and (tg_op = 'INSERT' or old.status <> 'active') and not new.is_owner then
    insert into public.arr_member_roles(user_id, role_id)
      select new.id, r.id from public.arr_roles r where r.is_default
      on conflict do nothing;
  end if;
  return null;
end;
$$;
drop trigger if exists arr_give_default_role on public.arr_profiles;
create trigger arr_give_default_role after insert or update of status on public.arr_profiles
for each row execute function public.arr_give_default_role();

-- Ränge speichern: ohne Rechte
create or replace function public.arr_save_rank(p_id uuid, p_name text, p_number int, p_color text, p_perms text[], p_default boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  my_rank int := public.arr_rank_of(auth.uid());
  owner boolean := coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false);
  o public.arr_ranks; rid uuid;
begin
  if not public.arr_can('manage_ranks') then raise exception 'Dir fehlt das Recht „Ränge bearbeiten“.'; end if;
  if char_length(trim(coalesce(p_name, ''))) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  if p_number is null or p_number < 0 or p_number > 99 then raise exception 'Die Nummer muss zwischen 0 und 99 liegen.'; end if;
  if p_id is not null then select * into o from public.arr_ranks where id = p_id for update; if not found then raise exception 'Rang nicht gefunden.'; end if; end if;
  if not owner then
    if p_number >= my_rank then raise exception 'Die Nummer muss unter deiner eigenen (%) liegen.', my_rank; end if;
    if o.id is not null and o.number >= my_rank then raise exception 'Dieser Rang steht gleich oder über deinem.'; end if;
  end if;
  if o.id is not null and o.is_default and not coalesce(p_default, false) then
    raise exception 'Es muss immer einen Standardrang geben – lege dafür einen anderen Rang als Standard fest.'; end if;
  if coalesce(p_default, false) then update public.arr_ranks set is_default = false where is_default and id is distinct from p_id; end if;
  if o.id is null then
    insert into public.arr_ranks(name, number, color, perms, is_default) values (trim(p_name), p_number, coalesce(nullif(p_color, ''), '#a78bfa'), '{}', coalesce(p_default, false)) returning id into rid;
    perform public.arr_log_add('hat einen Rang angelegt:', null, trim(p_name) || ' (' || p_number || ')');
  else
    update public.arr_ranks set name = trim(p_name), number = p_number, color = coalesce(nullif(p_color, ''), color), perms = '{}', is_default = coalesce(p_default, false) where id = p_id returning id into rid;
    perform public.arr_log_add('hat einen Rang bearbeitet:', null, trim(p_name) || ' (' || p_number || ')');
  end if;
  return rid;
end;
$$;

-- Rollen speichern: mit Standardrolle
drop function if exists public.arr_save_role(uuid, text, text, text[]);
create or replace function public.arr_save_role(p_id uuid, p_name text, p_color text, p_perms text[], p_default boolean default false)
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
  if coalesce(p_default, false) then update public.arr_roles set is_default = false where is_default and id is distinct from p_id; end if;
  if o.id is null then
    insert into public.arr_roles(name, color, rank, perms, is_default)
    values (trim(p_name), coalesce(nullif(p_color, ''), '#a78bfa'), 0, v_perms, coalesce(p_default, false)) returning id into rid;
    perform public.arr_log_add('hat eine Rolle angelegt:', null, trim(p_name));
  else
    update public.arr_roles set name = trim(p_name), color = coalesce(nullif(p_color, ''), color), perms = v_perms, is_default = coalesce(p_default, false)
    where id = p_id returning id into rid;
    perform public.arr_log_add('hat eine Rolle bearbeitet:', null, trim(p_name));
  end if;
  return rid;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_perms_of(uuid)','arr_default_member_role()','arr_save_rank(uuid,text,int,text,text[],boolean)','arr_save_role(uuid,text,text,text[],boolean)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.arr_give_default_role() from public, anon, authenticated;

-- ───────── Nur noch ein Name: der Charaktername (gespeichert in display_name) ─────────
alter table public.arr_profiles drop constraint if exists arr_profiles_display_name_check;
alter table public.arr_profiles add constraint arr_profiles_display_name_check check (char_length(display_name) between 1 and 60);
update public.arr_profiles set display_name = left(trim(character_name), 60) where nullif(trim(character_name), '') is not null;
update public.arr_profiles set character_name = null where character_name is not null;
