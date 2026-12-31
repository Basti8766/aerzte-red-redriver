# Ärzte Red River – internes RP-Portal

Webportal für die RDR 2 RP-Gemeinschaft **Ärzte Red River** (ausgelegt für rund 10–15 Mitglieder).
Die Oberfläche läuft auf GitHub Pages, Daten, Anmeldung und Live-Updates kommen von Supabase.

**Adresse:** https://basti8766.github.io/aerzte-red-redriver/
**Vorschau mit Beispieldaten (ohne Login):** https://basti8766.github.io/aerzte-red-redriver/?preview=1

## Funktionen

- **Lehrbuch:** Behandlungsleitfaden der Ärztekammer (16 Kapitel, 49 Einträge) mit Kapitel-Navigation, Suche, aufklappbaren Einträgen (Symptome · Behandlung · Nachsorge) und Hervorhebung von Hinweisen für Natives. Rechte „Lehrbuch ansehen“ / „Lehrbuch bearbeiten“.
- **Adressbuch:** Kontakte zu Army, Marshals & Sheriffs, Justiz und Regierung (Rang, Name, TG, ★ wichtige Ansprechpartner) sowie Kooperationspartner. Rechte „Adressbuch ansehen“ / „bearbeiten“.
- **Pharmazie:** Bestand (mit Soll-Bestand, rot wenn darunter), Verkäufe, Kassenbuch (Einnahmen, Ausgaben, Saldo, Bestellt/Geliefert/Eingelagert/Bezahlt) und Sammelliste. Rechte „Pharmazie ansehen“, „bearbeiten“, „Kassenbuch sehen & führen“.
- **Ausrüstung:** Dienstpferde, Kutschen und Dienstwaffen mit Status und Ausgabe. Rechte „Ausrüstung ansehen“ / „verwalten“.
- **Bewerbungen & Kündigungen** (Verwaltung): Bewerber mit Häkchen (Erinnerung, Führungszeugnis, Gespräch, Eingestellt) und „Als Benutzer anlegen“; Kündigungsliste.
- **Fachbereiche:** eigener Reiter unter Zusammenarbeit mit allen Benutzern; Vet., Aus., Pha. und Eid per Häkchen vergeben. Rechte „Fachbereiche ansehen“ / „Fachbereiche & Eid vergeben“.
- **Preisliste:** Verkaufspreise, Behandlungskosten und Einkaufspreise mit Rechner (Menge → Summe, wird nicht gespeichert). Rechte „Preisliste ansehen“ / „Preisliste bearbeiten“.
- **Abwesenheit:** „Abgemeldet bis“ im eigenen Profil (Leitung kann es für andere setzen); Hinweis und Fachbereich-Filter in der Mitgliederübersicht.
- **Zuständigkeiten:** Auf der Übersicht – Direktion, Fachbereiche und Praxisleitungen. Rechte „Zuständigkeiten ansehen“ / „Zuständigkeiten bearbeiten“.
- **Medikamente:** Eigener Menüpunkt, nach Kategorien gruppiert (Medikament, Wirkstoff/Inhalt, Anwendungsbereich, Wirkung, Anwendungsempfehlung, Eignung für Natives, Hinweise, Verkaufspreis, Herstellung), mit Suche, Filtern und Sortierung. Übernommen aus dem Dienstblatt der Ärztekammer (Blätter Medikamente, Preisliste, Pharma Rezepte). Rechte „Medikamente ansehen“ und „Medikamente bearbeiten“.
- **Benutzer endgültig löschen:** Archivierte Benutzer können unter Verwaltung → Benutzer mit 🗑 komplett gelöscht werden (Recht „Benutzer endgültig löschen“). Beiträge und Termine bleiben als „Ehemaliges Mitglied“ erhalten; das Anmeldekonto wird mitgelöscht, sofern es nicht noch woanders (z. B. Squad Hub) benutzt wird.
- **Zugang nur per Einladungslink:** Keine Selbst-Registrierung. Unter Verwaltung → Benutzer legt die Leitung einen Benutzer an (Charaktername, Benutzername, optional E-Mail, Rang, Rollen) und bekommt einen Einladungslink (7 Tage gültig) zum Kopieren. Über den Link legt der Benutzer sein Passwort fest – damit ist der Zugang freigeschaltet. Anmeldung mit Benutzername oder E-Mail + Passwort. Passwort vergessen: Button 🔑 bei den Benutzern erzeugt einen Link zum Zurücksetzen (24 Std. gültig, Recht „Passwort-Links erstellen“). Links sind nur einmal verwendbar. Edge Functions: `arr-admin-members` (Verwaltung) und `arr-access` (Login, Link prüfen, Passwort setzen).
- **Dienst:** Links unter dem Profil meldet man sich mit dem Dienst-Button an (rot = außer Dienst, grün = im Dienst) und wählt dabei die Stadt. Unter Verwaltung → Dienst werden die Städte angelegt, bearbeitet und sortiert (Recht „Städte verwalten“); dort stehen auch, wer gerade im Dienst ist, und das Dienstprotokoll mit Beginn, Ende und Dauer (Recht „Dienstprotokoll sehen“).
- **Automatische Dienst-Abmeldung:** Offene Seiten melden sich jede Minute beim Server. Kommt in der eingestellten Zeit (5, 10, 15 oder 20 Minuten) kein Lebenszeichen, wird man automatisch außer Dienst gesetzt; als Ende gilt das letzte Lebenszeichen. Ein- und ausschaltbar unter Verwaltung → Dienst. Läuft serverseitig jede Minute per pg_cron (Job `arr-duty-sweep`).
- **Dienstprotokoll bearbeiten & exportieren:** Einzelne Dienstzeiten ändern oder löschen (Recht „Dienstzeiten bearbeiten“). „PDF herunterladen“ erstellt ein PDF für den eingestellten Filter: Städte und Mitarbeiter nach Gesamtdienstzeit, danach jeder Mitarbeiter alphabetisch mit allen Ein- und Ausstempelzeiten. Danach (und über „Protokoll löschen“) kann das Protokoll im Filter gelöscht werden – mit Bestätigung, Recht „Dienstprotokoll löschen“; laufende Dienste bleiben erhalten.
- **Namen:** Es gibt nur einen Namen pro Mitglied – den **Charakternamen** (Registrierung, Profil, Mitgliederliste, Beiträge).

