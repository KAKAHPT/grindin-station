// What this computer keeps of emergency mode, in the browser's own database (IndexedDB "no_internet"): the copy of each
// event, the list of what was done since, and how the tournament stands. No imports: any page of the site may use it.
//
//   const store = await Store.open()        // throws StoreError: "refused" (private window, blocked) or "full"
//   store.laptop                            // this computer's id (uuid), the same for ever
//   await store.events()                    // the events kept here, in short (Kept below), the last used first
//   await store.place() / store.remember({ event, screen, round })   // where the person was
//   Store.used()                            // has anything ever been prepared in this browser? opens nothing
//   await store.forget()                    // removes every event that is not being run here (signing out)
//   await keptVersion()                     // the version of the emergency page kept here, or null
//
//   const event = store.event(eventId)      // one event; asks nothing yet
//   event.id
//   await event.kept()                      // Kept, or null when this computer has nothing of it
//   await event.read()                      // Kept and { copy, tested, actions, played }, or null
//   await event.refresh(answer)             // a newer copy: the JSON of GET /no-internet/events/:id/copy. Answers false,
//                                           // and changes nothing, while the event is being run here ("running")
//   await event.body()                      // { log, played }: exactly the body of POST /no-internet/events/:id/updates
//   await event.change({ hold, clock, … })  // small facts only (HOLD and CLOCK below)
//   await event.remove()                    // the site has everything: nothing of the event stays here
//   await event.forget()                    // the same, but only while it is not being run here
// Only the emergency page itself: event.tested(), begin(), add(), leave(), restore().
//
// Kept: { id, name, running, taken_at, engine, ready, count, round, tables, open, last_at, saved_at, saved_count, hold,
//         clock, laptop, log_id, site_engine, site_page, only_to_send }
//   running    an emergency was started here and is not over; count: how many actions it has
//   taken_at   when the site made the copy; engine: the digest of the rules this computer has for it
//   ready      the self test passed: the event can go on without internet
//   round, tables, open   where it stands: the latest round, its tables and how many have no result yet
//   saved_at, saved_count   the last backup file, and the count it had
//   site_engine, site_page   the rules and the version of this page the site had when the copy was made
//   only_to_send   from a file made by other rules: the site can have it, this computer cannot go on with it
// HOLD   { number } of the hold this computer has or had: the number goes with every POST …/hold, it is how a computer
//        finds out that the event was taken back (watch.js).
// CLOCK  the site's time minus this computer's, in ms: change({ clock: siteTime(answer.time, askedAt) }). The actions
//        are written with the site's hour already (desk.js), so nothing is left to correct in what is sent.
//
// The emergency page opens the update screen (update/update.js) like this, over an empty element:
//   const stop = mountUpdate(element, { store: event, engine, texts, onLine, onGone, onDone })
//   store   the event above (body(), change(), kept(), read(), remove()); store.id is its id
//   engine  the Engine with the event open, or null when it could not start (body() does not need it)
//   texts   texts("ready.title", { count: 3 }): a sentence of no_internet.update.* with its %{…}, and one/other by count;
//           texts.error("sign_in"): one of no_internet.errors.*
//   onLine  optional: the site has just stopped answering there, or answers again.
//   onGone  optional: the screen has removed the event from this computer, because the site has all of it.
//   onDone  onDone("updated") or onDone("kept_site") when the site has answered for good: the page removes the event from
//           this computer and says goodbye. onDone(null): the person goes back to the round; nothing is touched.
//   stop()  optional: called when the page puts something else in its place (stop asking the site).
//
// Every write is on the disk before its promise is kept. Two tabs cannot both write: an action has a number, and the
// second one with the same number is refused ("other_tab").
const NAME = "no_internet"
const VERSION = 1
const LOG_VERSION = 1
// A copy nobody used goes away: it has players' names. Counted from the last time it was made anew.
const KEPT_FOR = 5 * 24 * 60 * 60 * 1000

export class StoreError extends Error {
  constructor(code, cause) {
    super(code, { cause })
    this.code = code
  }
}

// The site's clock minus this one, from an answer's `time` and the moment (Date.now()) the question left.
export function siteTime(time, askedAt, now = Date.now()) {
  return Math.round(Date.parse(time) - (askedAt + now) / 2)
}

// The version of the emergency page kept here and whole (ready.js), or null: this computer was never made ready.
export async function keptVersion() {
  if (!("caches" in globalThis) || !await caches.has("no-internet")) return null
  return (await (await (await caches.open("no-internet")).match("/no-internet/current"))?.text()) ?? null
}

export class Store {
  static async open() {
    let database
    try {
      database = await connect()
    } catch (error) {
      throw new StoreError("refused", error)
    }
    const store = new Store(database)
    store.laptop = await store.#ownId()
    await store.forget({ before: Date.now() - KEPT_FOR }).catch(() => {})
    return store
  }

