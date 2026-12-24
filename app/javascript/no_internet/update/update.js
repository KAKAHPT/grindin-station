// "Update the tournament online": sends what was played here to the site, follows its work and asks the person what
// only a person can decide. Nothing is kept here: the site knows a list it has seen, so after a closed page or a lost
// connection it simply goes on from the start and nothing is done twice.
//
//   const stop = mountUpdate(element, { store, engine, texts, onLine, onGone, onDone })   // what each one is: no_internet/store.js
//
// onDone:
//   "updated"    the person goes on to the round on the site, in another tab. What was played here is removed
//                (store.remove) as soon as the site has it, not only then: the tab may simply be closed.
//   "kept_site"  the person kept the site's version; a file with what was played here was saved first
//   null         back to the round
// onGone (optional): what was played here has just been removed, because the site has it. The screen stays, and says what
// this answers: true, this computer could go on without internet again; false, it could not; null, there is no need.
// onLine (optional): the site has just stopped answering here, or answers again.
//
// The event's own actions must wait while this is open. The service worker leaves /no-internet/events/ alone.
import { saveFile } from "no_internet/backup"
import { pack } from "no_internet/update/parcel"
import { Screens } from "no_internet/update/screens"
import { Refusal, Site } from "no_internet/update/site"
import { Words } from "no_internet/update/words"

const PACE = 1000 // between two questions while the site works
const PACE_TAKEN = 15_000 // while another computer has the event
const SLOW = 20_000 // when a person starts to wonder
const RETRY = [2_000, 4_000, 8_000, 15_000, 30_000]
const RETRY_LATER = 60_000
const HAS_ALL = ["done", "up_to_date", "further"]
const OVER = [...HAS_ALL, "kept_site"]
const PASSING = ["lost", "trouble", "try_later"]
const TO_ANSWER = ["ready", "changed", "different"]

export function mountUpdate(element, options) {
  const update = new Update(element, options)
  update.start()
  return () => update.stop()
}

class Update {
  #store
  #engine
  #screens
  #done
  #gone
  #line
  #site = null
  #parcel = null
  #status = null
  #id = null
  #chosen = false // the person has answered; "heard" once the site is known to have the answer
  #turn = 0 // what is started takes the place of what was going on
  #tries = 0
  #wake = null
  #signingIn = false
  #cleared = null // what was played here is being removed
  #ready = null

