import { Controller } from "@hotwired/stimulus";

// The bell's pop-up: a tap on the bell opens or closes it instead of following the link to the notifications
// page; a tap elsewhere, Escape and leaving the page close it. Its frame loads the first time it opens and
// reloads on every later opening, so it shows what came in meanwhile.
export default class extends Controller {
  static targets = ["bell", "panel", "frame"];

  toggle(event) {
    event.preventDefault();
    this.panelTarget.hidden ? this.open() : this.close();
  }

  open() {
    if (this.opened) this.frameTarget.reload();
    this.opened = true;
    this.panelTarget.hidden = false;
    this.bellTarget.setAttribute("aria-expanded", "true");
  }

  close() {
    if (this.panelTarget.hidden) return;
    if (this.panelTarget.contains(document.activeElement)) this.bellTarget.focus();
    this.panelTarget.hidden = true;
    this.bellTarget.setAttribute("aria-expanded", "false");
  }

  outside(event) {
    if (!this.element.contains(event.target)) this.close();
  }
}
