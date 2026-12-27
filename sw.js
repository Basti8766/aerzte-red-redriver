// ÄRR Portal – Service Worker: schneller Start, Push-Mitteilungen und Klick auf eine Mitteilung.
// Zwischenspeicher: Die Seite selbst (index.html) wird immer zuerst frisch geladen (nur ohne Netz aus dem Speicher).
// Code, Design und Symbole haben eine Versionsnummer in der Adresse (?v=…) und werden deshalb sicher gespeichert:
// Neue Version = neue Adresse = wird frisch geladen. Alte Versionen werden automatisch aufgeräumt.
const CACHE = 'arr-static-v1';
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k.startsWith('arr-') && k !== CACHE) await caches.delete(k);
  await self.clients.claim();
})()));

const isStatic = u => u.origin === self.location.origin
  ? (/\.(js|css)$/.test(u.pathname) && u.searchParams.has('v')) || /\/icons\//.test(u.pathname) || u.pathname.endsWith('manifest.webmanifest')
  : (u.hostname === 'cdn.jsdelivr.net' && /@\d+\.\d+\.\d+/.test(u.pathname)) || u.hostname === 'fonts.gstatic.com';

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const u = new URL(req.url);
  if (req.mode === 'navigate' && u.origin === self.location.origin) {
    e.respondWith((async () => {
      try {
        const res = await fetch(req, { cache: 'no-cache' });
        if (res.ok) { const c = await caches.open(CACHE); c.put(new URL('./', self.registration.scope).href, res.clone()); }
        return res;
      } catch {
        const hit = await caches.match(new URL('./', self.registration.scope).href);
        return hit || Response.error();
      }
    })());
    return;
  }
  if (!isStatic(u)) return;
  e.respondWith((async () => {
    const c = await caches.open(CACHE), hit = await c.match(req);
    if (hit) return hit;
    const res = await fetch(req);
    if (res.ok || res.type === 'opaque') {
      if (u.origin === self.location.origin && u.searchParams.has('v')) {
        for (const k of await c.keys()) { const ku = new URL(k.url); if (ku.pathname === u.pathname && ku.search !== u.search) await c.delete(k); }
      }
      c.put(req, res.clone());
    }
    return res;
  })());
});

self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch { d = { title: 'Ärzte Red River', body: e.data ? e.data.text() : '' }; }
  const title = d.title || 'Ärzte Red River';
  e.waitUntil(self.registration.showNotification(title, {
    body: d.body || '',
    icon: 'icons/icon-192.png',
    badge: 'icons/icon-192.png',
    tag: d.tag || undefined,
    data: { link: d.link || '' },
    lang: 'de'
  }));
});

self.addEventListener('notificationclick', e => {
  e.notification.close();
  const link = (e.notification.data && e.notification.data.link) || '#notifications';
  const target = new URL(link.startsWith('#') ? './' + link : link, self.registration.scope).href;
  e.waitUntil((async () => {
    const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const c of all) {
      if (c.url.startsWith(self.registration.scope)) { await c.focus(); try { await c.navigate(target); } catch { c.postMessage({ type: 'open', link }); } return; }
    }
    await self.clients.openWindow(target);
  })());
});
