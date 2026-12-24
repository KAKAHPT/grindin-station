import { Controller } from "@hotwired/stimulus"

// Copies a text (data-copy-text-value) and says so on the button for a moment.
export default class extends Controller {
  static targets = ["button"]
  static values = { text: String, done: String }

  async copy() {
    await navigator.clipboard.writeText(this.textValue)
    const label = this.buttonTarget.textContent
    if (label === this.doneValue) return
    this.buttonTarget.textContent = this.doneValue
    setTimeout(() => { this.buttonTarget.textContent = label }, 2000)
  }
}
