import { Controller } from "@hotwired/stimulus";

// The viewer's menu under their picture (shared/_topbar). It opens by CSS: a mouse over the picture (:hover) or a tap
// on it (its focus, :focus-within). On an iPhone both stay after a tap on a part of the page that is not a button,
// so the menu lingered and sometimes took a second tap to close (owner on staging, 2026-12-15). Here a press
// anywhere but the menu's cards and the picture closes it at once (data-shut hides it whatever :hover or focus say),
// a second tap on the picture closes it too, and Escape. A mouse passing over the picture, a tap on it or a keyboard
// focus opens it again. A tap on the picture opens it by itself (data-open), never waiting for Safari's :hover or focus,
// which an iPhone does not always give after a tap (owner, 2026-12-15: the first tap often did nothing).
// The picture also takes the click itself (tap): an iPhone hands a tap's click to the nearest thing that takes clicks,
// which was the bell beside it, and a thumb a little off the picture sent its press to the bar (owner, later that day).
const CARDS = ".topbar-me-group, .topbar-me-foot a";
const TRIGGER = ".topbar-me-trigger";

export default class extends Controller {
  static targets = ["panel"];

  connect() {
    this.onDown = (event) => this.down(event);
    document.addEventListener("pointerdown", this.onDown, true);
    // A live refresh of the page (someone else's change) keeps a menu the viewer closed closed.
    this.keepShut = (event) => {
      const name = event.detail.attributeName;
      if (event.target === this.element && ["data-shut", "data-open", "data-hover"].includes(name)) event.preventDefault();
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keepShut);
    // The page goes to the Back button's store with the menu closed.
    this.forStore = () => this.shut(true);
    document.addEventListener("turbo:before-cache", this.forStore);
  }

  disconnect() {
    document.removeEventListener("pointerdown", this.onDown, true);
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepShut);
    document.removeEventListener("turbo:before-cache", this.forStore);
  }

  down(event) {
    const target = event.target instanceof Element ? event.target : null;
    const onTrigger = target && this.element.contains(target) && target.closest(TRIGGER);
    if (onTrigger) {
      // A mouse opens it by passing over the picture; only a touch or a pen toggles it.
      if (event.pointerType === "mouse") return;
      this.pressedAt = Date.now();
      if (this.held) this.shut(false);
      else this.open(true);
      return;
    }
    if (target && this.element.contains(target) && target.closest(CARDS)) return;
    if (!this.shown) return;
    this.pressedAt = Date.now();
    this.shut(true);
  }

  // The click of a tap whose press fell just beside the picture opens it; the click of a press already answered here
  // (a tap on the picture, or one that closed the menu) changes nothing, nor does a mouse's (the menu already shows).
  tap() {
    if (Date.now() - (this.pressedAt || 0) < 600 || this.shown) return;
    this.open(true);
  }

  // A mouse coming over the picture again, or a keyboard focus (not the one a tap gives), opens it again. The mouse's
  // own events say it is there (data-hover), since a browser may say it cannot hover while a mouse is plugged in (a
  // touch laptop in tablet mode, CI's Chrome) and CSS then shows nothing on :hover; leaving takes it away.
  enter(event) {
    if (event.pointerType !== "mouse") return;
    this.open();
    this.element.dataset.hover = "";
  }

  leave(event) {
    if (event.pointerType === "mouse") delete this.element.dataset.hover;
  }

  focus() {
    if (Date.now() - (this.pressedAt || 0) > 600) this.open();
  }

  escape() {
    if (this.shown) this.shut(true);
  }

  // held: a tap keeps it open until the next tap (a mouse's opening follows :hover and ends when it leaves).
  open(held = false) {
    delete this.element.dataset.shut;
    if (held) this.element.dataset.open = "";
  }

  shut(blur) {
    delete this.element.dataset.open;
    delete this.element.dataset.hover;
    this.element.dataset.shut = "";
    if (blur && this.element.contains(document.activeElement)) document.activeElement.blur();
  }

  get shown() {
    return this.hasPanelTarget && getComputedStyle(this.panelTarget).display !== "none";
  }

  // Open by a tap or kept open by focus, never counting :hover: Safari puts :hover on what a finger touches before the
  // press reaches here, so the first light tap found the menu "shown" and closed it (owner on a phone, 2026-12-17).
  get held() {
    if (this.element.hasAttribute("data-shut")) return false;
    return this.element.hasAttribute("data-open") || this.element.matches(":focus-within");
  }
}
