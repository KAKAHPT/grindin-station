// The emergency page. One event at a time: the one after the # of the address, else the one left open last. The screens
// (screens/*.js) are functions of the App that answer what to draw; what they press comes back here.
import { ask, draw, h, useIcons } from "no_internet/dom"
import { BadFile, readFile, saveFile } from "no_internet/backup"
import { Desk } from "no_internet/desk"
import { begun, hindrance, keepPage, NotReady, outdated, prepare, startEngine, tryOut } from "no_internet/ready"
import { hour, sentences, updateTexts } from "no_internet/words"
import { NoAnswer, Site } from "no_internet/site"
import { keptVersion, Store, StoreError } from "no_internet/store"
import { strip } from "no_internet/strip"
import { takeTab } from "no_internet/lock"
import { Watch } from "no_internet/watch"
import { message } from "no_internet/screens/message"
import { players } from "no_internet/screens/players"
import { paper, print } from "no_internet/screens/print"
import { round, tick } from "no_internet/screens/round"
import { standings } from "no_internet/screens/standings"
import { start } from "no_internet/screens/start"
import { update } from "no_internet/screens/update"

const SCREENS = { message, players, print, round, standings, start, update }
// Those of the round being played, where the person comes back to.
const PLACES = ["round", "players", "standings", "print"]
// Each of these is a step of the browser's Back.
const STEPS = [...PLACES, "update"]
const EVENT = /^#([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})$/

class App {
  screen = "message"
  view = {}
  facts = null
  desk = null
  busy = null
  #engine = null

  constructor(page) {
    this.page = page
    this.locale = page.locale
    this.words = sentences(page.texts.page)
    this.updateTexts = updateTexts(page.texts)
    this.places = Object.fromEntries(["strip", "main", "event", "said", "paper"].map((id) => [id, document.getElementById(`ni_${id}`)]))
    useIcons(page.icons)
  }

