import { html } from "stream/html"
import { morph } from "stream/morph"
import { Sync } from "stream/sync"
import { reading, leftOf, minutes, serverNow } from "stream/clock"
import { fill } from "stream/screens"
import * as view from "stream/dock_views"

// The dock in OBS. It draws the server's state and sends one small command per press; the answer is the new state. What
// a person is typing (drafts) is kept here until it is saved, and the page is changed in place (morph), so news from the
// server never wipes a field.
const root = document.querySelector("[data-dock]")
let boot = JSON.parse(root.dataset.boot)
let words = boot.words
const errors = []

const ui = { tab: "table", panel: null, table: null, player: null, editing: null, search: "", drafts: {}, toast: null, pairing: null,
  lostSince: null, busy: false, sure: null, report: "graphics", scope: "event", sponsor: false, previews: {}, removing: null, byHand: null }
let state = null
const LOST_AFTER = 6000

// ---- talking to the server ---------------------------------------------------------------------------------------

const sync = new Sync({
  url: `${boot.base}/state`,
  onState: (news) => take(news),
  // One answer that does not come is nothing: only after a few seconds without any is it said, and the buttons stop.
  onLost: (since, failing) => { if (Date.now() - failing > LOST_AFTER) { ui.lostSince = since; render() } },
  onRefused: () => location.reload(),
})

const take = (news) => {
  const before = state
  const same = before?.kit?.id === news.kit?.id && before?.event_id === news.event_id
  ui.lostSince = null
  // An answer that was overtaken by a newer one.
  if (same && news.live?.version < before?.live?.version) return render()
  state = news
  if (before?.kit && before.kit.id !== news.kit?.id) sync.forget()
  if (before && !same) startAgain()
  if (before && before.phase !== "signed_out" && news.phase === "signed_out" && !ui.leaving) toast(words.errors.ended)
  ui.leaving = false
  // A new round: the table chosen in the old one means nothing.
  if (before?.round?.id !== news.round?.id) ui.table = null
  news.live?.table?.seats.forEach((seat) => { if (life[seat.id]) seat.life += life[seat.id].by + life[seat.id].sent })
  render()
}

// Another event, or none: nothing typed or chosen in the last one goes with it.
const startAgain = () => {
  forgetBrand()
  Object.values(life).forEach((one) => clearTimeout(one.timer))
  Object.keys(life).forEach((id) => delete life[id])
  Object.assign(ui, { tab: "table", panel: null, table: null, editing: null, drafts: {}, search: "", scope: "event", byHand: null })
}

const toast = (text, kind = "bad") => {
  clearTimeout(toast.timer)
  ui.toast = text && { text, kind }
  toast.timer = setTimeout(() => { ui.toast = null; render() }, 5000)
  render()
}

// answered: called with any answer, before the page takes the new state.
const send = async (path, body = {}, method = "POST", answered = () => {}) => {
  send.error = null
  const form = body instanceof FormData
  const sentAt = Date.now()
  let answer, data
  try {
    answer = await fetch(`${boot.base}${path}`, { method, headers: { Accept: "application/json", "X-Stream-Kit": "dock", ...(form ? {} : { "Content-Type": "application/json" }) },
      body: method === "DELETE" ? undefined : form ? body : JSON.stringify(body), signal: AbortSignal.timeout(form ? 60_000 : 12_000) })
    data = await answer.json().catch(() => ({}))
  } catch {
    answered()
    send.error = "offline"
    errors.push(`${new Date().toISOString().slice(11, 19)} ${path}: no answer`)
    toast(words.errors.offline)
    return null
  }
  answered()
  if (answer.ok) {
    if (data.phase) sync.take(data, sentAt)
    return data
  }
  errors.push(`${new Date().toISOString().slice(11, 19)} ${path}: ${answer.status} ${data.error || ""}`)
  send.error = data.error
  if (answer.status === 401 && data.phase) { take(data); return null }
  if (data.state?.phase) sync.take(data.state, sentAt)
  toast(data.say || words.errors[data.error] || words.errors.other)
  return null
}

