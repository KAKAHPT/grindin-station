// One event being run on this computer: the engine that knows the rules and the list of what was done (store.js). An
// action counts when it is in the list on the disk, and only then does the page show it.
export class Desk {
  // From the copy the event was prepared with: emergency mode starts now. The newest copy was brought by the round page
  // without a trial. When it cannot be opened nothing starts: the answer is { older }, the copy that passed the trial,
  // which may be rounds behind. A person says whether to go on from it (older: true).
  static async begin(kept, engine, { older = false } = {}) {
    const { copy, tested } = await kept.read()
    const used = older ? tested : copy
    const opened = await engine.open(used)
    if (!opened.ok) {
      const other = !older && tested && tested.taken_at !== copy.taken_at && (await engine.open(tested)).ok
      return other ? { older: tested } : { error: opened.error }
    }

    await kept.begin(used, { fingerprint: opened.fingerprint, played: await played(engine) })
    return { desk: new Desk(kept, engine, opened.state, { copy: used, actions: [] }) }
  }

  // Where it was left: the copy and the whole list again, each code compared on the way.
  static async reopen(kept, engine) {
    const { copy, actions } = await kept.read()
    const opened = await engine.open(copy, actions)
    return opened.ok ? { desk: new Desk(kept, engine, opened.state, { copy, actions }) } : { error: opened.error }
  }

  #kept
  #engine
  #copy
  #actions

  constructor(kept, engine, state, { copy, actions }) {
    this.#kept = kept
    this.#engine = engine
    this.#copy = copy
    this.#actions = actions
    this.state = state
  }

  get engine() {
    return this.#engine
  }

  get actions() {
    return this.#actions
  }

  // { ok: true }, or { ok: false, error, … } with everything as it was. Throws StoreError when it could not be saved,
  // also with everything as it was.
  async act(what) {
    const action = { ...what, at: new Date().toISOString() }
    const answer = await this.#engine.act(action)
    if (!answer.ok) return answer

    try {
      const data = await played(this.#engine)
      const number = this.#actions.length + 1
      await this.#kept.add(number, action, { fingerprint: answer.fingerprint, played: data, standing: standing(answer.state) })
      this.#actions.push({ n: number, ...action, fingerprint: answer.fingerprint })
    } catch (error) {
      await this.#engine.open(this.#copy, this.#actions)
      throw error
    }
    this.state = answer.state
    return { ok: true }
  }

  get latest() {
    return this.state.rounds.at(-1)
  }

  // When the round's clock started, by this computer's clock. A round started here has this computer's hour already;
  // one from the copy has the site's. ahead: the site's clock minus this one.
  startedAt(round, ahead = 0) {
    if (!round.started_at) return null

    const time = Date.parse(round.started_at)
    const here = this.#actions.some((action) => action.do === "clock" && action.round === round.number && Date.parse(action.at) === time)
    return here ? time : time - ahead
  }
}

// The tournament as the site will read it. Never kept without it: the site would refuse the whole list. A Ruby that broke
// has been replaced by the time it is asked again.
async function played(engine) {
  for (let tries = 2; tries > 0; tries--) {
    const { ok, data } = await engine.data()
    if (ok) return data
  }
  throw new Error("no data")
}

// For the store: where the event stands, in three numbers.
export function standing(state) {
  const round = state.rounds.at(-1)
  return { round: round.number, tables: round.tables.length, open: round.tables.filter((table) => table.open).length }
}
