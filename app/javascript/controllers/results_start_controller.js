import { Controller } from "@hotwired/stimulus"

// A search, a filter or Grid · List used from a bar held under the top bar, far down a list, on a phone (/events; owner,
// 2026-12-22): the page first goes back to where the bar starts being held, so the new results show from their start
// and not from the middle, or past the end of a short list. Before the refresh, which then keeps that place.
export default class extends Controller {
  show(event) {
    // The search's own change event comes when the box is left, long after its results are there.
    if (event.type === "change" && event.target.type === "search") return
    const newTab = event.metaKey || event.ctrlKey || event.shiftKey || event.altKey
    if (event.type === "click" && (newTab || !event.target.closest("a[href]"))) return
    if (!this.element.hasAttribute("data-stuck") || !matchMedia("(max-width: 639.98px)").matches) return

    const held = parseFloat(getComputedStyle(this.element).top)
    this.element.style.position = "static"
    const top = this.element.getBoundingClientRect().top + window.scrollY - held
    this.element.style.position = ""
    window.scrollTo({ top, behavior: "instant" })
  }
}
