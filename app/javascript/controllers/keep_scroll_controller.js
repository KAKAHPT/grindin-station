import { Controller } from "@hotwired/stimulus";

// Lists keep their place when a filter changes (owner, 2026-12-05). The filter bar (its segments, selects and
// search) and a chip's ✕ reload the page, and Turbo scrolls a new page to the top. On the body of each layout: a
// click on one of those links, or the filter form's submit, remembers where the page was; the next page on the same
// address scrolls back there once Turbo has rendered it.
const KEY = "keep-scroll";
// Upcoming · Past ([data-list-filter]) and Grid · List ([data-view-switch]) refresh in place and keep their scroll on
// their own (application.js).
// Inside [data-keep-place] (the Euro pages: Eurostaff, the public page, Admin Euro; owner, 2026-12-11) every form
// and every link does the same: a switch, a filter or a Save that comes back to the same address leaves the page
// where it was. A form drawn again with its errors ([role=alert] inside) is shown from the top, as before.
const SOURCES = "form[data-filter-bar], [data-filter-chips], [data-keep-place] form, [data-keep-place] a[href]";
const ERRORS = "[data-keep-place] [role='alert']";

export default class extends Controller {
  connect() {
    const saved = this.saved();
    if (!saved) return;
    if (document.querySelector(ERRORS)) return sessionStorage.removeItem(KEY);
    const restore = () => window.scrollTo(0, saved.y);
    restore();
    requestAnimationFrame(restore);
    document.addEventListener("turbo:load", () => { restore(); sessionStorage.removeItem(KEY); }, { once: true });
  }

  remember(event) {
    // Previous and Next keep the pager under the finger (application.js); an older note would move them.
    if (event.target.closest?.("nav.pagination a[href]")) return sessionStorage.removeItem(KEY);
    const source = event.target.closest?.(SOURCES);
    if (!source) return;
    // A link or form that refreshes the page in place keeps the scroll itself (application.js).
    if (event.target.closest("[data-in-place]")) return;
    if (event.type === "click" && !event.target.closest("a[href]")) return;
    sessionStorage.setItem(KEY, JSON.stringify({ path: location.pathname, y: window.scrollY, at: Date.now() }));
  }

  saved() {
    try {
      const saved = JSON.parse(sessionStorage.getItem(KEY));
      if (saved && saved.path === location.pathname && Date.now() - saved.at < 10000) return saved;
    } catch {
      // Nothing usable stored.
    }
    sessionStorage.removeItem(KEY);
    return null;
  }
}
