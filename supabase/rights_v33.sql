-- ÄRR Portal – Version 33: Testkonten mit Rückgängig-Funktion. Nach rights_v32.sql ausführen.
-- Nur der Owner kann ein Konto als Testkonto markieren. Alles, was ein Testkonto ändert,
-- wird mit dem vorherigen Stand protokolliert und kann je Aktion oder komplett zurückgenommen werden.

alter table public.arr_profiles add column if not exists is_test boolean not null default false;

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
    'prices_view','prices_edit','precipe_view','precipe_edit','pharma_produce','duty_stats','alerts_receive','alerts_settings','report_pdf','notice_view','notice_edit','file_view','file_edit','blacklist_view','blacklist_suggest','blacklist_edit','backup_view','weekly_receive','must_read','reads_view','polls_create','activity_view','cert_create','inventory','docs_view','docs_edit','test_undo'
  ]::text[]
$$;

create table if not exists public.arr_undo_log (
  id bigserial primary key,
  at timestamptz not null default now(),
  tx bigint not null,
  actor uuid not null,
  tbl text not null,
  op text not null check (op in ('INSERT','UPDATE','DELETE')),
  pk jsonb not null,
  old_row jsonb,
  new_row jsonb,
  undone_at timestamptz,
  undone_by uuid,
  conflict text
);
create index if not exists arr_undo_log_tx on public.arr_undo_log(actor, tx);
alter table public.arr_undo_log enable row level security;
revoke all on public.arr_undo_log from anon, authenticated;

-- Schutz: is_test darf nur über arr_test_set geändert werden
create or replace function public.arr_profiles_test_guard() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.is_test is distinct from old.is_test and coalesce(current_setting('arr.allow_test', true), '') <> '1' then
    raise exception 'Testkonten kann nur der Owner festlegen.';
  end if;
  return new;
end $$;
drop trigger if exists arr_profiles_test_guard on public.arr_profiles;
create trigger arr_profiles_test_guard before update on public.arr_profiles for each row execute function public.arr_profiles_test_guard();
revoke all on function public.arr_profiles_test_guard() from public, anon, authenticated;

-- Aufzeichnung (TG_ARGV = Primärschlüssel-Spalten)
create or replace function public.arr_undo_capture() returns trigger language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); o jsonb; n jsonb; k jsonb := '{}'; c text; src jsonb;
begin
  if uid is null or coalesce(current_setting('arr.undoing', true), '') = '1' then return null; end if;
  if not exists (select 1 from public.arr_profiles where id = uid and is_test) then return null; end if;
  if tg_op <> 'INSERT' then o := to_jsonb(old); end if;
  if tg_op <> 'DELETE' then n := to_jsonb(new); end if;
  if tg_op = 'UPDATE' and (o - 'last_seen_at' - 'updated_at' - 'read') = (n - 'last_seen_at' - 'updated_at' - 'read') then return null; end if;
  src := coalesce(o, n);
  foreach c in array tg_argv loop k := k || jsonb_build_object(c, src -> c); end loop;
  insert into public.arr_undo_log(tx, actor, tbl, op, pk, old_row, new_row) values (txid_current(), uid, tg_table_name, tg_op, k, o, n);
  return null;
end $$;
revoke all on function public.arr_undo_capture() from public, anon, authenticated;

-- Trigger an alle Portal-Tabellen hängen (auch für spätere Tabellen erneut aufrufbar)
create or replace function public.arr_undo_attach_all() returns int language plpgsql security definer set search_path = '' as $$
declare r record; cnt int := 0;
begin
  for r in
    select c.relname, (select string_agg(quote_literal(a.attname), ',' order by array_position(i.indkey::int2[], a.attnum))
                       from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
                       where i.indrelid = c.oid and i.indisprimary) pk
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname like 'arr\_%'
      and c.relname not in ('arr_undo_log', 'arr_duty_seen', 'arr_push_subs')
  loop
    if r.pk is null then continue; end if;
    execute format('drop trigger if exists arr_undo_capture on public.%I', r.relname);
    execute format('create trigger arr_undo_capture after insert or update or delete on public.%I for each row execute function public.arr_undo_capture(%s)', r.relname, r.pk);
    cnt := cnt + 1;
  end loop;
  return cnt;
