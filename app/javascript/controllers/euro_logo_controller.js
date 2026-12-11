import { Controller } from "@hotwired/stimulus"

// The city under the championship's logo on /euro: its letters come in one after the other. The CSS does the
// motion (and none of it for reduced motion); this only wraps each letter and gives it its turn.
export default class extends Controller {
  connect() {
    if (this.element.dataset.split) return
    const text = this.element.textContent.trim()
    this.element.textContent = ""
    Array.from(text).forEach((letter, index) => {
      const span = document.createElement("span")
      span.textContent = letter === " " ? " " : letter
      span.style.animationDelay = `${0.9 + index * 0.09}s`
      this.element.append(span)
    })
    this.element.dataset.split = "1"
  }
}
