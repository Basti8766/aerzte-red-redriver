-- ÄRR Portal – Version 25: Notizzettel, Geburtstage und letzte Herstellungen für die Übersichts-Kacheln. Nach rights_v24.sql ausführen.
create table if not exists public.arr_notes (
  user_id uuid primary key references public.arr_profiles(id) on delete cascade,
  body text not null default '' check (char_length(body) <= 4000),
  updated_at timestamptz not null default now()
);
alter table public.arr_notes enable row level security;
revoke all on public.arr_notes from anon, authenticated;
grant select on public.arr_notes to authenticated;
drop policy if exists arr_notes_own on public.arr_notes;
create policy arr_notes_own on public.arr_notes for select to authenticated using (user_id = (select auth.uid()));

create or replace function public.arr_save_note(p_body text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.arr_is_active() then raise exception 'Kein Zugriff.'; end if;
  if char_length(coalesce(p_body, '')) > 4000 then raise exception 'Die Notiz ist zu lang (max. 4000 Zeichen).'; end if;
  insert into public.arr_notes(user_id, body, updated_at) values (auth.uid(), coalesce(p_body, ''), now())
  on conflict (user_id) do update set body = excluded.body, updated_at = now();
end;
$$;

create or replace function public.arr_birthdays()
returns table(user_id uuid, day int, month int)
language sql stable security definer set search_path = '' as $$
  select d.user_id, extract(day from d.birthday)::int, extract(month from d.birthday)::int
  from public.arr_member_admin_details d join public.arr_profiles p on p.id = d.user_id and p.status = 'active'
  where public.arr_can('members_view') and d.birthday is not null
$$;

create or replace function public.arr_recent_production(p_limit int default 6)
returns table(created_at timestamptz, actor text, detail text)
language sql stable security definer set search_path = '' as $$
  select l.created_at, coalesce(p.display_name, '–'), l.detail from public.arr_log l left join public.arr_profiles p on p.id = l.actor
  where (public.arr_can('pstock_view') or public.arr_can('pharma_produce')) and l.action = 'hat hergestellt:'
  order by l.created_at desc limit least(greatest(coalesce(p_limit, 6), 1), 20)
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_note(text)','arr_birthdays()','arr_recent_production(int)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
