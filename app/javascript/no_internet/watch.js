// Is the internet back? Found out by really reaching the site, never by what the browser believes: the event's own
// status, every some seconds. While the event is run here and the site answers, the site is told so (the hold).
import { Site } from "no_internet/site"
import { siteTime } from "no_internet/store"

const AWAY = 15_000
const HERE = 45_000
// A clock this much off, or less, is not worth writing down again.
const CLOCK_STEP = 2_000
const REFUSED = ["sign_in", "not_found", "switched_off"]
const ANSWERS = ["here", ...REFUSED]
const LOST = ["taken", "taken_back", "gone_on"]

export class Watch {
  // How the site is: "unknown", "away", "here", "sign_in" (it answers, nobody is signed in), "not_found" (it answers,
  // and this person has no such event there) or "switched_off" (the module is off there).
  site = "unknown"
  status = null
  // null, "taken" (another computer has the event), "taken_back" (an organizer took it from this one) or "gone_on" (it
  // came back to the site without this computer, and goes on there).
  lost = null
  // The site was brought everything this computer did: whoever pressed Update did not hear the answer.
  brought = false
  // While the update screen is open the site gives the event back by itself: the hold is left alone.
  quiet = false

  #kept
  #laptop
  #changed
  #asks
  #timer
  #asking = null

  constructor(kept, laptop, changed) {
    this.#kept = kept
    this.#laptop = laptop
    this.#changed = changed
    this.#asks = new Site(kept.id)
  }

  // The site answers, whatever it says.
  get back() {
    return ANSWERS.includes(this.site)
  }

  start() {
    window.addEventListener("online", this.#now)
    window.addEventListener("offline", this.#now)
    document.addEventListener("visibilitychange", this.#now)
    return this.check()
  }

  stop() {
    this.stopped = true
    clearTimeout(this.#timer)
    window.removeEventListener("online", this.#now)
    window.removeEventListener("offline", this.#now)
    document.removeEventListener("visibilitychange", this.#now)
  }

  // Answers how the site is now. Two questions at once are one.
  check() {
    clearTimeout(this.#timer)
    return this.#asking ??= this.#ask().finally(() => {
      this.#asking = null
      if (!this.stopped) this.#timer = setTimeout(this.#now, this.site === "here" ? HERE : AWAY)
    })
  }

  #now = () => {
    if (!document.hidden && !this.stopped) this.check()
  }

  async #ask() {
    const before = this.#seen
    try {
      this.status = await this.#asks.status()
      this.site = "here"
      if (!this.stopped) await this.#tell()
    } catch (answer) {
      this.site = REFUSED.includes(answer.word) ? answer.word : "away"
    }
    if (!this.stopped && before !== this.#seen) this.#changed()
    return this.site
  }

  // What the page shows of all this.
  get #seen() {
    return [this.site, this.lost, this.brought, this.held, this.status?.fits, this.status?.module_on].join()
  }

  // Once a question on its way, which may be taking the event, is over. The caller has stopped the watch.
  async idle() {
    await this.#asking?.catch(() => {})
  }

  async #tell() {
    const kept = await this.#kept.kept()
    if (!kept?.running) return

    const clock = siteTime(this.status.time, this.status.askedAt)
    if (Math.abs(clock - (kept.clock ?? 0)) > CLOCK_STEP) await this.#kept.change({ clock })
    // Everything done here, to the last action and with the same code after it: the event is not taken again.
    const { brought } = this.status
    this.brought = brought?.log_id === kept.log_id && brought.actions === kept.count && brought.end === kept.end
    if (this.brought) this.lost = null
    if (this.brought || this.quiet) return
    // A file only opened to be sent stays its own computer's.
    if (kept.laptop !== this.#laptop || kept.only_to_send) return

    try {
      const { hold } = await this.#asks.hold(this.#laptop, { number: kept.hold?.number, since: kept.taken_at })
      this.lost = null
      this.held = hold.number
      if (hold.number !== kept.hold?.number) await this.#kept.change({ hold: { number: hold.number } })
    } catch (answer) {
      if (LOST.includes(answer.word)) this.lost = answer.word
      else if (answer.word === "away") throw answer
    }
  }
}
