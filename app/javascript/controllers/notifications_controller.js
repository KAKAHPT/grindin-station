import { Controller } from "@hotwired/stimulus";

// The bell's pop-up: a tap on the bell opens or closes it instead of following the link to the notifications
// page; a tap elsewhere, Escape and leaving the page close it. Its rows come with the page (it opens whole at once),
// the frame fetches fresh ones the first time it shows and reloads on every later opening (also after Back, where
// the page comes from Turbo's cache), so it shows what came in meanwhile. A live morph refresh of the page (round, pairings) keeps the pop-up open and its rows. It never shows
// together with the viewer's menu (which opens on hover or focus): opening it takes the focus off the picture, and the
// menu opening (focus or pointer on the picture) closes it (owner, 2026-12-05).
export default class extends Controller {
  static targets = ["bell", "panel", "frame", "list"];

  toggle(event) {
    event.preventDefault();
    this.panelTarget.hidden ? this.open() : this.close();
  }

  open() {
    if (document.activeElement?.closest("[data-user-menu]")) document.activeElement.blur();
    if (this.frameTarget.hasAttribute("complete")) this.frameTarget.reload();
    this.panelTarget.hidden = false;
    this.listTop = 0;
    if (this.hasListTarget) this.listTargetConnected(this.listTarget);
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

  // The viewer's menu is opening: one pop-up at a time.
  userMenu(event) {
    if (event.target.closest?.("[data-user-menu]")) this.close();
  }

  // A dismiss button is replaced by the answer: the next card's X takes the focus (the one before it for the last card,
  // the pop-up itself for the only card and for Clear), and Turbo gives it back by its id once the answer is drawn.
  keepFocus({ currentTarget }) {
    const buttons = [...this.panelTarget.querySelectorAll("[data-notification-dismiss]")];
    const at = buttons.indexOf(currentTarget);
    const next = at < 0 ? null : buttons[at + 1] || buttons[at - 1];
    (next || this.panelTarget).focus({ preventScroll: true });
  }

  // A new list (the fresh rows, the answer to a dismiss) stays scrolled where the old one was.
  listTargetConnected(list) {
    list.scrollTop = this.listTop || 0;
    this.scrolled();
  }

  // Notes the list's place, and whether there is more below (the cards then darken above the buttons).
  scrolled() {
    if (this.panelTarget.hidden || !this.hasListTarget) return;
    const list = this.listTarget;
    this.listTop = list.scrollTop;
    list.toggleAttribute("data-more", list.scrollHeight - list.clientHeight - list.scrollTop > 1);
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