- **Anmeldung** per E-Mail/Passwort oder Discord, inkl. „Passwort vergessen“
- **Freischaltung:** Neue Konten landen im Wartebereich, bis die Leitung sie freischaltet. Die allererste Person, die sich anmeldet, wird automatisch Portal-Inhaber.
- **Ränge + Rollen:** ein Rang pro Benutzer (Nummer = Rangordnung), beliebig viele Rollen mit Zusatzrechten, 35 einzelne Rechte, Verwarnungen mit Auto-Timeout, Timeouts, Protokoll (Details unten)
- **Schwarzes Brett:** Beiträge in drei Bereichen, Antworten, Bearbeiten/Löschen, Anheften, Bekanntmachungen nur mit Recht
- **Kalender:** Monats- und Listenansicht, Termine mit Ort und Ende, Zu-/Absagen
- **Benachrichtigungen:** automatisch bei neuen Beiträgen, Antworten, Terminen, Anmeldungen und Freischaltungen, live ohne Neuladen; Rundschreiben an alle
- **Mitglieder:** echte Mitgliederliste mit Online-Status, Suche, Profilansicht
- **Benutzerverwaltung:** Benutzer einladen, Benutzerübersicht mit Dienstnummer, Eintritt, Geburtstag, Wunschabteilung, Rang/Rolle und Aktiv-/Archivstatus
- Profil, Einstellungen (Online-Status unsichtbar, Benachrichtigungen, Hell/Dunkel, Passwort)

