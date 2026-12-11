// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import { Turbo } from "@hotwired/turbo-rails";
import "controllers";

// Links marked data-keep-scroll (Previous / Next under a list) open the next page at the same scroll position
// instead of the top: the place is noted on the click and put back once the new page is drawn.
let keptScroll = null;
document.addEventListener("turbo:click", (event) => {
  keptScroll = event.target.closest("[data-keep-scroll]") ? window.scrollY : null;
});
document.addEventListener("turbo:load", () => {
  if (keptScroll === null) return;
  window.scrollTo(0, keptScroll);
  keptScroll = null;
});

// A page with such links (the tabs of a desk, a pager) is never shown from Turbo's stored copy while it loads: from
// the second visit on, that copy was drawn at the top of the page and then the page came back down, so switching
// tabs shook the page up and down (owner, 2026-12-10, Organizer mode). The Back button still shows the stored copy.
// Marked when the page is shown, because Turbo takes its copy before turbo:before-cache.
const noPreviewForKeptScroll = () => {
  if (document.querySelector("[data-keep-scroll], [data-keep-place]")) Turbo.cache.exemptPageFromPreview();
};
document.addEventListener("turbo:load", noPreviewForKeptScroll);
document.addEventListener("turbo:render", noPreviewForKeptScroll);

// Search boxes filter as you type (owner, 2026-12-06): no Enter needed. A search box of a GET form whose address is
// this page (filter bars, standings, admin lists) sends the form 300 ms after the last letter, and deleting the text
// (or the ✕) brings the whole list back. The page is refreshed in place (morph, scroll kept), so the box stays the
// same element with its focus and the phone keeps its keyboard; letters typed while the answer was on its way are
// kept. A form aimed at a turbo-frame on the page refreshes only that frame. A form that leads to another page (the landing's
// search, which opens /events) still waits for Enter. Filters run in the browser (pairings, Judge Center, profile)
// are not in such a form and keep their own input handlers.
const LIVE_SEARCH_DELAY = 300;
let liveSearchTimer = null;
document.addEventListener("input", (event) => {
  const input = event.target;
  if (!(input instanceof HTMLInputElement) || input.type !== "search") return;
  const form = input.form;
  if (!form || form.method !== "get") return;
  const url = new URL(form.action, window.location.href);
  if (url.pathname !== window.location.pathname) return;
  clearTimeout(liveSearchTimer);
  liveSearchTimer = setTimeout(() => {
    const frame = form.dataset.turboFrame;
    if (frame && frame !== "_top" && document.getElementById(frame)) return form.requestSubmit();
    url.search = new URLSearchParams(new FormData(form)).toString();
    Turbo.visit(url, { action: "replace", refresh: { method: "morph", scroll: "preserve" } });
  }, LIVE_SEARCH_DELAY);
});
// Enter still submits at once; the pending live search is dropped so the page is not asked for twice.
document.addEventListener("submit", () => clearTimeout(liveSearchTimer), true);
// The refresh would write the box's value back to what was sent; the box being typed in keeps its own text.
document.addEventListener("turbo:before-morph-attribute", (event) => {
  const target = event.target;
  if (event.detail.attributeName === "value" && target === document.activeElement && target.type === "search") {
    event.preventDefault();
  }
});

// Upcoming · Past on the event lists refreshes the page in place (owner, 2026-12-06): as a plain visit, Turbo first
// painted its stored copy of the other list at the top, then swapped the whole page and scrolled back down, which
// flashed on a phone. Morphing keeps the page, its banner art and the scroll position; only what changed is redrawn.
// Grid · List ([data-view-switch]) does the same: on an iPhone it still jumped to the top for a frame and came back.
document.addEventListener("click", (event) => {
  const link = event.target.closest?.("[data-list-filter] a[href], [data-view-switch] a[href]");
  if (!link || event.defaultPrevented || event.button !== 0) return;
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  Turbo.visit(link.href, { action: "replace", refresh: { method: "morph", scroll: "preserve" } });
});

// The filters refresh in place as well (owner, 2026-12-07): a select, a season button or a chip's ✕ loaded a whole new
// page, so on a computer the open filters drawer was drawn closed and opened again, a flash. A filter bar whose
// address is this page is sent as the same in-place refresh the search uses; its buttons and chips are links to this
// page and go the same way. A bar aimed at a turbo-frame, or at another page, is left alone.
const IN_PLACE = { action: "replace", refresh: { method: "morph", scroll: "preserve" } };
document.addEventListener("submit", (event) => {
  const form = event.target;
  if (!(form instanceof HTMLFormElement) || !form.matches("[data-filter-bar]") || form.method !== "get") return;
  const frame = form.dataset.turboFrame;
  if (frame && frame !== "_top") return;
  const url = new URL(form.action, window.location.href);
  if (url.pathname !== window.location.pathname) return;
  event.preventDefault();
  url.search = new URLSearchParams(new FormData(form)).toString();
  Turbo.visit(url, IN_PLACE);
});
document.addEventListener("click", (event) => {
  const link = event.target.closest?.("[data-filter-bar] .seg a[href], [data-filter-chips] a[href]");
  if (!link || event.defaultPrevented || event.button !== 0) return;
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  if (link.closest("turbo-frame") || new URL(link.href).pathname !== window.location.pathname) return;
  event.preventDefault();
  Turbo.visit(link.href, IN_PLACE);
});

// A standings page change (tournament and league standings, owner 2026-12-06) refreshes in place too, and so does
// a click on a column header that orders the tournament standings (owner, 2026-12-07). On a computer
// the page stays where it was; on a phone (under 640 px) it then moves to the start of the standings, under the top
// bar, since the reader was at the bottom of the list they have just left.
const STANDINGS_START = "[data-standings-search], [data-standings-card], [data-league-standings]";
document.addEventListener("click", (event) => {
  const link = event.target.closest?.("[data-standings-pages] a[href], a[data-standings-sort]");
  if (!link || event.defaultPrevented || event.button !== 0) return;
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  if (window.matchMedia("(max-width: 639px)").matches) {
    document.addEventListener("turbo:render", () => {
      const start = document.querySelector(STANDINGS_START);
      if (!start) return;
      const bar = document.querySelector(".topbar")?.getBoundingClientRect().bottom || 0;
      window.scrollTo(0, window.scrollY + start.getBoundingClientRect().top - bar - 10);
    }, { once: true });
  }
  Turbo.visit(link.href, { action: "replace", refresh: { method: "morph", scroll: "preserve" } });
});

// iOS Safari's swipe from the side of the screen (back / forward) is off (owner, 2026-12-06): under a Turbo page
// Safari had no picture of the previous page and slid in a blank white one. A one-finger touch that starts within
// 24 px of the left or right edge has its default cancelled, which keeps Safari from starting the gesture; touches
// anywhere else, and pinches, are left alone. A touch that starts on a control (the organizer menu's tab sits on the
// left edge, 24 px wide) is a tap, not a swipe: cancelling it lost the tap on an iPhone.
const SWIPE_EDGE = 24;
const EDGE_CONTROLS = "a, button, label, input, select, textarea, summary, [role=button]";
document.addEventListener("touchstart", (event) => {
  if (event.touches.length !== 1) return;
  if (event.target.closest?.(EDGE_CONTROLS)) return;
  const x = event.touches[0].clientX;
  if (x < SWIPE_EDGE || x > window.innerWidth - SWIPE_EDGE) event.preventDefault();
}, { passive: false });
