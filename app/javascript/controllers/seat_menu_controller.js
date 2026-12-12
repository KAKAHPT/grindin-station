import { Controller } from "@hotwired/stimulus";

// The ⋯ menus of the Judge Center's seats and tables (a <details>, 2026-12-12). Only one is open at a time; a tap
// outside, Escape or picking an action closes it. On a phone the panel is a sheet from the bottom over a shade
// (CSS); html.seat-menu-open keeps the page behind it from scrolling.
export default class extends Controller {
  connect() {
    // A live refresh (another judge's note or call) morphs the page: an open menu stays open.
    this.keepOpen = (event) => {
      if (event.target === this.element && event.detail.attributeName === "open") event.preventDefault();
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keepOpen);
    this.outside = (event) => {
      if (this.element.open && !this.element.contains(event.target)) this.close();
    };
    this.escape = (event) => {
      if (event.key !== "Escape" || !this.element.open) return;
      this.close();
      this.element.querySelector("summary")?.focus();
    };
    document.addEventListener("click", this.outside);
    document.addEventListener("keydown", this.escape);
  }

  disconnect() {
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepOpen);
    document.removeEventListener("click", this.outside);
    document.removeEventListener("keydown", this.escape);
    this.element.open = false;
    this.sync();
  }

  toggled() {
    if (this.element.open) {
      document.querySelectorAll("details[data-controller~='seat-menu'][open]").forEach((menu) => {
        if (menu !== this.element) menu.open = false;
      });
    }
    this.sync();
  }

  // An action was picked: the link or the button does its work, then the menu closes.
  picked(event) {
    if (event.target.closest("a, button")) setTimeout(() => this.close(), 0);
  }

  close() {
    this.element.open = false;
    this.sync();
  }

  sync() {
    const open = document.querySelector("details[data-controller~='seat-menu'][open]") !== null;
    document.documentElement.classList.toggle("seat-menu-open", open);
  }
}
