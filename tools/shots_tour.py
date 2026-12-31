"""Erzeugt die Screenshots für die Einführung (img/tour/*.jpg).

Benutzung (aus dem Repo-Ordner):
  python3 -m http.server 8766 &
  python3 tools/shots_tour.py            # optional: ARR_URL=http://localhost:8766 setzen

Die Seiten werden im Vorschaumodus (?preview=1) mit Beispieldaten geladen.
Nach einer UI-Änderung einfach neu ausführen und die Dateien in img/tour/ committen.
"""
import os
from pathlib import Path
from playwright.sync_api import sync_playwright

BASE = os.environ.get('ARR_URL', 'http://localhost:8766').rstrip('/')
OUT = Path(__file__).resolve().parent.parent / 'img' / 'tour'
PAGES = [
    ('overview', '#overview'), ('forum', '#forum'), ('calendar', '#calendar'),
    ('pharma', '#pharma'), ('notifications', '#notifications'), ('absences', '#absences'),
    ('book', '#book'), ('profile', '#profile'), ('admin', '#admin'),
]

OUT.mkdir(parents=True, exist_ok=True)
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page(viewport={"width": 1280, "height": 800}, device_scale_factor=1)
    pg.add_init_script("localStorage.setItem('arr_tour1_u1','1'); localStorage.setItem('arr_news_seen','2099-01-01')")
    pg.route("https://cdn.jsdelivr.net/**", lambda r: r.abort())
    for name, hash_ in PAGES:
        pg.goto(f"{BASE}/?preview=1{hash_}")
        pg.wait_for_timeout(1400)
        pg.evaluate("() => document.querySelectorAll('#modal').forEach(m => m.close && m.close())")
        pg.screenshot(path=str(OUT / f"{name}.jpg"), type="jpeg", quality=82)
        print('ok', name)
    b.close()
