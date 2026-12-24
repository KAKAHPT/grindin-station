// The line under the organizer's round page: how this computer stands for emergency mode (organizer/rounds/_no_internet).
// Loaded by that page alone, never through the import map. What the computer keeps is the store's business (store.js);
// here it is read, and while the page is open and the internet is there the copy of the event is made anew after each
// change, out of sight: a failure is for the next change to put right.
// While the event goes on in Emergency mode here and the site cannot be reached, this page is one from before (Back
// brings it from memory, or its tab was left open): it says so, and nothing on it can be pressed.
import { Controller } from "@hotwired/stimulus"
import { application } from "controllers/application"

// A burst of results is one question, and a busy round asks a few times a minute at most.
const AFTER_CHANGE = 3000
const BETWEEN = 15000
const DAY = { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" }

class NoInternetLine extends Controller {
  static targets = ["state", "link", "time"]
  static values = { event: String, copy: String, store: String, zone: String }

  connect() {
    if (!window.matchMedia("(min-width: 1024px)").matches || window.matchMedia("(pointer: coarse)").matches) return

    this.changed = () => this.#later(AFTER_CHANGE)
    // The page drawn again (somebody's change, or this person's), a table changed by a stream, the internet back.
    this.events = [[document, "turbo:load"], [document, "turbo:before-stream-render"], [window, "online"]]
    this.events.forEach(([on, name]) => on.addEventListener(name, this.changed))
    // Back from the emergency page, which may have prepared this computer: Back brings this page as it was.
    this.shown = (event) => event.persisted && this.#fromBefore()
    this.looked = () => !document.hidden && this.#fromBefore({ sure: false })
    window.addEventListener("pageshow", this.shown)
    window.addEventListener("offline", this.looked)
    document.addEventListener("visibilitychange", this.looked)
    this.#open()
  }

  disconnect() {
    clearTimeout(this.timer)
    this.timer = null
    this.events?.forEach(([on, name]) => on.removeEventListener(name, this.changed))
    window.removeEventListener("pageshow", this.shown)
    window.removeEventListener("offline", this.looked)
    document.removeEventListener("visibilitychange", this.looked)
  }

  // Back may also draw the page anew from the browser's disk, with or without internet: as old as one from memory.
  async #open() {
    await this.#show()
    await this.#fromBefore({ sure: performance.getEntriesByType("navigation")[0]?.type === "back_forward" })
    this.#later(0)
  }

  // Nothing ever prepared in this browser: it is not even asked for its database.
  async #kept() {
    try {
      const { Store, keptVersion } = await import(this.storeValue)
      if (!Store.used()) return null

      this.version = await keptVersion()

      this.kept = (this.store ??= await Store.open()).event(this.eventValue)
      return await this.kept.kept()
    } catch {
      return null // a private window, storage refused: the emergency page says why
    }
  }

  async #show() {
    const kept = await this.#kept()
    const state = this.alone ? "alone" : stateOf(kept, this.version)
    this.stateTargets.forEach((text) => { text.hidden = text.dataset.state !== state })
    this.linkTargets.forEach((link) => { link.hidden = !link.dataset.states.split(" ").includes(state) })
    if (state === "ready") this.timeTarget.textContent = this.timeTarget.dataset.words.replace("%{time}", this.#hour(kept.taken_at))
    this.element.dataset.shown = state
    return state
  }

  // sure: the page came from memory, so it is old whatever the internet does. Otherwise only the site's silence makes it so.
  async #fromBefore({ sure = true } = {}) {
    if (stateOf(await this.#kept(), this.version) !== "playing") return this.#show()

    if (sure) await this.#leaveAlone()
    if (await this.#siteAnswers()) return this.alone && location.reload()
    if (!this.alone) await this.#leaveAlone()
  }

  #leaveAlone() {
    this.alone = true
    document.querySelectorAll(".ob-acts, [data-round-staff]").forEach((part) => {
      part.inert = true
      part.classList.add("opacity-50")
    })
    return this.#show()
  }

  async #siteAnswers() {
    try {
      const response = await fetch(this.copyValue, { headers: { Accept: "application/json" }, cache: "no-store", signal: AbortSignal.timeout(8000) })
      return response.headers.has("X-Request-Id") // and not a venue's sign-in page
    } catch {
      return false
    }
  }

  // One wait at a time; a change during it, or during the question, is in the next copy.
  #later(wait) {
    if (this.timer) return
    const rest = (this.askedAt ?? -BETWEEN) + BETWEEN - performance.now()
    this.timer = setTimeout(async () => {
      this.timer = null
      await this.#refresh()
    }, Math.max(wait, rest))
  }

  async #refresh() {
    if (this.alone) return await this.#siteAnswers() && location.reload()

    const state = await this.#show()
    if (state !== "ready" && state !== "again") return
    if (!navigator.onLine) return

    this.askedAt = performance.now()
    const askedAt = Date.now()
    try {
      const response = await fetch(this.copyValue, { headers: { Accept: "application/json" }, cache: "no-store" })
      if (!response.ok) return

      await this.kept.refresh(await response.json(), askedAt)
      await this.#show()
    } catch { /* the internet went, or the disk is full: the copy from before is still there */ }
  }

  // In the event's own hours, with the day when it is not today's.
  #hour(time) {
    const zone = { timeZone: this.zoneValue }
    const day = (date) => date.toLocaleDateString("en-CA", zone)
    const taken = new Date(time)
    const page = document.documentElement.lang
    const language = page === "en" ? "en-GB" : page // "2 Jan", as the site writes it
    const parts = day(taken) === day(new Date()) ? { hour: "2-digit", minute: "2-digit" } : DAY
    return taken.toLocaleString(language, { ...zone, ...parts, hourCycle: "h23" })
  }
}

function stateOf(kept, version) {
  if (kept?.running) return "playing"
  if (!kept?.ready) return "prepare"

  // The site's rules or its emergency page are newer than this computer's: the old ones still work, but the time to
  // renew them is now.
  const older = (kept.site_engine && kept.site_engine !== kept.engine) || (kept.site_page && kept.site_page !== version)
  return older ? "again" : "ready"
}

application.register("no-internet-line", NoInternetLine)
