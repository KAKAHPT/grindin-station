import { Controller } from "@hotwired/stimulus"

// The circuit's Points card: the mode shows the tiers or the fixed table; tiers are added from the template and
// removed (the last one stays). Without JavaScript both tables show and the chosen mode still decides.
export default class extends Controller {
  static targets = ["bySize", "fixed", "rows", "row", "template"]

  switch(event) {
    const bySize = event.target.value === "by_size"
    this.bySizeTarget.hidden = !bySize
    this.fixedTarget.hidden = bySize
  }

  add() {
    this.rowsTarget.insertAdjacentHTML("beforeend", this.templateTarget.innerHTML)
  }

  remove(event) {
    if (this.rowTargets.length > 1) event.target.closest("tr").remove()
  }
}
