import { Controller } from "@hotwired/stimulus"

// The organizer circuit page's shortcuts bar (owner's option 3, 2026-12-08): it stays under the top bar and lights the
// section being read; a click scrolls to the section (anchors, scroll-margin in the CSS).
export default class extends Controller {
  static targets = ["link"]

  connect() {
    this.sections = this.linkTargets.map((link) => document.querySelector(link.getAttribute("href")))
    this.onScroll = () => this.mark()
    window.addEventListener("scroll", this.onScroll, { passive: true })
    this.mark()
  }

  disconnect() {
    window.removeEventListener("scroll", this.onScroll)
  }

  mark() {
    const line = this.element.getBoundingClientRect().bottom + 24
    let current = 0
    this.sections.forEach((section, index) => {
      if (section && section.getBoundingClientRect().top <= line) current = index
    })
    if (window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 4) current = this.sections.length - 1
    if (current !== this.current) {
      this.current = current
      const link = this.linkTargets[current]
      const left = link.getBoundingClientRect().left - this.element.getBoundingClientRect().left + this.element.scrollLeft
      this.element.scrollTo({ left: left - 40, behavior: "smooth" })
    }
    this.linkTargets.forEach((link, index) => {
      link.classList.toggle("on", index === current)
      if (index === current) link.setAttribute("aria-current", "true")
      else link.removeAttribute("aria-current")
    })
  }
}
