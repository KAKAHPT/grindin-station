import { Controller } from "@hotwired/stimulus"

// A Commander field (shared/_commander_fields): as the player types, the names of real commander cards are fetched
// from the site's own list (/commanders?q=) and offered under the field (a native datalist, so phones show their own
// picker). The server refuses a name that is not in the list, so a typo never gets saved.
export default class extends Controller {
  static targets = ["input", "list"]
  static values = { url: String }

  suggest({ target }) {
    clearTimeout(this.timer)
    const typed = target.value.trim()
    if (typed.length < 2) return
    this.timer = setTimeout(() => this.load(typed), 150)
  }

  async load(typed) {
    const response = await fetch(`${this.urlValue}?q=${encodeURIComponent(typed)}`, { headers: { Accept: "application/json" } })
    if (!response.ok) return
    const names = await response.json()
    this.listTarget.replaceChildren(...names.map((name) => Object.assign(document.createElement("option"), { value: name })))
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