### Ränge, Rollen & Rechte

- **Ränge** (Verwaltung → Ränge): Jeder Benutzer hat genau einen Rang mit Name, **Nummer** und Farbe – nur Titel und Rangordnung, **keine Rechte**. Sortierbar mit ▲ ▼ oder Ziehen am ⠿ (die Nummern werden dabei neu vergeben). Die Nummer bestimmt die Rangordnung – höhere Nummer steht darüber, gleiche Nummer = gleiche Stufe. Der **Standardrang** gilt für neue Mitglieder.
- **Rollen** (Verwaltung → Rollen): werden einzeln angelegt (z. B. „Ausbilder“, „Personalabteilung“) und geben die Rechte. Ein Benutzer kann beliebig viele Rollen haben. Ebenfalls sortierbar mit ▲ ▼ oder Ziehen am ⠿ (bestimmt die Anzeige-Reihenfolge).
- **Rechte eines Benutzers** = Rechte aller seiner Rollen (nur über Rollen). Die **Standardrolle** bekommt jeder automatisch beim Freischalten. Der 👑 Owner hat immer alle Rechte.
- Man kann nur Leute mit niedrigerem Rang verwalten, nur Ränge unterhalb des eigenen vergeben und nur Rollen/Rechte vergeben, die man selbst hat.

35 einzelne Rechte in 5 Gruppen:

| Gruppe | Rechte |
|---|---|
| Forum | Forum lesen · Neue Themen erstellen · Im Forum antworten · Eigene Beiträge bearbeiten · Eigene Beiträge löschen · Bekanntmachungen schreiben |
| Kalender | Kalender sehen · Termine erstellen · Eigene Termine bearbeiten & löschen · Zu Terminen zu- und absagen · Zusagen anderer sehen |
| Mitglieder & Profil | Mitgliederliste sehen · „Zuletzt online“ sehen · Eigenes Profil bearbeiten |
| Moderation | Beiträge anpinnen · Beiträge anderer bearbeiten · Beiträge anderer löschen · Termine anderer bearbeiten · Termine anderer löschen · Timeout vergeben · Verwarnungen sehen · Verwarnungen geben · Verwarnungen löschen |
| Verwaltung | Mitglieder freischalten · Ränge zuweisen · Rollen zuweisen · Mitglieder entfernen · Ränge bearbeiten · Rollen bearbeiten · Benutzerübersicht sehen · Benutzerdaten bearbeiten · Einladungen erstellen · Verwarnungs-Regeln ändern · Protokoll sehen · Rundschreiben senden |

**Freischalten:** Verwaltung → Mitglieder, bei der Person einen Rang statt „Nicht freigeschaltet“ wählen; Rollen über „＋ Rollen“.
**Verwarnungen:** Ab einer einstellbaren Zahl aktiver Verwarnungen (Standard 3) gibt es automatisch einen Timeout. Im Timeout kann man lesen, aber nichts schreiben.
**Protokoll:** Alle Verwaltungsaktionen werden festgehalten.

## Technik

- Supabase-Projekt: das gleiche wie Squad Hub (`wlnimmedzesyddaunahm`), aber mit eigenen Tabellen und Funktionen mit Präfix `arr_`. Die Konten (Logins) sind gemeinsam, der Portal-Zugang wird aber getrennt freigeschaltet.
- `supabase/schema.sql` (Grundschema), danach `rights_v2.sql`, `rights_v3.sql`, `rights_v4.sql` (Ränge + Rollen) – alles eingespielt. Für eine **neue, leere** Datenbank reicht `supabase/setup_complete.sql`.
- `supabase/functions/arr-admin-members` – Server-Funktion für Benutzerliste, Einladungen und private Zusatzdaten (Dienstnummer, Geburtstag, Wunschabteilung). Bereits bereitgestellt.
- Alle Rechte werden in der Datenbank geprüft – die Oberfläche blendet nur aus, was man nicht darf.
- `config.js` enthält nur den öffentlichen *publishable key*. Niemals einen `service_role`- oder Secret-Key eintragen.

