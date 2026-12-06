// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails";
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

// The ✕ inside a search box clears the filter at once. Filters run in the browser already follow the input event the
// ✕ fires; a filter applied by the server (a GET form whose box came back with text) is sent again empty, so the
// whole list comes back without pressing Enter. Enter keeps its own submit (noted so it is not sent twice).
let searchEnterAt = -Infinity;
document.addEventListener("keydown", (event) => {
  if (event.key === "Enter" && event.target.matches?.('input[type="search"]')) searchEnterAt = event.timeStamp;
}, true);
document.addEventListener("search", (event) => {
  const input = event.target;
  if (!(input instanceof HTMLInputElement) || input.value !== "" || input.defaultValue === "") return;
  if (event.timeStamp - searchEnterAt < 500) return;
  const form = input.form;
  if (form && form.method === "get") form.requestSubmit();
}, true);

// iOS Safari's swipe from the side of the screen (back / forward) is off (owner, 2026-12-06): under a Turbo page
// Safari had no picture of the previous page and slid in a blank white one. A one-finger touch that starts within
// 24 px of the left or right edge has its default cancelled, which keeps Safari from starting the gesture; touches
// anywhere else, and pinches, are left alone.
const SWIPE_EDGE = 24;
document.addEventListener("touchstart", (event) => {
  if (event.touches.length !== 1) return;
  const x = event.touches[0].clientX;
  if (x < SWIPE_EDGE || x > window.innerWidth - SWIPE_EDGE) event.preventDefault();
}, { passive: false });
