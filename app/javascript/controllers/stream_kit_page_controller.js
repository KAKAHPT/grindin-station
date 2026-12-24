import { Controller } from "@hotwired/stimulus"

// Organizer mode → Stream Kit. What is typed in the brand form is not lost by looking at another event without being
// asked, and the pictures of the stream are drawn again after a sponsor changes (its list is a frame of its own).
export default class extends Controller {
  static targets = ["preview", "readable", "unreadable"]
  static values = { leave: String }

  typed() { this.changed = true }

  ask(event) {
    if (!this.changed || window.confirm(this.leaveValue)) return
    event.stopImmediatePropagation()
    event.target.value = [...event.target.options].find((option) => option.defaultSelected)?.value ?? ""
  }

  // As StreamKit::Look#readable?: 3 to 1 against the plates it is written on.
  colour({ target: { value } }) {
    const light = (hex) => [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255)
      .map((part) => (part <= 0.03928 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4))
      .reduce((sum, part, at) => sum + part * [0.2126, 0.7152, 0.0722][at], 0)
    const readable = (light(value) + 0.05) / (light("#111315") + 0.05) >= 3
    this.readableTarget.hidden = !readable
    this.unreadableTarget.hidden = readable
  }

  drawAgain() { this.previewTargets.forEach((frame) => { frame.src = `${frame.src}` }) }
}
