import { Controller } from "@hotwired/stimulus"

// The Filters button of shared/_filter_bar (fold: true): it opens the filters in a drawer from the right over a shade
// (✕, the shade, Escape or a phone's Show results close it). The open state is kept for this page in sessionStorage, so it stays open after a filter reloads the page or the search refreshes the list in place (morph).
export default class extends Controller {
  static targets = ["panel", "button", "shade"]

  connect() {
    // On a phone the drawer covers the page: one left open (the Back button) does not open by itself on the next visit.
    // Filtering refreshes the page in place, which does not connect again, so the drawer stays open meanwhile.
    if (matchMedia("(max-width: 639.98px)").matches) sessionStorage.removeItem(this.key)
    this.restore()
  }

  // Put back the stored state without the slide (a reload, or a morph that dropped the open marks).
  restore() {
    this.panelTarget.setAttribute("data-instant", "")
    this.show(sessionStorage.getItem(this.key) === "open")
    requestAnimationFrame(() => requestAnimationFrame(() => this.panelTarget.removeAttribute("data-instant")))
  }

  // The page as the server sends it has the filters closed: a morph leaves the open marks as they are here, so open
  // filters do not close and reopen (owner, 2026-12-06).
  keep(event) {
    const marked = [this.panelTarget, this.buttonTarget, this.hasShadeTarget && this.shadeTarget].includes(event.target)
    if (marked && ["data-open", "aria-expanded", "data-instant"].includes(event.detail.attributeName)) event.preventDefault()
  }

  // The second tap of a finger's quick double tap lands on the drawer that has just come in: it would pick a filter.
  toggle(event) {
    this.set(!this.panelTarget.hasAttribute("data-open"))
    if (event?.pointerType !== "touch" || !this.panelTarget.hasAttribute("data-open")) return
    this.panelTarget.style.pointerEvents = "none"
    setTimeout(() => { this.panelTarget.style.pointerEvents = "" }, 400)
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
