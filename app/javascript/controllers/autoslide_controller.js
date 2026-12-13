import { Controller } from "@hotwired/stimulus";

// /events, featured strip on a phone: the boxes sit in one row, one at a time, that the visitor swipes sideways; it
// moves on to the next one by itself every interval (10 s), back to the first after the last. A touch restarts the
// wait. Nothing moves where the row does not overflow (computers) or for a visitor who asked for reduced motion.
// auto: false (the /events groups of tickets and circuits, owner 2026-12-13): the row never moves by itself; the
// controller only keeps the dots and See all.
export default class extends Controller {
  static targets = ["track", "dot"];
  static values = { interval: { type: Number, default: 10000 }, auto: { type: Boolean, default: true } };

  connect() {
    this.reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.restart = this.restart.bind(this);
    this.mark = this.mark.bind(this);
    this.trackTarget.addEventListener("scroll", this.mark, { passive: true });
    this.trackTarget.addEventListener("pointerdown", this.restart, { passive: true });
    this.trackTarget.addEventListener("touchstart", this.restart, { passive: true });
    this.restart();
  }

  disconnect() {
    clearInterval(this.timer);
    cancelAnimationFrame(this.marking);
    this.marking = null;
    this.trackTarget.removeEventListener("scroll", this.mark);
    this.trackTarget.removeEventListener("pointerdown", this.restart);
    this.trackTarget.removeEventListener("touchstart", this.restart);
  }

  restart() {
    clearInterval(this.timer);
    if (this.autoValue && !this.reduced) this.timer = setInterval(() => this.next(), this.intervalValue);
  }

  // The dots under a group of /events: the one of the box on screen is on. Once per frame at most, and only when the
  // box changes (owner, 2026-12-13: the row stuttered on an iPhone; reading the boxes' places on every scroll event
  // forced the page to lay itself out again in the middle of the swipe).
  mark() {
    if (!this.hasDotTarget || this.marking) return;
    this.marking = requestAnimationFrame(() => {
      this.marking = null;
      const track = this.trackTarget;
      const [first, second] = track.children;
      const step = second ? second.offsetLeft - first.offsetLeft : track.clientWidth;
      const current = Math.round(track.scrollLeft / (step || 1));
      if (this.dotTargets[current]?.classList.contains("on")) return; // read from the page: a redraw resets the dots
      this.dotTargets.forEach((dot, index) => dot.classList.toggle("on", index === current));
    });
  }

  // "See all" on a group of /events (phones): the row opens into the whole list below, and closes back.
  toggle(event) {
    const button = event.currentTarget;
    const open = this.element.classList.toggle("ev-slide-open");
    button.setAttribute("aria-expanded", String(open));
    button.textContent = open ? button.dataset.openLabel : button.dataset.closedLabel;
    if (!open) this.trackTarget.scrollTo({ left: 0 });
  }

  // The next box, or the first after the last; only when the row overflows (a phone).
  next() {
    const track = this.trackTarget;
    if (track.scrollWidth - track.clientWidth <= 2) return;
    const [first, second] = track.children;
    const step = second ? second.offsetLeft - first.offsetLeft : track.clientWidth;
    const atEnd = track.scrollLeft + track.clientWidth >= track.scrollWidth - 2;
    track.scrollTo({ left: atEnd ? 0 : track.scrollLeft + step, behavior: "smooth" });
  }
}
