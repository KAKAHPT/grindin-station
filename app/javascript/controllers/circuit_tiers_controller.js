import { Controller } from "@hotwired/stimulus"

// The circuit's Points card: the mode shows the tier cards or the fixed card; tier cards are added from the template
// (before the "+ Add a tier" card, which goes at the most there may be) and removed (the last one stays). Without JavaScript both show and the chosen mode
// still decides.
export default class extends Controller {
  static targets = ["bySize", "fixed", "rows", "row", "template", "adder"]
  static values = { max: Number }

  rowTargetConnected() { this.room() }

  rowTargetDisconnected() { this.room() }

  room() {
    if (this.hasAdderTarget) this.adderTarget.hidden = this.rowTargets.length >= this.maxValue
  }

  switch(event) {
    const bySize = event.target.value === "by_size"
    this.bySizeTarget.hidden = !bySize
    this.fixedTarget.hidden = bySize
  }

  add() {
    this.adderTarget.insertAdjacentHTML("beforebegin", this.templateTarget.innerHTML)
    this.adderTarget.previousElementSibling.querySelector("input")?.focus()
  }

  remove(event) {
    if (this.rowTargets.length > 1) event.target.closest("[data-circuit-tiers-target='row']").remove()
  }
}
