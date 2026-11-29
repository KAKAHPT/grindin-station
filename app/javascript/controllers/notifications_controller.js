import { Controller } from "@hotwired/stimulus";

// The bell's pop-up: a tap on the bell opens or closes it instead of following the link to the notifications
// page; a tap elsewhere, Escape and leaving the page close it. Its frame loads the first time it opens and reloads
// on every later opening (also after Back, where the page comes from Turbo's cache), so it shows what came in
// meanwhile. A live morph refresh of the page (round, pairings) keeps the pop-up open and its rows.
export default class extends Controller {
  static targets = ["bell", "panel", "frame"];

  toggle(event) {
    event.preventDefault();
    this.panelTarget.hidden ? this.open() : this.close();
  }

  open() {
    if (this.frameTarget.hasAttribute("complete")) this.frameTarget.reload();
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

  // A dismiss button is replaced by the answer: keep keyboard focus inside the pop-up instead of losing it.
  keepFocus() {
    this.panelTarget.focus({ preventScroll: true });
  }

  // Morph refresh: the open state belongs to the client.
  keepAttribute(event) {
    const { attributeName } = event.detail;
    if ((event.target === this.panelTarget && attributeName === "hidden") ||
      (event.target === this.bellTarget && attributeName === "aria-expanded")) event.preventDefault();
  }

  // Morph refresh: the loaded rows stay (the server's markup has an empty frame).
  keepFrame(event) {
    if (event.target === this.frameTarget && this.frameTarget.hasAttribute("complete")) event.preventDefault();
  }
}
