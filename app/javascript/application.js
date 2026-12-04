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