## Einmalige Einstellungen in Supabase

Im Supabase-Dashboard unter **Authentication → URL Configuration → Redirect URLs** muss
`https://basti8766.github.io/aerzte-red-redriver/**` eingetragen sein. Sonst führen Bestätigungs-Mails und der Discord-Login zurück zu Squad Hub.

## Lokal starten

`python3 -m http.server 8000` im Projektordner, dann `http://localhost:8000/?preview=1` öffnen.


### Benutzerverwaltung

Benutzer werden über die Supabase Edge Function `arr-admin-members` per E-Mail eingeladen. Der Einladungslink führt zur GitHub-Pages-Webseite; die eingeladene Person legt ihr Passwort selbst fest. Die Funktion prüft das Verwaltungsrecht und den Rang des einladenden Mitglieds. Ein geheimer Supabase-Schlüssel wird nie an den Browser ausgeliefert.

Die Zusatzdaten (Dienstnummer, Geburtstag und Wunschabteilung) liegen in `arr_member_admin_details`. Die Tabelle ist für normale Client-Zugriffe gesperrt; nur die Edge Function liest und ändert diese Angaben. Zum Bereitstellen der Funktion: `supabase functions deploy arr-admin-members` ausführen. Die Plattform stellt `SUPABASE_URL`, `SUPABASE_ANON_KEY` und `SUPABASE_SERVICE_ROLE_KEY` als Laufzeitvariablen bereit.

## Neue Version veröffentlichen

Nach Änderungen an `app.js`, `styles.css` oder `config.js` die Versionsnummer `?v=…` in `index.html` erhöhen – sonst zeigen Browser bis zu 10 Minuten die alte Version.

- **Feine Rechte (v18):** Ein-/Ausstempeln, „Wer im Dienst ist“ sehen und automatische Abmeldung einstellen sind eigene Rechte; Pharmazie (Bestand, Verkäufe, Kassenbuch, Sammelliste), Ausrüstung (Pferde, Kutschen, Waffen), Adressbuch (Kontakte, Kooperationen) und Kündigungen sind einzeln steuerbar.
- **Abmeldungen:** eigener Reiter (aktuell, geplant, vergangen; von–bis, Grund). Rechte „Abmeldungen ansehen“, „Eigene Abmeldungen erstellen & bearbeiten“, „Abmeldungen anderer bearbeiten & für andere erstellen“.
- **Menü sortieren:** Verwaltung → Menü, Reihenfolge von „Zusammenarbeit“ per Maus (Ziehen) oder ▲▼. Recht „Menü „Zusammenarbeit“ sortieren“.
- **Pharmazie-Rezepte:** Zutaten, Einkaufskosten, Herstellungsrechner mit Lagerabgleich. Rechte „Rezepte ansehen“ / „bearbeiten“.
- **Mindestbesetzung:** je Stadt in Verwaltung → Dienst; Übersicht zeigt „x von y“ und unterbesetzte Praxen.
- **v22:** Standardrolle beim Aktivieren eines Einladungslinks; Herstellen-Knopf bei Rezepten (Lager-Buchung, Recht „Herstellen“); Verkauf mit Preisliste (Lager + Kassenbuch); Dienststatistik (Recht „Dienststatistik ansehen“); Ausrüstung Ausgabe/Rückgabe mit Verlauf; Indizes & Rechte-Härtung.
- **v23:** Automatische Hinweise (Lager unter Soll, Abmeldung, Praxis unterbesetzt) mit Einstellungen; Bestellliste; Monatsbericht als PDF; Schnellsuche (Strg + K).
- **v24:** Übersicht selbst einrichten (Kacheln ein-/ausblenden, Breite, doppelte Höhe, per Maus verschieben; pro Benutzer gespeichert), neue Kacheln, Übersicht in voller Bildschirmbreite.
- **v25:** 8 weitere Kacheln: Schnellzugriff, Kassenstand, Offene Bestellungen, Verkäufe & Herstellungen, Neue Bewerbungen, Dienst-Rangliste, Geburtstage & Jubiläen, Notizzettel.

