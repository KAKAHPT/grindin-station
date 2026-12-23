import { Controller } from "@hotwired/stimulus"

// A heading kept on one line by CSS (white-space: nowrap) shrinks its font, half a pixel at a time, until it fits its
// box (owner, 2026-12-07: a circuit's name on a phone); a name too long even at the smallest size wraps instead,
// inside a word when the word alone is too wide. It refits when the box's width changes and once the fonts load.
export default class extends Controller {
  static values = { min: { type: Number, default: 14 } }

  connect() {
    this.fit = this.fit.bind(this)
    this.observer = new ResizeObserver(() => {
      if (this.element.clientWidth !== this.width) this.fit()
    })
    this.observer.observe(this.element)
    document.fonts?.ready.then(this.fit)
  }

  disconnect() {
    this.observer.disconnect()
  }

  fit() {
    const el = this.element
    this.width = el.clientWidth
    el.style.fontSize = ""
    el.style.whiteSpace = ""
    el.style.overflowWrap = ""
    let size = parseFloat(getComputedStyle(el).fontSize)
    while (el.scrollWidth > el.clientWidth && size > this.minValue) {
      size -= 0.5
      el.style.fontSize = `${size}px`
    }
    if (el.scrollWidth > el.clientWidth) {
      Object.assign(el.style, { whiteSpace: "normal", overflowWrap: "anywhere", fontSize: "18px" })
    }
  }
}
