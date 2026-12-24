// The tournament rules on a laptop without internet: the site's own Ruby (NoInternet::Bundle) in ruby.wasm.
//
//   const engine = await Engine.load({ wasmUrl, bundle })   // or { module }: a WebAssembly.Module already compiled
//   await engine.open(copy, log)                            // a NoInternet::Snapshot and the actions done since
//   await engine.act({ do: "publish", round: 2, at: new Date().toISOString() })
//   await engine.state()                                    // where it stands, changing nothing
//   await engine.data()                                     // .data: what the fingerprint is made of ("played")
//
// Each answers { ok, error, state, fingerprint }. error is a word ("tables_open", with tables: [3, 7]), never a
// sentence; "fault" is a mistake of the program (detail). A refused or failed action leaves the tournament as it was,
// and is not kept: the caller writes down only what came back ok.
//
// It runs in the page, not in a Web Worker: a worker's own files are asked for outside the emergency page's service
// worker (its scope is /no-internet/, the files are under /assets/), so without internet a worker might not start.
// Every call lets the page draw first ("Closing the round…").
import { File, OpenFile, PreopenDirectory, RbAbiGuest, WASI } from "no_internet/ruby_wasi"

// Ruby reads what it is given from this file, in memory only.
const INBOX = "in.json"
const START = `
  require "json"
  module Offline; BUNDLE = JSON.parse(File.read("/${INBOX}", encoding: "UTF-8")); end
  eval(Offline::BUNDLE["engine"], TOPLEVEL_BINDING, "offline/engine.rb")
  "started"
`
const CALL = `Offline.call(File.read("/${INBOX}", encoding: "UTF-8"))`

// One Ruby. When it breaks (out of memory, a trap in the wasm) it cannot go on: another takes its place.
class Ruby {
  static async start(module, bundle) {
    const ruby = new Ruby()
    await ruby.#boot(module)
    ruby.#eval(START, bundle)
    return ruby
  }

  #files = new Map()
  #guest = new RbAbiGuest()

  // Offline.call: an object in, an object out.
  call(message) {
    return JSON.parse(this.#eval(CALL, JSON.stringify(message)))
  }

  async #boot(module) {
    const nothing = () => new OpenFile(new File([]))
    const wasi = new WASI([], [], [nothing(), nothing(), nothing(), new PreopenDirectory("/", this.#files)], { debug: false })
    const imports = { wasi_snapshot_preview1: wasi.wasiImport, "rb-js-abi-host": {} }
    this.#guest.addToImports(imports)
    // Ruby's bridge to JavaScript stays shut, its "run this text" above all: text goes in and text comes out.
    const shut = () => { throw new Error("Ruby cannot reach JavaScript here") }
    for (const { module: from, name } of WebAssembly.Module.imports(module)) imports[from][name] ??= shut

    const instance = await WebAssembly.instantiate(module, imports)
    await this.#guest.instantiate(instance)
    wasi.initialize(instance)
    this.#guest.rubyInit(["ruby.wasm", "--disable-gems", "-EUTF-8", "-e_=0"].map((word) => `${word}\0`))
  }

  #eval(code, inbox) {
    this.#files.set(INBOX, new File(new TextEncoder().encode(inbox)))
    const [value, tag] = this.#guest.rbEvalStringProtect(code)
    if (tag === 0) return this.#guest.rstringPtr(value)

    // Offline.call never raises, so this is the start (a damaged bundle) or a broken Ruby.
    this.#guest.rbClearErrinfo()
    throw new Error("Ruby stopped")
  }
}

export class Engine {
  static async load({ wasmUrl, module, bundle }) {
    const compiled = module ?? await compile(wasmUrl)
    const text = typeof bundle === "string" ? bundle : JSON.stringify(bundle)
    return new Engine(compiled, text, await Ruby.start(compiled, text))
  }

  #module
  #bundle
  #ruby
  #copy = null
  #log = []
  #last = Promise.resolve()

  constructor(module, bundle, ruby) {
    this.#module = module
    this.#bundle = bundle
    this.#ruby = ruby
  }

  // The compiled wasm, to keep or to give to another Engine.
  get module() {
    return this.#module
  }

  // log: the actions as they were written down; their fingerprints, when they have them, are checked again.
  open(copy, log = []) {
    return this.#inTurn(async () => {
      this.#copy = copy
      this.#log = [...log]
      return this.#call(this.#opening)
    })
  }

  act(action) {
    return this.#inTurn(async () => {
      const answer = await this.#call({ act: action })
      if (answer.ok) this.#log.push(action)
      return answer
    })
  }

  state() {
    return this.#inTurn(() => this.#call({ state: true }))
  }

  data() {
    return this.#inTurn(() => this.#call({ data: true }))
  }

  get #opening() {
    return { open: { copy: this.#copy, log: this.#log } }
  }

  // One at a time, in the order asked, each after the page has had time to draw.
  #inTurn(work) {
    const turn = this.#last.then(() => new Promise((resolve) => setTimeout(resolve))).then(work)
    this.#last = turn.catch(() => {})
    return turn
  }

  // A broken Ruby is replaced and the tournament made again from the copy and the log, as if nothing was asked.
  async #call(message) {
    try {
      return this.#ruby.call(message)
    } catch (error) {
      this.#ruby = await Ruby.start(this.#module, this.#bundle)
      const again = this.#copy && !message.open ? this.#ruby.call(this.#opening) : {}
      return { ...again, ok: false, error: "fault", detail: String(error).slice(0, 200) }
    }
  }
}

async function compile(url) {
  const response = await fetch(url)
  if (!response.ok) throw new Error(`${url}: ${response.status}`)

  return WebAssembly.compileStreaming(response)
}
