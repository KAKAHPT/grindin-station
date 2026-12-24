// The event in one file, for a USB stick: the copy, the list of what was done and how the tournament stands. With it
// another computer goes on, or any computer with internet updates the site. It has the players' names, nothing more
// private. check: a damaged file is noticed; it does not prove who wrote it, the site checks everything again.
import { digest } from "no_internet/ready"
import { standing } from "no_internet/desk"

const KIND = "grindin-emergency"
const VERSION = 1
const LARGEST = 20_000_000

// why: "not_ours" or "damaged".
export class BadFile extends Error {
  constructor(why) {
    super(why)
    this.why = why
  }
}

// Hands the file to the browser, which puts it where its downloads go. Answers its name.
export async function saveFile(kept) {
  const { copy, name, round } = await kept.read()
  const { log, played } = await kept.body()
  const content = { event_id: kept.id, name, saved_at: new Date().toISOString(), copy, log, played }
  const text = JSON.stringify(content)
  const file = `{"kind":"${KIND}","version":${VERSION},"check":"${await digest(text)}",\n"content":${text}}\n`

  const address = URL.createObjectURL(new Blob([file], { type: "application/json" }))
  const called = fileName(name, round)
  const link = Object.assign(document.createElement("a"), { href: address, download: called })
  document.body.append(link)
  link.click()
  link.remove()
  setTimeout(() => URL.revokeObjectURL(address), 60_000)
  await kept.change({ saved_at: content.saved_at, saved_count: log.actions.length })
  return called
}

// grindin-friday-cedh-round-5-1542.json
function fileName(name, round) {
  const words = name.normalize("NFKD").replace(/\p{M}/gu, "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "")
  const now = new Date()
  const clock = [now.getHours(), now.getMinutes()].map((part) => String(part).padStart(2, "0")).join("")
  return `grindin-${words.slice(0, 40) || "event"}-round-${round}-${clock}.json`
}

// What is in the file, once the engine has gone through all of it: { event_id, name, saved_at, copy, log, played, now }.
// only_to_send: the file is whole, but the rules kept here make another tournament of it, or cannot read it. The site
// compares by itself, so it can still go there.
export async function readFile(file, engine) {
  if (file.size > LARGEST) throw new BadFile("not_ours")

  let content
  const text = await file.text()
  try {
    const whole = JSON.parse(text)
    if (whole.kind !== KIND || whole.version !== VERSION) throw new BadFile("not_ours")
    if (whole.check !== await digest(JSON.stringify(whole.content))) throw new BadFile("damaged")
    content = whole.content
  } catch (error) {
    if (error instanceof BadFile) throw error
    throw new BadFile(text.includes(KIND) ? "damaged" : "not_ours") // cut short: a stick pulled out too early
  }

  const opened = await engine.open(content.copy, content.log.actions)
  if (opened.ok && opened.fingerprint === content.log.end) return { ...content, now: standing(opened.state) }
  return { ...content, now: ended(content.played), only_to_send: true }
}

// Where it stands, from what the site is sent.
function ended({ rounds }) {
  const { number, tables, results } = rounds.at(-1)
  return { round: number, tables: tables.length, open: tables.filter(({ seats }) => seats.some((id) => !(id in results))).length }
}