  static used() {
    try {
      return localStorage.getItem(NAME) !== null
    } catch {
      return false
    }
  }

  #database

  constructor(database) {
    this.#use(database)
  }

  // The page's worker, or a later version of this file in another tab, may need it closed.
  #use(database) {
    this.#database = database
    database.onversionchange = () => database.close()
  }

  event(id) {
    return new KeptEvent(this, id)
  }

  async events() {
    const all = await this.work(["events"], "readonly", ({ events }) => result(events.getAll()))
    return all.sort((a, b) => b.touched_at - a.touched_at)
  }

  // before: only those not touched since then.
  forget({ before = Infinity } = {}) {
    return this.work(["events", "parts", "actions"], "readwrite", async (stores) => {
      const all = await result(stores.events.getAll())
      for (const event of all) if (!event.running && event.touched_at < before) await removeFrom(stores, event.id)
    })
  }

  place() {
    return this.work(["settings"], "readonly", ({ settings }) => result(settings.get("place")))
  }

  remember(place) {
    return this.work(["settings"], "readwrite", ({ settings }) => result(settings.put(place, "place")))
  }

  // One transaction: all of it is written, or nothing.
  async work(names, mode, steps) {
    const transaction = await this.#transaction(names, mode)
    const over = new Promise((resolve, reject) => {
      transaction.oncomplete = resolve
      transaction.onabort = () => reject(transaction.error)
    })
    over.catch(() => {})
    try {
      const value = await steps(Object.fromEntries(names.map((name) => [name, transaction.objectStore(name)])))
      await over
      return value
    } catch (error) {
      try { transaction.abort() } catch { /* it ended by itself */ }
      if (error instanceof StoreError) throw error
      throw new StoreError(error?.name === "QuotaExceededError" ? "full" : "refused", error)
    }
  }

  // A browser may close the database by itself (short of memory, cleaning up): opened again, once.
  async #transaction(names, mode) {
    const start = () => this.#database.transaction(names, mode, { durability: "strict" })
    try {
      return start()
    } catch (error) {
      if (error.name !== "InvalidStateError") throw new StoreError("refused", error)
    }
    try {
      this.#use(await connect())
      return start()
    } catch (error) {
      throw new StoreError("refused", error)
    }
  }

  #ownId() {
    return this.work(["settings"], "readwrite", async ({ settings }) => {
      const kept = await result(settings.get("laptop"))
      if (kept) return kept

      const id = crypto.randomUUID()
      await result(settings.put(id, "laptop"))
      return id
    })
  }
}

class KeptEvent {
  #store

  constructor(store, id) {
    this.#store = store
    this.id = id
  }

  kept() {
    return this.#store.work(["events"], "readonly", async ({ events }) => (await result(events.get(this.id))) ?? null)
  }

  read() {
    return this.#store.work(["events", "parts", "actions"], "readonly", async ({ events, parts, actions }) => {
      const kept = await result(events.get(this.id))
      if (!kept) return null

      return {
        ...kept,
        copy: await result(parts.get([this.id, "copy"])),
        tested: await result(parts.get([this.id, "tested"])),
        played: await result(parts.get([this.id, "played"])),
        actions: await result(actions.getAll(this.#actions)),
      }
    })
  }

