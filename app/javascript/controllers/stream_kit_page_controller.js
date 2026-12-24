import { Controller } from "@hotwired/stimulus"

// Organizer mode → Stream Kit. What is typed in the brand form is not lost by looking at another event without being
// asked, and the pictures of the stream are drawn again after a sponsor changes (its list is a frame of its own).
export default class extends Controller {
  static targets = ["preview"]
  static values = { leave: String }

  typed() { this.changed = true }

  ask(event) {
    if (!this.changed || window.confirm(this.leaveValue)) return
    event.stopImmediatePropagation()
    event.target.value = [...event.target.options].find((option) => option.defaultSelected)?.value ?? ""
  }

  drawAgain() { this.previewTargets.forEach((frame) => { frame.src = `${frame.src}` }) }
}
