import { Controller } from "@hotwired/stimulus"

// The Filters button of shared/_filter_bar (fold: true): on phones it opens the filters under it, on wider screens in a
// drawer from the right over a shade (✕, the shade or Escape close it). The open state is kept for this page in
// sessionStorage, so it stays open after a filter reloads the page or the search refreshes the list in place (morph).
export default class extends Controller {
  static targets = ["panel", "button", "shade"]

  connect() {
    this.restore()
  }

  // Put back the stored state without the slide (a reload, or a morph that dropped the open marks).
  restore() {
    this.panelTarget.setAttribute("data-instant", "")
    this.show(sessionStorage.getItem(this.key) === "open")
    requestAnimationFrame(() => requestAnimationFrame(() => this.panelTarget.removeAttribute("data-instant")))
  }

  toggle() {
    this.set(!this.panelTarget.hasAttribute("data-open"))
  }

  close() {
    if (this.panelTarget.hasAttribute("data-open")) this.set(false)
  }

  set(open) {
    this.show(open)
    try { sessionStorage.setItem(this.key, open ? "open" : "closed") } catch { /* private mode: no memory */ }
  }

  show(open) {
    this.panelTarget.toggleAttribute("data-open", open)
    if (this.hasShadeTarget) this.shadeTarget.toggleAttribute("data-open", open)
    this.buttonTarget.setAttribute("aria-expanded", String(open))
  }

  get key() {
    return `filter-fold:${location.pathname}`
  }
}
