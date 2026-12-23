import { Controller } from "@hotwired/stimulus";

// Back to the top on the long event lists (owner, 2026-12-13). The tap goes to the top of the list being read, not of
// the page (owner, later that day): the page's [data-to-top-anchor] (the pairings' round and search line, the
// standings' search) lands just under what stays on screen above it (the top bar, and on a phone the event's Menu
// bar); a page without one goes to its top. Smooth unless the reader asked for reduced motion. The button shows
// (data-shown) once the list's top is more than half a screen above the screen. A live refresh morphs the page and
// drops data-shown, so the state is worked out again after every render.
export default class extends Controller {
  connect() {
    this.update = this.update.bind(this);
    this.noteRound = () => { this.round = this.shownRound(); };
    this.bringBack = this.bringBack.bind(this);
    document.addEventListener("turbo:before-render", this.noteRound);
    document.addEventListener("turbo:morph", this.bringBack);
    window.addEventListener("scroll", this.update, { passive: true });
    window.addEventListener("resize", this.update);
    document.addEventListener("turbo:morph", this.update);
    document.addEventListener("turbo:render", this.update);
    this.update();
  }

  disconnect() {
    document.removeEventListener("turbo:before-render", this.noteRound);
    document.removeEventListener("turbo:morph", this.bringBack);
    window.removeEventListener("scroll", this.update);
    window.removeEventListener("resize", this.update);
    document.removeEventListener("turbo:morph", this.update);
    document.removeEventListener("turbo:render", this.update);
  }

  update() {
    const shown = window.scrollY > this.target() + window.innerHeight / 2;
    this.element.toggleAttribute("data-shown", shown);
    this.element.tabIndex = shown ? 0 : -1;
  }

  shownRound() {
    return document.querySelector("[data-round-number]")?.dataset.roundNumber;
  }

  // A shorter round (the Top 16, the final) came out by itself while the reader was further down: with no table left on
  // the screen, back to the top of the pairings instead of the page's footer (2026-12-23).
  bringBack() {
    if (!window.grindinLiveRefresh?.() || this.shownRound() === this.round) return;
    requestAnimationFrame(() => {
      const seen = [...document.querySelectorAll("[data-pairing-table]")].some((table) => {
        const box = table.getBoundingClientRect();
        return box.height > 0 && box.bottom > 130 && box.top < window.innerHeight;
      });
      if (!seen) this.go();
    });
  }

  go() {
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    window.scrollTo({ top: this.target(), behavior: still ? "auto" : "smooth" });
    this.element.blur();
  }

  // Where the page scrolls to: the anchor's place minus the bars that stick to the top of the screen once there.
  target() {
    const anchor = document.querySelector("[data-to-top-anchor]");
    if (!anchor) return 0;
    let covered = 0;
    document.querySelectorAll(".topbar, .event-bar").forEach((bar) => {
      const style = getComputedStyle(bar);
      if (!bar.offsetParent && style.position !== "fixed") return; // hidden (display: none)
      if (style.position === "sticky" || style.position === "fixed") {
        covered = Math.max(covered, (parseFloat(style.top) || 0) + bar.offsetHeight);
      }
    });
    const top = anchor.getBoundingClientRect().top + window.scrollY - covered - 8;
    return Math.max(0, Math.round(top));
  }
}
