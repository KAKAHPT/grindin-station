import { Controller } from "@hotwired/stimulus";

// The landing's featured events (owner's option C, 2026-12-08): one at a time beside the claim, its cover behind
// the page, moving on every few seconds and back to the first after the last; a thumbnail picks one and restarts
// the wait. The shown event counts down to its start each second. Nothing turns by itself for reduced motion.
export default class extends Controller {
  static targets = ["item", "backdrop", "thumb"];
  static values = { every: { type: Number, default: 6000 } };

  connect() {
    this.index = 0;
    this.still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.clock = setInterval(() => this.tick(), 1000);
    this.show(0);
  }

  disconnect() {
    clearInterval(this.clock);
    clearTimeout(this.timer);
  }

  pick(event) {
    this.show(Number(event.currentTarget.dataset.index));
  }

  show(index) {
    if (!this.itemTargets.length) return;
    this.index = (index + this.itemTargets.length) % this.itemTargets.length;
    this.itemTargets.forEach((item, at) => { item.hidden = at !== this.index; });
    this.backdropTargets.forEach((layer, at) => layer.classList.toggle("on", at === this.index));
    this.thumbTargets.forEach((thumb, at) => {
      thumb.classList.remove("on");
      void thumb.offsetWidth; // restart the progress line
      thumb.classList.toggle("on", at === this.index);
    });
    this.tick();
    clearTimeout(this.timer);
    if (!this.still && this.itemTargets.length > 1) this.timer = setTimeout(() => this.show(this.index + 1), this.everyValue);
  }

  tick() {
    const item = this.itemTargets[this.index];
    const starts = Number(item?.dataset.starts);
    if (!starts) return;
    const left = Math.max(0, starts - Math.floor(Date.now() / 1000));
    const parts = { days: Math.floor(left / 86400), hours: Math.floor((left % 86400) / 3600), minutes: Math.floor((left % 3600) / 60), seconds: left % 60 };
    item.querySelectorAll("[data-unit]").forEach((cell) => { cell.textContent = String(parts[cell.dataset.unit]).padStart(2, "0"); });
  }
}
