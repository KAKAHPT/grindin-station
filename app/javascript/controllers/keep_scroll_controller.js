import { Controller } from "@hotwired/stimulus";

// Lists keep their place when the view or a filter changes (owner, 2026-12-05). Grid · List, the filter bar (its
// segments, selects and search), and a chip's ✕ reload the page, and Turbo scrolls a new page to the
// top. On the body of each layout: a click on one of those links, or the filter form's submit, remembers where the
// page was; the next page on the same address scrolls back there once Turbo has rendered it.
const KEY = "keep-scroll";
// Upcoming · Past ([data-list-filter]) refreshes in place and keeps its scroll on its own (application.js).
const SOURCES = "form[data-filter-bar], [data-view-switch], [data-filter-chips]";

export default class extends Controller {
  connect() {
    const saved = this.saved();
    if (!saved) return;
    const restore = () => window.scrollTo(0, saved.y);
    restore();
    requestAnimationFrame(restore);
    document.addEventListener("turbo:load", () => { restore(); sessionStorage.removeItem(KEY); }, { once: true });
  }

  remember(event) {
    const source = event.target.closest?.(SOURCES);
    if (!source) return;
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
