-- ÄRR Portal – Version 12: Lehrbuch (Behandlungsleitfaden der Ärztekammer)
-- Kapitel + Einträge (Symptome, Behandlung, Nachsorge), Rechte „Lehrbuch ansehen“ (book_view) und „Lehrbuch bearbeiten“ (book_edit).
-- Nach rights_v11.sql ausführen. Kann mehrfach ausgeführt werden.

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
    'users_delete','meds_view','meds_edit','book_view','book_edit'
  ]::text[]
$$;

create table if not exists public.arr_book_chapters (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  intro text check (intro is null or char_length(intro) <= 2000),
  sort int not null default 0,
  updated_at timestamptz not null default now()
);
create table if not exists public.arr_book_entries (
  id uuid primary key default gen_random_uuid(),
  chapter_id uuid not null references public.arr_book_chapters(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  symptoms text check (symptoms is null or char_length(symptoms) <= 3000),
  treatment text check (treatment is null or char_length(treatment) <= 6000),
  aftercare text check (aftercare is null or char_length(aftercare) <= 4000),
  sort int not null default 0,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.arr_profiles(id) on delete set null
);
create index if not exists arr_book_entries_chapter_idx on public.arr_book_entries(chapter_id, sort);

alter table public.arr_book_chapters enable row level security;
alter table public.arr_book_entries enable row level security;
revoke all on public.arr_book_chapters, public.arr_book_entries from anon, authenticated;
grant select on public.arr_book_chapters, public.arr_book_entries to authenticated;
drop policy if exists arr_book_chapters_read on public.arr_book_chapters;
create policy arr_book_chapters_read on public.arr_book_chapters for select to authenticated using ((select public.arr_can('book_view')));
drop policy if exists arr_book_entries_read on public.arr_book_entries;
create policy arr_book_entries_read on public.arr_book_entries for select to authenticated using ((select public.arr_can('book_view')));

create or replace function public.arr_save_book_chapter(p_id uuid, p_name text, p_intro text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v text := trim(coalesce(p_name, '')); i text := nullif(trim(coalesce(p_intro, '')), ''); cid uuid;
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  if char_length(v) = 0 or char_length(v) > 80 then raise exception 'Der Kapitelname muss 1–80 Zeichen haben.'; end if;
  if p_id is null then
    insert into public.arr_book_chapters(name, intro, sort) values (v, left(i, 2000), coalesce((select max(sort) from public.arr_book_chapters), 0) + 1) returning id into cid;
    perform public.arr_log_add('hat ein Lehrbuch-Kapitel angelegt:', null, v);
  else
    update public.arr_book_chapters set name = v, intro = left(i, 2000), updated_at = now() where id = p_id returning id into cid;
    if cid is null then raise exception 'Dieses Kapitel gibt es nicht mehr – bitte neu laden.'; end if;
    perform public.arr_log_add('hat ein Lehrbuch-Kapitel bearbeitet:', null, v);
  end if;
  return cid;
end;
$$;

create or replace function public.arr_delete_book_chapter(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  delete from public.arr_book_chapters where id = p_id returning name into v;
  if v is null then raise exception 'Dieses Kapitel gibt es nicht mehr.'; end if;
  perform public.arr_log_add('hat ein Lehrbuch-Kapitel gelöscht:', null, v);
end;
$$;

create or replace function public.arr_reorder_book_chapters(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[];
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_book_chapters;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Liste ist nicht mehr aktuell – bitte neu laden.'; end if;
  for i in 1..cardinality(p_ids) loop update public.arr_book_chapters set sort = i where id = p_ids[i]; end loop;
end;
$$;

create or replace function public.arr_save_book_entry(p_id uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v text := trim(coalesce(p ->> 'title', '')); ch uuid := nullif(p ->> 'chapter_id', '')::uuid; eid uuid;
  sy text := left(nullif(trim(coalesce(p ->> 'symptoms', '')), ''), 3000);
  tr text := left(nullif(trim(coalesce(p ->> 'treatment', '')), ''), 6000);
  af text := left(nullif(trim(coalesce(p ->> 'aftercare', '')), ''), 4000);
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  if char_length(v) = 0 or char_length(v) > 200 then raise exception 'Der Titel muss 1–200 Zeichen haben.'; end if;
  if not exists (select 1 from public.arr_book_chapters where id = ch) then raise exception 'Bitte ein Kapitel auswählen.'; end if;
  if p_id is null then
    insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort, updated_by)
    values (ch, v, sy, tr, af, coalesce((select max(sort) from public.arr_book_entries where chapter_id = ch), 0) + 1, auth.uid()) returning id into eid;
    perform public.arr_log_add('hat einen Lehrbuch-Eintrag angelegt:', null, v);
  else
    update public.arr_book_entries set
      sort = case when chapter_id = ch then sort else coalesce((select max(sort) from public.arr_book_entries where chapter_id = ch), 0) + 1 end,
      chapter_id = ch, title = v, symptoms = sy, treatment = tr, aftercare = af, updated_at = now(), updated_by = auth.uid()
    where id = p_id returning id into eid;
    if eid is null then raise exception 'Dieser Eintrag existiert nicht mehr – bitte neu laden.'; end if;
    perform public.arr_log_add('hat einen Lehrbuch-Eintrag bearbeitet:', null, v);
  end if;
  return eid;
end;
$$;

create or replace function public.arr_delete_book_entry(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  delete from public.arr_book_entries where id = p_id returning title into v;
  if v is null then raise exception 'Dieser Eintrag existiert nicht mehr.'; end if;
  perform public.arr_log_add('hat einen Lehrbuch-Eintrag gelöscht:', null, v);
end;
$$;

create or replace function public.arr_reorder_book_entries(p_chapter uuid, p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare cur_ids uuid[];
begin
  if not public.arr_can('book_edit') then raise exception 'Dir fehlt das Recht „Lehrbuch bearbeiten“.'; end if;
  select coalesce(array_agg(id), '{}') into cur_ids from public.arr_book_entries where chapter_id = p_chapter;
  if p_ids is null or cardinality(p_ids) <> cardinality(cur_ids) or not (p_ids @> cur_ids and cur_ids @> p_ids) then
    raise exception 'Die Liste ist nicht mehr aktuell – bitte neu laden.'; end if;
  for i in 1..cardinality(p_ids) loop update public.arr_book_entries set sort = i where id = p_ids[i]; end loop;
end;
$$;

do $$ declare f text; begin
  foreach f in array array['arr_save_book_chapter(uuid,text,text)','arr_delete_book_chapter(uuid)','arr_reorder_book_chapters(uuid[])',
    'arr_save_book_entry(uuid,jsonb)','arr_delete_book_entry(uuid)','arr_reorder_book_entries(uuid,uuid[])'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ declare t text; begin
  foreach t in array array['arr_book_chapters','arr_book_entries'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Rollen mit allen bisherigen Rechten bekommen die neuen dazu
update public.arr_roles set perms = array(select distinct x from unnest(perms || array['book_view','book_edit']) x)
where cardinality(array(select x from unnest(perms) x where x not in ('book_view','book_edit'))) >= 43;

-- Inhalt aus dem Dienstblatt der Ärztekammer (Blatt „Lehrbuch“). Nur auf einer leeren Datenbank ausführen.
with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Grundsätze', null, 1) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Grundsätzliches', null, '• Lebensbedrohliche Verletzungen haben Vorrang!
• Die Behandlung beginnt IMMER mit der Versorgung der schwersten Verletzung!
• Bei JEDER Behandlung MÜSSEN Mundschutz & Handschuhe getragen werden!
•  Dies dient sowohl dem Schutz des Arztes als auch dem Schutz des Patienten!', null, 1),
  ('Nachbehandlungen', null, '• Der Patient muss über notwendige Nachbehandlungen informiert & aufgeklärt werden.

• Ein ärztlich ausgesprochenes Berufsverbot ist nicht gültig!', null, 2),
  ('Mehrere Verletzte', null, '• Wenn mehrere Verletzte gleichzeitig "hochgeholt" | behandelt werden müssen gilt:
•  Alle Patienten werden zunächst "hoch geholt" bevor mit Behandlungen begonnen wird!
• Den Patienten nach dem "hochholen" z.B. ein Stofftuch auf die Wunden halten lassen
oder einen vorübergehenden Druckverband anlegen!
•  Patienten werden dann nach Schwere der Verletzungen behandelt!', null, 3)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Patienten & Erstkontakt', null, 2) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Patient ist nicht ansprechbar', '• Der Patient ist bewusstlos & wird von einer Begleitperson in die Praxis gebracht.

Achtung:
Stadtbürger | Stadtwachen (NPC´s):
•  Körper ist kalt
➔ hat keinen Herzschlag
➔ "Beerdigen"', '1. Begleitpersonen befragen:
➔ Was ist passiert?
➔ Was wurde evtl beobachtet?
2. Vitalfunktionen überprüfen:
➔ Puls & Atmung kontrollieren
➔ Atmung wird anhand der Brustkorbbewegung oder mit einem Spiegel/Messer vor Mund | Nase gehalten & geprüft
3. Bewusstlosigkeit behandeln:
➔  Je nach Patient Adrenalin | Riechsalz einsetzen!
➔ Bei Natives ausschließlich Riechsalz!
4. Sobald der Patient ansprechbar ist, beruhigen und erklären wo er sich gerade befindet
5. Den Patienten selbst befragen! Die weitere Behandlung richtet sich nach seinen Angaben!
6. Unverträglichkeiten erfragen! Allergien fragen!
7. Schmerzmittel anbieten: Bei Bedarf ein Schmerzmittel entsprechend der Verletzungen bzw. Schmerzen (Skala 1-?) verabreichen!', '•  Sollte die Ursache der Bewusstlosigkeit des Patienten unklar sein oder kann der Patient keine Angabe dazu machen, einmal mit (/doc1) nachsehen & dementsprechend danach Behandeln.

• Erst ab Assistenzarzt möglich!', 1),
  ('Patient ist ansprechbar', '• Der Patient kommt selbstständig in die Praxis
•  Der Patient kann angaben zu Beschwerden & Schmerzen machen', '1. Unfallhergang erfragen:
➔ Was ist passiert?
➔ Woran erinnert sich der Patient?
2. Beschwerden ermitteln:
➔ Wo befinden sich die Schmerzen?
➔ Gibt es weitere Symptome oder Verletzungen?
3. Untersuchung durchführen:
➔  Zustand & Verletzungen beurteilen
4. Unverträglichkeiten erfragen! Allergien fragen!
5. Schmerzmittel anbieten: Bei Bedarf ein Schmerzmittel entsprechend der Verletzungen bzw. Schmerzen (Skala 1-?) verabreichen! Siehe Lehrbuch!', '• Dem Patienten erklären, welche Nachbehandlung notwendig ist und worauf er achten sollte.', 2),
  ('Umgang mit schwierigen Patienten', '• Der Patient verhält sich unfreundlich, gereizt oder beleidigend.
• Der Patient lehnt die Behandlung ab oder reagiert aggressiv.', '1. Ruhe bewahren:
➔ Auch bei unfreundlichem Verhalten sachlich & respektvoll bleiben!
2. Gespräch führen:
➔ Dem Patienten zuhören & versuchen, den Grund für seine Reaktion zu verstehen!
3. Situation "beruhigen":
➔ Deeskalierend wirken!
4. Bei Bedarf einen Gute-Laune-Tee anbieten.
➔ Ziel ist es, die Situation zu deeskalieren & eine sichere Behandlung zu ermöglichen!', null, 3),
  ('Umgang mit Angstpatienten', '• Der Patient wirkt ängstlich, nervös oder beinahe Ohnmächtig
• Der Patient hat Angst vor Spritzen, Medikamenten oder der Behandlung selbst.', '1. Patienten beruhigen:
➔ Ruhig sprechen & Verständnis zeigen.
2. Behandlung erklären:
➔ Die einzelnen Behandlungsschritte verständlich erklären & Fragen zulassen!
3. Ablenkung anbieten:
➔ Bei Bedarf dem Patienten eine Medizinische Zigarette oder einen Gute-Laune-Tee anbieten!
4. Auf den Patienten eingehen:
➔ Die Behandlung an seine Ängste anpassen & Sicherheit vermitteln!
• Der Patient soll sich ernst genommen fühlen & die Behandlung ruhig & vertrauensvoll erleben!', null, 4)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Wundreinigung', null, 3) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Säuberung einer Wunde', '• Wunden können durch Schmutz, Staub, Erde oder andere Rückstände verunreinigt sein.', '➔ Vor der weiteren Versorgung muss die Wunde auf Verschmutzungen geprüft werden!
➔ Ein sauberes Stofftuch mit Wasser verwenden
➔ Schmutz vorsichtig von der Wunde entfernen', null, 1),
  ('Desinfektion einer Wunde', '• Jede Wunde muss vor der weiteren Versorgung Desinfiziert werden!', 'Faustregel: Lieber einmal zu viel Desinfizieren als einmal zu wenig!
➔ Das Desinfizieren einer Wunde darf auf keinen Fall vergessen werden!!
➔ Infektionsgefahr!!!
➔ Vor der Anwendung ist der Patient zu fragen ob Alkohol oder Karbol (Pflanzliche Alternative) benutzt werden darf!
➔ Desinfektion vorsichtig auf die Wunde auftragen
➔ Bei Natives darf kein Alkohol verwendet werden! Karbol ist die Pflanzliche Alternative!
➔ Ausnahme: Sollte ein Native sagen das Alkohol in Ordnung ist, darf dieser zur Desinfektion benutzt werden!', null, 2),
  ('Spülen einer Wunde', '• Eine Wundspülung kann bei tiefen oder stark verschmutzten Wunden sowie bei Durchschüssen erforderlich sein!
• Die Notwendigkeit richtet sich nach der Art & Schwere der Verletzung!', '➔ Vor dem Spülen der Wunde, die stelle lokal mit einer Kokainspritze betäuben!
-falls Patient keine Betäubung möchte, Beißriemen anbieten-

➔ Abwarten bis die betäubung wirkt!
➔ eine Spritze (ohne Nadel) mit Desinfektionmittel (Alkohol | Karbol) aufziehen und die Wunde vorsichtig durchspülen

➔ immer saubere Stofftücher zur Hand haben
(bei Durchschüssen saubere Stofftücher unterlegen!)', null, 3)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Brüche', null, 4) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Geschlossene Brüche', '• Schmerzen an der betroffenen Stelle

• Schwellung der betroffenen Stelle

• Bewegung nur eingeschränkt möglich', '1. Bruch untersuchen:
➔ Vorsichtig abtasten & prüfen, ob der Knochen richtig sitzt oder verschoben ist.

2. Schmerzen lindern:
➔ Bei Bedarf ein geeignetes Schmerzmittel geben!
➔ Bei Natives: Weidenrindentinktur | Kokainspritze.
➔ Medizinische Zigarette + Weidenrindentinktur = komplette Betäubung

3. Knochen richten:
➔Ist der Knochen verschoben, diesen vorsichtig wieder in die richtige Position bringen.

4. Schwellung behandeln:
➔Es wird vorsichtig eine geeignete Salbe aufgetragen!
➔ Ringelblumensalbe | Aloe Vera Gel | Senf-Minz salbe!

5. Bruch stabilisieren:
➔ Die betroffene Stelle bandagieren und eine Schiene anlegen.

Aufbau der Schiene:
➔ Drei Stöcke verwenden
➔ Zwei davon seitlich und einen hinten an der betroffenen Stelle anlegen.
➔ Alles mit einer Bandage festigen, damit der Bruch möglichst ruhig bleibt!
➔ Bei Rippenbrüchen wird ein Stützkorsett angelegt!
➔ Das Korsett wird von den Ärzten angelegt!', '• Nachsorge -nach jeder Behandlung-
1. geeignetes Schmerzmittel anbieten & mitgeben!
2. Den Patienten nach 3 - 4 Tagen zur Kontrolle ins Ärztehaus kommen lassen.
• Entscheidung wie der Bruch verheilt ist
3. Den Patienten darauf hinweisen, das er bei starker Schwellung früher wiederkommen soll!

• Nachbehandlung
1. Verband & gegebenenfalls Stützkorsett entfernen.
2. Den Bruch kontrollieren.
• Bei offenen Brüchen zusätzlich die Naht prüfen & evtl Fäden ziehen.
3. Die betroffene Stelle bei Bedarf erneut bandagieren & ruhigstellen, bis der Bruch ausreichend verheilt ist.', 1),
  ('Offene Brüche', '• Starke Schmerzen an der betroffenen Stelle

• Knochen ist sichtbar oder ragt aus der Wunde heraus

• Wunde blutet', '1. Schmerzen lindern:
➔ Es wird ein geeignetes Schmerzmittel angeboten!
➔ Bei Natives: Weidenrindentinktur | Kokainspritze
➔ Medizinische Zigarette + Weidenrindentinktur = komplette Betäubung!
2. Wunde reinigen:
➔ Schmutz & Blut vorsichtig entfernen & die Wunde desinfizieren.
➔ Patient fragen ob man Alkohol, Jod oder Karbol (Pflanzliche Alternative) verwenden darf!
3. Blutung stillen:
➔ Die Blutung wird vorsichtig versorgt, ohne zusätzlichen Druck auf den herausragenden Knochen auszuüben!
4. Knochen versorgen:
➔ Knochen vorsichtig wieder in die richtige Position bringen & danach unnötige Bewegungen vermeiden!
5. Verletzung erneut untersuchen: erneut Prüfen, ob weitere Verletzungen vorhanden sind.
➔ Sollten Innere Verletzungen vorhanden sein, mit einem Seidenfaden nähen oder kauterisieren (ausbrennen)
6. Die Wunde wird erneut gereinigt & desinfiziert!
7. Die Wunde wird mit einem Stofffaden vernäht und um die Wundränder der Naht wird Salbe auftragen
➔ Aktivkohle-Salbe
8. Bruch stabilisieren: Die betroffene Stelle wird mit einer Schiene oder einem Stützkorsett ruhig gestellt!

Aufbau der Schiene:
➔ Drei Stöcke verwenden
➔ Zwei davon seitlich und einen hinten an der betroffenen Stelle anlegen.
➔ Alles mit einer Bandage festigen, damit der Bruch möglichst ruhig bleibt!
➔ Bei Rippenbrüchen wird ein Stützkorsett angelegt!
➔ Das Korsett wird von den Ärzten angelegt!', '• Nachsorge -nach jeder Behandlung-

1. geeignetes Schmerzmittel anbieten & mitgeben!

2. Den Patienten nach 3 - 4 Tagen zur Kontrolle ins Ärztehaus kommen lassen.

3. Den Patienten darauf hinweisen, die Wunde sauber zu halten und sich bei Entzündungszeichen oder anderen Auffälligkeiten früher im Ärztehaus zu melden.

Nachbehandlung:

1. Verband und gegebenenfalls Stützkorsett entfernen.

2. Den gebrochenen Knochen & die Wunde kontrollieren!
➔ Bei einer genähten Wunde auch die Naht & die Fäden prüfen!

3. Die betroffene Stelle erneut bandagieren & ruhigstellen, bis sie ausreichend verheilt ist!', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Pferdetritte', null, 5) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Tritt gegen den Kopf', '• Schmerzen im Kopfbereich

• Platzwunde
 (siehe Behandlung Platzwunde)

• Hämatome
 (siehe Hämatome)', 'Wichtig: Zuerst prüfen, ob eine Gehirnerschütterung vorliegt!

Schmerztherapie:
➔ Bei leichten, nicht sichtbaren Blutungen können ASS-Tabletten (Acetylsalicylsäuretabletten) eingesetzt werden.
➔ Bei starken, anhaltenden Schmerzen kann eine Morphintablette angeboten werden.

Kleinere Platzwunde | Muss nicht zwingend genäht werden!
➔ Wunde mit Alkohol | Karbol desinfizieren & die Blutung durch vorsichtigen Druck stillen.
➔ Wunde untersuchen und einen Schafgarbensalben-Verband mit etwas Druck verwenden.
➔ Wunde anschließend verbinden.

Größere Platzwunde | Muss genäht werden!
1. Wunde reinigen, desinfizieren und die Blutung anschließend mit Druck versuchen zu stillen.
2. Die Wunde wird bei Bedarf örtlich mit einer Kokainspritze betäubt.
➔ Sollte der Patient die betäubung ablehnen, kann alternativ ein Beißriemen angeboten werden!
3. Die Wunde wird mit einem Stofffaden vernäht.
4. Aktivkohle-Salbe vorsichtig auftragen.
5. Wunde verbinden

Normales Hämatom
1. Den Bereich säubern & anschließend mit Senf Minz-Salbe | Ringelblumen Salbe oder Aloe Vera Gel einreiben
2. Es wird nur eine Bandage angelegt wenn sich das Hämatom unter der Kleidung befindet um diese nicht schmutzig zu machen.', 'Nachsorge -nach jeder Behandlung-

1. Verband kontrollieren & bei Bedarf täglich wechseln.

2. Der Patient sollte nach 3-4 Tagen zur Kontrolle ins Ärztehaus kommen.

Nachbehandlung

1. Nach 3-4 Tagen prüfen, wie die Wunde verheilt ist, & gegebenenfalls können die Fäden gezogen werden.

2. Bei Verschlimmerung nochmals 1-2 Tage warten & erneut untersuchen.', 1),
  ('Tritt gegen den Oberkörper', '• Schmerzen im Brust oder Rückenbereich

• Schwellung oder Druckschmerz

• Eingeschränkte Beweglichkeit

• Hämatom
• siehe Hämatome

• Mögliche Brüche von Rippen, Schlüsselbein oder anderen Knochen!', '1. Atmung kontrollieren!
➔ Den Patienten auffordern, ruhig & gleichmäßig zu atmen.
➔ Auf Atemnot, starke Schmerzen oder auffällige Atemgeräusche achten!
➔ knistert oder pfeift es beim Atmen, könnte eine Rippe die Lunge durchstoßen haben!
➔ Falls der Patient hustet: Stofftuch vor den Mund halten. Sollte Blut ausgehustet werden ist ein Operativer Eingriff nötig!

2. Normales Hämatom
➔ siehe bei Abschnitt Hämatom

3. geschlossener Bruch
➔ siehe bei Abschnitt Brüche

Aufbau der Schiene:
➔ Drei Stöcke verwenden
➔ Zwei davon seitlich und einen hinten an der betroffenen Stelle anlegen.
➔ Alles mit einer Bandage festigen, damit der Bruch möglichst ruhig bleibt!
➔ Bei Rippenbrüchen wird ein Stützkorsett angelegt!
➔ Das Korsett wird von den Ärzten angelegt!', '• Bei einem Hämatom:
➔ siehe Abschnitt „Hämatom“

• Bei einem geschlossenen Bruch:
➔ siehe Abschnitt „Geschlossene Brüche“', 2),
  ('Tritt im Magenbereich | Bauchraum', '• Schmerzen im Bauchraum, besonders bei Druck

• Schwellung oder Verhärtung des Bauches
➔ dies könnte ein Hinweis auf innere Verletzungen sein.

• Hämatom oder sichtbare Verletzungen

• Mögliche innere Verletzungen, beispielsweise an Magen oder Darm

• Weitere Beschwerden wie Übelkeit, Erbrechen oder Kreislaufprobleme', '1. Zustand des Patienten prüfen!
➔ Den Patienten nach Stärkte & Ort der Schmerzen fragen.
➔ Den Bauch vorsichtig untersuchen & auf Schwellungen, Verhärtungen & Druckschmerz achten!
➔ Auf Anzeichen innerer Verletzungen achten, insbesondere bei starken oder zunehmenden Schmerzen!

2. Schmerztherapie:
➔ Bei leichten Schmerzen ohne Hinweise auf innere Verletzungen kann eine Weidenrindentinktur verabreicht werden.
➔ Bei starken Schmerzen und Verdacht auf innere Verletzungen den Patienten sorgfältig untersuchen und gegebenenfalls eine Morphintablette anbieten.
➔ Bei Natives: Brennesseltinktur als Alternative!
Patient husten lassen und Stofftuch über den Mund halten.  Falls Blut kommt, ist das ein Hinweis auf innere Verletzungen und kann zur OP führen.
Bei kleinsten Anzeichen von innernen Verletzungen, den unteren Bauchraum abtasten. Sollte dieser extrem verhärtet sein dann ist von einer inneren Blutung auszugehen.
Diese kann nur durch eine Operation gestoppt werden.
➔ Siehe Operation allg.

Normales Hämatom
1. Den Bereich mit Senf Minz-Salbe | Ringelblumen Salbe oder Aloe Vera Gel vorsichtig einreiben.
2. Eine Bandage wird nur angelegt wenn sich das Hämatom direkt unter der Kleidung befindet, um die Kleidung nicht zu verschmutzen!', '• Bei einem Hämatom:
➔ siehe Abschnitt „Hämatom“

• Sollte es zu einer Operation kommen:
➔ siehe „Operationen allgemein“', 3)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Blutergüsse | Hämatome', null, 6) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Normales Hämatom', '• Blut sammelt sich unter der Haut im Gewebe an.

• Die betroffene Stelle ist druckempfindlich & kann schmerzen.

• Sichtbare Verfärbung, beispielsweise:
➔ blau, gelb oder grün', '1. Betroffene Stelle untersuchen:
➔ Prüfen, wo sich das Hämatom befindet & wie groß es ist.
2. Salbe auftragen:
➔ Den Patienten mit einbeziehen & fragen welche Salbe er bevorzugt.
➔ Ringelblumensalbe | Aloe Vera Gel oder Senf-Minz Salbe stehen zur auswahl.
3. Bei Bedarf bandagieren:
➔ Einen Verband nur dann anlegen, wenn er notwendig ist, beispielsweise um die Kleidung vor verschmutzung zu schützen.', 'Nachsorge -nach jeder Behandlung-
1. Den Verband nach 1-2 Tagen wechseln, sofern einer angelegt wurde.
2. Nach 3 Tagen kann der Verband komplett weg gelassen werden.

Nachbehandlung:
• bei gewürgten Patienten:
• Bei Bedarf einen Tee anbieten.
• Den Tee mit dem Hinweis mitgeben, ihn morgens & abends einzunehmen.', 1),
  ('Schwarzes Hämatom', '• Blut sammelt sich unter der Haut im Gewebe an.

• Die betroffene Stelle ist druckempfindlich & kann schmerzen.

• Sichtbare dunkle Verfärbung durch geronnenes Blut
➔ Schwarze verfärbung!', '1. Betäubung vorbereiten:
➔ Die betroffene Stelle örtlich mit einer Kokainspritze betäuben.
➔ Bei Natives: Weidenrindentinktur
2. Wunde öffnen:
➔ Stelle desinfizieren und mit einem Skalpell vorsichtig öffnen.
3. Blutgerinnsel entfernen:
➔ Das geronnene Blut vorsichtig mit einem Messer entfernen oder ausdrücken.
4. Wunde reinigen:
➔ Die Wunde gründlich reinigen, ausspülen & desinfizieren! -Alkohol | Jod oder Karbol-
➔ Vor dem Desinfizieren nachfragen was dafür benutzt werden darf!
➔ ggf. Schafgarbensalbe in die Wunde geben.
5. Wunde verschließen:
➔ Die Wunde wird mit einem Stofffaden vernäht.
➔ Anschließend wird eine Aktivkohle Salbe aufgetragen.
6. Wunde verbinden:
➔ Zum Schluss wird eine Bandage angelegt!', 'Nachsorge -nach jeder Behandlung-

1. Verband täglich wechseln!

2. Den Patienten nach 3-4 Tagen zur Kontrolle & gegebenenfalls zum Fädenziehen wiederkommen lassen.

Nachbehandlung

1. Nach 3-4 Tagen kontrollieren, ob die Wunde gut verheilt ist, & gegebenenfalls die Fäden ziehen.

2. Bei verschlimmerung oder neuen Beschwerden den Patienten bitten, umgehend wieder ins Ärztehaus zu kommen.', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Kopfverletzungen', null, 7) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Gehirnerschütterung', '• Kopfschmerzen

• Übelkeit

• Lichtempfindlichkeit

• Doppelbilder

• Schwindel

• Verwirrtheit', '1. Kopf untersuchen:
➔ Den Kopf auf Verletzungen, Beulen & Platzwunden untersuchen. Sichtbare Wunden reinigen & versorgen.
2. Kontrollfragen stellen:
➔ Prüfen, ob der Patient einfache Fragen richtig beantworten kann. Falsche oder ausbleibende Antworten können auf eine Gehirnerschütterung hinweisen.
3. Arnika-Lavendel-Tinktur anwenden:
➔ Die Tinktur auf die Stirn auftragen. Bei einer Gehirnerschütterung keine Morphintablette, sondern bei Bedarf ASS geben.
4. Dem Patient ein kühles Tuch auf die Stirn legen & ihn bitten, sich ein paar minuten auszuruhen.
5. Kontrollfragen wiederholen:
➔Die Fragen nach einer gewissen Zeit erneut stellen. Kann der Patient sie weiterhin nicht richtig beantworten, erneut Arnika-Lavendel-Tinktur auftragen & den Zustand weiter beobachten.
➔Kann der Patient die Fragen beantworten ist ein Abklingen der Gehirnerschütterung erkennbar.
6. Dem Patienten beim Aufstehen & Verlassen des Ärztehauses helfen, wenn er noch unsicher auf den Beinen ist.

Beispiel Fragen:
  ➔  einfache Rechenaufgabe
  ➔  Welche Tageszeit ist es ungefähr?
  ➔   Wo befinden wir uns gerade?', 'Nachsorge -nach jeder Behandlung-

1. Den Patienten darauf hinweisen, sich bei zunehmenden Kopfschmerzen, Schwindel, Übelkeit oder anderen Beschwerden sofort wieder im Ärztehaus vorzustellen!

2. Am nächsten bzw. am übernächsten Tag eine Nachkontrolle durchführen.

Nachbehandlung

1. Die Verletzung erneut kontrollieren

2. Prüfen, ob der Patient die Kontrollfragen wieder richtig beantworten kann

3. Bei einer deutlichen Verbesserung kann die Behandlung abgeschlossen werden.

4. Bei einer Verschlechterung muss der Patient erneut untersucht werden.', 1),
  ('Platzwunde', '• Häufig an gespannten Hautpartien

• Starke Blutung möglich

• Haut ist sichtbar aufgerissen

• Wundränder können weit auseinanderstehen', 'Kleinere Platzwunde | Muss nicht zwingend genäht werden!
1. Blutung stillen:
➔ Mit einem sauberen Stofftuch vorsichtig Druck auf die Wunde ausüben
2. Wunde reinigen:
➔ Die Wunde vorsichtig mit klarem Wasser säubern & anschließend desinfizieren!
(Vorher fragen was an desinfektion benutzt werden darf!)
3. Wunde versorgen:
➔ Schafgarbensalbe auftragen, einen Verband anlegen & die Wunde verbinden.
4. Naht prüfen:
➔ Eine kleinere Platzwunde muss nicht zwingend genäht werden. Entscheidend ist, wie weit die Wundränder auseinanderstehen!

Bei tieferer Platzwunde
1. Blutung mit Druck stoppen oder abbinden!
 ➔ anschließend Wunde säubern & desinfizieren (Alkohol | Jod | Karbol)
(Vorher fragen was an desinfektion benutzt werden darf!)
2. Örtlich betäuben (Kokainspritze) (falls nicht gewünscht Beißriemen anbieten)
➔ Wunde vernähen & anschließend mit Aktivkohle-Salbe versorgen!
3. Wunde verbinden', 'Nachsorge -nach jeder Behandlung-

1. Den Patienten darauf hinweisen, sich in den nächsten Tagen körperlich zu schonen.

2. Den Verband bei Bedarf selbst wechseln oder erneut ins Ärztehaus kommen, falls man dies nicht selbst schafft oder kann.

3. Den Patienten informieren, dass er sich bei Schmerzen, Entzündungsanzeichen oder einer allgemeinen Verschlechterung erneut im Ärztehaus vorstellen soll.

4. Nach 3-4 Tagen ist eine Nachkontrolle mit evtl Fäden ziehen vorgesehen.

Nachbehandlung

1. Verbände zum wechseln & Aloe Vera Gel bzw Aktivkohle-Salbe zum selbstständigen "behandeln" mitgeben.

2. Nach 3-4 Tagen die Wunde kontrollieren & Fäden ziehen.', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Giftschlangenbisse', null, 8) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Schlangenbiss', '• Schwarz vor Augen

• Schwindelgefühle

• Pulsierende Schmerzen

• Übelkeit

• in schweren Fällen Bewusstlosigkeit', '1. Gegengift verabreichen:
➔ Dem Patienten das vorgesehene Schlangenantidot geben.
2. Bissstelle untersuchen:
➔ Die Bissstelle auf Schwellungen, Verfärbungen & weitere Auffälligkeiten untersuchen.
3. Wunde reinigen:
➔ Die Bissstelle vorsichtig säubern & desinfizieren.
➔ Bei Natives: Karbol statt Alkohol! (außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
4. Wunde versorgen:
➔ Nach der Reinigung & Desinfektion, eine Saugglocke über die Wunde stülpen & das Gift "raus ziehen".
➔ Anschließend aktivkohle-salbe auftragen & die Bissstelle mit einem Verband umwickeln.', 'Nachsorge -nach jeder Behandlung-

1. Aktivkohle-Salbe zur vorbeugung von Entzündungen mitgeben
2. Den Patient darauf hinweisen, die Wunde sauber & trocken zu halten
3. Bei zunehmenden Schmerzen, Schwellungen, Entzündungsanzeichen oder anderen Beschwerden eine sofortige Wiedervorstellung empfehlen!
4. Eine Nachkontrolle nach 3-4 Tagen vereinbaren.

Nachbehandlung:

1.Kontrollieren, ob die Bissstelle gut verheilt ist.
2. Den Verband bei Bedarf erneuern & gegebenenfalls die Wunde erneut mit Knoblauch-Ingwer Salbe einreiben.
3. Bei guter Heilung kann der Verband entfernt werden.', 1)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Schussverletzungen', null, 9) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Streifschuss', '• Blutende Wunde, meist an der Außenseite von Arm, Bein oder Ohr

• Haut & Gewebe sind durch das Geschoss verletzt worden

• Schmerzen & mögliche Schwellung der betroffenen Stelle', '1. Blutung stillen:
➔ Die Blutung durch direkten Druck oder Abbinden stoppen.
2. Wunde reinigen:
➔ Die Wunde säubern & desinfizieren.
➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!
(Außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
3. Innere Verletzungen ausschließen:
➔ Prüfen, ob das Geschoss möglicherweise innenliegendes Gewebe verletzt hat.
➔ Wenn innere Verletzungen vorhanden sind, mit Seidenfaden nähen oder Kauterisieren
➔ Bei Kauterisierung und Nähen der Wunde die Stelle vorher lokal oder vollständig betäuben!
4. Wunde versorgen:
➔ Je nach Größe & Tiefe wird die Wunde äußerlich vernäht!
5. Naht versorgen:
➔ Aktivkohle-Salbe um die Naht herum auftragen
6. Verband anlegen:
➔ Die Wunde wird mit einem sauberen Verband abgedeckt!', 'Nachsorge -nach jeder Behandlung-

1. Der Patient erhält bei Bedarf Schmerzmittel und Aktivkohle-Salbe um die Wunde für die nächsten 2 Tage selbst zu versorgen.
2. Die Wunde muss bei Selbstversorgung mit klarem Wasser gereinigt , mit Aktivkohle-Salbe vorsichtig eingerieben und neu bandagiert werden.
 (ggf. Aloe Vera Gel)
3. Die Wunde wird nach 3-4 Tagen nachkontrolliert und auf Infektionen geprüft.
➔ Sollte alles soweit gut verheilt sein, können die Fäden gezogen werden.

Nachbehandlung:
1. Den Verband vorsichtig entfernen.
2. Wunde und Naht kontrollieren.
3. Patient fragen ob er Schmerzmittel möchte ggf. kann die Stelle auch lokal betäubt werden.
4. Wenn die Wunde gut verheilt ist, werden die Fäden vorsichtig aufgeschnitten und mit einer sterilisierten Pinzette entfernt.
5. Bei Bedarf erneut Aktivkohle Salbe auftragen & einen frischen Verband anlegen.
6. Dem Patienten mitteilen, das er den Verband nach 1-2 Tagen ablegen darf.', 1),
  ('Durchschuss', '• Blutende Ein- & Austrittswunde

• Schmerzen im Bereich der Verletzung

• Mögliche innere Verletzungen durch das Geschoss', '1. Blutung stillen:
➔ Die Blutung durch direkten Druck oder Abbinden stoppen.
2. Wunde reinigen:
➔ Die ein- & austrittsstelle vorsichtig säubern & desinfizieren!
➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!
(Außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
3. Betäubung & prüfen auf innere Verletzungen:
➔ Stelle Lokal betäuben & prüfen ob innenliegendes Gewebe oder Organe verletzt wurden.
➔ Sollten innere Verletzungen vorhanden sein, Kauterisieren!
➔ Sind keine inneren Verletzungen vorhanden, die Wunden mit einem Stofffaden zunähen.
4. Salbe auftragen:
➔ Schafgarbensalbe oder Aktivkohle Salbe um die Naht herum auftragen.
5. Verband anlegen:
➔ Es wird ein sauberer Verband um die Wunden herum angelegt!

Bei inneren Verletzungen: (Kauterisieren):
1. Die  Blutung durch direkten Druck oder Abbinden stillen
2.  Stelle Lokal betäuben oder ggf. andere Betäubung anbieten
3.  Wunde(n) Säubern und mit Alkohol desinfizieren.
➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!
(Außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
4.  Kauterisierung durchführen.
➔ Mit einem heißen Draht oder Messer!
5. Schafgarbensalbe vorsichtig in die Wunde "packen"
6. Die Wunde äußerlich mit einem Stofffaden vernähen.
7. Aktivkohle-Salbe auftragen & eine Bandage anlegen!', 'Nachsorge -nach jeder Behandlung-

1. Der Patient erhält bei Bedarf Schmerzmittel und Aktivkohle-Salbe um die Wunde für die nächsten 2 Tage selbst zu versorgen.
2. Die Wunde muss bei Selbstversorgung mit klarem Wasser gereinigt , mit Aktivkohle-Salbe vorsichtig eingerieben und neu bandagiert werden.
3. Die Wunde wird nach 3-4 Tagen nachkontrolliert und auf Infektionen geprüft.
➔ Sollte alles soweit gut verheilt sein, können die Fäden gezogen werden.

Nachbehandlung:

1. Den Verband vorsichtig entfernen.
2. Wunde und Naht kontrollieren.
3. Patient fragen ob er Schmerzmittel möchte ggf. kann die Stelle auch lokal betäubt werden.
4. Wenn die Wunde gut verheilt ist, werden die Fäden vorsichtig aufgeschnitten und mit einer sterilisierten Pinzette entfernt.
5. Bei Bedarf erneut Aktivkohle Salbe auftragen & einen frischen Verband anlegen.
6. Dem Patienten mitteilen, das er den Verband nach 1-2 Tagen ablegen darf.', 2),
  ('Steckschuss', '• Stark blutende Wunde

• Keine Austrittswunde

• Die Kugel steckt noch in der Wunde', '1. Wunde reinigen:
➔ Die Wunde vorsichtig säubern & desinfizieren.
➔ Bei Natives wird Karbol anstelle von Alkohol verwendet!
(Außer es wird ausdrücklich gesagt das Alkohol in Ordnung ist!)
➔ bei sehr starken Schmerzen kann eine Weidenrindentinktur, ein Gute-Laune-Tee oder eine Morphin Tbl. gegeben werden.
➔ Alternativ zur Morphin Tablette ist die Brennnesseltinktur für Natives anzubieten!
2. Die Wunde wird lokal betäubt.
3. Prüfen, ob Munitionsrückstände in der Wunde stecken und die Rückstände mit einem Wundspreizer und einer Pinzette entfernen.
➔ Sollte es nötig sein, wird das Geschoss operativ entfernt!
   (Operationen erst ab Assistenzarzt mit begleitung oder unter Anleitung auch als Student!)
4. Bei starker Blutung nach der entfernung der Munitionsrückstände, diese durch direkten Druck oder "Abbinden" versuchen zu stoppen. Gegebenenfalls Kauterisieren!
5. Noch einmal auf innere Verletzungen kontrollieren & die Wunde erneut säubern & desinfizieren!
6. Schafgarbensalbe vorsichtig in die Wunde "packen" & die Wunde anschließend mit einem Stofffaden vernähen.
7. Aktivkohle-Salbe um die Wunde herum auftragen
8. Bandage anlegen', 'Nachsorge -nach jeder Behandlung-

1. Der Patient erhält bei Bedarf Schmerzmittel und Aktivkohle-Salbe um die Wunde für die nächsten 2 Tage selbst zu versorgen.
2. Die Wunde muss bei Selbstversorgung mit klarem Wasser gereinigt , mit Aktivkohle-Salbe vorsichtig eingerieben und neu bandagiert werden.
3. Die Wunde wird nach 3-4 Tagen nachkontrolliert und auf Infektionen geprüft.
➔ Sollte alles soweit gut verheilt sein, können die Fäden gezogen werden.

Nachbehandlung:

1. Den Verband vorsichtig entfernen.
2. Wunde und Naht kontrollieren.
3. Patient fragen ob er Schmerzmittel möchte ggf. kann die Stelle auch lokal betäubt werden.
4. Wenn die Wunde gut verheilt ist, werden die Fäden vorsichtig aufgeschnitten und mit einer sterilisierten Pinzette entfernt.
5. Bei Bedarf erneut Aktivkohle Salbe auftragen & einen frischen Verband anlegen.
6. Dem Patienten mitteilen, das er den Verband nach 1-2 Tagen ablegen darf.', 3),
  ('Schrotschuss', '• Mehrere kleine Metallkugeln oder Splitter in der Haut

• Häufig befinden sich etwa 2-7 "splitter" in der Wunde

• Mehrere kleine Wunden statt einer einzelnen großen', '1. Stellen säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
2. vorher örtlich betäuben, Position aller kleinen Schrotsplittern feststellen
3. Schrotsplitter mit Pinzette und/oder Spreizer entfernen
4. Wunden erneut desinfiziernen
5. in die tiefen Wunden Schafgarben-Salbe auftragen
6. bei Bedarf vernähen und auf die Naht Aktivkohle-Salbe auftragen
7. Bandagieren', 'Nachsorge (Immer nach Behandlung):
1. Eigenständiger Verbandswechsel nach 1-2 Tagen
2. Wunden immer sauber und trocken halten
3. Bei Verschlimmerung sofort in einem ÄH vorstellen
4. Nach 3-4 Tagen nochmals zur Kontrolle kommen

Nachbehandlung:
1. Verband vorsichtig entfernen
2. Wunde kontrollieren
3. Aktivkohle-Salbe auftragen
4. Verband anlegen und Patient mitteilen, dass er den Verband nach 1-2 Tagen ablegen darf', 4),
  ('Pfeilschuss', '-Pfeil steckt sichtbar im Körper
-Pfeilspitze noch im Körper
-stark blutend
-große Entzündungsgefahr', 'Normale Pfeilverletzung
1. Patient nach Betäubung fragen
2. Blutung stillen
3. Wunde genauer betrachten und Holzstiel wenn vorhanden fixieren und abbrechen
4. örtlich betäuben und Wunde desinfizieren, Wunde spreizen mit Spreizer
5. vorsichtig Spitze herausziehen
5a. Stelle säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
6. ggf. operieren falls Innere Verletzungen vorhanden
7. nach Behandlung vorsichtig zunähen
8. Aktivkohle-Salbe auftragen
9. Verband anlegen', 'Nachsorge (Immer nach Behandlung):
1. Bei Verschlimmerungen oder erneuter Blutung sofort beim nächsten Ärztehaus vorstellen
2. Wunde Sauber und trocken halten
3. Nach 3-4 Tagen zur Nachkontrolle kommen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. Ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aktivkohle-Salbe auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 5),
  ('Giftpfeil', '-Pfeil steckt sichtbar im Körper
-Pfeilspitze noch im Körper
-stark blutend
-große Entzündungsgefahr
-Vergiftungserscheinungen
-Übelkeit
-Magenkrämpfe und Magenbeschwerden
-Blassheit
-Schwindel
- stark gerötete Haut um die Wunde herum', 'Normale Pfeilverletzung
1. Patient nach Betäubung fragen
2. Blutung stillen
3. Wunde genauer betrachten und Holzstiel wenn vorhanden fixieren und abbrechen
4. Örtlich betäuben und Wunde desinfizieren, Wunde spreizen mit Spreizer
5. Pfeilspitze vorsichtig herausziehen
5a. Stelle säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
6. ggf. operieren falls Innere Verletzungen vorhanden
7. nach Behandlung vorsichtig zunähen
8. Aktivkohle-Salbe
9. Verband anlegen
Vergiftung
1. Medizinische Kohletablette verabreichen (zieht Giftstoffe aus dem Körper)
2. Das Gift eventuell mit der Saugglocke aus der Wunde ziehen.
3. Am Ende einen Kamillentee verabreichen (magenschonend)', 'Nachsorge (Immer nach Behandlung):
1. bei Verschlimmerung oder erneuter Blutung sofort beim nächsten Ärztehaus vorstellen
2. Aktivkohle-Salbe mitgeben
3. Wunde sauber und trocken halten
4. Nach 3-4 Tagen zur Nachkontrolle kommen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4.  Aktivkohle-Salbe auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann

Vergiftung
1. Kamillentee und Fenchelsalbei Tee mitgeben, zum beruhigen des Magens
2. Nach 3-4 Tagen zur Nachkontrolle in ein ÄH und bei Verschlimmerung sofortige Wiedervorstellung

Nachbehandlung:
1. Erneut Medizin verabreichen und nochmals einen Tee mitgeben', 6),
  ('Brandpfeil', '- sichtbarer verkohlter Pfeilstiel
- Pfeilspitze noch im Körper
- Schmerzen
- Blasenbildung (ab 2ten Grad)
- Schwellung
- Hautverlust
- verschmorte Kleidung', '1. Patient mit Äther betäuben
2. Wunde genauer betrachten und verkohlten Holzstiel wenn vorhanden fixieren und abbrechen
3. örtlich betäuben und Wunde desinfizieren, Wunde spreizen mit Spreizer
4. Vorsichtig Spitze herausziehen
4a. Stelle säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
5. ggf. operieren, falls Innere Verletzungen vorhanden
6. nach Behandlung vorsichtig zunähen
7. Aktivkohle-Salbe auf die Nähte auftragen
Verbrennung:
1. Wunden sorgfältig reinigen und desinfizieren
2. verkohltes Gewebe mit sauberen Wasser und Stofftuch erst einweichen und dann Gewebe vorsichtig abtragen, Wunde vernähen
3. Medizinischen Honig großflächig auftragen, auf die Naht selbst Aktivkohle-Salbe / Natives: Aktivkohle-Salbe
4. Wunde verbinden', 'Nachsorge (Immer nach Behandlung):
1. Aktivkohle-Salbe ggf. Schmerzmittel
2. Patient darauf hinweisen, dass die Wunde sauber und trocken gehalten werden muss
3. Bei Verschlimmerung oder Entzündung sofortige Wiedervorstellung empfehlen
4. Nachkontrolle nach 3-4 Tagen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4.  Aktivkohle-Salbe mitgeben
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 7),
  ('Explosionspfeil', '-zerfetzte Areale am Körper
-Gefahr des Verblutens
-Hautverlust
-zerfetzte Kleidung
- stärkste Schmerzen', '1. Patienten mit Äther betäuben
2. örtlich betäuben und Wunden säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3. offene Wunden wenn möglich vernähen
4. Salbe (siehe Medikamentenempfehlung) grosszügig auftragen
5. Wunden Verbinden', 'Nachsorge (Immer nach Behandlung):
1. Aktivkohle-Salbe und Schmerzmittel mitgeben
2. Patient darauf hinweisen die Wunde sauber und trocken zu halten.
3. Bei Verschlimmerung oder Entzündung sofortige Wiedervorstellung empfehlen
4. Nachkontrolle nach 3-4 Tagen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. Ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aktivkohle-Salbe auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 8)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Verbrennungen', null, 10) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Verbrennungen | Verbrühungen', '-Schmerzen
- stark gerötete Haut
-Blasenbildung (ab 2ten Grad)
-Schwellung
-Hautverlust
- Verschmorte Kleidung', 'Leichte Verbrennung:
1. kühle Wasserwickel zum Kühlen verabreichen
2. Wunden sorgfältig säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3. Aloe Vera Gel oder ggf. Salbe nach Medikamentenempfehlung wählen und großzügig auftragen(nur auf geschlossene Wunden)
4. Wunden Verbinden

Stärkere Verbrennung:
1. kühle Wasserwickel zum Kühlen verabreichen
2.Wunden sorgfältig säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3.verkohltes Gewebe entfernen, Wunde vernähen örtliche Betäubung (Kokainspritze)
4.Medizinischen Honig großflächig auftragen / Native Aloe Vera Gel
5.Wunde verbinden
Brandblasen werden nicht eröffnet oder vernäht! Infektionsgefahr!', 'Nachsorge (Immer nach Behandlung):
1. Aloe Vera Gel mitgeben ggf. eine medizinische Zigarette oder Weidenrindentinktur
2. Patient darauf hinweisen die Wunde sauber und trocken zu halten.
3. Bei Verschlimmerung oder Entzündung sofortige Wiedervorstellung empfehlen
4. Nachkontrolle nach 3-4 Tagen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 1),
  ('Explosionen', '-Zerfetzte Areale am Körper
-Gefahr des Verblutens
- hohe Infektionsgefahr!
-Hautverlust
-Zerfetzte Kleidung
-Schmerzen', '1. Patient mit Äther betäuben
1a.  Wasserwickel zum Kühlen verabreichen
2. Wunden säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3. tiefe Wunden mit Schafgarbensalbe behandeln
4. vernähen und Aktivkohle-Salbe auf die Naht geben
5. Wunden Verbinden', 'Nachsorge (Immer nach Behandlung):
1. Aktivkohle-Salbe mitgeben ggf. Schmerzmittel
2. Patient darauf hinweisen die Wunde sauber und trocken zu halten.
3. Bei Verschlimmerung oder Entzündung sofortige Wiedervorstellung empfehlen
4. Nachkontrolle nach 3-4 Tagen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Verletzungen durch Tiere', null, 11) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Tierbiss', '-Schmerzen
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- zerfetzte Kleidung
- oberflächliche bis tiefe Wunden', '1. Wunde säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
2. Blutung stillen (bei starker Blutung kautarisieren und nochmals desinfizieren, Schafgabensalbe)
3. Wunde vernähen (wenn die Haut sehr zerfetzt ist kauterisieren) siehe auch allg. Operationen
4. Aktivkohle-Salbe auftragen und bandagieren', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält eine Aktivkohle-Salbe zur Pflege
3. 3-4 Tage zur Nachkontrolle mit ggf. Fädenziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 1),
  ('Kratzspuren', '-Schmerzen
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- zerfetzte Kleidung', '1. Wunde betrachten ggf. Blutung stoppen
2. säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
3. Je nach Wundgrad behandeln

Wundgrad 1: oberflächliche Wunde-> Ringelblumensalbe auftragen
Wundgrad 2: tiefe Kratzwunde -> Desinfizieren, nähen, Aktivkohle-Salbe auftragen und verbinden
entzündete Wunden: Aktivkohle-Salbe auftragen', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält ein Aktivkohle-Salbe zur Pflege
3. nach 3-4 Tagen zur Nachkontrolle und ggf. zum Fädenziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 2)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Schnitt- und Stichverletzungen', null, 12) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Schnittverletzung', '-Schmerzen
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- zerfetzte Kleidung', '1. Wunde säubern und desinfizieren/spülen (Alkohol/Jod/Karbol)
2. Wunde untersuchen und ggf. nähen.
3. Aktivkohle-Salbe auftragen', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält eine Aktivkohle-Salbe zur Pflege
3. 3-4 Tage zur Nachkontrolle mit ggf. Fäden ziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 1),
  ('Stichverletzung', '-Schmerzen
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- zerfetzte Kleidung', '1. Blutung stillen (Druck oder Abbindung)
2. Wunde(n) säubern und desinfizieren/spülen (Alkohol/Jod/Karbol)
3. Auf innere Verletzungen untersuchen. Wenn ja nähen (Seidenfaden) oder kauterisieren
3.1 Bei Kauterisierung und Nähen vorher lokal oder vollständig betäuben
4. Wunde vernähen
5. Salbe auftragen
6. Bandage anlegen', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält eine Aktivkohle-Salbe zur Pflege
3. 3-4 Tage zur Nachkontrolle mit ggf. Fäden ziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. Ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 2),
  ('Schnittverletzung mit steckendem Gegenstand', '-Schmerzen
- sichtbar steckender Gegenstand
-Verletzung des Gewebes
-mittlere bis starke Blutungen
- Zerfetzte Kleidung', '1. Messer stabilisieren, danach  Patient oder Wunde lokal betäuben
2. Wunde säubern und desinfizieren/spülen (Alkohol/Jod/Karbol)
3. Wunde wenn nötig etwas erweitern um Gegenstand ohne weitere Verletztungen herauszuziehen
4. Messer langsam rausziehen
5. auf innere Verletzungen untersuchen.  Wenn ja nähen (Seidenfaden) oder kauterisieren
6. Wunde vernähen
7. Salbe auftragen (siehe Medikamentenempfehlung) und Bandage anlegen', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel je nach Bedarf mitgeben
2. Der Patient erhält ein Aktivkohle-Salbe zur Pflege
3. 3-4 Tage zur Nachkontrolle mit ggf. Fäden ziehen

Nachbehandlung:
1. Verband abnehmen
2. Nähte und Wunde kontrollieren
3. Ggf. Fäden ziehen oder bei Verschlimmerung Wunde nach Entzündung behandeln
4. Aloe-Vera-Gel auftragen
5. Verbinden und sagen, dass er nach 3 Tagen den Verband ablegen kann', 3)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Sonstige Krankheitsbilder', null, 13) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Erkrankungen des Magen-Darm-Traktes
z.B. Alkohol- oder Lebensmittelvergiftung (nach Verzehr von Fliegenpilzen, zu viel Alkohol)', '- Durchfall
- Übelkeit
- Erbrechen
- Schwindel', '- Patient bei Vergiftung erst Medizin verabreichen und zum Erbrechen bringen (Eimer bereit halten)
- Bei Durchfall und Erbrechen medizinische Kohletablette verabreichen und Tee anbieten', 'Nachsorge: (Immer nach der Behandlung):
1. Aktivkohle-Tabletten und/oder Medizin mitgeben
2. Tee mitgeben
3. Auf ausreichende Trinkmenge hinweisen

Nachbehandlung:
- Wiedervorstellung nur notwendig, wenn die Symptome nicht besser werden. Nochmals wie gehabt vorgehen', 1),
  ('Nasenbluten und ggf. Nasenbruch', '- stark blutende Nase
- Schmerzen
- Nase sichtbar verschoben
- bei zu großem Blutverlust Schwindel', '- Blutung stillen (2 saubere Stoffstreifen vorsichtig in die Nase stopfen
- etwas Kaltes in den Nacken legen
- Schmerzmittel anbieten (Kein ASS! und kein med. Schnupftabak!)
- warten bis Blutung aufhört

- bei Bruch:
- siehe oben
- Pat. Beißriemen anbieten, tief einatmen lassen. Auf 3 ausatmen lassen und in diesem Moment Nase wieder richten (Pat. könnte kurz schwindelig werden)
- Aloe-Vera-Gel auf den Nasenrücken auftragen', 'Nachsorge:
- Schmerzmittel und Stofftücher mitgeben
- Aloe-Vera-Gel mitgeben
- Pat. darauf hinweisen, dass er die nächsten 3-4 Tage langsam machen soll.
- Wiedervorstellung nur nötig, wenn Blutung erneut auftritt. Dann wie gehabt vorgehen.', 2),
  ('Verletzungen durch Elektrizität | Blitzeinschläge', '- Verbrennung der Ein- und     Austrittswunde
- Verwirrtheit/Schwindel/Aufregung
- unregelmäßiger/erhöhter Puls
-  starke (Kopf)Schmerzen
- Taubheitsgefühl der Gliedmaßen
- Ohnmacht', '- Erfragen der Symptome und Allergien
- Schmerzmittel verabreichen
- nach der Ein- und Austrittswunde suchen
- Wunde säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
- medizinischen Honig auftragen
- Puls fühlen und Herz abhören (wenn unregelm. muss der Patient die nächsten Tage ruhen
- Patienten beruhigen. Falls verwirrt Arnika-Lavendel-Tinktur auftragen', '- die Wunden sauber und trocken halten (med. Honig und Verband mitgeben)
- der Patient soll sich die nächsten 3-4 Tage körperlich schonen
- auf ausreichende Flüssigkeitsaufnahme achten
- sofortige Wiedervorstellung in einem der ÄH bei Verschlechterung oder bei erneutem Auftreten der Symptome', 3),
  ('Verschlucken von Fremdkörpern', '- Patient hat starke Atemnot (japst)
- starker Husten und Würgereiz
- Patient läuft ggf. blau an
- kann kaum sprechen
- Halsschmerzen/Schluckbeschwerden', '- Patient soll sich nach vorne beugen
- Eimer nehmen falls der Pat. erbrechen muss
- Arzt soll dem Pat. zwischen die Schulterblätter klopfen bist Fremdkörper rauskommt
- anschließend Pat. einen warmen Tee anbieten, Hustensaft oder ein Bonbon
- Pat. unter Beobachtung stellen, bis es ihm sichtlich wieder gut geht', '- Tee mitgeben
- auf ausreichende Flüssigkeitszufuhr achten', 4),
  ('Ausgerenkte Gelenke', '- sichtbare Fehlstellung des Gelenks
- starke Schmerzen  und Bewegungsunfähigkeit
- kaum Gefühl bzw. Kribbeln der betroffenen Gliedmaße', '- Patient sichten: ist der eine Arm länger als der andere? Dann ist die Schulter ausgerenkt
- Erfragen der Symptome und Allergien und dementsprechend  Schmerzmittel verabreichen
- betroffenes Gelenk vorsichtig abtasten. Erfühlen, ob Gelenk noch in der Gelenkpfanne sitzt. (in diesem Fall nein)
- Beißriemen oder Kokainspritze anbieten
- Mit gezieltem Zug und Druck das Gelenk wieder in richtige Position bringen. (z.B. Pat. einatmenlassen, bei 3 ausatmen lassen und in dem Moment Gelenk einrenken
- wenn Gelenk wieder auf richtiger Position mit Salbe einreiben und ruhig stellen. (Schulterschlaufe, Bandage oder Tuch zum fixieren)', 'Nachsorge: (immer nach Behandlung)
- Pat. Salbe (siehe Medi-Empf) mitgeben
- körperliche Schonung für die nächsten 3-4 Tage
- Tragen der Bandage/Armschlinge usw. empfohlen
- sofortige Wiedervorstellung in einem der ÄH falls wieder Schmerzen auftreten oder das Gelenk erneut aus der Pfanne springt
Nachbehandlung:
- soll nach 3-4 Tagen zur Kontrolle kommen, ob Gelenk wieder richtig sitzt. Bandage/Schiene usw. kann abgenommen werden.', 5),
  ('Wasser in Lunge', '-Husten
-Lunge hört sich beim Abhören belegt an
- Patient bekommt schlecht Luft/Atemnot', '1. Lunge von vorne und von hinten abhören. Mehrfach ein- und ausatmen lassen.
2.Patienten vorsichtig zwischen die Schulterblätter klopfen
2. Seitenlage
3. Wasser aushusten lassen (Medizin verabreichen bis der Patient sich erbricht)', 'Nachsorge (Immer nach Behandlung):
1. Lunge erneut abhören, ob das Wasser komplett ausgehustet wurde
2. Patient darauf hinweisen, dass er sich nochmal im ÄH vorstellen soll, wenn er erneut Atemnot oder Husten hat.
3. ggf. Hustensaft mitgeben zur Verbesserung des Hustens

Nachbehandlung:
1. Sollte Patient wieder kommen nochmals kontrollieren und erneut Hustensaft mitgeben für Morgens und Abends', 6),
  ('Schwindel, Magen- und Herz-Kreislauf-Beschwerden', '-Übelkeit
-Magenkrämpfe und Magenbeschwerden
-Blassheit
-Schwindel', '1. Patient fragen was er gemacht hat
2. Genau erklären lassen was für Probleme er genau hat
3. Patient Medizin verabreichen und Eimer holen, da er sich übergeben könnte
4. Am Schluss der Behandlung einen Tee geben', 'Nachsorge (Immer nach Behandlung):
1. Kamillentee, Minztee oder Fenchelsalbei Tee mitgeben
2. Bitten nach 3-4 Tagen zur Nachkontrolle zu kommen und bei Verschlimmerung sofort im ÄH vorstellen. Patient darauf hinweisen, dass er ausreichend Flüssigkeit und Nahrung zu sich nehmen soll
Nachbehandlung:
1. Kontrolle ob alles wieder in Ordnung ist, Patienten dann entlassen', 7),
  ('Vergiftungen', '-Vergiftungserscheinungen
-Übelkeit
-Magenkrämpfe/Schmerzen
-Blassheit
-Schwindel', '1. Patient fragen was er getrunken oder gegessen hat
2. Patient unter Beobachtung halten
3. Patient Medizin verabreichen damit er sich übergibt
4. Am Ende einen Kamillentee verabreichen', 'Nachsorge (Immer nach Behandlung):
1. Kamillentee und Fenchelsalbei Tee mitgeben, zum beruhigen des Magens
2. Bitten nach 3-4 Tagen zur Nachkontrolle zu kommen und bei Verschlimmerung sich sofort vorzustellen wieder

Nachbehandlung:
1. Erneut Medizin verabreichen und nochmals einen Tee mitgeben', 8),
  ('Augenverletzungen', '- Schmerzen im Auge
- Sehverlust
- gerötete Augen
- entzündete/eitrige Augen', '1. Patient nach Symptomen fragen
2. Auge genauer betrachten
3. Sehtest durchführen
4. Fremdkörper, Splitter oder ähnliches entfernen
5. Auge mit verdünntem Kamillentee ausspülen. (auf keinen Fall mit Alkohol -> Erblindungsgefahr!!)
6. Patient muss bei der Behandlung liegen, das erkrankte Auge unten, damit beim Ausspülen das gesunde Auge nicht auch noch verletzt wird.
7. Auge verbinden. (Pat soll sich z.B. beim Schneider eine  Augenklappe holen, damit der Verband besser hält)', 'Nachsorge (Immer nach Behandlungen):
1. Kamillentee mitgeben zum spülen
2. 3-4 Tagen zur Nachkontrolle in eine Praxis bitten
3. bei Verschlimmerung sofortigen Besuch in einer Praxis

Nachbehandlung:
1. Auge anschauen, ggf. erneut ausspülen', 9),
  ('Dehydrierung', '- Schwindel
- Kopfschmerzen
- Bewusstlosigkeit
- Benommenheit
- Verwirrtheit
- trockener Mund', '1. Patienten befragen, welcher Tag etc.
2. bei leichten Kopfschmerzen ASS verabreichen
3. Patienten genügend zu Trinken geben, leicht zuführen (Kamillen Tee)', 'Nachsorge (Immer nach Behandlungen):
1. Kamillentee mitgeben
2. Patienten an ausreichend Flüssigkeitsaufnahme erinnern

Nachbehandlung:
ggf. bei Verschlechterung noch mal Vorstellen', 10),
  ('Entzündungen', '-juckend
- stark gerötete Wundränder
-heiße/überwärmte Wunde
- aus der Wunde tritt gelber Eiter aus
-pochende Schmerzen
-ggf. Fieber', '1. sichten und entscheiden, ob man noch mal eröffnen muss (evtl. Abszessbildung)
2. Nähte vorsichtig ziehend und Wunde mit einem sauberen Skalpell eröffnen
3. Wundflüssigkeit rauslaufen lassen (Eiter, Blut usw.)
4. Wunde säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
5. Nach dem die Wunde ausgeräumt und gesäubert wurde wenn nötig erneut vernähen.
6. Um Wundränder und Wunde die Knoblauch Ingwer Salbe schmieren und neu verbinden
7. nach 3-4 Tagen muss der Patient nochmals zur Nachkontrolle in eines der ÄH.', 'Nachsorge (Immer nach Behandlung):
1. Aktivkohle-Salbe mitgeben
2. Bei Verschlimmerung sofort melden
3. Wunde sauber und trocken halten
4. Nach 3-4 Tagen zur Nachkontrolle und ggf. Fadenzug in ein ÄH kommen

Nachbehandlung:
1. Wunde betrachten und Kontrollieren ggf. Fäden ziehen
2. Bei Verschlimmerung nochmals Knoblauch Ingwer Salbe auftragen
3. Bei Verbesserung Aloe Vera Gel oder Senf Minz Salbe auftragen
4. Bandagieren
5. Nach 3 Tagen darf er Verband abnehmen', 11)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Musterung', null, 14) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Musterung für die Army', 'Musterung für die Army', 'Vorlage für Ärzte Dokument :
Musterung
von (Name) / TG xxx
am xx.xx.1899 (Datum) durch xxx (Arzt)

- hiermit bestätigen wir die erfolgreiche Musterung von Mr./Ms. (Name)
- hiermit bestätigen wir die nicht bestandene Musterung von (Anwärter Name)

Sehtest:
Körperliche Eignung:
Hörtest:
Auffälligkeiten/Einschränkungen:

Empfehlung:
Unterschrift des ausführenden Arztes', 'Hat er Vorerkrankungen?
Hat er eine Suchterkrankungen? ( Drogen, Alkohol, Tabak)
Körpercheck: (Gewicht - Körpergröße - Prüfung, ob alle Glieder vorhanden sind)
Alte Verletzungen (an Wand stellen und nach Deformierungen schauen - Mund-check )
Lunge & Herz abhören (Puls vor dem körperlichen Test messen)
Leistenbruch-Check (Leistengriff - prüfen, ob man einen Leistenbruch spürt)
Körperlicher Test: (5 Runden joggen - Puls messen -  5 Runden rennen - Puls messen!)
Sehtest: (jeweilige Umgebung nutzen und z.B. erfragen, ob Rekrut lesen kann, was auf einem Schild steht)
Hörtest: (Prüfer flüstert - Anwärter muss nachsprechen)
Flüstern und der Anwärter muss mit geschlossenen Augen die Richtung sagen)', 1)
) v(title, symptoms, treatment, aftercare, sort);

with c as (insert into public.arr_book_chapters(name, intro, sort) values ('Operationen', 'Operationen sind erst ab Assistenzarzt und nach Freigabe des Ausbilders gestattet!
Studenten dürfen nur unter Anleitung des Ausbilders Operieren!', 15) returning id)
insert into public.arr_book_entries(chapter_id, title, symptoms, treatment, aftercare, sort)
select c.id, v.* from c, (values
  ('Betäubung', '- Wirkt Schläfrig
- betäubt die Wunden
- Zur Operation oder Lokal Betäubung
- Wahlweise geben', '1. Kokainspritze (für örtliche Betäubung, Nativ geeignet)
2. Morphintablette (Nicht für Natives geeignet, lindert starke Schmerzen)
3. Weidenrindentinktur, wirkt schmerzlindernd, die Wirkung hält aber an
4. Medizinische Zigarette/Gute-Laune-Tee (bsp. wenn Patient vor Nadeln Angst hat)
5. Aether (betäubt, verwenden bei sehr starken Schmerzen, Patienten zum einschlafen bringen)
Patient aufwecken, Dosierung herabsetzten, bei Natives: Weidenrindentinktur/ Kokainspritze.
(Medizinische Zigarette/Gute-Laune-Tee + Weidenrindentinktur komplette Betäubung)
6. Acetylsalicylsäuretabletten ASS ( Kopfschmerzen etc.)', 'Nachsorge (Immer nach Behandlung):
1. Schmerzmittel nur bei bedarf rausgeben

Nachbehandlung:
2. Schmerzmittel nur bei bedarf rausgeben', 1),
  ('Operation allg.', '- bei Inneren Verletzungen
- verletzten Adern
- verletzten Organe
- Zum Entfernen von Munition/Fremdkörpern', '1.Maske aufziehen/Hygiene aufgrund offener Wunde
2.Wunde Lokal betäuben oder Patienten nach entsprechender Betäubung fragen
3.Blutung stoppen, anschließend  säubern und  desinfizieren/spülen (Alkohol/Jod/Karbol)
4.Betroffene Stelle genau anschauen
5.Bei Bedarf spreizen
6.Bei Schuss mit desinfizierter Pinzette die Kugel herausziehen
7.Wunde erneut desinfizieren um Munitionsrückständ endgültig zu entfernen
8.Ggf. Wunde Kauterisieren (ausbrennen) mit heißen Draht, Heißen Messer oder Löffel, je nach Größe der Wunde oder wenn Adern getroffen wurden
9.Erneut alles ausspülen und desinfizieren (Alkohol, Nativs Karbol)
10.Bei Inneren Verletzungen die genäht werden müssen Bsp. an Organen einen Seidenfaden zum nähen verwenden
11.Erneut alles desinfizieren
12.Am Ende mit Stofffaden die Wunde außen zunähen', 'Nachsorge (Immer nach Behandlung):
1. Bei Verschlimmerung sofort melden
2. Wunde Sauber und trocken halten
3. Nach 3-4 Tagen zur Kontrolle kommen aufgrund Fäden

Nachbehandlung:
1. Wunde betrachten und Kontrollieren ggf. Fäden ziehen
2. Bei Verschlimmerung nochmals Knoblauch Ingwer Salbe auftragen
3. Bei Verbesserung Ringelblumensalbe oder Senf Minz Salbe auftragen
4. Bandagieren
5. Nach 3 Tagen darf er Verband abnehmen', 2)
) v(title, symptoms, treatment, aftercare, sort);

insert into public.arr_book_chapters(name, intro, sort) values ('Rangordnung', 'Sofern Themen in einer Praxis aufkommen, diese wie folgt angehen:
1. Student oder Assistenzarzt hat ein Problem, so meldet er dieses einem Rang höheren Angestellten, oder seinen Oberarzt
2. Sofern dieses Problem nicht von dem jeweiligen höheren Angestellten, oder Oberarzt gelöst werden kann, so geht er auf einen der Fach-Oberärzte zu.
3. Kann der Fach-Oberarzt dieses Problem nicht lösen, so geht er auf die Direktion zu.', 16);

update public.arr_book_entries set symptoms = null, treatment = 'Ablauf der Musterung:' || chr(10) || aftercare || chr(10) || chr(10) || treatment, aftercare = null where title = 'Musterung für die Army' and aftercare is not null;
