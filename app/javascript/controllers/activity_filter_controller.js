import { Controller } from "@hotwired/stimulus";

// Organizer mode's dashboard on a phone (owner's option D, 2026-12-13): the activity is one list, and its Filter
// button opens a small menu of kinds (All, Needs you, Registrations, Rounds, Results). The pick sets data-filter on
// the activity; CSS hides what does not match. A tap outside or Escape closes the menu; a Turbo morph keeps the pick.
export default class extends Controller {
  static targets = ["menu", "toggle", "label"];

  connect() {
    this.outside = (event) => { if (!this.element.contains(event.target)) this.set(false); };
    this.escape = (event) => { if (event.key === "Escape") this.set(false); };
    this.keep = (event) => {
      const { attributeName } = event.detail;
      if ((event.target === this.element && attributeName === "data-filter") ||
          (event.target === this.menuTarget && attributeName === "data-open") ||
          (event.target === this.toggleTarget && attributeName === "aria-expanded")) event.preventDefault();
    };
    document.addEventListener("click", this.outside);
    document.addEventListener("keydown", this.escape);
    this.element.addEventListener("turbo:before-morph-attribute", this.keep);
  }

  disconnect() {
    document.removeEventListener("click", this.outside);
    document.removeEventListener("keydown", this.escape);
    this.element.removeEventListener("turbo:before-morph-attribute", this.keep);
  }

  toggle() {
    this.set(this.menuTarget.dataset.open !== "true");
  }

  pick(event) {
    const button = event.currentTarget;
    this.element.dataset.filter = button.dataset.actFilter;
    this.labelTarget.textContent = button.textContent.trim();
    this.menuTarget.querySelectorAll("[data-act-filter]").forEach((item) => {
      item.setAttribute("aria-pressed", String(item === button));
    });
    this.set(false);
  }

  set(open) {
    this.menuTarget.dataset.open = String(open);
    this.toggleTarget.setAttribute("aria-expanded", String(open));
  }
}
