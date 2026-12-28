import { Controller } from "@hotwired/stimulus";

// The ⋯ menus of the Judge Center's seats and tables (a <details>, 2026-12-12), also the pairings' round list and the
// organizer's Actions and Create menus. Only one is open at a time; a tap
// outside, Escape or picking an action closes it. On a phone the panel is a sheet from the bottom over a shade
// (CSS); html.seat-menu-open keeps the page behind it from scrolling. On a computer a menu with no room under it (the
// screen's bottom, or the page box that clips what passes its end, as the last tables do) opens upwards (data-up).
export default class extends Controller {
  connect() {
    // A live refresh (another judge's note or call) morphs the page: an open menu stays open, and the way it opened.
    this.keepOpen = (event) => {
      if (event.target === this.element && ["open", "data-up"].includes(event.detail.attributeName)) {
        event.preventDefault();
      }
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keepOpen);
    // A tap outside closes it; on a phone the shade is the menu's own ::before, so a tap on it reports the menu itself.
    // A tap, not a click: an iPhone sends no click for a tap on plain text or the background (owner, 2026-12-13, the
    // pairings' round list stayed open), and a finger that moves is a scroll, which leaves the menu open.
    this.down = (event) => {
      this.press = { x: event.clientX, y: event.clientY, target: event.target };
    };
    this.outside = (event) => {
      const press = this.press;
      this.press = null;
      if (!press || !this.element.open) return;
      if (Math.abs(event.clientX - press.x) > 10 || Math.abs(event.clientY - press.y) > 10) return;
      if (press.target === this.element || !this.element.contains(press.target)) this.close();
    };
    this.escape = (event) => {
      if (event.key !== "Escape" || !this.element.open) return;
      this.close();
      this.element.querySelector("summary")?.focus();
    };
    document.addEventListener("pointerdown", this.down, true);
    document.addEventListener("pointerup", this.outside, true);
    document.addEventListener("keydown", this.escape);
  }

  disconnect() {
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepOpen);
    document.removeEventListener("pointerdown", this.down, true);
    document.removeEventListener("pointerup", this.outside, true);
    document.removeEventListener("keydown", this.escape);
    this.element.open = false;
    this.sync();
  }

  toggled() {
    if (this.element.open) {
      document.querySelectorAll("details[data-controller~='seat-menu'][open]").forEach((menu) => {
        if (menu !== this.element) menu.open = false;
      });
      this.place();
    }
    this.sync();
  }

  // Downwards when the whole list fits under the button, else upwards when it fits there better.
  place() {
    this.element.removeAttribute("data-up");
    const panel = this.element.querySelector(".seat-menu-panel");
    if (!panel || getComputedStyle(panel).position !== "absolute") return; // the phone's sheet is fixed

    let top = 0;
    let bottom = window.innerHeight;
    for (let box = this.element.parentElement; box; box = box.parentElement) {
      const style = getComputedStyle(box);
      if (["hidden", "clip", "auto", "scroll"].includes(style.overflowY)) {
        const rect = box.getBoundingClientRect();
        top = Math.max(top, rect.top);
        bottom = Math.min(bottom, rect.bottom);
      }
    }
    const panelRect = panel.getBoundingClientRect();
    const button = this.element.getBoundingClientRect();
    const roomAbove = button.top - top;
    if (panelRect.top + panel.offsetHeight > bottom && roomAbove > bottom - button.bottom) this.element.setAttribute("data-up", "");
  }

  // An action was picked: the link or the button does its work, then the menu closes.
  picked(event) {
    if (event.target.closest("a, button")) setTimeout(() => this.close(), 0);
  }

  close() {
    this.element.open = false;
    this.sync();
  }

  // The page behind stays still only under the phone's sheet (a fixed panel over a shade). The other menus on this
  // controller (the pairings' round list, Actions, Create) open under their button and leave the page free: locking
  // it stopped the scroll and took the top bar away on an iPhone (owner, 2026-12-13).
  sync() {
    const sheet = [...document.querySelectorAll("details[data-controller~='seat-menu'][open] .seat-menu-panel")]
      .some((panel) => getComputedStyle(panel).position === "fixed");
    document.documentElement.classList.toggle("seat-menu-open", sheet);
  }
}
