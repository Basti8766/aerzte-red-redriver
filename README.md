# Ärzte Red Redriver – internes RP-Portal

Webportal für die RDR 2 RP-Gemeinschaft **Ärzte Red Redriver** (ausgelegt für rund 10–15 Mitglieder).
Die Oberfläche läuft auf GitHub Pages, Daten, Anmeldung und Live-Updates kommen von Supabase.

**Adresse:** https://basti8766.github.io/aerzte-red-redriver/
**Vorschau mit Beispieldaten (ohne Login):** https://basti8766.github.io/aerzte-red-redriver/?preview=1

## Funktionen

- **Anmeldung** per E-Mail/Passwort oder Discord, inkl. „Passwort vergessen“
- **Freischaltung:** Neue Konten landen im Wartebereich, bis die Leitung sie freischaltet. Die allererste Person, die sich anmeldet, wird automatisch Portal-Inhaber.
- **Rollen & Rechte wie in Squad Hub:** Rangordnung per Liste, Owner über allen, 20 Rechte in 4 Gruppen, Standardrolle, Verwarnungen mit Auto-Timeout, Timeouts, Protokoll (Details unten)
- **Schwarzes Brett:** Beiträge in drei Bereichen, Antworten, Bearbeiten/Löschen, Anheften, Bekanntmachungen nur mit Recht
- **Kalender:** Monats- und Listenansicht, Termine mit Ort und Ende, Zu-/Absagen
- **Benachrichtigungen:** automatisch bei neuen Beiträgen, Antworten, Terminen, Anmeldungen und Freischaltungen, live ohne Neuladen; Rundschreiben an alle
- **Mitglieder:** echte Mitgliederliste mit Online-Status, Suche, Profilansicht
- **Benutzerverwaltung:** Benutzer einladen, Benutzerübersicht mit Dienstnummer, Eintritt, Geburtstag, Wunschabteilung, Rang/Rolle und Aktiv-/Archivstatus
- Profil, Einstellungen (Online-Status unsichtbar, Benachrichtigungen, Hell/Dunkel, Passwort)

### Rechte (wie in Squad Hub)

Rollen stehen in einer Liste – **oben die höchste Rolle**. Der 👑 Owner steht über allen. Man kann nur Leute mit niedrigerer Rolle freischalten, entfernen, verwarnen, timeouten oder ihre Beiträge bearbeiten/löschen – und nur Rollen unterhalb der eigenen vergeben oder bearbeiten.
Rollen werden unter **Verwaltung → Rollen & Rechte** bearbeitet (aufklappbare Karten, ▲ ▼ oder Ziehen am ⠿, Farben, „Alle Rechte geben“) und gemeinsam mit **„Rollen speichern“** übernommen. Die **Standardrolle** gilt für freigeschaltete Mitglieder ohne eigene Rolle und kann nicht entfernt werden.

| Gruppe | Rechte |
|---|---|
| Forum | Forum lesen · Neue Themen erstellen · Im Forum antworten |
| Bereiche | Kalender sehen · Termine erstellen · Mitgliederliste sehen |
| Moderation | Beiträge anpinnen · Beiträge anderer bearbeiten · Termine anderer bearbeiten · Beiträge anderer löschen · Timeout vergeben · Verwarnungen geben · Verwarnungen löschen · Ankündigungen schreiben |
| Verwaltung | Rollen zuweisen · Rollen & Rechte bearbeiten · Mitglieder entfernen · Einladungen erstellen · Protokoll sehen · Rundschreiben senden |

**Freischalten:** Verwaltung → Mitglieder, bei der Person eine Rolle statt „Nicht freigeschaltet“ wählen.
**Verwarnungen:** Ab einer einstellbaren Zahl aktiver Verwarnungen (Standard 3) gibt es automatisch einen Timeout; Verwarnungen verfallen nach einstellbaren Tagen. Im Timeout kann man lesen, aber nichts schreiben.
**Protokoll:** Alle Verwaltungsaktionen (Freischaltungen, Rollenänderungen, Verwarnungen, Timeouts, gelöschte fremde Beiträge …).

## Technik

- Supabase-Projekt: das gleiche wie Squad Hub (`wlnimmedzesyddaunahm`), aber mit eigenen Tabellen und Funktionen mit Präfix `arr_`. Die Konten (Logins) sind gemeinsam, der Portal-Zugang wird aber getrennt freigeschaltet.
- `supabase/schema.sql` (Grundschema) und danach `supabase/rights_v2.sql` (Rechte-System wie Squad Hub) – beides ist bereits eingespielt und kann gefahrlos erneut ausgeführt werden.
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
