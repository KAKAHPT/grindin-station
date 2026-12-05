import { Controller } from "@hotwired/stimulus"

// Event tickets lean slightly towards the mouse while it is over them (a few degrees, lifted a little) and settle
// back when it leaves. Only with a mouse; never for touch or with reduced motion.
// On a touch screen a ticket grows a little while a finger presses it (owner, 2026-12-05), held a moment after a
// quick tap so it shows; not when the finger is on a button (View event, Register: they must not move under the
// finger) or the decklist field, and never with reduced motion.
export default class extends Controller {
  static MAX_X = 7
  static MAX_Y = 9
  static PRESS_HOLD = 140

  connect() {
    this.connectPress()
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
    this.disconnectPress()
    if (!this.enabled) return

    this.element.removeEventListener("mousemove", this.move)
    this.element.removeEventListener("mouseleave", this.leave)
    this.element.style.transform = ""
  }

  move(event) {
    const box = this.element.getBoundingClientRect()
    const x = (event.clientX - box.left) / box.width
    const y = (event.clientY - box.top) / box.height
    const rotateX = (0.5 - y) * this.constructor.MAX_X
    const rotateY = (x - 0.5) * this.constructor.MAX_Y
    this.element.style.transform =
      `perspective(900px) rotateX(${rotateX.toFixed(2)}deg) rotateY(${rotateY.toFixed(2)}deg) translateY(-3px)`
  }

  leave() {
    this.element.style.transform = ""
  }

  connectPress() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    this.press = this.press.bind(this)
    this.release = this.release.bind(this)
    this.element.classList.add("press")
    this.element.addEventListener("pointerdown", this.press)
    for (const name of ["pointerup", "pointercancel", "pointerleave"]) this.element.addEventListener(name, this.release)
    document.addEventListener("turbo:before-cache", this.release)
  }

  disconnectPress() {
    if (!this.press) return

    this.element.removeEventListener("pointerdown", this.press)
    for (const name of ["pointerup", "pointercancel", "pointerleave"]) this.element.removeEventListener(name, this.release)
    document.removeEventListener("turbo:before-cache", this.release)
    clearTimeout(this.releaseTimer)
    this.element.classList.remove("is-pressed")
  }

  press(event) {
    if (event.pointerType !== "touch") return
    if (event.target.closest("input, textarea, select, button, .btn, .lp-evr-act, [data-my-decklist-form]")) return

    clearTimeout(this.releaseTimer)
    this.pressedAt = Date.now()
    this.element.classList.add("is-pressed")
  }

  release() {
    if (!this.element.classList.contains("is-pressed")) return

    const wait = Math.max(0, this.constructor.PRESS_HOLD - (Date.now() - this.pressedAt))
    this.releaseTimer = setTimeout(() => this.element.classList.remove("is-pressed"), wait)
  }
}
