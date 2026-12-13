import { Controller } from "@hotwired/stimulus"

// The check-in prompt at the top of a tournament's pages (play/_check_in_prompt, owner 2026-12-13): Hide puts it away
// for the rest of the visit, in this tab, for this event only; the You card keeps Check in.
export default class extends Controller {
  static values = { key: String }

  connect() {
    if (this.hidden()) this.element.remove()
  }

  close() {
    try { sessionStorage.setItem(this.keyValue, "1") } catch (_) { /* private mode: hide for this page only */ }
    this.element.remove()
  }

  hidden() {
    try { return sessionStorage.getItem(this.keyValue) === "1" } catch (_) { return false }
  }
}