  async begin() {
    const hindered = hindrance()
    if (hindered) {
      this.trouble(hindered)
      return begun()
    }

    window.addEventListener("hashchange", () => this.open())
    window.addEventListener("popstate", ({ state }) => this.#step(state))
    // What is kept here may have changed in another tab: a newer copy, or none after signing out.
    document.addEventListener("visibilitychange", () => this.#look())
    window.addEventListener("scroll", () => this.deep(), { passive: true })
    window.addEventListener("resize", () => this.deep(), { passive: true })
    window.addEventListener("beforeprint", () => this.#paper())
    // The clock over the whole screen. Heard here: in Safari a pressed button does not have the keyboard.
    window.addEventListener("keydown", ({ key }) => {
      if (key === "Escape" && this.view.clock) this.bigClock(false)
    })
    setInterval(() => tick(this), 1000)
    await this.takeTab()
    await begun()
  }

  async takeTab({ steal = false } = {}) {
    try {
      this.store ??= await Store.open()
      // A tab left open after preparing has nothing to lose: this one takes its place without a question.
      steal ||= await this.nothingRunning()
    } catch (error) {
      return this.trouble("no_storage", error)
    }
    if (!await takeTab(() => this.otherTab(), { steal })) return this.otherTab()

    this.taken = true
    await this.open()
  }

  otherTab() {
    this.taken = false
    this.watch?.stop()
    this.trouble("other_tab", null, { yes: "trouble.use_here", press: () => this.takeTab({ steal: true }) })
  }

  // The event of the address, or the last one. said: a sentence for the round it opens on.
  async open(said = null) {
    if (!this.taken) return

    this.watch?.stop()
    const place = await this.store.place()
    const id = location.hash.match(EVENT)?.[1] ?? place?.event
    if (id && id !== place?.event) await this.store.remember({ event: id, screen: "start" }) // signing in loses the #
    this.desk = null
    this.facts = null
    this.kept = null
    this.view = {}
    this.others = await this.store.events()
    if (!id) return this.go("start")

    this.kept = this.store.event(id)
    this.facts = await this.kept.kept()
    const from = cameFrom(id)
    this.back = from ?? `/organizer/tournaments/${id}`
    this.arrived = from !== null
    this.watch = new Watch(this.kept, this.store.laptop, () => this.siteChanged())
    this.file = null
    const { state } = history
    if (state?.prepared) history.replaceState({ ...state, prepared: false }, "") // said once, after the page changed itself
    if (this.facts?.running) await this.goOn(place, said)
    else this.go("start", { prepared: state?.prepared && this.facts?.ready })
    this.watch.start()
  }

  // An event already being run here, where it was left.
  async goOn(place, said) {
    this.desk = null
    if (this.facts.only_to_send) return this.trouble("only_to_send") // the strip has the way to the site
    if (history.state?.clock) history.replaceState({ ...history.state, clock: false }, "")
    this.wait("opening")
    try {
      const { desk, error } = await Desk.reopen(this.kept, await this.engine())
      if (error) return this.trouble("cannot_open", error)
      this.desk = desk
    } catch (error) {
      return this.trouble("cannot_open", error)
    }
    this.view = { round: place?.event === this.kept.id ? place.round : null }
    this.go(place?.event === this.kept.id && PLACES.includes(place.screen) ? place.screen : "round", { said })
    if (said) this.say(said)
  }

  async engine() {
    this.#engine ??= startEngine()
    try {
      return (await this.#engine).engine
    } catch (error) {
      this.#engine = null
      throw error
    }
  }

  go(screen, view = {}) {
    this.#show(screen, view)
    window.scrollTo(0, 0)
    // A keyboard or a screen reader starts at the top of what is new, unless it is still on what it pressed.
    if (document.activeElement === document.body) this.places.main.focus({ preventScroll: true })
  }

  #show(screen, view) {
    if (this.screen === "update") this.stopUpdate?.()
    this.screen = screen
    this.file = null
    this.view = { ...this.view, pick: null, said: null, refused: null, clock: false, ...view }
    if (PLACES.includes(screen)) this.store.remember({ event: this.kept.id, screen, round: this.view.round ?? null }).catch(() => {})
    this.#remember()
    this.draw()
  }

  // Back goes from Players or the big clock to the round, and not out to a page of the site from before the internet
  // went. The first screen of the round takes the place of what was there; the others come after it.
  #remember() {
    const now = { event: this.kept?.id ?? null, screen: this.screen, round: this.view.round ?? null, clock: Boolean(this.view.clock) }
    const { state } = history
    if (Object.keys(now).every((name) => now[name] === state?.[name])) return

    const further = STEPS.includes(now.screen) && STEPS.includes(state?.screen) && state.event === now.event
    history[further ? "pushState" : "replaceState"](now, "")
  }

  // Back or forward. The browser puts the page where it was.
  #step(state) {
    if (!this.taken || !this.desk || !this.facts?.running) return
    if (state?.event === this.kept.id && STEPS.includes(state.screen)) this.#show(state.screen, { round: state.round, clock: state.clock })
  }

  bigClock(big) {
    if (!big) return history.back()
    this.view.clock = true
    this.#remember()
    this.draw()
  }

  // The bar with the next step is out of sight: it is shown at the foot of the window too (.ni-low).
  deep() {
    const bar = this.places.main.querySelector(".ni-round-bar")
    const deep = Boolean(bar) && bar.getBoundingClientRect().bottom < this.places.strip.getBoundingClientRect().bottom
    document.body.toggleAttribute("data-deep", deep)
  }

  draw() {
    this.places.event.textContent = this.facts?.name ?? this.words("title")
    this.drawStrip()
    draw(this.places.main, SCREENS[this.screen](this))
    tick(this)
    this.deep()
  }

  drawStrip() {
    draw(this.places.strip, this.taken ? strip(this) : null)
  }

  // The site answered, or stopped answering. On the start screen what a person came for begins by itself: the first
  // preparation when they pressed "Prepare" on the round page, a copy of this moment when the computer is ready.
  async siteChanged() {
    const { site, status, brought } = this.watch
    if (this.facts?.running) {
      // The site has everything done here: whoever pressed Update did not hear so. The update screen finishes it.
      if (brought && PLACES.includes(this.screen)) return this.go("update")
      if (this.screen === "round" && this.desk.state.step === "close_online") return this.draw() // its line says what now
      return this.drawStrip() // the update screen draws itself
    }
    if (this.screen !== "start") return this.drawStrip()
    // Over, or not this person's: the players' names do not stay here for whoever comes next.
    if (site === "not_found" || (site === "here" && !status.fits)) {
      await this.kept.forget()
      this.facts = null
      return this.draw()
    }
    if (site === "away") this.view.prepared = false // from now on it is about going on

    const can = site === "here" && !this.watch.asked
    this.watch.asked ||= can
    if (can && !this.facts?.ready && this.arrived) return this.prepare()
    if (can && this.facts?.ready) {
      await this.refresh()
      // Sent here by "Prepare this computer again", or this page is the site's because the one kept here did not start.
      if (this.view.newer && (this.arrived || await keptVersion() !== this.page.version)) return this.prepare()
    }
    if (this.screen === "start") this.draw()
  }

  async #look() {
    if (document.hidden || !this.taken || this.screen !== "start" || !this.kept) return

    this.facts = await this.kept.kept()
    if (this.screen === "start") this.draw()
  }

