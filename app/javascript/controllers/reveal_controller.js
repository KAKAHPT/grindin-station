import { Controller } from "@hotwired/stimulus";

// Items rise into place as they scroll into view (the landing's four rules). Without JavaScript, or with reduced
// motion, they are simply there: only a connected controller hides them first.
export default class extends Controller {
  static targets = ["item"];

  connect() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches || !("IntersectionObserver" in window)) return;
    this.element.classList.add("reveal-on");
    this.observer = new IntersectionObserver((entries) => entries.forEach((entry) => {
      if (!entry.isIntersecting) return;
      entry.target.classList.add("in");
      this.observer.unobserve(entry.target);
    }), { threshold: 0.3 });
    this.itemTargets.forEach((item) => this.observer.observe(item));
  }

  disconnect() {
    this.observer?.disconnect();
  }
}
