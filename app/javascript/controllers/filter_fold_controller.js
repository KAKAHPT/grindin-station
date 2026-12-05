import { Controller } from "@hotwired/stimulus"

// Phones: the Filters button of shared/_filter_bar (fold: true) opens and closes the filters under it.
// The open state is kept for this page in sessionStorage, so it stays open after a filter reloads the page.
export default class extends Controller {
  static targets = ["panel", "button"]

  connect() {
    this.show(sessionStorage.getItem(this.key) === "open")
  }

  toggle() {
    const open = !this.panelTarget.hasAttribute("data-open")
    this.show(open)
    try { sessionStorage.setItem(this.key, open ? "open" : "closed") } catch { /* private mode: no memory */ }
  }

  show(open) {
    this.panelTarget.toggleAttribute("data-open", open)
    this.buttonTarget.setAttribute("aria-expanded", String(open))
  }

  get key() {
    return `filter-fold:${location.pathname}`
  }
}