  constructor(element, { store, engine, texts, onLine, onGone, onDone }) {
    this.#store = store
    this.#engine = engine
    this.#screens = new Screens(element, store.id, new Words(texts), {
      again: () => this.start(),
      resume: () => this.#resume(),
      choose: (choice) => this.#choose(choice),
      leave: (how) => this.#leave(how)
    })
    this.#done = onDone
    this.#gone = onGone
    this.#line = onLine
    window.addEventListener("online", this.#back)
    document.addEventListener("visibilitychange", this.#back)
  }

  stop() {
    this.#turn++
    this.#wake?.()
    window.removeEventListener("online", this.#back)
    document.removeEventListener("visibilitychange", this.#back)
    this.#screens.clear()
  }

  start() {
    return this.#begin()
  }

  async #leave(how) {
    if (how === "updated") await this.#cleared?.catch(() => {})
    this.#done(how)
  }

  // quiet: tried again by itself, so the screen changes only when the site answers.
  #begin({ quiet = false } = {}) {
    this.#id = null
    this.#chosen = false
    return this.#go(quiet ? null : "sending", async () => {
      if (!await this.#store.kept()) throw new Refusal("nothing")
      this.#parcel = await pack(this.#store, this.#engine)
      this.#site ??= new Site(this.#store.id)
      this.#status = await this.#site.status()
      this.#screens.working("sending")
      const { log, played } = this.#parcel
      return this.#switchedOff(log) ?? this.#site.send({ log, played })
    })
  }

  // Emergency mode is off on the site and no computer holds the event there: it takes nothing more. What it has already
  // it still says.
  #switchedOff(log) {
    const { module_on, hold, brought, fingerprint } = this.#status
    if (module_on || hold) return null
    if (brought?.log_id !== log.log_id || brought.actions !== log.actions.length || brought.end !== log.end) throw new Refusal("switched_off")

    return { id: null, state: fingerprint === log.end ? "done" : "further", report: {} }
  }

  // After a lost connection: the row the site already has, looked at without touching it.
  #resume(options = {}) {
    if (!this.#id) return this.#begin(options)
    return this.#go(options.quiet ? null : "checking", () => this.#site.follow(this.#id))
  }

  #choose(choice) {
    this.#chosen = true
    const working = { apply: "updating", use_this_computer: "writing", keep_site: "keeping" }[choice]
    return this.#go(working, async () => {
      // Nothing played is ever only thrown away. First, while the press still counts for the browser as one.
      if (choice === "keep_site") await saveFile(this.#store)
      // Answered too late: the site is somewhere else by now, and says where.
      const update = await this.#site.answer(this.#id, choice).catch((refusal) => {
        if (refusal.body?.update) return refusal.body.update
        throw refusal
      })
      this.#chosen = "heard"
      return update
    })
  }

  async #go(working, step) {
    const turn = ++this.#turn
    const over = () => turn !== this.#turn
    this.#wake?.()
    this.#signingIn = false
    try {
      if (working) this.#screens.working(working)
      let update = await step()
      const since = Date.now()
      while (!over() && (update.working || (update.taken_by && !OVER.includes(update.state)))) {
        this.#heard(update)
        if (update.working) this.#screens.working(update.state, { slow: Date.now() - since > SLOW })
        else this.#screens.taken(update, this.#facts())
        this.#chosen = update.working && this.#chosen && "heard"
        await this.#sleep(update.working ? PACE : PACE_TAKEN)
        if (!over()) update = await this.#site.follow(this.#id)
      }
      if (!over()) this.#settled(update)
    } catch (error) {
      if (!over()) this.#refused(error)
    }
  }

  #heard(update) {
    this.#id = update.id
    if (this.#tries > 0) this.#line?.()
    this.#tries = 0
  }

  #settled(update) {
    this.#heard(update)
    // Asked again after an answer: it never arrived, or the site changed before it could be done.
    const note = this.#chosen && TO_ANSWER.includes(update.state)
      ? (this.#chosen === "heard" ? "changed_meanwhile" : "not_received") : null
    this.#chosen = false
    if (update.state === "kept_site") return this.#leave("kept_site")

    this.#screens.show(update, { ...this.#facts(), note })
    if (HAS_ALL.includes(update.state)) this.#finish(update)
  }

  // The site has it: what was played here goes away, players' names too, and with it the reason to hold the event. The
  // page may have asked for the event once more in the very second it was given back: the same list sent again frees it.
  async #finish(update) {
    const turn = this.#turn
    const { log, played } = this.#parcel
    try {
      this.#cleared = this.#store.remove().then(() => this.#gone?.())
      this.#ready = await this.#cleared
      if (turn === this.#turn && this.#ready != null) this.#screens.show(update, this.#facts())
      await new Promise((resolve) => setTimeout(resolve, PACE))
      const status = await this.#site.status()
      if (status.hold?.laptop === log.laptop) await this.#site.send({ log, played })
      // Or it has gone further than this list: then its own page says what comes next.
      if (turn === this.#turn && status.fingerprint !== log.end) this.#screens.further(this.#facts())
    } catch (error) {
      console.warn("emergency mode:", error)
    }
  }

  #facts() {
    const { log, here, held } = this.#parcel
    const { hold, ended } = this.#status
    return { log, here, ready: this.#ready, takenBack: held && hold?.laptop !== log.laptop && ended?.release_reason === "taken_back" }
  }

  async #refused(error) {
    // Not the site's: what was played could not be read here.
    if (!(error instanceof Refusal)) {
      console.error(error)
      return this.#screens.refused("fault")
    }
    this.#signingIn = error.word === "sign_in"
    this.#screens.refused(error.word, this.#outdated(error), { sent: Boolean(this.#id) })
    if (["lost", "trouble"].includes(error.word)) this.#line?.()
    if (!PASSING.includes(error.word)) return

    const turn = this.#turn
    const wait = RETRY[Math.min(this.#tries++, RETRY.length - 1)]
    await this.#sleep(error.word === "try_later" ? RETRY_LATER : wait)
    if (turn === this.#turn) this.#resume({ quiet: true })
  }

  // A list the site cannot read, made by rules older than its own.
  #outdated(error) {
    return error.word === "invalid" && (error.body.what === "version" || this.#status?.engine !== this.#parcel?.log.engine)
  }

  #sleep(time) {
    return new Promise((resolve) => {
      const timer = setTimeout(resolve, time)
      this.#wake = () => { clearTimeout(timer); resolve() }
    })
  }

  // The internet or the person is back (from signing in on another tab): now, not in half a minute.
  #back = () => {
    if (document.visibilityState !== "visible") return
    if (this.#signingIn) this.#resume()
    else this.#wake?.()
  }
}
