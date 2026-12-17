import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// The registration box of an event whose registration opens later (owner, 2026-12-17): once the opening time comes,
// the page reloads itself so Register appears. The server counts the seconds left (the phone's clock may be wrong);
// a short random wait spreads the reloads of everyone waiting on the same event. A phone that slept past the time
// reloads when it is shown again.
const SPREAD_MS = 4000
const LONGEST_WAIT_MS = 2 ** 31 - 1 // setTimeout's limit, about 24 days

export default class extends Controller {
  static values = { seconds: Number }

  connect() {
    this.due = Date.now() + Math.max(this.secondsValue, 0) * 1000 + Math.floor(Math.random() * SPREAD_MS)
    this.onShow = () => { if (document.visibilityState === "visible" && Date.now() >= this.due) this.reload() }
    document.addEventListener("visibilitychange", this.onShow)
    const wait = this.due - Date.now()
    if (wait < LONGEST_WAIT_MS) this.timer = setTimeout(() => this.reload(), Math.max(wait, 0))
  }

  disconnect() {
    clearTimeout(this.timer)
    document.removeEventListener("visibilitychange", this.onShow)
  }

  reload() {
    if (this.reloaded || !this.element.isConnected) return
    this.reloaded = true
    Turbo.visit(window.location.href, { action: "replace" })
  }
}