// Signing in, saving a brand, opening an event: one at a time, its button says so (ui.busy). A second press does nothing.
const once = async (work, what = "busy") => {
  if (ui.busy) return null
  ui.busy = what
  root.classList.add("busy")
  render()
  try { return await work() } finally { ui.busy = null; root.classList.remove("busy"); render() }
}

// The stream's commands go one after the other, in the order they were pressed: none is lost while another is on its
// way. After one that failed, those pressed before the answer are dropped (they were for a stream that is not so).
let line = Promise.resolve()
let turn = 0
const act = (name, params = {}) => {
  const mine = turn
  const done = line.then(async () => {
    if (mine !== turn || !state.state) return null
    const values = typeof params === "function" ? params() : params
    const answer = await send("/act", { do: name, rev: state.state.rev, ...values })
    if (!answer) turn += 1
    return answer
  })
  line = done.catch(() => {})
  return done
}

// Life: shown at once, and quick presses go as one. by: not sent yet; sent: on its way.
const life = {}
const changeLife = (id, by) => {
  const one = (life[id] ||= { by: 0, sent: 0 })
  one.by += by
  const seat = state.live.table?.seats.find((row) => row.id === id)
  if (seat) seat.life += by
  render()
  clearTimeout(one.timer)
  one.timer = setTimeout(() => {
    const change = one.by
    one.by = 0
    one.sent += change
    if (change) send("/act", { do: "life", id, by: change }, "POST", () => { one.sent -= change }).then((answer) => { if (!answer) sync.ask() })
  }, 350)
}
// A number typed: whole numbers only, anything else goes back to what it was.
const typeLife = (input) => {
  const seat = state.live.table?.seats.find((row) => row.id === input.dataset.id)
  if (!seat) return
  if (!/^-?\d{1,4}$/.test(input.value.trim())) { input.value = seat.life; return }
  seat.life = Number(input.value)
  send("/act", { do: "life", id: seat.id, to: seat.life }).then((answer) => { if (!answer) sync.ask() })
}

// ---- what each button does ---------------------------------------------------------------------------------------

const DRAFT_BRAND = ["name", "colour", "link", "language"]
const SWITCHES = ["show_commanders", "show_flags", "show_photos", "show_standing"]

const brandForm = (all) => {
  const form = new FormData()
  form.append("for", all ? "all" : "event")
  ;[...DRAFT_BRAND, ...SWITCHES].forEach((name) => { if (ui.drafts[`brand.${name}`] !== undefined) form.append(name, ui.drafts[`brand.${name}`]) })
  if (ui.logo) form.append("logo", ui.logo)
  return form
}

const brandDrafts = () => Object.fromEntries(Object.entries(ui.drafts).filter(([name]) => name.startsWith("brand.")))
const dropPreview = (which) => { if (ui.previews[which]) URL.revokeObjectURL(ui.previews[which]); delete ui.previews[which] }

const forgetBrand = () => {
  Object.keys(ui.drafts).forEach((name) => { if (name.startsWith("brand.") || name.startsWith("sponsor.")) delete ui.drafts[name] })
  Object.keys(ui.previews).forEach(dropPreview)
  Object.assign(ui, { logo: null, sponsorLogo: null, sponsor: false })
}
// Saved: only what was sent stops being a draft, more may have been typed or chosen meanwhile.
const brandSaved = (sent, logo) => {
  Object.entries(sent).forEach(([name, value]) => { if (ui.drafts[name] === value) delete ui.drafts[name] })
  if (logo && ui.logo === logo) { ui.logo = null; dropPreview("logo") }
}

const casterRows = () => state.state.casters.map((caster, i) => ({
  name: ui.drafts[`caster.${i}.name`] ?? caster.name, handle: ui.drafts[`caster.${i}.handle`] ?? caster.handle, source: caster.source }))
// change: what to do to the rows as they are when their turn comes. Only what was sent stops being a draft: more may
// have been typed meanwhile. Saving again after someone else's press is safe.
const saveCasters = async (change = (rows) => rows) => {
  let sent
  const rows = () => {
    sent = Object.entries(ui.drafts).filter(([name]) => name.startsWith("caster."))
    return { casters: change(casterRows()) }
  }
  const saved = (await act("casters", rows)) || (send.error === "stale" && (await act("casters", rows)))
  if (saved) sent.forEach(([name, value]) => { if (ui.drafts[name] === value) delete ui.drafts[name] })
  render()
}

