import { Controller } from "@hotwired/stimulus";

// The player panel's frame on a circuit page (owner, 2026-12-07: it must come and go smoothly). Closing slides the
// panel out before the frame is emptied; picking another player while it is open swaps the content in place,
// without sliding in again.
export default class extends Controller {
  connect() {
    this.swap = (event) => {
      if (!this.element.querySelector("[data-circuit-player]")) return;
      event.detail.newFrame.querySelectorAll(".cp-panel, .cp-veil").forEach((el) => el.classList.add("cp-swap"));
    };
    this.element.addEventListener("turbo:before-frame-render", this.swap);
  }

  disconnect() {
    this.element.removeEventListener("turbo:before-frame-render", this.swap);
    clearTimeout(this.timer);
  }

  close() {
    const panel = this.element.querySelector(".cp-panel");
    if (!panel || this.element.classList.contains("cp-leaving")) return;
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (still) return this.empty();
    this.element.classList.add("cp-leaving");
    panel.addEventListener("animationend", () => this.empty(), { once: true });
    this.timer = setTimeout(() => this.empty(), 400);
  }

  empty() {
    clearTimeout(this.timer);
    this.element.classList.remove("cp-leaving");
    this.element.removeAttribute("src");
    this.element.innerHTML = "";
  }
}