end $$;
revoke all on function public.arr_undo_attach_all() from public, anon, authenticated;
select public.arr_undo_attach_all();

-- Owner: Testkonto an/aus
create or replace function public.arr_test_set(p_user uuid, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not coalesce((select is_owner from public.arr_profiles where id = auth.uid()), false) then raise exception 'Nur der Owner kann Testkonten festlegen.'; end if;
  if (select is_owner from public.arr_profiles where id = p_user) then raise exception 'Der Owner kann kein Testkonto sein.'; end if;
  perform set_config('arr.allow_test', '1', true);
  update public.arr_profiles set is_test = coalesce(p_on, false) where id = p_user;
  if not found then raise exception 'Mitglied nicht gefunden.'; end if;
  perform public.arr_log_add(case when p_on then 'Als Testkonto markiert' else 'Testkonto aufgehoben' end, p_user, null::text);
end $$;
revoke all on function public.arr_test_set(uuid, boolean) from public, anon; grant execute on function public.arr_test_set(uuid, boolean) to authenticated;

-- Liste der Aktionen (gruppiert je Vorgang)
create or replace function public.arr_undo_list(p_limit int default 150) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('test_undo') then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(g order by g->>'at' desc) from (
    select jsonb_build_object('tx', l.tx, 'actor', l.actor, 'at', min(l.at), 'count', count(*),
      'undone', bool_and(l.undone_at is not null), 'undone_at', max(l.undone_at), 'conflict', max(l.conflict),
      'items', jsonb_agg(jsonb_build_object('id', l.id, 'tbl', l.tbl, 'op', l.op,
        'label', coalesce(coalesce(l.new_row, l.old_row)->>'title', coalesce(l.new_row, l.old_row)->>'name', coalesce(l.new_row, l.old_row)->'data'->>'name', coalesce(l.new_row, l.old_row)->>'display_name', coalesce(l.new_row, l.old_row)->>'action', coalesce(l.new_row, l.old_row)->>'body'),
        'kind', coalesce(l.new_row, l.old_row)->>'kind',
        'changed', case when l.op = 'UPDATE' then (select jsonb_agg(e.key) from jsonb_each(l.new_row) e where e.value is distinct from l.old_row->e.key and e.key not in ('updated_at','last_seen_at')) end,
        'undone', l.undone_at is not null) order by l.id)) g
    from public.arr_undo_log l group by l.tx, l.actor order by min(l.at) desc limit greatest(1, least(p_limit, 500))) s), '[]'::jsonb);
end $$;
revoke all on function public.arr_undo_list(int) from public, anon; grant execute on function public.arr_undo_list(int) to authenticated;