const COUNTDOWNS = ["starting", "break"]

const ACTIONS = {
  async signIn() {
    await once(() => send("/session", { email: ui.drafts["login.email"] || "", password: field("login.password")?.value || "" }))
    delete ui.drafts["login.password"]
  },
  continue: () => once(() => send("/continue")),
  async signOut() { ui.leaving = true; sync.forget(); await send("/session", {}, "DELETE") },
  async pair() { await startPairing() },
  stopPairing() { stopPairing(); render() },

  // One kit runs one stream: opening another event while one is on OBS asks first.
  async open({ id, sure }) {
    const chosen = state.events.find((event) => event.id === id)
    const live = state.events.find((event) => event.open && event.id !== id && (chosen ? event.kit === chosen.kit : event.mine))
    if (live && !sure) { ui.sure = { id, live: live.name, name: chosen?.name || words.events.practice }; render(); return root.querySelector(".sheet .b1")?.focus() }
    ui.sure = null
    await once(() => send("/event", { id }))
    ui.panel = null
    render()
  },
  notSure() { ui.sure = null; render() },
  events() { ui.panel = "events"; render(); root.querySelector(".sheet .ev")?.focus() },
  close() { ui.panel = null; ui.sure = null; ui.editing = null; forgetEdit(); render() },
  tab({ name }) { Object.assign(ui, { tab: name, panel: null, editing: null }); render() },

  async show({ screen }) {
    if (screen === "table" && !state.ready.table) { ACTIONS.tab({ name: "table" }); return toast(words.errors.no_table) }
    if (await act("show", { screen })) {
      Object.assign(ui, { panel: COUNTDOWNS.includes(screen) ? "countdown" : null, editing: null })
      if (screen === "table") ui.tab = "table"
      if (screen === "player" || screen === "road") ui.tab = "players"
      if (screen === "casters") ui.tab = "casters"
      render()
    }
  },
  choose({ number }) { ui.table = Number(number); ui.editing = null; render() },
  async take() { if (await act("take", { number: view.chosenTable(state, ui), round_id: state.round?.id })) { ui.table = null; ui.panel = null; render() } },
  updateSeats: () => act("take", { number: state.state.table.number, round_id: state.round?.id }),
  layout: ({ layout }) => act("layout", { layout }),
  rotate: () => act("rotate"),
  lifeOn: () => act("life_on", () => ({ on: !state.state.life_on })),
  life: ({ id, by }) => changeLife(id, Number(by)),

  edit({ id }) { ui.editing = id; forgetEdit(); render(); field("edit.name")?.focus() },
  async saveEdit() {
    const row = Object.fromEntries(["name", "country", "commander"].map((name) => [name, field(`edit.${name}`)?.value || ""]))
    const site = state.players.find((one) => one.id === ui.editing)?.site || {}
    Object.keys(row).forEach((name) => { if (row[name] === (site[name] || "")) row[name] = "" })
    if (await act("edit", { id: ui.editing, ...row })) ACTIONS.close()
  },
  async resetEdit() { if (await act("edit", { id: ui.editing })) ACTIONS.close() },

  pick: ({ id }) => act("player", { id }),
  showPlayer: ({ screen }) => act("player", () => ({ id: state.state.player_id, screen })),

  addCaster: () => saveCasters((rows) => [...rows, { name: "", handle: "", source: "camera" }]),
  removeCaster: ({ index }) => saveCasters((rows) => rows.filter((_, i) => i !== Number(index))),
  source: ({ index, source }) => saveCasters((rows) => rows.map((row, i) => (i === Number(index) ? { ...row, source } : row))),
  names: () => act("names"),
  async copy({ text }) {
    const done = await copy(text)
    ui.byHand = done ? null : text
    if (done) return toast(words.copied, "good")
    toast(words.copy_failed)
    root.querySelector("[name=link]")?.select()
  },

  countdown: ({ which, ...rest }) => act("countdown", { which, ...rest }),
  hide: () => act("hide", () => ({ on: state.state.screen !== "cameras" })),
  undo: () => act("undo"),

  report() { ui.panel = "report"; render() },
  kind({ kind }) { ui.report = kind; render() },
  async sendReport() {
    const sent = await once(() => send("/report", { kind: ui.report, body: field("report.body")?.value || "", errors: errors.slice(-5) }))
    if (!sent) return
    delete ui.drafts["report.body"]
    ui.panel = null
    toast(words.report.sent, "good")
  },

  colour({ colour }) { ui.drafts["brand.colour"] = colour; render() },
  flip({ name, on }) { ui.drafts[`brand.${name}`] = on !== "true"; render() },
  streamLanguage({ code }) { ui.drafts["brand.language"] = code; render() },
  // Kept by the server for this dock. Only the words change: nothing typed or chosen is lost.
  async language({ code }) {
    const page = await fetch(`${boot.base}?language=${code}`).then((answer) => (answer.ok ? answer.text() : null)).catch(() => null)
    const fresh = page && new DOMParser().parseFromString(page, "text/html")
    const next = fresh?.querySelector("[data-dock]")?.dataset.boot
    if (!next) return toast(words.errors.offline)
    boot = JSON.parse(next)
    words = boot.words
    document.documentElement.lang = fresh.documentElement.lang
    render()
    sync.ask()
  },
  scope({ scope }) { ui.scope = scope; render() },
  brand() { ui.panel = "brand"; render() },
  notBrand() { ui.panel = null; forgetBrand(); render() },
  async saveBrand({ all }) {
    const everywhere = all === "true" || (ui.scope === "all" && state.mine) || state.practice || !state.kit
    const sent = brandDrafts()
    const logo = ui.logo
    if (!(await once(() => send("/brand", brandForm(everywhere)), "brand"))) return
    brandSaved(sent, logo)
    if (!state.kit) ui.panel = null
    toast(words.saved, "good")
  },
  sponsor() { ui.sponsor = !ui.sponsor; render(); field("sponsor.name")?.focus() },
  async addSponsor() {
    const form = new FormData()
    form.append("name", ui.drafts["sponsor.name"] || "")
    if (ui.sponsorLogo) form.append("logo", ui.sponsorLogo)
    if (!(await once(() => send("/sponsors", form), "sponsor"))) return
    delete ui.drafts["sponsor.name"]
    Object.assign(ui, { sponsor: false, sponsorLogo: null })
    dropPreview("sponsor")
    render()
  },
  // The first press asks, the second takes it out of every event.
  removeSponsor({ id }) {
    if (ui.removing !== id) { ui.removing = id; return render() }
    ui.removing = null
    return once(() => send(`/sponsors/${id}`, {}, "DELETE"))
  },
}

