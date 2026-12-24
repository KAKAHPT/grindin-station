// What the emergency page asks the site while there is internet: how the event stands, a new copy, and the hold ("this
// computer is running the event"). Sending the tournament back is the update screen's (update/site.js).

const PATIENCE = 8_000
const PATIENCE_COPY = 30_000

// word: the site's own refusal ("sign_in", "not_found", "taken", …); "switched_off" when it has no such address; or
// "away" when nobody answered or it was not the site: a venue's Wi-Fi often answers everything with a page of its own.
export class NoAnswer extends Error {
  constructor(word, body = {}) {
    super(word)
    this.word = word
    this.body = body
  }
}

export class Site {
  #address
  #token

  constructor(eventId) {
    this.#address = `/no-internet/events/${eventId}`
  }

  async status() {
    const askedAt = Date.now()
    const status = await this.#ask("", { patience: PATIENCE })
    this.#token = status.token
    return { ...status, askedAt }
  }

  async copy() {
    const askedAt = Date.now()
    return { ...await this.#ask("/copy", { patience: PATIENCE_COPY }), askedAt }
  }

  // laptop: this computer's id; number: of the hold it had, by which it learns that the event was taken back; since:
  // when its copy was made, by which it learns that the tournament came back to the site without it.
  hold(laptop, { number, since }) {
    return this.#ask("/hold", { method: "POST", body: JSON.stringify({ laptop, number, since }), patience: PATIENCE })
  }

  // Nothing was done here: the event is everybody's again.
  async giveBack(laptop, number) {
    if (!this.#token) await this.status()
    return this.#ask("/hold", { method: "DELETE", body: JSON.stringify({ laptop, number }), patience: PATIENCE })
  }

  async #ask(path, { method = "GET", body, patience }) {
    const headers = { Accept: "application/json" }
    if (body) Object.assign(headers, { "Content-Type": "application/json", "X-CSRF-Token": this.#token })
    let response, json = null
    try {
      const signal = AbortSignal.timeout(patience)
      response = await fetch(this.#address + path, { method, headers, body, signal, cache: "no-store" })
      const text = await response.text()
      if (response.headers.get("Content-Type")?.includes("json")) json = JSON.parse(text)
    } catch {
      throw new NoAnswer("away")
    }
    if (response.ok && json) return json
    // The module is off: the address is not there. Said by the site itself (it numbers its answers) and not by what
    // stands before it while it is down, when emergency mode is most needed.
    if (response.status === 404 && !json?.error && response.headers.has("X-Request-Id")) throw new NoAnswer("switched_off")
    throw new NoAnswer(json?.error ?? "away", json ?? {})
  }
}