  say(text) {
    this.places.said.textContent = ""
    requestAnimationFrame(() => { this.places.said.textContent = text })
  }

  wait(what, share = null) {
    this.screen = "message"
    this.view = { wait: `wait.${what}`, share }
    this.draw()
  }

  // A sentence that takes the whole page. yes, press: what the person can do about it.
  trouble(what, cause = null, action = {}) {
    if (cause) console.warn("emergency mode:", what, cause)
    this.screen = "message"
    this.view = { trouble: `trouble.${what}`, ...action }
    this.draw()
  }

  // One thing done in the tournament. said: the sentence when it went well.
  async act(what, said) {
    if (this.busy || !this.taken) return false

    this.busy = what.do
    this.file = null
    const { pick } = this.view
    this.draw()
    let refused = null
    try {
      const answer = await this.desk.act(what)
      if (!answer.ok) refused = this.refusal(answer)
      this.facts = await this.kept.kept()
    } catch (error) {
      refused = this.words(error instanceof StoreError ? `trouble.not_saved_${error.code === "full" ? "full" : "refused"}` : "refused.fault")
      console.warn("emergency mode:", error)
      if (error.code === "other_tab") { this.busy = null; this.otherTab(); return false }
    }
    this.busy = null
    // A list that came from a file is this computer's from its first action on: the site hears it now, not in a while.
    if (this.watch.site === "here" && !this.watch.lost && !this.facts.hold) this.watch.check()
    // Another table's winner may have been pressed meanwhile: that one stays.
    this.view = { ...this.view, pick: this.view.pick === pick ? null : this.view.pick, refused, said: refused ? null : said }
    this.draw()
    // Pressed far down the page, a refusal must not go unseen; what went well shows on the table itself.
    if (refused) this.places.main.querySelector(".ni-refused")?.scrollIntoView({ block: "center" })
    this.say(refused ?? said ?? "")
    return refused === null
  }

  refusal({ error, tables, detail }) {
    if (detail) console.warn("emergency mode:", error, detail)
    const word = this.words.has(`refused.${error}`) ? error : "other"
    return tables ? this.words("refused.tables_open", { count: tables.length, tables: tables.join(", ") }) : this.words(`refused.${word}`)
  }

  ask(question, values = {}, kind = "primary") {
    const text = (part) => (this.words.has(`ask.${question}.${part}`) ? this.words(`ask.${question}.${part}`, values) : null)
    return ask({ title: text("title"), text: [text("text"), values.more], yes: text("yes"), no: this.words("ask.no"), kind })
  }

  // ---- Before the internet goes ----------------------------------------------------------------------------------

  async prepare() {
    const progress = ({ step, share }) => this.wait(`prepare_${step}`, share)
    progress({ step: "tournament", share: 0 })
    try {
      const { engine, digest } = await prepare(this.kept, new Site(this.kept.id), { renew: await this.nothingRunning(), progress })
      // A newer page was brought: from here on it is that one that works.
      if (await keptVersion() !== this.page.version) {
        history.replaceState({ ...history.state, prepared: true }, "")
        return location.reload()
      }
      this.#engine = Promise.resolve({ engine, digest })
      this.facts = await this.kept.kept()
      this.go("start", { prepared: true, newer: false })
      await this.#newer()
      if (this.screen === "start") this.draw()
    } catch (error) {
      this.facts = await this.kept.kept().catch(() => null)
      // It was ready before and still is, with what it had.
      if (this.facts?.ready && [error.why, error.word].includes("away")) return this.go("start", { not_renewed: true })
      const why = error.why ?? error.word ?? (error.code === "full" ? "full" : error.code && "no_storage") ?? "test"
      this.trouble(this.words.has(`trouble.prepare_${why}`) ? `prepare_${why}` : "prepare_test", error,
        { yes: why === "sign_in" ? null : "trouble.again", press: () => this.prepare(), sign_in: why === "sign_in" })
    }
  }

