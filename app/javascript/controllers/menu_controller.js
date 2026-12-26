import { Controller } from "@hotwired/stimulus";

// Top bar on phones: the menu button opens the drawer (links, language) from the left; its close button, a tap on
// the darkened page, Escape and leaving the page (Turbo cache) close it.
// The open state belongs to the client: a Turbo morph refresh (round page broadcasts) keeps the
// panel's data-open and the button's aria-expanded instead of resetting them to the server's "false".
export default class extends Controller {
  static targets = ["panel", "button"];

  connect() {
    this.keepState = (event) => {
      const { attributeName } = event.detail;
      // A page refreshed in place (league page, 2026-12-13) may morph this element while its panel is not in it yet.
      // The panel's style is where the bar stands (set below).
      const owned = (this.hasPanelTarget && event.target === this.panelTarget && ["data-open", "style"].includes(attributeName)) ||
        (this.hasButtonTarget && event.target === this.buttonTarget && attributeName === "aria-expanded");
      if (owned) event.preventDefault();
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keepState);
  }

  disconnect() {
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepState);
  }

  toggle() {
    this.set(this.panelTarget.dataset.open !== "true");
  }

  close() {
    this.set(false);
  }

  set(open) {
    // Closing hides the focused link or button: hand focus back to the menu button so keyboard users keep their place.
    if (!open && this.panelTarget.contains(document.activeElement)) this.buttonTarget.focus();
    // Where the bar stands now: under a strip at the top of the page, until the page goes up.
    if (open) this.panelTarget.style.setProperty("--bar-top", `${Math.max(0, this.element.getBoundingClientRect().top)}px`);
    this.panelTarget.dataset.open = String(open);
    this.buttonTarget.setAttribute("aria-expanded", String(open));
  }
}
