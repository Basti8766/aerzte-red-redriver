-- ÄRR Portal – Version 34: Versionen im Lehrbuch. Nach rights_v33.sql ausführen.
create table if not exists public.arr_book_versions (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null,
  snapshot jsonb not null,
  version_at timestamptz,
  version_by uuid,
  replaced_at timestamptz not null default now(),
  replaced_by uuid
);
create index if not exists arr_book_versions_entry on public.arr_book_versions(entry_id, replaced_at desc);
alter table public.arr_book_versions enable row level security;
revoke all on public.arr_book_versions from anon, authenticated;

create or replace function public.arr_book_version_save() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (old.title, old.symptoms, old.treatment, old.aftercare, old.urgency, old.chapter_id) is not distinct from (new.title, new.symptoms, new.treatment, new.aftercare, new.urgency, new.chapter_id) then return new; end if;
  insert into public.arr_book_versions(entry_id, snapshot, version_at, version_by, replaced_by)
    values (old.id, jsonb_build_object('title', old.title, 'symptoms', old.symptoms, 'treatment', old.treatment, 'aftercare', old.aftercare, 'urgency', old.urgency, 'chapter_id', old.chapter_id), old.updated_at, old.updated_by, auth.uid());
  delete from public.arr_book_versions where entry_id = old.id and id not in (select id from public.arr_book_versions where entry_id = old.id order by replaced_at desc limit 30);
  new.updated_at := now(); new.updated_by := coalesce(auth.uid(), new.updated_by);
  return new;
end $$;
revoke all on function public.arr_book_version_save() from public, anon, authenticated;
drop trigger if exists arr_book_version_save on public.arr_book_entries;
create trigger arr_book_version_save before update on public.arr_book_entries for each row execute function public.arr_book_version_save();

create or replace function public.arr_book_versions_of(p_entry uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.arr_can('book_view') then raise exception 'Keine Berechtigung.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'snapshot', v.snapshot, 'version_at', v.version_at, 'version_by', v.version_by, 'replaced_at', v.replaced_at, 'replaced_by', v.replaced_by) order by v.replaced_at desc)
    from public.arr_book_versions v where v.entry_id = p_entry), '[]'::jsonb);
end $$;
revoke all on function public.arr_book_versions_of(uuid) from public, anon; grant execute on function public.arr_book_versions_of(uuid) to authenticated;

create or replace function public.arr_book_restore(p_version uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v public.arr_book_versions;
begin
  if not public.arr_can('book_edit') then raise exception 'Keine Berechtigung.'; end if;
  select * into v from public.arr_book_versions where id = p_version;
  if v.id is null then raise exception 'Version nicht gefunden.'; end if;
  update public.arr_book_entries set title = v.snapshot->>'title', symptoms = v.snapshot->>'symptoms', treatment = v.snapshot->>'treatment', aftercare = v.snapshot->>'aftercare', urgency = v.snapshot->>'urgency',
    chapter_id = coalesce((select c.id from public.arr_book_chapters c where c.id = (v.snapshot->>'chapter_id')::uuid), chapter_id)
    where id = v.entry_id;
  if not found then raise exception 'Der Eintrag existiert nicht mehr.'; end if;
  perform public.arr_log_add('Lehrbuch-Version wiederhergestellt', null::uuid, v.snapshot->>'title');
end $$;
revoke all on function public.arr_book_restore(uuid) from public, anon; grant execute on function public.arr_book_restore(uuid) to authenticated;

select public.arr_undo_attach_all();
