import { Controller } from "@hotwired/stimulus";

// Roster: Stats in a row's ⋯ (or a "+") shows or hides the stats row that follows it.
export default class extends Controller {
  connect() {
    // A live refresh of the standings leaves the rows the reader opened open.
    this.keepOpen = (event) => {
      const el = event.target;
      if (event.detail.attributeName === "hidden" && this.openRows.includes(el)) event.preventDefault();
      if (event.detail.attributeName === "aria-expanded" && el.getAttribute("aria-expanded") === "true") event.preventDefault();
    };
    this.keepSign = (event) => {
      if (event.target.matches?.("[data-sign]") && event.target.closest("[aria-expanded=true]")) event.preventDefault();
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keepOpen);
    this.element.addEventListener("turbo:before-morph-element", this.keepSign);
  }

  disconnect() {
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepOpen);
    this.element.removeEventListener("turbo:before-morph-element", this.keepSign);
  }

  get openRows() {
    return [...this.element.querySelectorAll("[aria-expanded=true][aria-controls]")]
      .map((button) => document.getElementById(button.getAttribute("aria-controls")));
  }

  toggle(event) {
    const button = event.currentTarget;
    const row = document.getElementById(button.getAttribute("aria-controls"));
    if (!row) return;

    const open = row.hidden;
    row.hidden = !open;
    button.setAttribute("aria-expanded", String(open));
    const sign = button.querySelector("[data-sign]"); // a menu's line has none
    if (sign) sign.textContent = open ? "−" : "+";
  }
}
