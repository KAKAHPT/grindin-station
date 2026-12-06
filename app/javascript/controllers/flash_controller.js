import { Controller } from "@hotwired/stimulus"

// A success notice leaves on its own; alerts stay until closed.
export default class extends Controller {
  static values = { after: { type: Number, default: 2000 } }

  connect() {
    this.restart = this.restart.bind(this)
    this.element.addEventListener("turbo:morph-element", this.restart)
    this.restart()
  }

  disconnect() {
    this.element.removeEventListener("turbo:morph-element", this.restart)
    clearTimeout(this.timeout)
  }

  // A morph refresh reuses this element for the next notice without reconnecting the controller: the new
  // notice gets its full time, not what was left of the previous one's.
  restart() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.element.remove(), this.afterValue)
  }
}