### Wichtige Hinweise & feste Besprechungen (v26)
- Kachel „Wichtige Hinweise“ oben auf der Übersicht (Rechte `notice_view` / `notice_edit`), Einträge mit ▲▼ sortierbar.
- Wiederkehrende Termine über `arr_event_series` (n-ter Wochentag im Monat, Zeitzone Europe/Berlin). `arr_fill_series()` trägt die nächsten 12 Monate ein; Cron `arr-fill-series` läuft täglich 03:07.
- Vorbelegt: Oberarzt-Besprechung (1. Sonntag, 19 Uhr), Ärztebesprechung (2. Sonntag, 20 Uhr).
- Enthält außerdem Notizzettel (`arr_notes`), `arr_birthdays()` und `arr_recent_production()`.

### Bedienung vereinfacht (23.12.)
- Menü in Gruppen (Team, Wissen, Pharmazie & Ausrüstung, Konto), einklappbar (pro Gerät gemerkt). ☆ heftet Einträge als Favoriten an (gespeichert im Profil, Feld `dashboard` als Eintrag `{id:"_fav"}`).
- Verwaltung → Menü: Einträge per Ziehen auch zwischen Gruppen verschieben (`nav_order` mit Gruppen-Markern `gteam`, `gwissen`, `gpharma`).
- Handy: Leiste unten (Übersicht, Favorit/Kalender, Dienst, Meldungen, Menü). Oben „＋ Neu“ für schnelle Einträge.
- Verwaltung in Bereiche gruppiert; Rechte-Editor mit Suche und „Gruppe an/aus“.
- Tabellen: „☷ Spalten“ (pro Gerät), auf dem Handy als Karten. ⓘ-Hilfe auf jeder Seite, Einführung beim ersten Login.
- Benachrichtigungen mit Filtern und nach Tagen gruppiert; Kalender merkt sich Monat/Liste, feste Besprechungen ausblendbar.

### Personalakte, Push & Termin-Erinnerungen (v27)
- Personalakte (`#file/<id>`, Rechte `file_view`/`file_edit`): Dienstzeiten, Verlauf aus dem Protokoll, Verwarnungen, Abmeldungen, Notizen (`arr_staff_notes`).
- Termin-Erinnerungen: Cron `arr-event-remind` (jede Minute), Vorlauf in `arr_settings.event_remind_min` (Verwaltung → Einstellungen → Hinweise).
- App: `manifest.webmanifest`, `sw.js`, `icons/`. Push: Abos in `arr_push_subs`; Trigger `arr_push_on_notify` ruft per pg_net die Edge Function `arr-push` (Quelltext in `supabase/functions/arr-push`) auf. VAPID-Schlüssel und das gemeinsame Geheimnis liegen im Supabase Vault, der öffentliche VAPID-Schlüssel steht in `config.js`.

### Blacklist (v28)
- Tabelle `arr_blacklist` (Name, Grund, Stufe `no_treat`/`prepay`/`caution`, Merkmale, gültig bis, Status `active`/`pending`/`rejected`).
- Rechte: `blacklist_view` (ansehen), `blacklist_suggest` (vorschlagen), `blacklist_edit` (direkt eintragen, ändern, löschen, Vorschläge freigeben/ablehnen).
- Vorschläge benachrichtigen alle mit `blacklist_edit`; die Entscheidung benachrichtigt den Vorschlagenden.
- Mitgliederliste: Hinweis „Filter aktiv – zurücksetzen“; Filter werden beim Verlassen der Seite zurückgesetzt.

