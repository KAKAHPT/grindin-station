import { Controller } from "@hotwired/stimulus"

// /my-events grid (owner, 2026-12-10): opening one ticket's decklist (the + of shared/_ticket_deck) grows only that
// ticket. A grid row stretches every ticket to its tallest one, so while a deck is open the other tickets keep the
// height they had with every deck closed (measured then) and stop stretching; all closed, the row is left alone.
export default class extends Controller {
  connect() {
    this.measure = this.measure.bind(this)
    this.update = this.update.bind(this)
    this.element.addEventListener("click", this.measure, true) // before the fold opens: fonts and images are in
    this.element.addEventListener("change", this.update)
    window.addEventListener("resize", this.measure)
    this.measure()
  }

  disconnect() {
    this.element.removeEventListener("click", this.measure, true)
    this.element.removeEventListener("change", this.update)
    window.removeEventListener("resize", this.measure)
  }

  get tickets() {
    return Array.from(this.element.children)
  }

  open(ticket) {
    return ticket.querySelector(".me-deck-check:checked") !== null
  }

  measure() {
    if (this.tickets.some((ticket) => this.open(ticket))) return
    this.heights = new Map(this.tickets.map((ticket) => [ticket, ticket.getBoundingClientRect().height]))
  }

  update(event) {
    if (!event.target.matches(".me-deck-check")) return
    const anyOpen = this.tickets.some((ticket) => this.open(ticket))
    this.tickets.forEach((ticket) => {
      const height = this.heights?.get(ticket)
      if (anyOpen && !this.open(ticket) && height) {
        ticket.style.height = `${height}px`
        ticket.style.alignSelf = "start"
      } else {
        ticket.style.height = ""
        ticket.style.alignSelf = ""
      }
    })
  }
}
