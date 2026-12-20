// List · Calendar in a circuit's Next events (owner, 2026-12-20): the buttons show one or the other, ‹ › move
// between the calendar's months (all drawn by the server, one shown at a time).
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["list", "calendar", "tab", "month", "title", "previous", "next"]

  connect() {
    this.index = Math.max(0, this.monthTargets.findIndex((month) => !month.hidden))
    this.render()
  }

  show(event) {
    const view = event.currentTarget.dataset.view
    this.listTarget.hidden = view !== "list"
    this.calendarTarget.hidden = view !== "calendar"
    this.element.dataset.calendarView = view
    this.tabTargets.forEach((tab) => tab.setAttribute("aria-pressed", String(tab.dataset.view === view)))
  }

  previous() { this.move(-1) }

  next() { this.move(1) }

  move(step) {
    const index = this.index + step
    if (index < 0 || index >= this.monthTargets.length) return
    this.index = index
    this.render()
  }

  render() {
    this.monthTargets.forEach((month, i) => (month.hidden = i !== this.index))
    this.titleTargets.forEach((title, i) => (title.hidden = i !== this.index))
    this.previousTarget.disabled = this.index === 0
    this.nextTarget.disabled = this.index === this.monthTargets.length - 1
  }
}
