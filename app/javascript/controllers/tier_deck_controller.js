import { Controller } from "@hotwired/stimulus"

// The circuit page's points tiers as a deck on the banner: every 3 s the front card flies off and goes to the back
// (data-pos 0 is the front; the styles place the others behind). Stops while the pointer is over it, and never
// moves with reduced motion or a single tier.
export default class extends Controller {
  static targets = ["card"]

  connect() {
    this.order = this.cardTargets.map((_, index) => index)
    if (this.cardTargets.length < 2 || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    this.hold = false
    this.enter = () => (this.hold = true)
    this.leave = () => (this.hold = false)
    this.element.addEventListener("mouseenter", this.enter)
    this.element.addEventListener("mouseleave", this.leave)
    this.timer = setInterval(() => this.next(), 3000)
  }

  disconnect() {
    clearInterval(this.timer)
    clearTimeout(this.landing)
    this.element.removeEventListener("mouseenter", this.enter)
    this.element.removeEventListener("mouseleave", this.leave)
  }

  next() {
    if (this.hold) return

    const front = this.cardTargets[this.order[0]]
    front.classList.add("fly")
    this.landing = setTimeout(() => {
      this.order.push(this.order.shift())
      this.order.forEach((card, position) => (this.cardTargets[card].dataset.pos = position))
      front.classList.remove("fly")
    }, 600)
  }
}
