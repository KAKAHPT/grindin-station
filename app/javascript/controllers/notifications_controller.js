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

  // A dismissed card fades and the ones under it move up; the answer, which draws the list anew, waits for that
  // (owner, 2026-12-28). A list drawn meanwhile leaves out the cards still on their way.
  leave({ target }) {
    const card = target.closest("[data-popover-notification]");
    if (!card) return;
    this.leaving ||= new Map();
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.leaving.set(card.id, still ? { over: Promise.resolve() } : this.shut(card));
  }

  shut(card) {
    const { height, paddingTop, paddingBottom } = getComputedStyle(card);
    const gap = getComputedStyle(card.parentElement).rowGap;
    Object.assign(card.style, { overflow: "hidden", minHeight: "0" });
    const fade = card.animate({ opacity: [1, 0] }, { duration: 150, easing: "ease-out", fill: "forwards" });
    const move = card.animate({ height: [height, "0px"], paddingTop: [paddingTop, "0px"], paddingBottom: [paddingBottom, "0px"],
      borderWidth: ["1px", "0px"], marginBottom: ["0px", `-${gap}`] }, { delay: 120, duration: 200, easing: "ease-out", fill: "forwards" });
    return { over: move.finished.catch(() => {}), back: () => { fade.cancel(); move.cancel(); Object.assign(card.style, { overflow: "", minHeight: "" }); } };
  }

  // Not sent: the card comes back. Cut by the next dismissal, it may have arrived: that one's answer says.
  // The form may be gone from the page by then, with the list drawn anew meanwhile.
  left({ detail }) {
    const id = detail.formSubmission.formElement.closest("[data-popover-notification]")?.id;
    if (detail.success || !this.leaving?.has(id)) return;
    if (detail.success === false) {
      this.leaving.get(id).back?.();
      document.getElementById(id)?.style.removeProperty("display");
    }
    this.leaving.delete(id);
  }

  draw(event) {
    if (event.target.target !== "notifications_popover" || !this.leaving?.size) return;
    const { render } = event.detail, over = [...this.leaving.values()].map((card) => card.over);
    event.detail.render = async (stream) => {
      await Promise.all(over);
      const focused = document.activeElement?.id;
      await render(stream);
      if (focused) document.getElementById(focused)?.focus({ preventScroll: true });
      this.leaving.forEach((_, id) => {
        const card = document.getElementById(id);
        card ? card.style.display = "none" : this.leaving.delete(id);
      });
    };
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