-- Eine Aktion zurücknehmen (intern)
create or replace function public.arr_undo_tx_internal(p_tx bigint, p_actor uuid) returns text language plpgsql security definer set search_path = '' as $$
declare l record; cur jsonb; w text; cols text; kc text;
begin
  perform set_config('arr.undoing', '1', true);
  set local session_replication_role = replica;
  for l in select * from public.arr_undo_log where tx = p_tx and actor = p_actor and undone_at is null order by id desc loop
    select string_agg(format('%I = (%L::jsonb ->> %L)::%s', e.key, l.pk, e.key, format_type(a.atttypid, a.atttypmod)), ' and ') into w
      from jsonb_each(l.pk) e join pg_attribute a on a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attname = e.key;
    execute format('select to_jsonb(t) from public.%I t where %s', l.tbl, w) into cur;
    if l.op = 'INSERT' then
      if cur is not null and (cur - 'last_seen_at' - 'updated_at' - 'read') <> (l.new_row - 'last_seen_at' - 'updated_at' - 'read') then
        raise exception 'conflict:%', l.tbl;
      end if;
      if cur is not null then execute format('delete from public.%I where %s', l.tbl, w); end if;
    elsif l.op = 'UPDATE' then
      if cur is null then raise exception 'conflict:%', l.tbl; end if;
      if (cur - 'last_seen_at' - 'updated_at' - 'read') <> (l.new_row - 'last_seen_at' - 'updated_at' - 'read') then raise exception 'conflict:%', l.tbl; end if;
      select string_agg(format('%I', a.attname), ',') into cols from pg_attribute a
        where a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attnum > 0 and not a.attisdropped and l.old_row ? a.attname;
      execute format('update public.%I t set (%s) = (select %s from jsonb_populate_record(null::public.%I, %L::jsonb)) where %s', l.tbl, cols, cols, l.tbl, l.old_row, w);
    else
      if cur is not null then
        if (cur - 'last_seen_at' - 'updated_at' - 'read') = (l.old_row - 'last_seen_at' - 'updated_at' - 'read') then null; else raise exception 'conflict:%', l.tbl; end if;
      else
        select string_agg(format('%I', a.attname), ',') into cols from pg_attribute a
          where a.attrelid = ('public.' || quote_ident(l.tbl))::regclass and a.attnum > 0 and not a.attisdropped and l.old_row ? a.attname;
        execute format('insert into public.%I (%s) select %s from jsonb_populate_record(null::public.%I, %L::jsonb)', l.tbl, cols, cols, l.tbl, l.old_row);
      end if;
    end if;
  end loop;
  update public.arr_undo_log set undone_at = now(), undone_by = auth.uid(), conflict = null where tx = p_tx and actor = p_actor and undone_at is null;
  set local session_replication_role = origin;
  return 'ok';
end $$;
revoke all on function public.arr_undo_tx_internal(bigint, uuid) from public, anon, authenticated;

create or replace function public.arr_undo_tx(p_tx bigint, p_actor uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare msg text;
begin
  if not public.arr_can('test_undo') then raise exception 'Keine Berechtigung.'; end if;
  begin
    perform public.arr_undo_tx_internal(p_tx, p_actor);
  exception when others then
    msg := sqlerrm;
    set local session_replication_role = origin;
    if msg like 'conflict:%' then
      update public.arr_undo_log set conflict = 'Eintrag wurde danach von jemand anderem geändert' where tx = p_tx and actor = p_actor and undone_at is null;
      return jsonb_build_object('ok', false, 'conflict', true);
    end if;
    raise;
  end;
  perform public.arr_log_add('Teständerung rückgängig gemacht', p_actor, null::text);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.arr_undo_tx(bigint, uuid) from public, anon; grant execute on function public.arr_undo_tx(bigint, uuid) to authenticated;

create or replace function public.arr_undo_all(p_actor uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare t record; ok int := 0; bad int := 0;
begin
  if not public.arr_can('test_undo') then raise exception 'Keine Berechtigung.'; end if;
  for t in select tx, max(id) mx from public.arr_undo_log where actor = p_actor and undone_at is null group by tx order by mx desc loop
    begin
      perform public.arr_undo_tx_internal(t.tx, p_actor); ok := ok + 1;
    exception when others then
      set local session_replication_role = origin;
      if sqlerrm not like 'conflict:%' then raise; end if;
      update public.arr_undo_log set conflict = 'Eintrag wurde danach von jemand anderem geändert' where tx = t.tx and actor = p_actor and undone_at is null;
      bad := bad + 1;
    end;
  end loop;
  perform public.arr_log_add('Alle Teständerungen rückgängig gemacht', p_actor, ok || ' Aktionen' || case when bad > 0 then ', ' || bad || ' Konflikte' else '' end);
  return jsonb_build_object('ok', ok, 'conflicts', bad);
end $$;
revoke all on function public.arr_undo_all(uuid) from public, anon; grant execute on function public.arr_undo_all(uuid) to authenticated;

-- Erledigte Einträge aufräumen
create or replace function public.arr_undo_clear(p_actor uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_can('test_undo') then raise exception 'Keine Berechtigung.'; end if;
  delete from public.arr_undo_log where actor = p_actor and undone_at is not null;
end $$;
revoke all on function public.arr_undo_clear(uuid) from public, anon; grant execute on function public.arr_undo_clear(uuid) to authenticated;
