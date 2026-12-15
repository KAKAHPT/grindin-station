import { Controller } from "@hotwired/stimulus";

// An event's phone menu (shared/_tabs_drawer, owner's option E1, 2026-12-15): the pages open as a short list right
// under the button, and the page behind does not scroll while it is open. On opening, the list fits the room left
// under the button; with too little room the page first moves up so the bar sits under the top bar.
const ROOM = 240; // px a list needs before the page is moved up
const EDGE = 12; // px kept free under the list

export default class extends Controller {
  static targets = ["panel", "button"];

  connect() {
    // Someone else's change refreshes the page in place: the open list keeps the height fitted to this screen.
    this.keepFit = (event) => {
      if (this.hasPanelTarget && event.target === this.panelTarget && event.detail.attributeName === "style") {
        event.preventDefault();
      }
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keepFit);
  }

  disconnect() {
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepFit);
  }

  fit() {
    const panel = this.panelTarget;
    panel.style.maxHeight = "";
    if (panel.dataset.open !== "true") return;

    let room = window.innerHeight - this.buttonTarget.getBoundingClientRect().bottom - EDGE;
    if (room < ROOM) {
      const top = document.querySelector(".topbar")?.getBoundingClientRect().bottom ?? 0;
      window.scrollBy({ top: this.element.getBoundingClientRect().top - top - 8, behavior: "instant" });
      room = window.innerHeight - this.buttonTarget.getBoundingClientRect().bottom - EDGE;
    }
    panel.style.maxHeight = `${Math.max(Math.min(room - 8, window.innerHeight * 0.7, 512), 120)}px`;
  }
}
