# Ärzte Red Redriver – internes RP-Portal

Webportal für die RDR 2 RP-Gemeinschaft **Ärzte Red Redriver** (ausgelegt für rund 10–15 Mitglieder).
Die Oberfläche läuft auf GitHub Pages, Daten, Anmeldung und Live-Updates kommen von Supabase.

**Adresse:** https://basti8766.github.io/aerzte-red-redriver/
**Vorschau mit Beispieldaten (ohne Login):** https://basti8766.github.io/aerzte-red-redriver/?preview=1

## Funktionen

- **Anmeldung** per E-Mail/Passwort oder Discord, inkl. „Passwort vergessen“
- **Freischaltung:** Neue Konten landen im Wartebereich, bis die Leitung sie freischaltet. Die allererste Person, die sich anmeldet, wird automatisch Portal-Inhaber.
- **Rollen & Rechte:** frei anlegbare Rollen mit Farbe und einzelnen Rechten. Sortiert wie in Squad Hub: oben steht die höchste Rolle, verschoben wird mit ▲ ▼ oder per Ziehen am ⠿. Rollen auf oder über der eigenen Stufe kann man weder verschieben noch bearbeiten oder vergeben.
- **Schwarzes Brett:** Beiträge in drei Bereichen, Antworten, Bearbeiten/Löschen, Anheften, Bekanntmachungen nur mit Recht
- **Kalender:** Monats- und Listenansicht, Termine mit Ort und Ende, Zu-/Absagen
- **Benachrichtigungen:** automatisch bei neuen Beiträgen, Antworten, Terminen, Anmeldungen und Freischaltungen, live ohne Neuladen; Rundschreiben an alle
- **Mitglieder:** echte Mitgliederliste mit Online-Status, Suche, Profilansicht
- Profil, Einstellungen (Online-Status unsichtbar, Benachrichtigungen, Hell/Dunkel, Passwort)

### Rechte

| Recht | Bedeutung |
|---|---|
| `members.approve` | Neue Mitglieder freischalten |
| `members.manage` | Rollen vergeben, Mitglieder sperren |
| `roles.manage` | Rollen anlegen und bearbeiten |
| `forum.post` | Beiträge und Antworten schreiben |
| `forum.announce` | Bekanntmachungen veröffentlichen |
| `forum.moderate` | Anheften, fremde Beiträge bearbeiten/löschen |
| `calendar.create` | Termine erstellen (eigene bearbeiten) |
| `calendar.manage` | Alle Termine bearbeiten und löschen |
| `notify.broadcast` | Rundschreiben senden |

Standardrollen (von oben nach unten): Leitung, Arzt, Sanitäter, Anwärter – alles in der Verwaltung änderbar.

## Technik

- Supabase-Projekt: das gleiche wie Squad Hub (`wlnimmedzesyddaunahm`), aber mit eigenen Tabellen und Funktionen mit Präfix `arr_`. Die Konten (Logins) sind gemeinsam, der Portal-Zugang wird aber getrennt freigeschaltet.
- `supabase/schema.sql` enthält das komplette Schema inklusive Sicherheitsregeln (RLS). Es ist bereits eingespielt und kann gefahrlos erneut ausgeführt werden.
- Alle Rechte werden in der Datenbank geprüft – die Oberfläche blendet nur aus, was man nicht darf.
- `config.js` enthält nur den öffentlichen *publishable key*. Niemals einen `service_role`- oder Secret-Key eintragen.

## Einmalige Einstellungen in Supabase

Im Supabase-Dashboard unter **Authentication → URL Configuration → Redirect URLs** muss
`https://basti8766.github.io/aerzte-red-redriver/**` eingetragen sein. Sonst führen Bestätigungs-Mails und der Discord-Login zurück zu Squad Hub.

## Lokal starten

`python3 -m http.server 8000` im Projektordner, dann `http://localhost:8000/?preview=1` öffnen.
