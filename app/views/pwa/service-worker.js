// Only shows phone notices (Push). No fetch handler and no cache: this worker can never serve an old page.
self.addEventListener("install", () => self.skipWaiting());

// Every message is shown: Apple takes the permission back after one that is not.
self.addEventListener("push", (event) => {
  const { title, body, tag, url, icon } = event.data.json();
  event.waitUntil(self.registration.showNotification(title, { body, tag, icon, renotify: true, data: { url } }));
});

// A tap goes to the page, or to the window already on it; no other open page is taken away from its reader.
self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const url = new URL(event.notification.data.url, self.location.origin).href;
  event.waitUntil((async () => {
    const pages = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    const open = pages.find((page) => page.url === url);
    return open ? open.focus() : self.clients.openWindow(url);
  })());
});
