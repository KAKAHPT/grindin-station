import { Controller } from "@hotwired/stimulus"

// Event tickets lean slightly towards the mouse while it is over them (a few degrees, lifted a little) and settle
// back when it leaves. Only with a mouse; never for touch or with reduced motion.
// On a touch screen a ticket stays still (owner, 2026-12-07: the groups slide sideways there).
// Owner, 2026-12-10: it leaned too much and away from the mouse, as if running from it; now at most 1.5° up or down
// and 2° sideways, and the side under the mouse comes forward.
export default class extends Controller {
  static MAX_X = 3
  static MAX_Y = 4

  connect() {
    this.enabled = window.matchMedia("(hover: hover) and (pointer: fine)").matches &&
      !window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (!this.enabled) return

    this.move = this.move.bind(this)
    this.leave = this.leave.bind(this)
    this.element.classList.add("tilt")
    this.element.addEventListener("mousemove", this.move)
    this.element.addEventListener("mouseleave", this.leave)
  }

  disconnect() {
    if (!this.enabled) return

    this.element.removeEventListener("mousemove", this.move)
    this.element.removeEventListener("mouseleave", this.leave)
    this.element.style.transform = ""
  }

  move(event) {
    const box = this.element.getBoundingClientRect()
    const x = (event.clientX - box.left) / box.width
    const y = (event.clientY - box.top) / box.height
    const rotateX = (y - 0.5) * this.constructor.MAX_X
    const rotateY = (0.5 - x) * this.constructor.MAX_Y
    this.element.style.transform =
      `perspective(900px) rotateX(${rotateX.toFixed(2)}deg) rotateY(${rotateY.toFixed(2)}deg) translateY(-3px)`
  }

  leave() {
    this.element.style.transform = ""
  }
}
