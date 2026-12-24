// Getting this computer ready, once, while there is internet: the page with all its files and the tournament rules are
// put where worker.js finds them, the event's copy where store.js keeps it, and then the whole is tried as it will be
// used. "Ready" is only said after that trial: the engine started from what is kept here and it reads the copy as the
// site does.
//
// The files lie in the browser's Cache, one shelf per version ("no-internet-<version>"); "no-internet" says which one
// is in use. A new version is put beside the old one and takes its place when it is whole, never while an event is
// being run here.
import { Engine } from "no_internet/engine"
import { keptVersion } from "no_internet/store"

const SHELF = "no-internet"
const CURRENT = "/no-internet/current"
const OPENING = "/no-internet/opening"
const PAGE = "/no-internet/"
// Also without the last /, as people type it (PagesController#worker allows it).
const SCOPE = "/no-internet"
const AT_ONCE = 6
const TRIES = 3
// The big file, about: only for the bar that fills up.
const WASM_SIZE = 33_000_000

// why: "sign_in", "not_allowed", "away", "full", "test", "worker" or "no_page" (the site has no emergency page now).
export class NotReady extends Error {
  constructor(why, cause) {
    super(why, { cause })
    this.why = why
  }
}

// What keeps this browser from it: "too_old", "no_storage" (a private window may have none of these) or null.
export function hindrance() {
  if (!("WebAssembly" in window) || !WebAssembly.compileStreaming || !("indexedDB" in window) || !crypto.randomUUID ||
      !window.HTMLDialogElement || !navigator.locks) return "too_old"

  return "serviceWorker" in navigator && "caches" in window ? null : "no_storage"
}

// This page has started: next time the worker gives the same one. Without this word it asks the site for another.
// A browser may have put the worker away and left the rest: then nothing would open without internet, so it is asked in
// again.
export async function begun() {
  try {
    if (await caches.has(SHELF)) await (await caches.open(SHELF)).delete(OPENING)
    if (await keptVersion() && !await ownWorker()) await startWorker()
  } catch { /* a private window, or no internet */ }
}

// Whether the site has another version of the page than the one kept here (a correction, another language).
export async function outdated() {
  return (await askPage()).page.version !== await keptVersion()
}

// Everything but the event. renew: also when something is kept already, if the site has another version.
export async function keepPage({ renew = true, progress = () => {} } = {}) {
  await startWorker()
  const old = await keptVersion()
  if (old && !renew) return old

  const { html, page } = await askPage()
  if (page.version === old) return old

  const shelf = await caches.open(`${SHELF}-${page.version}`)
  const before = old && await caches.open(`${SHELF}-${old}`)
  try {
    await keepFiles(shelf, before, page, progress)
    await keepRules(shelf, page)
    await shelf.put(PAGE, html)
    await use(page.version)
  } catch (error) {
    if (error instanceof NotReady) throw error
    throw new NotReady(error?.name === "QuotaExceededError" ? "full" : "away", error)
  }
  return page.version
}

// The tournament rules, started from what is kept here and nothing else. Answers { engine, digest }.
export async function startEngine() {
  const version = await keptVersion()
  if (!version) throw new NotReady("no_page")

  const shelf = await caches.open(`${SHELF}-${version}`)
  const page = read(await (await shelf.match(PAGE)).text())
  const [wasm, rules] = await Promise.all([shelf.match(page.wasm), shelf.match(page.bundle)])
  const module = await WebAssembly.compileStreaming(wasm)
  return { engine: await Engine.load({ module, bundle: await rules.text() }), digest: page.engine }
}

// The whole of it for one event (kept: a KeptEvent of store.js, site: site.js). progress({ step, share }): step is
// "tournament", "files" or "test"; share goes from 0 to 1. Answers { engine, digest }.
export async function prepare(kept, site, { renew, progress }) {
  progress({ step: "tournament", share: 0 })
  const answer = await site.copy()
  progress({ step: "files", share: 0 })
  await keepPage({ renew, progress: (share) => progress({ step: "files", share }) })
  progress({ step: "test", share: 1 })
  const rules = await startEngine()
  await tryOut(kept, site, rules, answer)
  return rules
}