### Weihnachts-Update (v30/v31)
- **Datensicherung:** Edge Function `arr-backup` (Quelltext in `supabase/functions/arr-backup`) erstellt eine Excel-Datei aller Inhalte im privaten Speicher `arr-backups` (Cron `arr-backup`, sonntags 02:00 UTC; letzte 8 bleiben). Verwaltung → Berichte → Sicherungen (Recht `backup_view`).
- **Wochenrückblick:** `arr_weekly_run()` (Cron `arr-weekly`, sonntags 19:00 UTC), Tabelle `arr_weekly`, Recht `weekly_receive`; optional als Beitrag (`arr_settings.weekly_post`).
- **Pflicht-Lektüre:** `arr_posts.must_read`, `arr_post_reads`, Erinnerung per Cron `arr-post-remind`; Rechte `must_read`, `reads_view`.
- **Umfragen:** `arr_polls`, `arr_poll_votes`, RPCs `arr_poll_*`; Recht `polls_create`.
- **Aktivitäts-Warnung:** `arr_inactive_members()`, Einstellung `arr_settings.inactive_days`; Recht `activity_view`.
- **Urkunden** (jsPDF, Recht `cert_create`), **Inventur** (`arr_inventories`, `arr_inventory_save`, Recht `inventory`), **Charakterbild** (öffentlicher Speicher `arr-avatars`, `arr_profiles.avatar_url`), **Diagnose-Hilfe** (Lehrbuch), **Was ist neu?** (Liste `NEWS` in `app.js` – bei jedem Update ergänzen), **Dokumente** (Datensatz-Art `document`, Rechte `docs_view`/`docs_edit`).

## Version 33 – Testkonten mit Rückgängig-Funktion
`supabase/rights_v33.sql` ausführen. Nur der Owner kann unter Verwaltung → Berichte → Testkonten ein Mitglied als Testkonto markieren.
Alle Änderungen eines Testkontos (inkl. Folgen wie Benachrichtigungen) werden in `arr_undo_log` mit altem Stand gespeichert und können je Aktion oder komplett zurückgenommen werden (Recht `test_undo`). Bei späteren Änderungen durch andere wird nichts überschrieben (Konflikt).
Neue Tabellen später mit `select public.arr_undo_attach_all();` einbinden.

## Version 34 – Lehrbuch-Versionen
`supabase/rights_v34.sql` ausführen. Jede Änderung an einem Lehrbuch-Eintrag speichert die vorherige Fassung (max. 30 je Eintrag) in `arr_book_versions`; Wiederherstellen mit Recht `book_edit`. Die Einkaufsliste im Lager braucht keine Datenbank-Änderung.

## Version 35 – Pharmazie-Paket
`supabase/rights_v35.sql` ausführen. Neu: `arr_sell_cart` (Warenkorb, Partner-Rabatt aus `partner.data.discount`, Bestandsprüfung), `arr_sale_cancel` (Storno mit Lager- und Kassen-Gegenbuchung), `arr_stock_moves` (Bestandsverlauf per Trigger), `arr_stock_add`, `arr_cash_checks` (Kassenprüfung), `arr_settings.cash_archive_days`, Datums-Trigger für Kassenbuch/Verkäufe (TT.MM.JJJJ + `ts`). Preise und Rezepte haben jetzt ein festes `stock_id` zum Lagerartikel.

## Version 36 – Archiv für Verkäufe
`supabase/rights_v36.sql` ausführen (`arr_settings.sale_archive_days`, Standard 7, RPC `arr_save_sale_archive`).

