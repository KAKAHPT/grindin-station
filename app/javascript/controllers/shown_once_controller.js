import { Controller } from "@hotwired/stimulus"

// A window with something shown only once (a key just made): it opens as it reaches the page and leaves it when closed.
export default class extends Controller {
  connect() {
    if (!this.element.open) this.element.showModal()
  }

  close() {
    this.element.close()
  }

  gone() {
    this.element.remove()
  }
}
