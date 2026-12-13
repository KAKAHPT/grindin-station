import { Controller } from "@hotwired/stimulus";

// Back to the top on the long event lists (owner, 2026-12-13): the button shows once the page is scrolled down more
// than a screen (data-shown) and a tap scrolls to the top, smoothly unless the reader asked for reduced motion.
// A live refresh morphs the page and drops data-shown, so the state is worked out again after every render.
export default class extends Controller {
  connect() {
    this.update = this.update.bind(this);
    window.addEventListener("scroll", this.update, { passive: true });
    window.addEventListener("resize", this.update);
    document.addEventListener("turbo:morph", this.update);
    document.addEventListener("turbo:render", this.update);
    this.update();
  }

  disconnect() {
    window.removeEventListener("scroll", this.update);
    window.removeEventListener("resize", this.update);
    document.removeEventListener("turbo:morph", this.update);
    document.removeEventListener("turbo:render", this.update);
  }

  update() {
    const shown = window.scrollY > window.innerHeight;
    this.element.toggleAttribute("data-shown", shown);
    this.element.tabIndex = shown ? 0 : -1;
  }

  go() {
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    window.scrollTo({ top: 0, behavior: still ? "auto" : "smooth" });
    this.element.blur();
  }
}
