import { Controller } from "@hotwired/stimulus";

// Organizer mode's dashboard on a phone (owner's option D, 2026-12-13): the activity is one list, and its Filter
// button opens a small menu of kinds (All, Needs you, Registrations, Rounds, Results). The pick sets data-filter on
// the activity; CSS hides what does not match. A tap outside or Escape closes the menu; a Turbo morph keeps the pick.
// The box often ends the page, whose box clips what passes its end: then the menu opens upwards (data-up), as the
// Judge Center's seat menus do (owner's iPhone, 2026-12-16: Rounds and Results were cut). The activity's one Dismiss
// all sends the pick (scope).
export default class extends Controller {
  static targets = ["menu", "toggle", "label"];

  connect() {
    this.outside = (event) => { if (!this.element.contains(event.target)) this.set(false); };
    this.escape = (event) => { if (event.key === "Escape") this.set(false); };
    this.keep = (event) => {
      const { attributeName } = event.detail;
      if ((event.target === this.element && attributeName === "data-filter") ||
          (event.target === this.menuTarget && ["data-open", "data-up"].includes(attributeName)) ||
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

  // Dismiss all clears what the filter shows (owner, 2026-12-16): the pick goes with its form as it is sent.
  sendPick(event) {
    const field = event.target.querySelector("input[name=scope]");
    if (field) field.value = this.element.dataset.filter || "all";
  }

  set(open) {
    this.menuTarget.dataset.open = String(open);
    this.toggleTarget.setAttribute("aria-expanded", String(open));
    if (open) this.place();
  }

  // Downwards when the whole menu fits under the button (the screen, the top bar and every box that clips), else
  // upwards when there is more room above.
  place() {
    const menu = this.menuTarget;
    menu.removeAttribute("data-up");
    let top = document.querySelector("[data-topbar]")?.getBoundingClientRect().bottom || 0;
    let bottom = window.innerHeight;
    for (let box = menu.parentElement; box; box = box.parentElement) {
      if (["hidden", "clip", "auto", "scroll"].includes(getComputedStyle(box).overflowY)) {
        const rect = box.getBoundingClientRect();
        top = Math.max(top, rect.top);
        bottom = Math.min(bottom, rect.bottom);
      }
    }
    const button = this.toggleTarget.getBoundingClientRect();
    if (menu.getBoundingClientRect().bottom > bottom && button.top - top > bottom - button.bottom) {
      menu.setAttribute("data-up", "");
    }
  }
}
