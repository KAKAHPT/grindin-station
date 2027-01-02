import { Controller } from "@hotwired/stimulus"

// My decks' card views (computers, 2026-12-09). View cards loads a deck's cards into the deck_cards frame under the
// deck cards; this marks the open deck (white ring, its button reads Hide cards), switches the four views (the last one
// is remembered), fills the large preview with the card under the mouse and closes (Hide cards, ✕ Close, Escape).
const VIEW_KEY = "deck_cards_view"
const VIEWS = ["stacks", "mana", "grid", "list"]

export default class extends Controller {
  static targets = ["frame"]

  connect() {
    this.openId = this.held()
    this.onLoad = this.loaded.bind(this)
    this.onKey = (event) => { if (event.key === "Escape" && this.openId) this.close() }
    // A deck card redrawn live (an import finishing) comes back plain: mark it again.
    this.onStream = (event) => {
      const render = event.detail.render
      event.detail.render = async (stream) => { await render(stream); this.mark() }
    }
    if (this.hasFrameTarget) this.frameTarget.addEventListener("turbo:frame-load", this.onLoad)
    document.addEventListener("keydown", this.onKey)
    document.addEventListener("turbo:before-stream-render", this.onStream)
  }

  disconnect() {
    if (this.hasFrameTarget) this.frameTarget.removeEventListener("turbo:frame-load", this.onLoad)
    document.removeEventListener("keydown", this.onKey)
    document.removeEventListener("turbo:before-stream-render", this.onStream)
  }

  // The deck the frame holds: a page refreshed in place takes its cards away, Back brings them again.
  held() {
    return (this.hasFrameTarget && this.frameTarget.querySelector("[data-deck-cards]")?.dataset.deckCards) || null
  }

  // The open deck's own button closes instead of loading the same cards again.
  toggle(event) {
    this.openId = this.held()
    if (this.openId && event.currentTarget.dataset.deckCardsOpen === this.openId) {
      event.preventDefault()
      this.close()
    }
  }

  loaded() {
    const panel = this.frameTarget.querySelector("[data-deck-cards]")
    const wasOpen = Boolean(this.openId)
    this.openId = panel ? panel.dataset.deckCards : null
    this.mark()
    if (!panel) return
    this.show(null, this.savedView())
    if (!wasOpen) {
      const top = this.frameTarget.getBoundingClientRect().top + window.scrollY - this.covered() - 11
      window.scrollTo({ top, behavior: this.behavior() })
    }
  }

  // How far down the bars held at the top of the screen reach: the top bar and, on a phone, the event's Menu bar.
  covered() {
    const bar = document.querySelector(".event-bar")
    if (!bar?.offsetHeight) return 65
    const style = getComputedStyle(bar)
    return style.position === "sticky" ? parseFloat(style.top) + bar.offsetHeight : 65
  }

  behavior() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"
  }

  show(event, name) {
    const view = name || event.currentTarget.dataset.deckViewButton
    try { localStorage.setItem(VIEW_KEY, view) } catch { /* private mode: the view is simply not remembered */ }
    this.frameTarget.querySelectorAll("[data-deck-view-button]").forEach((button) => {
      const on = button.dataset.deckViewButton === view
      button.classList.toggle("on", on)
      button.setAttribute("aria-selected", on)
    })
    this.frameTarget.querySelectorAll("[data-deck-view]").forEach((pane) => {
      pane.classList.toggle("on", pane.dataset.deckView === view)
    })
  }

  hover(event) {
    const card = event.target.closest("[data-deck-row], img[data-deck-card]")
    if (!card) return
    const src = card.dataset.img ?? card.getAttribute("src")
    if (!src) return
    const image = this.frameTarget.querySelector("[data-deck-preview-image]")
    const name = this.frameTarget.querySelector("[data-deck-preview-name]")
    if (image.getAttribute("src") === src) return
    image.src = src
    image.alt = card.dataset.name ?? card.alt
    image.hidden = false
    if (name) name.textContent = card.dataset.name ?? card.alt
  }

  close() {
    const opener = this.element.querySelector(`[data-deck-cards-open="${this.openId}"]`)
    this.openId = null
    this.frameTarget.removeAttribute("src")
    this.frameTarget.replaceChildren()
    this.mark()
    // On a tournament's Metagame, back to the player it was opened from when a long decklist took it off the screen.
    if (!this.element.closest(".mm-page") || !opener?.getClientRects().length) return
    const box = opener.getBoundingClientRect()
    if (box.top < this.covered() || box.bottom > window.innerHeight) opener.scrollIntoView({ block: "center", behavior: this.behavior() })
  }

  mark() {
    this.element.classList.toggle("dk-open", Boolean(this.openId))
    this.element.querySelectorAll("[data-deck-cards-open]").forEach((link) => {
      const on = link.dataset.deckCardsOpen === this.openId
      link.closest(".deck-card")?.classList.toggle("dk-on", on)
      const label = link.querySelector("[data-deck-cards-label]")
      if (label) label.textContent = on ? link.dataset.labelHide : link.dataset.labelView
      link.setAttribute("aria-expanded", on)
    })
  }

  savedView() {
    let view = null
    try { view = localStorage.getItem(VIEW_KEY) } catch { /* private mode */ }
    return VIEWS.includes(view) ? view : "stacks"
  }
}
