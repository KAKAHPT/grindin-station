// Sending the tournament back (NoInternet::UpdatesController): JSON in, JSON out. The page's other questions to the
// site are in no_internet/site.js.

// The site said no, or was not there. word: its "error", or one of ours:
//   lost      nobody answered, or what answered is not the site (a venue's sign-in page)
//   trouble   the site answered that it cannot now (being restarted, a fault)
//   switched_off   emergency mode is off on the site, and nobody holds this event there
// body: what came with it ("update": the row as it is now).
export class Refusal extends Error {
  constructor(word, body = {}) {
    super(word)
    this.word = word
    this.body = body
  }
}

const WORDS = { 401: "sign_in", 404: "switched_off", 413: "too_large", 429: "try_later" }
const PATIENCE = 20_000
// The whole afternoon in one piece, over a telephone's connection.
const PATIENCE_SENDING = 120_000

export class Site {
  #address
  #token = null

  constructor(eventId) {
    this.#address = `/no-internet/events/${eventId}`
  }

  // Asked before anything is sent: the page may be days old and its form token with it.
  async status() {
    const status = await this.#ask("")
    this.#token = status.token
    return status
  }

  send(parcel) {
    return this.#write("/updates", "POST", parcel, PATIENCE_SENDING)
  }

  follow(id) {
    return this.#ask(`/updates/${id}`)
  }

  answer(id, choice) {
    return this.#write(`/updates/${id}`, "PATCH", { answer: choice })
  }

  // Signing in again on another tab makes the token old: asked for once more, unseen.
  async #write(path, method, body, patience) {
    const send = () => this.#ask(path, { method, patience, body: JSON.stringify(body) })
    try {
      return await send()
    } catch (refusal) {
      if (refusal.word !== "form_token") throw refusal

      await this.status()
      return send()
    }
  }

  async #ask(path, { method = "GET", body, patience = PATIENCE } = {}) {
    const headers = { Accept: "application/json" }
    if (body) Object.assign(headers, { "Content-Type": "application/json", "X-CSRF-Token": this.#token })

    let response, answer
    try {
      const signal = AbortSignal.timeout(patience)
      response = await fetch(this.#address + path, { method, headers, body, signal, cache: "no-store", credentials: "same-origin" })
      answer = await response.text()
    } catch {
      throw new Refusal("lost")
    }
    const json = parse(answer)
    if (response.ok && json) return json

    // An address the site does not have is said by the site itself (it numbers its answers), not by what stands before
    // it while it is down.
    const word = response.status === 404 && !response.headers.has("X-Request-Id") ? "trouble" : WORDS[response.status]
    throw new Refusal(json?.error ?? word ?? (response.ok ? "lost" : "trouble"), json ?? {})
  }
}

// Null for anything that is not the site's own answer.
function parse(text) {
  try {
    const json = JSON.parse(text)
    return json && typeof json === "object" ? json : null
  } catch {
    return null
  }
}
