import { Controller } from "@hotwired/stimulus";

// /events, featured row on a computer (owner, 2026-12-07): tilted boxes. While they all fit the row they stand still,
// spaced out (CSS, --n), and every interval the next one faces the visitor for a moment (.on), then turns back. When
// they no longer fit, the row is doubled (copies hidden from readers and the keyboard) and passes slowly from right
// to left (CSS animation, --dur), waiting while the mouse is on it. A box under the mouse faces the visitor (CSS).
// For reduced motion nothing takes turns or passes (the long row scrolls sideways instead).
const STEP = 256; // a box and the space after it, as in the stylesheet
const FACING_MS = 2200;

export default class extends Controller {
  static targets = ["track", "card"];
  static values = { interval: { type: Number, default: 3400 } };

  connect() {
    this.reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.build = this.build.bind(this);
    window.addEventListener("resize", this.build);
    this.build();
  }

  disconnect() {
    window.removeEventListener("resize", this.build);
    this.stop();
  }

  // Also runs on a page restored from Turbo's cache, which still holds the copies and a facing box.
  build() {
    this.stop();
    this.element.querySelectorAll("[data-feat-clone]").forEach((copy) => copy.remove());
    const cards = this.cardTargets;
    cards.forEach((card) => card.classList.remove("on"));
    const width = this.element.clientWidth;
    if (!width || !cards.length) return; // a phone: the row is not shown
    const still = cards.length * STEP <= width;
    this.element.classList.toggle("still", still);
    this.element.classList.toggle("run", !still);
    this.trackTarget.style.setProperty("--n", cards.length);
    this.trackTarget.style.setProperty("--dur", `${cards.length * 9}s`);
    if (still) this.takeTurns(cards);
    else cards.forEach((card) => this.trackTarget.append(this.copy(card)));
  }

  takeTurns(cards) {
    if (this.reduced) return;
    let index = -1;
    const step = () => {
      if (this.element.matches(":hover")) return;
      index = (index + 1) % cards.length;
      const card = cards[index];
      card.classList.add("on");
      this.facing = setTimeout(() => card.classList.remove("on"), FACING_MS);
    };
    // The first box turns after one interval, not at once: the row first shows still, every box in its place
    // (owner, 2026-12-15).
    this.timer = setInterval(step, this.intervalValue);
  }

  copy(card) {
    const copy = card.cloneNode(true);
    copy.dataset.featClone = "";
    copy.removeAttribute("data-feat-row-target");
    copy.setAttribute("aria-hidden", "true");
    copy.tabIndex = -1;
    return copy;
  }

  stop() {
    clearInterval(this.timer);
    clearTimeout(this.facing);
  }
}
