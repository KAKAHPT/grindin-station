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
