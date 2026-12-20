# Ärzte Red Redriver – internes RP-Portal

Statisches Webportal für die RDR 2 RP Gemeinschaft **Ärzte Red Redriver**. Das Projekt ist für rund 10–15 Mitglieder ausgelegt und nutzt GitHub Pages für die Oberfläche sowie Supabase für Auth, Datenbank und Realtime.

## Lokal starten

`index.html` kann über einen lokalen Webserver geöffnet werden, zum Beispiel `python3 -m http.server 8000`. Für reine UI-Vorschau ohne Supabase auf `/?preview=1` gehen.

## Supabase verbinden

1. Im Supabase-Projekt **Project Settings → API Keys** den *publishable key* kopieren.
2. In `config.js` `PASTE_SUPABASE_PUBLISHABLE_KEY_HERE` ersetzen. Niemals den `service_role`- oder Secret-Key in den Browser eintragen.
3. `supabase/schema.sql` im SQL Editor des Projekts ausführen.
4. In **Authentication → URL Configuration** die lokale URL sowie später `https://basti8766.github.io/aerzte-red-redriver/` eintragen.
5. In **Authentication → Providers** Discord aktivieren und Discord OAuth Client ID/Secret hinterlegen. Redirect-URI aus Supabase in Discord Developer Portal eintragen.
6. GitHub Repository → **Settings → Pages** auf *GitHub Actions* setzen. Nach Push auf `main` veröffentlicht der Workflow die Seite.

Die Registrierung ist zunächst offen. Für den kleinen Mitgliederkreis kann die Admin-Freigabe in Supabase über `profiles.is_approved` gesetzt werden. Neue Konten sind bis zur Freigabe nicht für Portal-Daten zugelassen. Rollenbezeichnungen und Verwaltungsrechte sind absichtlich noch nicht festgelegt.

## Enthalten

Login/Registrierung (E-Mail/Passwort) und Discord OAuth, Profile, Online-Präsenz, Forum-Grundfunktionen, Kalender, Benachrichtigungen, Farbschema, responsive Portalnavigation und eine Basis-Adminseite. Die Oberfläche zeigt im Vorschau-Modus Beispieldaten, echte Daten werden aus Supabase gelesen.
