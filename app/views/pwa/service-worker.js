// Only shows phone notices (Push). No fetch handler and no cache: this worker can never serve an old page.
self.addEventListener("install", () => self.skipWaiting());

// Every message is shown: Apple takes the permission back after one that is not.
self.addEventListener("push", (event) => {
  const { title, body, tag, url, icon } = event.data.json();
  event.waitUntil(self.registration.showNotification(title, { body, tag, icon, renotify: true, data: { url } }));
});

// A tap goes to the page, in the window already open on it if there is one. That window is always told to go there
// (application.js), never only brought to the front: a round's address is the same every time, the page may have been
// asleep since the last one, and its url here is the one it was opened at, whatever Turbo shows in it now.
const place = (address) => {
  const url = new URL(address, self.location.origin);
  url.searchParams.delete("locale");
  return url.href;
};
self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const url = new URL(event.notification.data.url, self.location.origin).href;
  event.waitUntil((async () => {
    const pages = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    const open = pages.find((page) => place(page.url) === place(url));
    if (!open) return self.clients.openWindow(url);
    (await open.focus()).postMessage({ visit: url });
  })());
});
