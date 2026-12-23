-- ÄRR Portal – Version 29: Blacklist um optionale TG-Nummer erweitert. Nach rights_v28.sql ausführen.
alter table public.arr_blacklist add column if not exists tg text check (tg is null or char_length(tg) <= 20);
drop function if exists public.arr_blacklist_save(uuid, text, text, text, text, date);
CREATE OR REPLACE FUNCTION public.arr_blacklist_save(p_id uuid, p_name text, p_reason text, p_level text, p_features text, p_until date, p_tg text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v uuid; ed boolean := public.arr_can('blacklist_edit'); eds uuid[]; me text; t text := nullif(trim(coalesce(p_tg, '')), '');
begin
  if not ed and not public.arr_can('blacklist_suggest') then raise exception 'Dir fehlt das Recht, Einträge für die Blacklist anzulegen oder vorzuschlagen.'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'Bitte einen Namen angeben.'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Bitte einen Grund angeben.'; end if;
  if p_level not in ('no_treat','prepay','caution') then raise exception 'Ungültige Stufe.'; end if;
  if t is not null and char_length(t) > 20 then raise exception 'Die TG-Nummer ist zu lang (max. 20 Zeichen).'; end if;
  if p_id is not null then
    if not ed then raise exception 'Nur wer das Recht „Blacklist bearbeiten“ hat, kann Einträge ändern.'; end if;
    update public.arr_blacklist set name = trim(p_name), reason = trim(p_reason), level = p_level, features = nullif(trim(coalesce(p_features, '')), ''), valid_until = p_until, tg = t, updated_at = now() where id = p_id returning id into v;
    if v is null then raise exception 'Eintrag nicht gefunden.'; end if;
    perform public.arr_log_add('hat einen Blacklist-Eintrag geändert:', null, trim(p_name));
    return v;
  end if;
  insert into public.arr_blacklist(name, reason, level, features, valid_until, tg, status, created_by, decided_by, decided_at)
  values (trim(p_name), trim(p_reason), p_level, nullif(trim(coalesce(p_features, '')), ''), p_until, t, case when ed then 'active' else 'pending' end, auth.uid(), case when ed then auth.uid() end, case when ed then now() end)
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
$function$;
revoke all on function public.arr_blacklist_save(uuid,text,text,text,text,date,text) from public, anon;
grant execute on function public.arr_blacklist_save(uuid,text,text,text,text,date,text) to authenticated;
