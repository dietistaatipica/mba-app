// Mutina Beach Academy: questo file serve solo per le notifiche sul telefono. Non tiene in memoria le pagine dell'app.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('push', (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_e) { d = { testo: e.data ? e.data.text() : '' }; }
  e.waitUntil(self.registration.showNotification(d.titolo || 'Mutina Beach Academy', { body: d.testo || '', icon: 'icons/icona_MBA_192.png', badge: 'icons/icona_MBA_192.png', data: { url: './' } }));
});
self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((aperte) => {
    for (const c of aperte) if ('focus' in c) return c.focus();
    return self.clients.openWindow('./');
  }));
});