const forgetEdit = () => Object.keys(ui.drafts).forEach((name) => { if (name.startsWith("edit.")) delete ui.drafts[name] })
const field = (name) => root.querySelector(`[name="${name}"]`)

// OBS has no clipboard permission in a dock: the old way works there.
const copy = async (text) => {
  try {
    await navigator.clipboard.writeText(text)
    return true
  } catch {
    const area = Object.assign(document.createElement("textarea"), { value: text })
    document.body.append(area)
    area.select()
    const done = document.execCommand("copy")
    area.remove()
    return done
  }
}

// ---- signing in with the phone -----------------------------------------------------------------------------------

const startPairing = async () => {
  stopPairing()
  const pairing = await once(() => send("/pairing"))
  if (!pairing) return
  ui.pairing = pairing
  render()
  const ask = async () => {
    if (ui.pairing !== pairing) return
    if (Date.now() > pairing.asked_until) return startPairing()
    try {
      const answer = await fetch(`${boot.base}/pairing/collect`, { method: "POST", headers: { Accept: "application/json", "Content-Type": "application/json", "X-Stream-Kit": "dock" }, body: JSON.stringify({ secret: pairing.secret }) })
      const data = await answer.json()
      if (ui.pairing !== pairing) return
      if (data.phase) { stopPairing(); return sync.take(data) }
      if (answer.status === 410) { stopPairing(); return toast(words.errors.pair_gone) }
    } catch { /* no net for a moment: the next question */ }
    setTimeout(ask, 2500)
  }
  pairing.asked_until = Date.now() + 9.5 * 60_000
  setTimeout(ask, 2500)
}
const stopPairing = () => { ui.pairing = null }

