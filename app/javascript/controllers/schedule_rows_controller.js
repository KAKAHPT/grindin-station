import { Controller } from "@hotwired/stimulus"

// The schedule of the Final in Eurostaff → Public page: "Add a day" appends an empty day (a copy of the
// template), "Remove" takes one away. Without JavaScript the page still offers two empty days on every load.
export default class extends Controller {
  static targets = ["list", "template"]

  add() {
    this.listTarget.append(this.templateTarget.content.cloneNode(true))
    this.listTarget.lastElementChild?.querySelector("input")?.focus()
  }

  remove(event) {
    event.target.closest("[data-schedule-day]")?.remove()
  }
}