  // tried: the rules kept here have just read this copy (ready.js).
  refresh({ copy, name, engine, page, time }, askedAt = Date.now(), { tried = false } = {}) {
    return this.#change(["parts"], async (kept, { parts }) => {
      if (kept?.running) return false

      const site = { site_engine: engine, site_page: page }
      // Written in a way the rules kept here cannot read: the last one they can stays, until this computer is prepared again.
      const tested = kept?.ready && !tried && await result(parts.get([this.id, "tested"]))
      if (tested && tested.version !== copy.version) return { ...kept, ...site }

      await result(parts.put(copy, [this.id, "copy"]))
      return {
        ...(kept ?? { id: this.id, running: false, ready: false, count: 0, engine }), ...site,
        name, taken_at: copy.taken_at, clock: siteTime(time, askedAt), ...standing(copy),
      }
    }, { create: true })
  }

  // The self test passed with this copy, by the rules with this digest: from here on the event is ready. The copy that
  // passed is kept aside, in case a newer one brought by the round page cannot be opened.
  tested(copy, engine) {
    return this.#change(["parts"], async (kept, { parts }) => {
      await result(parts.put(copy, [this.id, "tested"]))
      return { ...kept, ready: true, engine }
    }).then(() => localStorage.setItem(NAME, "1"))
  }

  // Emergency mode starts here: from now on no copy of the site takes this one's place. played: Engine#data().data.
  begin(copy, { fingerprint, played }) {
    return this.#change(["parts", "actions"], async (kept, { parts, actions }) => {
      if (kept.running) throw new StoreError("other_tab")

      await result(actions.delete(this.#actions))
      await result(parts.put(copy, [this.id, "copy"]))
      await result(parts.put(played, [this.id, "played"]))
      return {
        ...kept, running: true, count: 0, base: fingerprint, end: fingerprint, log_id: crypto.randomUUID(),
        laptop: this.#store.laptop, taken_at: copy.taken_at, ...standing(copy), saved_at: null, saved_count: null,
        hold: null,
      }
    })
  }

  // One action, already accepted by the engine, with the code after it. number: its place in the list.
  add(number, action, { fingerprint, played, standing: now }) {
    return this.#change(["parts", "actions"], async (kept, { parts, actions }) => {
      if (!kept.running || kept.count !== number - 1) throw new StoreError("other_tab")

      await result(actions.add({ n: number, ...action, fingerprint }, [this.id, number]))
      await result(parts.put(played, [this.id, "played"]))
      // Whoever plays on is the computer that has the event, also when the list came from another one's file.
      return { ...kept, count: number, end: fingerprint, laptop: this.#store.laptop, last_at: action.at, ...now }
    })
  }

  // Nothing was done: the event is only prepared again.
  leave() {
    return this.#change(["parts"], async (kept, { parts }) => {
      if (kept.count > 0) throw new StoreError("running")

      await result(parts.delete([this.id, "played"]))
      return { ...kept, running: false }
    })
  }

  async body() {
    const kept = await this.read()
    if (!kept?.running) throw new StoreError("not_running")

    const { log_id, laptop, engine, base, end, actions, played } = kept
    const log = { version: LOG_VERSION, log_id, event_id: this.id, laptop, engine, base, clock: 0, actions, end }
    return { log, played }
  }

  // From a backup file (backup.js): the list keeps its number and the computer it came from.
  restore({ name, copy, log, played, now, only_to_send = false }) {
    return this.#change(["parts", "actions"], async (kept, { parts, actions }) => {
      await result(actions.delete(this.#actions))
      for (const action of log.actions) await result(actions.put(action, [this.id, action.n]))
      await result(parts.put(copy, [this.id, "copy"]))
      await result(parts.put(copy, [this.id, "tested"]))
      await result(parts.put(played, [this.id, "played"]))
      return {
        id: this.id, name, running: true, ready: true, engine: log.engine, taken_at: copy.taken_at, clock: kept?.clock ?? 0,
        count: log.actions.length, base: log.base, end: log.end, log_id: log.log_id, laptop: log.laptop,
        last_at: log.actions.at(-1)?.at ?? null, hold: null, saved_at: null, saved_count: log.actions.length, only_to_send, ...now,
      }
    }, { create: true }).then(() => localStorage.setItem(NAME, "1"))
  }

  change(facts) {
    return this.#change([], async (kept) => ({ ...kept, ...facts }))
  }

  remove() {
    return this.#store.work(["events", "parts", "actions"], "readwrite", (stores) => removeFrom(stores, this.id))
  }

  forget() {
    return this.#store.work(["events", "parts", "actions"], "readwrite", async (stores) => {
      if (!(await result(stores.events.get(this.id)))?.running) await removeFrom(stores, this.id)
    })
  }

  get #actions() {
    return actionsOf(this.id)
  }

  // Reads the event, lets `steps` answer how it is from now on (false: as it was), and writes that.
  #change(names, steps, { create = false } = {}) {
    return this.#store.work(["events", ...names], "readwrite", async ({ events, ...others }) => {
      const kept = await result(events.get(this.id))
      if (!kept && !create) throw new StoreError("not_here")

      const next = await steps(kept, others)
      if (next) await result(events.put({ ...next, touched_at: Date.now() }))
      return next !== false
    })
  }
}

const actionsOf = (id) => IDBKeyRange.bound([id, 0], [id, Infinity])

async function removeFrom({ events, parts, actions }, id) {
  await result(actions.delete(actionsOf(id)))
  await result(parts.delete(IDBKeyRange.bound([id], [id, []])))
  await result(events.delete(id))
}

// Where a copy stands: its latest round, the tables of it and how many wait for a result.
function standing(copy) {
  const round = copy.rounds.at(-1)
  const done = new Set(round.results.map((row) => row.player))
  const open = round.pods.filter((pod) => pod.seats.some(([, player]) => !done.has(player)))
  return { round: round.number, tables: round.pods.length, open: open.length }
}

function connect() {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(NAME, VERSION)
    request.onupgradeneeded = () => {
      request.result.createObjectStore("settings")
      request.result.createObjectStore("events", { keyPath: "id" })
      request.result.createObjectStore("parts")
      request.result.createObjectStore("actions")
    }
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error)
    request.onblocked = () => reject(new Error("blocked"))
  })
}

function result(request) {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error)
  })
}