// The copy the site has just given, opened by the rules kept here ({ engine, digest }): it stays, and with it the event
// can go on without internet.
export async function tryOut(kept, site, { engine, digest }, answer) {
  // A result that came in while the copy was being made gives a copy that is neither before nor after it: once more.
  for (let left = TRIES; left > 0; left--) {
    const opened = await engine.open(answer.copy)
    if (opened.ok && opened.fingerprint === answer.fingerprint) {
      if (!await kept.refresh(answer, answer.askedAt, { tried: true })) throw new NotReady("running")
      await kept.tested(answer.copy, digest)
      // Browsers mostly say no: it is asked for and not counted on.
      navigator.storage?.persist?.().catch(() => {})
      return
    }
    answer = await site.copy()
  }
  throw new NotReady("test")
}

async function startWorker() {
  try {
    await navigator.serviceWorker.register("/no-internet/worker.js", { scope: SCOPE, updateViaCache: "none" })
    await navigator.serviceWorker.ready
  } catch (error) {
    // Without internet the one that is there already is enough.
    if (!await ownWorker()) throw new NotReady("worker", error)
  }
}

// Not the one of the site's phone notices, which the browser answers with where this page has none.
async function ownWorker() {
  const found = await navigator.serviceWorker.getRegistration(PAGE)
  return Boolean(found) && new URL(found.scope).pathname === SCOPE
}

// The page as the site gives it now: not a navigation, so the worker lets the question through.
async function askPage() {
  let response
  try {
    response = await fetch(PAGE, { cache: "no-store" })
  } catch (error) {
    throw new NotReady("away", error)
  }
  if (response.status === 404) throw new NotReady("no_page")
  if (!response.ok) throw new NotReady("away")

  const page = read(await response.clone().text())
  if (!page) throw new NotReady("away") // a venue's own sign-in page

  return { html: response, page }
}

function read(html) {
  const text = new DOMParser().parseFromString(html, "text/html").getElementById("ni_page")?.textContent
  return text ? JSON.parse(text) : null
}

async function keepFiles(shelf, before, page, progress) {
  const small = page.files.filter((path) => path !== page.wasm)
  const queue = [...small]
  const carry = async () => {
    for (let path = queue.shift(); path; path = queue.shift()) await keepFile(shelf, before, path)
  }
  await Promise.all(Array.from({ length: AT_ONCE }, carry))
  await keepFile(shelf, before, page.wasm, (bytes) => progress(Math.min(bytes / WASM_SIZE, 1)))
  progress(1)
}

// Every file's address carries its digest: the one of another version is the same file.
async function keepFile(shelf, before, path, arrived) {
  if (await shelf.match(path)) return

  const same = await before?.match(path)
  if (same) return shelf.put(path, same)

  const response = await fetch(path)
  if (!response.ok) throw new Error(`${path}: ${response.status}`)
  if (!arrived) return shelf.put(path, response)

  const parts = []
  let bytes = 0
  const reader = response.body.getReader()
  for (let part = await reader.read(); !part.done; part = await reader.read()) {
    parts.push(part.value)
    arrived(bytes += part.value.length)
  }
  await shelf.put(path, new Response(new Blob(parts), { headers: { "Content-Type": response.headers.get("Content-Type") } }))
}

// The rules must be those the page speaks of: the site may be changing version at this very moment.
async function keepRules(shelf, page) {
  const response = await fetch(page.bundle, { headers: { Accept: "application/json" }, cache: "no-store" })
  if (response.status === 401) throw new NotReady("sign_in")
  if (response.status === 404) throw new NotReady("not_allowed")
  if (!response.ok) throw new NotReady("away")

  const text = await response.clone().text()
  if (await digest(text) !== page.engine) throw new NotReady("away")
  await shelf.put(page.bundle, response)
}

export async function digest(text) {
  const bytes = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("")
}

async function use(version) {
  await (await caches.open(SHELF)).put(CURRENT, new Response(version))
  const names = await caches.keys()
  const old = names.filter((name) => name.startsWith(`${SHELF}-`) && name !== `${SHELF}-${version}`)
  await Promise.all(old.map((name) => caches.delete(name)))
}
