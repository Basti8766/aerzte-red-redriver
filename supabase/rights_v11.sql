-- ÄRR Portal – Version 11: Medikamente erweitert (Kategorie, Wirkung, Empfehlung, Natives, Preis, Herstellung)
-- Nach rights_v10.sql ausführen. Kann mehrfach ausgeführt werden.

alter table public.arr_medications add column if not exists category text check (category is null or char_length(category) <= 60);
alter table public.arr_medications add column if not exists effect text check (effect is null or char_length(effect) <= 200);
alter table public.arr_medications add column if not exists recommendation text check (recommendation is null or char_length(recommendation) <= 400);
alter table public.arr_medications add column if not exists natives text check (natives is null or natives in ('yes', 'no', 'unknown'));
alter table public.arr_medications add column if not exists price text check (price is null or char_length(price) <= 30);
alter table public.arr_medications add column if not exists recipe text check (recipe is null or char_length(recipe) <= 300);
alter table public.arr_medications drop constraint if exists arr_medications_ingredient_check;
alter table public.arr_medications add constraint arr_medications_ingredient_check check (ingredient is null or char_length(ingredient) <= 200);

drop function if exists public.arr_save_med(uuid, text, text, text, text, text);
create or replace function public.arr_save_med(p_id uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v text := trim(coalesce(p ->> 'name', '')); mid uuid;
  t text[] := array[]::text[];
  nat text := nullif(p ->> 'natives', '');
  f jsonb := jsonb_build_object(
    'category', left(nullif(trim(coalesce(p ->> 'category', '')), ''), 60),
    'usage', left(nullif(trim(coalesce(p ->> 'usage', '')), ''), 300),
    'effect', left(nullif(trim(coalesce(p ->> 'effect', '')), ''), 200),
    'recommendation', left(nullif(trim(coalesce(p ->> 'recommendation', '')), ''), 400),
    'notes', left(nullif(trim(coalesce(p ->> 'notes', '')), ''), 600),
    'ingredient', left(nullif(trim(coalesce(p ->> 'ingredient', '')), ''), 200),
    'price', left(nullif(trim(coalesce(p ->> 'price', '')), ''), 30),
    'recipe', left(nullif(trim(coalesce(p ->> 'recipe', '')), ''), 300));
begin
  if not public.arr_can('meds_edit') then raise exception 'Dir fehlt das Recht „Medikamente bearbeiten“.'; end if;
  if char_length(v) = 0 then raise exception 'Bitte einen Namen angeben.'; end if;
  if char_length(v) > 80 then raise exception 'Der Name darf höchstens 80 Zeichen haben.'; end if;
  if nat is not null and nat not in ('yes', 'no', 'unknown') then nat := null; end if;
  if p_id is null then
    insert into public.arr_medications(name, category, usage, effect, recommendation, natives, notes, ingredient, price, recipe, sort, updated_by)
    values (v, f ->> 'category', f ->> 'usage', f ->> 'effect', f ->> 'recommendation', nat, f ->> 'notes', f ->> 'ingredient', f ->> 'price', f ->> 'recipe',
      coalesce((select max(sort) from public.arr_medications), 0) + 1, auth.uid())
    returning id into mid;
    perform public.arr_log_add('hat ein Medikament angelegt:', null, v);
  else
    update public.arr_medications set name = v, category = f ->> 'category', usage = f ->> 'usage', effect = f ->> 'effect',
      recommendation = f ->> 'recommendation', natives = nat, notes = f ->> 'notes', ingredient = f ->> 'ingredient',
      price = f ->> 'price', recipe = f ->> 'recipe', updated_at = now(), updated_by = auth.uid()
    where id = p_id returning id into mid;
    if mid is null then raise exception 'Dieses Medikament gibt es nicht mehr – bitte neu laden.'; end if;
    perform public.arr_log_add('hat ein Medikament bearbeitet:', null, v);
  end if;
  return mid;
end;
$$;
revoke all on function public.arr_save_med(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.arr_save_med(uuid, jsonb) to authenticated;
-- Medikamentenliste aus dem Dienstblatt der Ärztekammer (nur wenn die Tabelle noch leer ist)
insert into public.arr_medications(category, name, usage, effect, recommendation, natives, notes, ingredient, price, recipe, sort)
select * from (values
('Erste Hilfe','Adrenalinspritze | Epinephrinspritze','Bewusstlosigkeit','stimulierend | "belebend"','Injektion in den Oberschenkel ➔ Wirkt nach 30-45 Sek.','no','Beachten ob Nativ oder nicht!','Epinephrin',null,null,1),
('Erste Hilfe','Riechsalz','Bewusstlosigkeit','stimulierend | "belebend"','Riechsalz unter die Nase halten ➔ Wirkt "sofort"','yes','Riecht sehr unangenehm!','Salz & Kräuter',null,null,2),
('Erste Hilfe','Bandagen','Wundversorgung (Erste hilfe) | Verletzungen','Blutungsstillend','Nutzbar mit Klemmbrett oder "Heilen" um Wunden zu versorgen','yes','Bandagen sind nur von Ärzten nutzbar!','Stoff',null,'2× Stoff',3),
('Desinfektionsmittel','Alkohol','Desinfizierend','Desinfizierend & Wundreinigend','allg. Wunden vor und nach der Behandlung desinfizieren','no','Wirkt stark Antibakteriell | Brennt in Wunden','Alkohol',null,null,4),
('Desinfektionsmittel','Jod','Desinfizierend','Desinfizierend & Wundreinigend','wird bei größeren OP´s verwenden','no','Sehr starkes Brennen in Wunden','Jod & Salz',null,null,5),
('Desinfektionsmittel','Karbol','Pflanzliche Desinfektion','Desinfizierend & Wundreinigend','allg. Wunden vor und nach der Behandlung desinfizieren','yes','Brennt in Wunden','Kräuter',null,null,6),
('Betäubungsmittel','Morphintablette','sehr starke Schmerzen (Skala 9-?)','Betäubend | Sedierend','Patient vor der Behandlung die Tablette geben und einnehmen lassen (evtl. Kamillentee dazu geben)','no','Achtung, keine Einnahme mit Alkohol!','Morphium',null,'Ergibt 5 Stück: 2× Schlafmohn, 1× Schwefel, 1× Nitrite, 1× Salz',7),
('Betäubungsmittel','Brennesseltinktur','sehr starke Schmerzen (Skala 9-?)','Betäubend | Sedierend','Patient vor der Behandlung zum Trinken geben. (3-4 Schlücke reichen)','yes','zum Trinken | Wirkt ähnlich wie Morphin! Vorsicht!','Brennessel, Agave, Kamille, Kaktuspulver, Zwiebeln, Wasser',null,null,8),
('Betäubungsmittel','Kokainspritze','Offene Wunden (z.b. Schuss & Schnittverletzungen)','Lokale Betäubung starker Schmerzen','wird um die offene Wunde "injiziert" um eine lokale Betäubung zu gewährleisten','yes','Nur eine Lokale Betäubung','Kokain',null,null,9),
('Betäubungsmittel','Weidenrindentinktur','Starke Schmerzen (Skala 6-9)','Betäubend | leicht Sedierend','Wird dem Patient zum Trinken gegeben. (3-4 Schlücke reichen)','yes','länger anhaltende, starke Wirkung (Wirkungseintritt verzögert)','Kräuter',null,null,10),
('Betäubungsmittel','Aether','Wird bei Operationen eingesetzt!','Betäubend | Sedierend! Patient schläft!','Flüssigen Aether auf ein Tuch auftragen & den Patienten inhalieren lassen','no','Wirkung hält lange an | zum aufwecken Riechsalz benutzen ;)','Alkohol & Schwefel',null,null,11),
('Betäubungsmittel','Med. Zigarette','Leichte - Mittelgradige Schmerzen (Skala 1-5)','Betäubend | Schmerzstillend','Für Angstpatienten geeignet','yes','Fenster auf & lüften!','Cannabis & Tabak','$5,00','1× Zigaretten, 1× Kokablatt',12),
('Betäubungsmittel','Med. Schnupftabak','Leichte - Mittelgradige Schmerzen (Skala 1-5)','Betäubend | Schmerzstillend','Für Angstpatienten geeignet','yes',null,'Tabak, Kokablatt, Rosmarin, Hagebutten, Kohle',null,null,13),
('Betäubungsmittel','Gute Laune Tee','Leichte - Mittelgradige Schmerzen (Skala 1-5) | Angstpatienten','Beruhigend | Entspannend','Für Angstpatienten geeignet','yes','zum Trinken (Wirkungseintritt verzögert)','Hagebutten, Orangen, Cannabis, Trinkwasser, Bienenhonig','$5,00',null,14),
('Salben, Cremes & Tinkturen','Aloe Vera Gel','Hämatome | Hautreizungen | leichte Verbrennungen','Beruhigend | Kühlend','zum Auftragen auf der Haut, danach Verband umlegen | kann nach der Behandlung mitgegeben werden','yes','Darf nicht in die Wunde kommen','Aloe Vera',null,null,15),
('Salben, Cremes & Tinkturen','Arnika Lavendel Tinktur','Gehirnerschütterung','Beruhigend | Wundheilungsfördernd','Die Tinktur wird auf die Stirn aufgetragen.','yes',null,'Arnika, Lavendel',null,null,16),
('Salben, Cremes & Tinkturen','Senf Minz Salbe','Prellungen | Hämatome','Beruhigend | schnellere Wundheilung','Vorsichtig auf die Verletzung auftragen','yes','Starker Senfgeruch, kann reizung der Atemwege verursachen','Senf, Minze',null,null,17),
('Salben, Cremes & Tinkturen','Knoblauch Ingwer Salbe','Entzündungen','Entzündungshemmend | beruhigend','Um entzündete Wunde salben','yes','Riecht stark nach Knoblauch','Knoblauch, Ingwer',null,null,18),
('Salben, Cremes & Tinkturen','Ringelblumen Salbe','Hämatome | Hautreizungen','Kühlend | Wundheilungsfördernd','vorsichtig auftragen, nicht auf offene Wunden/nach nähen ok','yes','Verschmutzt die Kleidung','Ringelblume',null,null,19),
('Salben, Cremes & Tinkturen','Schafgarben Salbe','Operationen | offene Verletzungen','Blutstillend und entzündungshemmend','Patient muss es selbst auftragen/ Nachsorge Produkt','yes',null,'Honig, Kamille, Baumwolle','$19,00',null,20),
('Salben, Cremes & Tinkturen','Aktivkohle Salbe','Schlangenbisse | entzündete Wunden','Desinfizierend | Entzündungshemmend | zieht "rückstände" aus der Wunde.','Zum auftragen auf eine entzündete Stelle oder Nachsorgeprodukt','yes','Verschmutzt die Kleidung','Schwarzer Balsam, Harz, Zwiebeln, Hagebutten, Bienenhonig',null,null,21),
('Teesorten','Kamillen Tee','Hals & Magenbeschwerden','Beruhigend | wohltuend','Patient zum trinken geben/ mitgeben','yes','Wird für Quetschungen am Hals verwendet','Kamille, Honig','$3,00','1× Kamille, 1× Sauberes Trinkwasser, 1× Bienenhonig',22),
('Teesorten','Minz Tee','Hals & Magenbeschwerden','erfrischend | wohltuend','Patient zum trinken geben /mitgeben','yes',null,'Minze, Honig','$3,00','1× Wilde Minze, 1× Sauberes Trinkwasser, 1× Bienenhonig',23),
('Teesorten','Fenchel Salbei Tee','Hals & Magenbeschwerden','krampflösend | schleimlösend','Patient zum trinken geben /mitgeben','yes','Wird für Magenkrämpfe verwendet','Fenchel, Salbei, Honig','$3,00','1× Sauberes Trinkwasser, 1× Fenchel, 1× Salbei, 1× Bienenhonig',24),
('Sonstige Medikamente','Hustensaft','Husten | Erkältung | Halsbeschwerden','zur Linderung von Symptomen','Patient zum trinken geben/ ggf. mitgeben für Abends/Morgens','yes','Medikament ohne merkbare Wirkung','Kamille, Fenchel, Salbei, Minze','$5,00','1× Sauberes Trinkwasser, 2× Kamille, 1× Fenchel, 1× Salbei, 2× Wilde Minze',25),
('Sonstige Medikamente','Medizin','Erschöpftheit | Schwindel | Wasser in Lunge usw.','zur Linderung von Symptomen','Patient zum trinken geben','yes','Patient könnte sich Übergeben','Agave, Salbei, Wasser','$20,00','1× Sauberes Trinkwasser, 2× Agave, 2× Salbei',26),
('Sonstige Medikamente','Med. Honig','Verbrennungen | Schnittverletzungen','Bessere Wundheilung','Patienten Verabreichen / Auf Wunden geben','yes','Dünn auftragen weil Klebrig','Honig, Salz, Nitrit, Medizin','$18,00',null,27),
('Sonstige Medikamente','Schlangen Antidot','Gegengift','Wirkt dem Gift der Schlange entgegen','Dem Patienten selbst verabreichen lassen (Spritze)','yes','Auf sofortige Einnahme achten!','Schlangengift, Kamille, Seidenpflanze','$8,00','1× Schlangengift, 1× Sauberes Trinkwasser, 1× Kamille, 1× Indianer-Seidenpflanze',28),
('Sonstige Medikamente','Acetylsalicylsäuretabletten','Kopfschmerzen | sehr leichte Schmerzen','Hilft ohne merkbare Wirkung','Ist dem Patienten zu verabreichen oder mitzugeben','no','Schwächstes Schmerzmittel','Cannabis, Salbei, Schwefel','$5,00','Ergibt 5 Stück: 1× Schwefel, 1× Cannabis, 1× Kamille, 1× Salbei, 1× Nitrite',29),
('Sonstige Medikamente','Medizinische Kohletablette','Vergiftungen | Magenkrämpfe | Durchfall','Hilft ohne merkbare Wirkung','Ist dem Patienten zu verabreichen oder mitzugeben','yes',null,'Minze, Kamille, Hagebutten, Thymian, Harz, Speisesalz, Kohle',null,null,30),
('Veterinärprodukte','Aufbau Tonikum für Pferde (Blau)','Injektion zum Aufbau des Pferdes','Herz und Lunge werden wieder gestärkt','Der Besitzer spritzt seinem Pferd die Spritze in den Nacken',null,null,'Schwefel, Heidelbeere','$40,00','5× Schwefel, 1× Sauberes Trinkwasser, 3× Heidelbeere, 1× Spritze',31),
('Veterinärprodukte','Vitamin Serum für Pferde (Grün)','Injektion zum Aufbau des Pferdes','Die Ausdauer wird gestärkt','Der Besitzer spritzt seinem Pferd die Spritze in den Nacken',null,null,'Schwefel, Heidelbeere','$20,00','5× Schwefel, 1× Sauberes Trinkwasser, 3× Heidelbeere, 1× Spritze',32),
('Veterinärprodukte','Immun Tonikum für Pferde (Rot)','Injektion zum Aufbau des Pferdes','Stärkt das Herz | Heu Ersatz','Der Besitzer spritzt seinem Pferd die Spritze in den Nacken',null,null,'Schwefel, Heidelbeere','$15,00','5× Schwefel, 1× Sauberes Trinkwasser, 3× Heidelbeere, 1× Spritze',33),
('Veterinärprodukte','Verbandskit für Haustiere','Schwere Verletzungen am Haustier | Bewusstlose Haustiere','Haustier wird geheilt','Der Besitzer gibt seinem Tier eine "Tablette" bzw. "Tropfen" ➔ ab ins Körbchen ausruhen :)',null,null,'Verband/Tabletten','$18,00','2× Bandagen',34),
('Veterinärprodukte','Tierwasser','Trinkwasser für Haustiere','Wirkt gegen Dehydration','Der Besitzer gibt seinem Tier das Wasser zum trinken',null,null,'Wasser','$3,00','1× Sauberes Trinkwasser',35),
('Veterinärprodukte','Tierfutter','Futter für Haustiere','Wirkt Hunger entgegen','Der Besitzer gibt seinem Tier das Futter zum Essen',null,null,'Fleisch, Mais','$3,00','2× Mais, 2× Wildfleisch',36),
('Apothekenprodukte','Druckverband','zum Verbinden von Verletzungen','Blutstillende Wirkung','Für den Eigengebrauch','yes',null,'Stoff','$18,00','2× Stoff',37),
('Apothekenprodukte','Heilsalbe','zum auftragen auf die Haut','Stärkt das Herz','Für den Eigengebrauch','yes',null,'Salbei, Agave, Kaktuspulver','$19,00','2× Kaktuspulver, 1× Agave, 1× Salbei',38)
) v(category, name, usage, effect, recommendation, natives, notes, ingredient, price, recipe, sort)
where not exists (select 1 from public.arr_medications);
