// ÄRR Portal – Service Worker: Push-Mitteilungen und Klick auf eine Mitteilung.
// Es wird absichtlich nichts zwischengespeichert, damit immer die neueste Version geladen wird.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));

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
