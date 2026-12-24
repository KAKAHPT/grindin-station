import { Controller } from "@hotwired/stimulus"

// A notice (shared/_notices) leaves on its own, but not while the pointer or the keyboard is on it: then it has its whole
// time again. An alert brings no time and stays until its button closes it. Each shows once: one that comes with a page
// Turbo stored (Back) carries the mark and goes. Not taken off as Turbo stores the page: it does so for a # link too.
export default class extends Controller {
  static values = { after: Number }

  connect() {
    if ("shown" in this.element.dataset) return this.close()
    this.element.dataset.shown = ""
    this.leave()
  }

  disconnect() {
    this.stay()
  }

  stay() {
    clearTimeout(this.timeout)
  }

  leave() {
    this.stay()
    if (this.hasAfterValue) this.timeout = setTimeout(() => this.close(), this.afterValue)
  }

  close() {
    this.element.remove()
  }
}
