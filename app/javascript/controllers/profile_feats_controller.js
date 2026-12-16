import { Controller } from "@hotwired/stimulus";

// A kind's feats on the profile (owner, 2026-12-16): five stickers in view and the rest behind the +N hexagon, which
// turns into a "−" while they show. A sticker's full name shows under the mouse (data-hover, set from the pointer
// itself: a CSS (hover: hover) rule is never true on a machine that reports no hovering device) or on a tap, kept
// inside the screen; one name at a time, gone on a tap elsewhere or after a few seconds.
const SHOWN_FOR = 3500;

export default class extends Controller {
  connect() {
    this.away = (event) => { if (!this.element.contains(event.target)) this.hide(); };
    document.addEventListener("click", this.away);
  }

  disconnect() {
    document.removeEventListener("click", this.away);
    clearTimeout(this.timer);
  }

  toggle(event) {
    const button = event.currentTarget;
    const open = this.element.dataset.open !== "true";
    this.element.dataset.open = String(open);
    button.setAttribute("aria-expanded", String(open));
    button.setAttribute("aria-label", open ? button.dataset.less : button.dataset.more);
    button.textContent = open ? "−" : `+${this.element.querySelectorAll("[data-feat-extra]").length}`;
  }

  show(event) {
    const feat = event.currentTarget.closest("[data-feat]");
    const was = feat.hasAttribute("data-shown");
    this.hide();
    if (was) return;
    this.place({ currentTarget: feat });
    feat.setAttribute("data-shown", "");
    this.timer = setTimeout(() => this.hide(), SHOWN_FOR);
  }

  // A mouse over a sticker shows its name; a finger's pointer is left to the tap (show).
  enter(event) {
    if (event.pointerType !== "mouse") return;
    this.place(event);
    event.currentTarget.setAttribute("data-hover", "");
  }

  leave(event) {
    event.currentTarget.removeAttribute("data-hover");
  }

  // Moves the name sideways so it never leaves the screen (a sticker near an edge on a phone).
  place({ currentTarget: feat }) {
    const name = feat.querySelector(".pf-feat-name");
    if (!name) return;
    name.style.setProperty("--nudge", "0px");
    const box = name.getBoundingClientRect();
    const room = document.documentElement.clientWidth;
    const nudge = box.left < 8 ? 8 - box.left : box.right > room - 8 ? room - 8 - box.right : 0;
    name.style.setProperty("--nudge", `${Math.round(nudge)}px`);
  }

  hide() {
    clearTimeout(this.timer);
    this.element.querySelectorAll("[data-shown]").forEach((feat) => feat.removeAttribute("data-shown"));
  }
}
