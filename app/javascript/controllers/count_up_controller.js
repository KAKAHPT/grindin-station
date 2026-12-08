import { Controller } from "@hotwired/stimulus";

// Circuit info (owner, 2026-12-08): its figures count up from 0 the first time the box comes into view. The page is
// served with the real numbers, which stay as they are without JavaScript and for reduced motion.
export default class extends Controller {
  static targets = ["number"];

  connect() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches || !("IntersectionObserver" in window)) return;
    this.observer = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return;
      this.observer.disconnect();
      this.run();
    }, { threshold: 0.3 });
    this.observer.observe(this.element);
  }

  disconnect() {
    this.observer?.disconnect();
    cancelAnimationFrame(this.frame);
  }

  run() {
    const numbers = this.numberTargets.map((el) => ({ el, end: Number(el.textContent.trim()), text: el.textContent }));
    const start = performance.now();
    const step = (now) => {
      const k = Math.min(1, (now - start) / 1200);
      const eased = 1 - Math.pow(1 - k, 3);
      numbers.forEach(({ el, end, text }) => { el.textContent = Number.isFinite(end) && k < 1 ? Math.round(end * eased) : text; });
      if (k < 1) this.frame = requestAnimationFrame(step);
    };
    this.frame = requestAnimationFrame(step);
  }
}
