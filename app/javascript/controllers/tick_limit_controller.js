import { Controller } from "@hotwired/stimulus"

// A list of tick boxes with a limit (Eurostaff, Give the tickets): once `max` boxes are ticked the others cannot
// be, and a note says how many are picked. The server refuses more than the limit anyway.
export default class extends Controller {
  static targets = ["box", "note"]
  static values = { max: Number }

  connect() {
    this.count()
  }

  count() {
    const open = this.boxTargets.filter((box) => !box.dataset.held)
    const ticked = open.filter((box) => box.checked).length
    open.forEach((box) => { box.disabled = !box.checked && ticked >= this.maxValue })
    if (this.hasNoteTarget) this.noteTarget.textContent = this.noteTarget.dataset.text.replace("__N__", ticked)
  }
}
