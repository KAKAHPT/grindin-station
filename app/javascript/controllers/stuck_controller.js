import { Controller } from "@hotwired/stimulus"

// Marks a sticky bar with data-stuck while it is held at its top (the event's Menu bar on phones, owner 2026-12-13),
// so its glass band shows only then. Checked on scroll, resize and after Turbo redraws the page, since a live morph
// drops the attribute the server never sent.
//
// The band fades in and out as the reader scrolls. A page that arrives with the bar already held (a pick from the
// Menu bar opens there) shows the band whole from its first frame, and a live refresh keeps the mark: the band faded
// in on every new page and dipped on every refresh, which blinked behind the bar (owner on a phone, 2026-12-17).
export default class extends Controller {
  connect() {
    this.check = this.check.bind(this)
    this.queue = () => {
      if (this.frame) return
      this.frame = requestAnimationFrame(() => { this.frame = null; this.check() })
    }
    this.settle = () => this.check(true)
    this.keepMark = (event) => {
      if (event.target === this.element && event.detail.attributeName === "data-stuck") event.preventDefault()
    }
    window.addEventListener("scroll", this.queue, { passive: true })
    window.addEventListener("resize", this.queue)
    document.addEventListener("turbo:load", this.settle)
    document.addEventListener("turbo:morph", this.settle)
    document.addEventListener("turbo:render", this.settle)
    this.element.addEventListener("turbo:before-morph-attribute", this.keepMark)
    this.check(true)
  }

  disconnect() {
    window.removeEventListener("scroll", this.queue)
    window.removeEventListener("resize", this.queue)
    document.removeEventListener("turbo:load", this.settle)
    document.removeEventListener("turbo:morph", this.settle)
    document.removeEventListener("turbo:render", this.settle)
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepMark)
    if (this.frame) cancelAnimationFrame(this.frame)
  }

  // at once: the band takes its new state with no fade (the page arrived or was redrawn, nobody scrolled)
  check(atOnce = false) {
    const style = getComputedStyle(this.element)
    const stuck = style.position === "sticky" && window.scrollY > 0 &&
      this.element.getBoundingClientRect().top <= parseFloat(style.top) + 0.5
    if (stuck === this.element.hasAttribute("data-stuck")) return
    if (!atOnce) return this.element.toggleAttribute("data-stuck", stuck)

    this.element.setAttribute("data-stuck-now", "")
    this.element.toggleAttribute("data-stuck", stuck)
    getComputedStyle(this.element, "::before").opacity // the band's new state is taken now, with no fade
    requestAnimationFrame(() => this.element.removeAttribute("data-stuck-now"))
  }
}