// ---- drawing -----------------------------------------------------------------------------------------------------

const REGIONS = ["head", "screens", "body", "foot", "over"]
root.replaceChildren(...REGIONS.map((name) => Object.assign(document.createElement("div"), { className: `r-${name}` })))
const region = (name) => root.children[REGIONS.indexOf(name)]

const render = () => {
  const page = view.page(state, ui, { words, live: boot.live, mark: boot.mark, countries: boot.countries, site: boot.site, sponsorsMax: boot.sponsors_max, now: boot.now })
  REGIONS.forEach((name) => morph(region(name), page[name] || html``))
  root.dataset.phase = state?.phase || "loading"
  tick()
}

const tick = () => {
  root.querySelectorAll("[data-clock]").forEach((one) => write(one, reading(state?.live?.latest_clock)))
  root.querySelectorAll("[data-countdown]").forEach((one) => {
    const left = leftOf(state?.live?.countdown?.[one.dataset.countdown])
    write(one, left === null ? "–" : left > 0 ? minutes(left) : words.countdown.now)
  })
  root.querySelectorAll("[data-ends]").forEach((one) => write(one, fill(words.pair.new_in, { time: minutes(Number(one.dataset.ends) - serverNow()) })))
  root.querySelectorAll("[data-since]").forEach((one) => write(one, fill(words.lost.again, { seconds: Math.round((Date.now() - Number(one.dataset.since)) / 1000) })))
}
const write = (element, text) => { if (element.textContent !== text) element.textContent = text }

// ---- the person --------------------------------------------------------------------------------------------------

const REPEATS = ["life", "rotate", "countdown", "undo", "removeSponsor", "tab"]
const pressed = new Set()
root.addEventListener("click", (event) => {
  const button = event.target.closest("[data-do]")
  if (!button || button.disabled || button.type === "submit") return
  if (ui.removing && button.dataset.do !== "removeSponsor") { ui.removing = null; render() }
  const { do: name, key, ...params } = button.dataset
  if (REPEATS.includes(name)) return ACTIONS[name](params)
  // A double click is one press.
  if (pressed.has(key)) return
  pressed.add(key)
  Promise.all([ACTIONS[name]?.(params), new Promise((done) => setTimeout(done, 400))]).finally(() => pressed.delete(key))
})
root.addEventListener("submit", (event) => {
  event.preventDefault()
  ACTIONS[event.target.dataset.do]?.({ ...event.target.dataset })
})
root.addEventListener("input", (event) => {
  const { name, value, type } = event.target
  if (!name || type === "file") return
  if (name === "login.password") return // never kept
  if (name === "search") { ui.search = value; return render() }
  if (event.target.dataset.life || name === "link") return
  ui.drafts[name] = value
  if (name === "brand.colour" || name === "brand.name") render()
})
root.addEventListener("change", (event) => {
  const { name, files } = event.target
  if (name?.startsWith("caster.")) return saveCasters()
  if (event.target.dataset.life) return typeLife(event.target)
  if (event.target.type !== "file" || !files[0]) return
  const which = name === "sponsor.logo" ? "sponsor" : "logo"
  if (files[0].size > 4 * 1024 * 1024) { event.target.value = ""; return toast(words.errors.file_big) }
  const [file] = files
  if (which === "sponsor") ui.sponsorLogo = file
  else ui.logo = file
  dropPreview(which)
  ui.previews[which] = URL.createObjectURL(file)
  event.target.value = "" // the same file, corrected, can be chosen again
  render()
})
// A life total is typed over the old one, never after it.
root.addEventListener("focusin", (event) => { if (event.target.dataset.life) setTimeout(() => event.target.select()) })
root.addEventListener("keydown", (event) => { if (event.key === "Escape" && (ui.panel || ui.editing || ui.sure)) ACTIONS.close() })
addEventListener("error", (event) => errors.push(`${event.message} ${event.filename?.split("/").pop()}:${event.lineno}`))
addEventListener("unhandledrejection", (event) => errors.push(String(event.reason).slice(0, 200)))

setInterval(tick, 250)
render()
sync.start()