  async nothingRunning() {
    return (await this.store.events()).every((event) => !event.running)
  }

  // A newer copy while the site answers and nothing has started: the start screen shows it.
  async refresh() {
    try {
      const answer = await new Site(this.kept.id).copy()
      await this.kept.refresh(answer, answer.askedAt)
      this.facts = await this.kept.kept()
    } catch (error) {
      if (![NoAnswer, NotReady, StoreError].some((kind) => error instanceof kind)) throw error
    }
    await this.#newer()
  }

  // Whether this computer should be prepared again, and what keeps it from it (leftover: tournaments still run here).
  async #newer() {
    try {
      const page = await outdated()
      const running = (await this.store.events()).filter((event) => event.running)
      this.view.leftover = page ? running : []
      this.view.newer = page ? running.length === 0 : this.facts.engine !== this.facts.site_engine
    } catch (error) {
      if (!(error instanceof NotReady || error instanceof StoreError)) throw error
    }
  }

  // From here on the site refuses the players' phones: with the internet working, as it is this very moment, that is
  // asked first.
  async toStart() {
    if (this.watch.site === "here") {
      const { view } = this
      this.wait("opening")
      if (await this.watch.check() === "here" && !await this.ask("start_online")) return this.go("start", view)
    }
    this.startHere()
  }

  async startHere({ older = false } = {}) {
    this.wait("opening")
    try {
      const { desk, older: other, error } = await Desk.begin(this.kept, await this.engine(), { older })
      if (error) return this.trouble("cannot_open", error)
      if (other) return this.fromOlder(other)
      this.desk = desk
      this.facts = await this.kept.kept()
    } catch (error) {
      if (error instanceof StoreError) return this.trouble(error.code === "full" ? "prepare_full" : "no_storage", error)
      return this.trouble("cannot_open", error)
    }
    this.go("round", { round: null })
    this.watch.check()
  }

  // The newest copy does not open here. The one from the preparation does, but the tournament has gone on since.
  async fromOlder({ taken_at, rounds }) {
    const time = hour(taken_at, this.locale)
    if (await this.ask("older_copy", { time, round: rounds.at(-1).number }, "danger")) return this.startHere({ older: true })
    this.go("start")
  }

  // Emergency mode was opened and nothing was done with it. The site may be refusing everybody else because of it: that
  // ends first, and if the site cannot be told, nothing is left.
  async leave() {
    this.watch.stop()
    await this.watch.idle()
    try {
      await this.#giveBack(this.kept)
      await this.kept.leave()
    } catch (error) {
      console.warn("emergency mode:", error)
      this.watch = new Watch(this.kept, this.store.laptop, () => this.siteChanged())
      this.watch.start()
      this.view = { ...this.view, said: null, refused: this.words("trouble.not_left") }
      return this.draw()
    }
    await this.open()
  }

  // The site ends it only for the person who took it. Another account signed in here meanwhile is told to it by the next
  // question (watch.js), and then it can be given back.
  async #giveBack(kept) {
    const { hold } = await kept.kept()
    if (!hold) return

    const left = await new Site(kept.id).giveBack(this.store.laptop, hold.number)
    if (left.hold?.laptop === this.store.laptop) throw new Error("not given back")
  }

  // Not needed on this computer any more. In the middle of a failure it may be all there is: asked first.
  async remove() {
    if (!await this.ask("remove", { name: this.facts.name }, "danger")) return

    await this.kept.forget()
    await this.#nothing()
  }

  // A tournament still run here that nobody will send to the site: a practice, or one that another computer finished.
  async discard({ id, name }) {
    if (!await this.ask("discard", { name }, "danger")) return

    const event = this.store.event(id)
    try {
      await saveFile(event)
      // Without the site its organizer can still take it back there.
      await this.#giveBack(event).catch((error) => console.warn("emergency mode:", error))
      await event.remove()
    } catch (error) {
      return this.trouble("no_storage", error)
    }
    await this.open()
  }

  // The page as somebody opens it for the first time.
  async #nothing() {
    await this.#forgetPlace()
    await this.open()
  }

  // ---- The file --------------------------------------------------------------------------------------------------

  async save() {
    try {
      this.file = await saveFile(this.kept)
      this.facts = await this.kept.kept()
    } catch (error) {
      console.warn("emergency mode:", error)
      this.view.refused = this.words("trouble.not_saved_refused")
      return this.draw()
    }
    this.drawStrip()
  }

  async openFile(file) {
    if (!file) return
    this.wait("file")
    try {
      if (!await keptVersion()) await keepPage({ progress: (share) => this.wait("prepare_files", share) })
      const found = await readFile(file, await this.engine())
      const here = await this.store.event(found.event_id).kept()
      if (here?.running && !await this.#fileInstead(here, found)) return this.open()

      await this.store.event(found.event_id).restore(found)
      await this.store.remember({ event: found.event_id, screen: "round", round: null })
      history.replaceState(null, "", `#${found.event_id}`)
      await this.open(this.words("said.file", { time: hour(found.saved_at, this.locale) }))
    } catch (error) {
      const why = error instanceof BadFile ? `file_${error.why}` : error.why === "sign_in" ? "file_sign_in" : error instanceof NotReady && this.words.has(`trouble.prepare_${error.why}`) ? `prepare_${error.why}` : "cannot_open"
      this.trouble(why, error, { yes: "trouble.back", press: () => this.open(), sign_in: error.why === "sign_in" })
    }
  }

  #fileInstead(here, { log, now }) {
    const where = (event) => this.words("start.done", { count: event.count, round: event.round })
    return this.ask("file", { here: where(here), file: where({ count: log.actions.length, ...now }) }, "danger")
  }

  // ---- The way back ----------------------------------------------------------------------------------------------

  // When an organizer took the event back, two people may think it is theirs: agreed first, sent afterwards.
  async toUpdate() {
    if (this.watch.lost === "taken_back" && !await this.ask("update_taken_back")) return
    this.go("update")
  }

  // The site has everything and nothing of what was played is here any more (the update screen removed it): no strip, no
  // copy to save. While the tournament goes on, the internet may go again: this computer takes a new copy at once.
  // Answers whether it is ready with it (true or false), or null when nothing is left to play.
  async gone() {
    const over = this.desk?.state.step === "close_online"
    this.desk = null
    this.facts = null
    this.drawStrip()
    const ready = over ? null : await this.#readyAgain()
    this.facts = await this.kept.kept()
    if (ready) await this.store.remember({ event: this.kept.id, screen: "start" })
    else await this.#forgetPlace()
    return ready
  }

  async #readyAgain() {
    try {
      const site = new Site(this.kept.id)
      const answer = await site.copy()
      await this.engine()
      await tryOut(this.kept, site, await this.#engine, answer)
      return true
    } catch (error) {
      console.warn("emergency mode:", error)
      return ["not_running", "not_found"].includes(error.word) ? null : false
    }
  }

  // The site has answered for good ("updated", "kept_site"). Without a new copy the players' names do not stay on this
  // computer, and the page opened again starts from nothing.
  async done(how) {
    if (!how) return this.desk ? this.go("round") : this.open()

    this.watch.stop()
    if (how === "updated" && this.facts?.ready && !this.facts.running) {
      history.replaceState({ prepared: true }, "", `#${this.kept.id}`)
      return this.open()
    }
    this.desk = null
    this.facts = null
    await this.kept.remove()
    await this.#forgetPlace()
    this.trouble(how, null, { good: true, href: this.back, yes: "trouble.to_event" })
  }

  async #forgetPlace() {
    history.replaceState(null, "", location.pathname)
    await this.store.remember(null)
  }

  // ---- Paper -----------------------------------------------------------------------------------------------------

  #paper() {
    if (this.desk) this.places.paper.replaceChildren(paper(this))
  }

  print() {
    this.#paper()
    window.print()
  }
}

// The page of the event in Organizer mode that the person came from, or null.
function cameFrom(id) {
  const event = `/organizer/tournaments/${id}`
  const from = document.referrer ? new URL(document.referrer) : null
  return from?.origin === location.origin && `${from.pathname}/`.startsWith(`${event}/`) ? from.pathname : null
}

const page = JSON.parse(document.getElementById("ni_page").textContent)
new App(page).begin()
