import { Controller } from "@hotwired/stimulus"

// Marks a sticky bar with data-stuck while it is held at its top (the event's Menu bar on phones, owner 2026-12-13),
// so its glass band shows only then. Checked on scroll, resize and after Turbo redraws the page, since a live morph
// drops the attribute the server never sent.
export default class extends Controller {
  connect() {
    this.check = this.check.bind(this)
    this.queue = () => {
      if (this.frame) return
      this.frame = requestAnimationFrame(() => { this.frame = null; this.check() })
    }
    window.addEventListener("scroll", this.queue, { passive: true })
    window.addEventListener("resize", this.queue)
    document.addEventListener("turbo:morph", this.queue)
    document.addEventListener("turbo:render", this.queue)
    this.check()
  }

  disconnect() {
    window.removeEventListener("scroll", this.queue)
    window.removeEventListener("resize", this.queue)
    document.removeEventListener("turbo:morph", this.queue)
    document.removeEventListener("turbo:render", this.queue)
    if (this.frame) cancelAnimationFrame(this.frame)
  }

  check() {
    const style = getComputedStyle(this.element)
    const stuck = style.position === "sticky" && window.scrollY > 0 &&
      this.element.getBoundingClientRect().top <= parseFloat(style.top) + 0.5
    this.element.toggleAttribute("data-stuck", stuck)
  }
}
