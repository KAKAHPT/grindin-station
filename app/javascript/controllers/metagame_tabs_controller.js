import { Controller } from "@hotwired/stimulus"

// Metagame tab of a finished tournament (owner, 2026-12-10): Top cut · Commanders · Cards are tabs. One panel shows at
// a time and the page never moves: as links to the sections they scrolled the page, to its bottom when the sections
// below were short. The panels' box keeps the tallest height seen so far, so a shorter tab cannot pull the page up
// either. Without JavaScript the links still lead to the sections, all shown. On a phone the same tabs sit in a
// button's list (the pairings' round button, owner 2026-12-13), whose label follows the open tab.
export default class extends Controller {
  static targets = ["tab", "panel", "panels", "label"]

  connect() {
    this.show("top")
    this.element.toggleAttribute("data-ready", true) // the styles hid the other panels until now
  }

  select(event) {
    event.preventDefault()
    const name = event.currentTarget.dataset.panel
    if (this.hasPanelsTarget) {
      const box = this.panelsTarget
      box.style.minHeight = `${Math.max(box.offsetHeight, parseFloat(box.style.minHeight) || 0)}px`
    }
    this.show(name)
  }

  show(name) {
    this.tabTargets.forEach((tab) => {
      const on = tab.dataset.panel === name
      tab.classList.toggle("on", on)
      if (on) tab.setAttribute("aria-current", "true")
      else tab.removeAttribute("aria-current")
    })
    this.panelTargets.forEach((panel) => { panel.hidden = panel.dataset.panel !== name })
    // The phone's button names the open tab (owner, 2026-12-13).
    const open = this.tabTargets.find((tab) => tab.dataset.panel === name)
    if (open && this.hasLabelTarget) this.labelTarget.textContent = open.textContent.trim()
  }
}
