import { Controller } from "@hotwired/stimulus";

// The top bar's entries with a menu: Euro (shared/_topbar_euro_group) and Leaderboards (shared/_topbar_leaderboards).
// From 1280 px its menu shows under the mouse (data-hover, set here from the mouse's own pointer events, since a browser may say it cannot hover
// while a mouse is plugged in: a touch laptop in tablet mode, CI's Chrome; plus CSS :hover where it can) and the
// keyboard's focus (:focus-within); a tap or a pen toggles it here (data-open),
// and a press outside, Escape or leaving the page closes it (data-shut hides it whatever :hover or focus say, which an
// iPhone or iPad keeps after a tap). The mouse coming back or a keyboard focus opens it again. Below 1280 px the CSS
// draws Euro's two links as drawer lines, and Leaderboards is a line whose click, by finger or mouse, opens and closes it.
export default class extends Controller {
  static targets = ["label"];

  connect() {
    this.onDown = (event) => this.down(event);
    document.addEventListener("pointerdown", this.onDown, true);
    // Someone else's change refreshing the page keeps the menu as the viewer left it.
    this.keep = (event) => {
      const name = event.detail.attributeName;
      const own = event.target === this.element && ["data-open", "data-shut", "data-hover"].includes(name);
      if (own || (event.target === this.labelTarget && name === "aria-expanded")) event.preventDefault();
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keep);
  }

  disconnect() {
    document.removeEventListener("pointerdown", this.onDown, true);
    this.element.removeEventListener("turbo:before-morph-attribute", this.keep);
  }

  // In the drawer only the line itself opens and closes: closing on any press moved the lines under the finger.
  down(event) {
    if (this.drawer) return;
    const target = event.target instanceof Element ? event.target : null;
    if (target && this.labelTarget.contains(target)) {
      // A mouse opens it by passing over the label; only a touch or a pen toggles it.
      if (event.pointerType === "mouse") return;
      this.pressedAt = Date.now();
      this.held ? this.close() : this.open();
      return;
    }
    if (target && this.element.contains(target)) return;
    if (this.held || !("shut" in this.element.dataset)) this.close();
  }

  // The click of a press answered above changes nothing; Enter or Space on the label (a click with no press) toggles.
  click(event) {
    if (!this.drawer && (Date.now() - (this.pressedAt || 0) < 600 || event.detail !== 0)) return;
    this.held ? this.close() : this.open();
  }

  enter(event) {
    if (event.pointerType !== "mouse") return;
    delete this.element.dataset.shut;
    this.element.dataset.hover = "";
  }

  leave(event) {
    if (event.pointerType === "mouse") delete this.element.dataset.hover;
  }

  focus() {
    if (Date.now() - (this.pressedAt || 0) > 600) delete this.element.dataset.shut;
  }

  escape() {
    this.close();
  }

  open() {
    delete this.element.dataset.shut;
    this.element.dataset.open = "";
    this.labelTarget.setAttribute("aria-expanded", "true");
  }

  close() {
    delete this.element.dataset.open;
    delete this.element.dataset.hover;
    this.element.dataset.shut = "";
    this.labelTarget.setAttribute("aria-expanded", "false");
    if (this.element.contains(document.activeElement)) document.activeElement.blur();
  }

  get drawer() {
    return !matchMedia("(min-width: 1280px)").matches;
  }

  get held() {
    return "open" in this.element.dataset;
  }
}
