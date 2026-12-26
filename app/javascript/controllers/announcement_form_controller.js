import { Controller } from "@hotwired/stimulus"

// Admin → Notices: a strip has a kind and hours, a notice under the bell does not; the button says what it does and how
// many people it reaches, and only the bell, which cannot be taken back, asks first.
export default class extends Controller {
  static values = { buttons: Object }
  static targets = ["stripOnly", "button"]

  connect() {
    this.show()
  }

  show() {
    const place = this.picked("place")
    const words = this.buttonsValue[this.picked("audience")]
    this.stripOnlyTargets.forEach((element) => {
      element.hidden = place !== "top"
      element.querySelectorAll("input").forEach((input) => { input.disabled = place !== "top" })
    })
    this.buttonTarget.textContent = words[place]
    if (place === "bell") this.buttonTarget.dataset.turboConfirm = words.ask
    else delete this.buttonTarget.dataset.turboConfirm
  }

  picked(field) {
    return this.element.querySelector(`input[name="announcement[${field}]"]:checked`).value
  }
}
