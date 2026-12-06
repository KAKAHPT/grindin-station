import { Controller } from "@hotwired/stimulus";

// The landing's four "seats" steps on one line: pointing at, focusing or tapping a name shows that step's text
// and hides the others. Without JavaScript the four texts are all listed.
// The picked step's name fills a bar in 5 s (CSS, step-progress) and the next step follows when it is full, round
// and round (owner, 2026-12-06: bigger and livelier). The bar stops while the pointer or the focus is in the steps;
// with reduced motion there is no bar, so nothing moves on by itself.
export default class extends Controller {
  static targets = ["tab", "text"];

  connect() {
    this.element.classList.add("steps-on");
    this.advance = this.advance.bind(this);
    this.element.addEventListener("animationend", this.advance);
    this.show(0);
  }

  disconnect() {
    this.element.removeEventListener("animationend", this.advance);
  }

  pick(event) {
    this.show(this.tabTargets.indexOf(event.currentTarget));
  }

  advance(event) {
    if (event.animationName !== "step-progress") return;
    const index = this.tabTargets.indexOf(event.target);
    if (index < 0 || event.target.getAttribute("aria-pressed") !== "true") return;
    this.show((index + 1) % this.tabTargets.length);
  }

  show(index) {
    this.tabTargets.forEach((tab, i) => tab.setAttribute("aria-pressed", i === index));
    this.textTargets.forEach((text, i) => text.classList.toggle("step-on", i === index));
  }
}
