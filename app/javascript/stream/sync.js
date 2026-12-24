import { createConsumer } from "@rails/actioncable"
import { setServerTime } from "stream/clock"

// Keeps a page in step with the server. A cable message only says "something changed"; the page then asks for the whole
// state with its own key. Without the cable it asks every few seconds, and every half a minute in any case, so a lost
// message is never a frozen stream. onState(state), onLost(last answer, first failure) while nothing answers, onRefused(status) for good.
const SAFETY = 30_000
const ALONE = 5_000
const SOON = 2_000 // after a question nobody answered
const TOO_LONG = 10_000

export class Sync {
  constructor({ url, headers = () => ({}), onState, onLost = () => {}, onRefused = () => {} }) {
    Object.assign(this, { url, headers, onState, onLost, onRefused })
    this.listening = false
    this.lastAnswer = Date.now()
  }

  start() {
    this.ask()
    addEventListener("online", () => this.ask())
    return this
  }

  stop() {
    clearTimeout(this.timer)
    this.stopped = true
    this.consumer?.disconnect()
  }

  // One question at a time; a change that arrives in the middle asks once more after it.
  async ask() {
    if (this.stopped) return
    if (this.asking) return (this.again = true)
    this.asking = true
    clearTimeout(this.timer)
    const askedAt = Date.now()
    try {
      await this.fetchState()
    } catch {
      this.failing ||= askedAt
      this.onLost(this.lastAnswer, this.failing)
    }
    this.asking = false
    if (this.again) {
      this.again = false
      return this.ask()
    }
    this.timer = setTimeout(() => this.ask(), (this.failing ? SOON : this.listening ? SAFETY : ALONE) * (0.85 + Math.random() * 0.3))
  }

  async fetchState() {
    const sentAt = Date.now()
    const answer = await fetch(this.url, { headers: { Accept: "application/json", ...this.headers() }, cache: "no-store",
                                           signal: AbortSignal.timeout(TOO_LONG) })
    if ([401, 404, 410].includes(answer.status)) {
      this.lastAnswer = Date.now()
      this.failing = null
      return this.onRefused(answer.status)
    }
    if (!answer.ok) throw new Error(`state ${answer.status}`)
    this.take(await answer.json(), sentAt)
  }

  // A state that came with another answer (a command's) counts as an answer too.
  take(state, sentAt = Date.now()) {
    this.lastAnswer = Date.now()
    this.failing = null
    if (state.now) setServerTime(state.now, sentAt)
    this.ticket = state.ticket
    this.listen()
    this.onState(state)
  }

  listen() {
    if (!this.ticket || this.subscription || this.stopped) return
    this.consumer ||= createConsumer()
    this.subscription = this.consumer.subscriptions.create({ channel: "StreamKit::Channel", ticket: this.ticket }, {
      connected: () => { this.listening = true; this.ask() },
      disconnected: () => { this.listening = false; this.ask() },
      received: () => this.ask(),
      // An old ticket: the next answer brings a new one.
      rejected: () => { this.listening = false; this.subscription = null },
    })
  }

  // The dock changed kit (another organizer's event) or left it.
  forget() {
    this.subscription?.unsubscribe()
    this.subscription = null
    this.listening = false
    this.ticket = null
  }
}