## Version 37 – Fehlerberichte, Aufräumen, schnellerer Start
`supabase/rights_v37.sql` ausführen: `arr_client_errors` + `arr_report_error`/`arr_errors_list`/`arr_errors_clear` (Recht `errors_view`), täglicher Cron `arr-cleanup` (Benachrichtigungen > 60 Tage, Protokoll > 180 Tage, Fehler > 30 Tage).
Veröffentlichung: Die GitHub-Action baut jetzt nach `_site` (nur Webseiten-Dateien, `app.js`/`styles.css` mit esbuild verkleinert). Der Ordner `supabase/` und die README sind damit nicht mehr öffentlich abrufbar. Der Service Worker speichert versionierte Dateien (`?v=`) zwischen; die App zeigt beim Start den zuletzt geladenen Stand (localStorage `arr_snap_<uid>`, wird beim Abmelden gelöscht).

## Version 38 – IT-Anliegen
`supabase/rights_v38.sql` ausführen: Tabelle `arr_it_tickets`, RPCs `arr_it_list/save/status/delete`, Rechte `it_create`, `it_edit` (Leitung & Administrator) und `it_status` (zunächst nur Owner).

## Version 39/40 – Dateien & Archiv bei Dokumenten
`rights_v39.sql`: privater Bucket `arr-docs` (25 MB, PDF/Bilder/Office/Text/ZIP; lesen `docs_view`, hochladen/löschen `docs_edit`).
`rights_v40.sql`: Archiv für Dokumente – Rechte `docs_archive` (archivieren & zurückholen) und `docs_archive_view` (Archiv ansehen, per RLS erzwungen), RPC `arr_doc_archive`, Schutz-Trigger gegen Ändern des Archiv-Status über normales Speichern.

`rights_v42.sql`: Kündigen aus der Verwaltung – Recht `members_dismiss` (automatisch für Rollen mit `remove_members`), RPC `arr_dismiss_member` (entzieht alle Rollen und den Rang, sperrt den Zugang, beendet den Dienst, legt einen Kündigungs-Eintrag mit Grund/Notizen an), `arr_left_info` für das Benutzer-Archiv, Realtime für `arr_poll_votes` und `arr_it_tickets`.

`rights_v43.sql`: Feste Termine verwalten – Recht `series_edit` (automatisch für Rollen mit `events_edit`), Rhythmus jede Woche / n-ter / letzter Wochentag, Tabelle `arr_series_skips` + Trigger (abgesagte Einzeltermine kommen nicht wieder), RPCs `arr_series_list`, `arr_series_save`, `arr_series_active`, `arr_series_delete`.

`rights_v44.sql`: Pharmazie-Logik – Zutaten per `stock_id` verknüpft (`arr_ing_stock`), `arr_produce` blockiert bei fehlenden Lagerartikeln und rechnet doppelte Zutaten zusammen, `arr_sell_cart` speichert tatsächlich abgezogene Mengen, Trigger `arr_pharma_guard` schützt Verkäufe und verknüpfte Kassenbuchungen, `arr_cash_balance` zählt nur Bezahltes.
`rights_v45.sql` (inkl. v46, Archiv ab 10 Tagen): Dienstprotokoll-Archiv – Spalte `arr_duty.archived_at`, Funktion `arr_duty_archive()` läuft täglich 03:25 (Cron `arr-duty-archive`) und archiviert beendete Dienste, die älter als 10 Tage sind; RPC `arr_duty_clear_ids` löscht genau die angezeigten Einträge (Recht `duty_delete_log`).
`rights_v47.sql`: Archiv-Einträge zurück ins Dienstprotokoll holen – Spalte `arr_duty.keep_visible`, RPC `arr_duty_unarchive` (Recht `duty_log`); die Archivierung überspringt solche Einträge.
`rights_v48.sql`: Recht „Bewerber eintragen“ (`applicants_add`) getrennt von „Bewerbungen bearbeiten“; Rollen mit Bearbeiten-Recht erhalten es automatisch. `arr_save_record` prüft beim Neuanlegen einer Bewerbung dieses Recht.

`rights_v49.sql`: Die Standardrolle (`is_default`, derzeit „Mitarbeiter“) erhält `applicants_add`, damit Mitglieder Bewerber eintragen können.
