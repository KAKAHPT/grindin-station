import { Controller } from "@hotwired/stimulus";

// /events, featured strip on a computer (owner's option B of four, 2026-12-06): every interval (3 s) the next box
// turns over to its back (date and time, format, players registered, View event) while the one turned before turns
// back to its front, one after the other along the row. A box under the mouse turns to its back and stays there until
// the mouse leaves. The turn is two halves (to the edge, swap the faces, back to flat), so no face is ever mirrored.
// Nothing turns on a phone (the strip swipes sideways there) or for a visitor who asked for reduced motion.
// While a box turns it is squeezed to its edge, so a mouse near its side is briefly not over it: that mouseleave is
// not a leave (it turned the box back, it grew under the mouse again and turned over again, shaking; owner,
// 2026-12-06). Once the box is flat again the mouse's last position says whether it is still over it.
const WIDE = "(min-width: 768px)";
const HALF_MS = 220;
const IN_MS = 260;

export default class extends Controller {
  static values = { interval: { type: Number, default: 3000 } };

  connect() {
    this.boxes = [...this.element.querySelectorAll(".lp-feat-mini")];
    this.wide = window.matchMedia(WIDE);
    this.reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.next = 0;
    this.hovered = null;
    this.reset = this.reset.bind(this);
    this.pointer = null;
    this.track = (event) => { this.pointer = { x: event.clientX, y: event.clientY }; };
    document.addEventListener("mousemove", this.track, { passive: true });
    this.boxes.forEach((box) => {
      box.addEventListener("mouseenter", () => this.hover(box));
      box.addEventListener("mouseleave", () => this.leave(box));
    });
    document.addEventListener("turbo:before-cache", this.reset);
    if (!this.reduced) this.timer = setInterval(() => this.step(), this.intervalValue);
  }

  disconnect() {
    clearInterval(this.timer);
    document.removeEventListener("turbo:before-cache", this.reset);
    document.removeEventListener("mousemove", this.track);
  }

  step() {
    if (!this.wide.matches || this.boxes.length === 0) return;
    const box = this.boxes[this.next % this.boxes.length];
    this.next += 1;
    this.boxes.forEach((other) => { if (other !== box && other !== this.hovered) this.turn(other, "front"); });
    if (box !== this.hovered) this.turn(box, "back");
  }

  hover(box) {
    if (!this.wide.matches) return;
    this.hovered = box;
    this.turn(box, "back");
  }

  leave(box) {
    if (this.hovered !== box || box.featTurning) return;
    this.hovered = null;
    this.turn(box, "front");
  }

  // Turns a box to a side: a quarter turn to the edge, the faces swapped, a quarter turn back to flat.
  turn(box, side) {
    if ((box.dataset.featSide || "front") === side) return;
    box.dataset.featSide = side;
    if (this.reduced) return this.show(box, side);
    clearTimeout(box.featTurn);
    box.featTurning = true;
    box.classList.remove("lp-feat-in");
    box.classList.add("lp-feat-out");
    box.featTurn = setTimeout(() => {
      this.show(box, box.dataset.featSide);
      box.classList.replace("lp-feat-out", "lp-feat-in");
      box.featTurn = setTimeout(() => this.settled(box), IN_MS);
    }, HALF_MS);
  }

  // The turn is over and the box flat: a hovered box the mouse is no longer over now turns back.
  settled(box) {
    box.featTurning = false;
    if (this.hovered === box && !this.under(box)) this.leave(box);
  }

  under(box) {
    if (!this.pointer) return false;
    const rect = box.getBoundingClientRect();
    const { x, y } = this.pointer;
    return x >= rect.left && x <= rect.right && y >= rect.top && y <= rect.bottom;
  }

  show(box, side) {
    const back = side === "back";
    const front = box.querySelector("[data-feat-front]");
    const backFace = box.querySelector("[data-feat-back]");
    front.toggleAttribute("inert", back);
    front.style.visibility = back ? "hidden" : "";
    backFace.hidden = !back;
    backFace.inert = !back;
  }

  reset() {
    this.hovered = null;
    this.boxes.forEach((box) => {
      clearTimeout(box.featTurn);
      box.featTurning = false;
      box.classList.remove("lp-feat-out", "lp-feat-in");
      delete box.dataset.featSide;
      this.show(box, "front");
    });
  }
}
