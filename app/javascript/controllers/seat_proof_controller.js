import { Controller } from "@hotwired/stimulus";

// The landing's seat proof: Grindin or Random draw swaps every bar, value and figure to the other seating (both sets
// are in the page as data-fair / data-random) and counts the big number to its new value.
export default class extends Controller {
  static targets = ["mode", "bar", "value", "never", "caption", "big"];

  pick(event) {
    const mode = event.currentTarget.dataset.mode;
    this.modeTargets.forEach((button) => {
      const on = button.dataset.mode === mode;
      button.classList.toggle("on", on);
      button.setAttribute("aria-pressed", on);
    });
    this.barTargets.forEach((bar) => {
      bar.style.width = `${bar.dataset[mode]}%`;
      bar.classList.toggle("rand", mode === "random");
    });
    [...this.valueTargets, ...this.neverTargets, ...this.captionTargets].forEach((el) => { el.textContent = el.dataset[mode]; });
    this.count(this.bigTarget, Number(this.bigTarget.dataset[mode]));
  }

  count(el, to) {
    const from = parseFloat(el.textContent) || 0;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) { el.textContent = to.toFixed(1); return; }
    const start = performance.now();
    const step = (now) => {
      const p = Math.min(1, (now - start) / 900);
      el.textContent = (from + (to - from) * (1 - (1 - p) ** 3)).toFixed(1);
      if (p < 1) requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  }
}
