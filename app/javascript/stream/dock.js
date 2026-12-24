import { draw, html } from "stream/html"
import { Sync } from "stream/sync"
import { reading, leftOf, minutes, serverNow } from "stream/clock"
import { fill } from "stream/screens"
import * as view from "stream/dock_views"

// The dock in OBS. It draws the server's state and sends one small command per press; the answer is the new state. What
// a person is typing (drafts) is kept here until it is saved, so news from the server never wipes a field.
const root = document.querySelector("[data-dock]")
const boot = JSON.parse(root.dataset.boot)
const words = boot.words
const errors = []

const ui = { tab: "table", panel: null, table: null, player: null, editing: null, search: "", drafts: {}, toast: null, pairing: null,
  lostSince: null, busy: false, sure: null, report: "graphics", scope: "event", sponsor: false, previews: {}, removeLogo: false }
let state = null

// ---- talking to the server ---------------------------------------------------------------------------------------

const sync = new Sync({
  url: `${boot.base}/state`,
  onState: (news) => take(news),
  onLost: (since) => { ui.lostSince = since; render() },
  onRefused: () => location.reload(),
})

const take = (news) => {
  const before = state
  state = news
  ui.lostSince = null
  if (before?.kit?.id !== news.kit?.id) {
    if (before?.kit) sync.forget()
    Object.assign(ui, { tab: "table", panel: null, table: null, player: null, editing: null, drafts: {}, search: "" })
  }
  // A new round: the table chosen in the old one means nothing.
  if (before?.round?.id !== news.round?.id) ui.table = null
  render()
}

const toast = (text, kind = "bad") => {
  clearTimeout(toast.timer)
  ui.toast = text && { text, kind }
  toast.timer = setTimeout(() => { ui.toast = null; render() }, 5000)
  render()
}

const send = async (path, body = {}, method = "POST") => {
  const form = body instanceof FormData
  const sentAt = Date.now()
  let answer, data
  try {
    answer = await fetch(`${boot.base}${path}`, { method, headers: { Accept: "application/json", "X-Stream-Kit": "dock", ...(form ? {} : { "Content-Type": "application/json" }) },
      body: method === "DELETE" ? undefined : form ? body : JSON.stringify(body), signal: AbortSignal.timeout(form ? 60_000 : 12_000) })
    data = await answer.json().catch(() => ({}))
  } catch {
    errors.push(`${new Date().toISOString().slice(11, 19)} ${path}: no answer`)
    toast(words.errors.offline)
    return null
  }
  if (answer.ok) {
    if (data.phase) sync.take(data, sentAt)
    return data
  }
  errors.push(`${new Date().toISOString().slice(11, 19)} ${path}: ${answer.status} ${data.error || ""}`)
  if (answer.status === 401 && data.phase) return take(data)
  if (data.state?.phase) sync.take(data.state, sentAt)
  toast(data.say || words.errors[data.error] || words.errors.other)
  return null
}

// One command at a time: a second press while the first is on its way does nothing.
const once = async (work) => {
  if (ui.busy) return null
  ui.busy = true
  root.classList.add("busy")
  try { return await work() } finally { ui.busy = false; root.classList.remove("busy") }
}
const act = (name, params = {}) => once(() => send("/act", { do: name, rev: state.state.rev, ...params }))

// Life: shown at once, and quick presses go as one.
const life = {}
const changeLife = (id, by) => {
  life[id] ||= { by: 0 }
  life[id].by += by
  const seat = state.live.table?.seats.find((one) => one.id === id)
  if (seat) seat.life += by
  render()
  clearTimeout(life[id].timer)
  life[id].timer = setTimeout(() => {
    const change = life[id].by
    delete life[id]
    if (change) send("/act", { do: "life", id, by: change })
  }, 350)
}

// ---- what each button does ---------------------------------------------------------------------------------------

const DRAFT_BRAND = ["name", "colour", "link"]
const SWITCHES = ["show_commanders", "show_flags", "show_photos", "show_standing"]

const brandForm = (all) => {
  const form = new FormData()
  form.append("for", all ? "all" : "event")
  ;[...DRAFT_BRAND, ...SWITCHES].forEach((name) => { if (ui.drafts[`brand.${name}`] !== undefined) form.append(name, ui.drafts[`brand.${name}`]) })
  if (ui.logo) form.append("logo", ui.logo)
  return form
}

const forgetBrand = () => {
  Object.keys(ui.drafts).forEach((name) => { if (name.startsWith("brand.") || name.startsWith("sponsor.")) delete ui.drafts[name] })
  Object.values(ui.previews).forEach((address) => URL.revokeObjectURL(address))
  Object.assign(ui, { logo: null, sponsorLogo: null, sponsor: false, previews: {} })
}

const casterRows = () => state.state.casters.map((caster, i) => ({
  name: ui.drafts[`caster.${i}.name`] ?? caster.name, handle: ui.drafts[`caster.${i}.handle`] ?? caster.handle, source: caster.source }))
const saveCasters = async (rows) => {
  if (await act("casters", { casters: rows })) Object.keys(ui.drafts).forEach((name) => { if (name.startsWith("caster.")) delete ui.drafts[name] })
  render()
}

const COUNTDOWNS = ["starting", "break"]

const ACTIONS = {
  async signIn() {
    await once(() => send("/session", { email: ui.drafts["login.email"] || "", password: field("login.password")?.value || "" }))
    delete ui.drafts["login.password"]
  },
  continue: () => once(() => send("/continue")),
  async signOut() { sync.forget(); await send("/session", {}, "DELETE") },
  async pair() { await startPairing() },
  stopPairing() { stopPairing(); render() },

  // One kit runs one stream: opening another event while one is on OBS asks first.
  async open({ id, sure }) {
    const chosen = state.events.find((event) => event.id === id)
    const live = state.events.find((event) => event.open && event.id !== id && (chosen ? event.kit === chosen.kit : event.mine))
    if (live && !sure) { ui.sure = { id, live: live.name, name: chosen?.name || words.events.practice }; return render() }
    ui.sure = null
    await once(() => send("/event", { id }))
    ui.panel = null
    render()
  },
  notSure() { ui.sure = null; render() },
  events() { ui.panel = "events"; render() },
  close() { ui.panel = null; ui.sure = null; ui.editing = null; forgetEdit(); render() },
  tab({ name }) { Object.assign(ui, { tab: name, panel: null, editing: null }); render() },

  async show({ screen }) {
    if (screen === "table" && !state.ready.table) return ACTIONS.tab({ name: "table" })
    if (await act("show", { screen })) {
      ui.panel = COUNTDOWNS.includes(screen) ? "countdown" : null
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
  lifeOn: () => act("life_on", { on: !state.state.life_on }),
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
  showPlayer: ({ screen }) => act("player", { id: state.state.player_id || state.players[0]?.id, screen }),

  addCaster: () => saveCasters([...casterRows(), { name: "", handle: "", source: "camera" }]),
  removeCaster: ({ index }) => saveCasters(casterRows().filter((_, i) => i !== Number(index))),
  source: ({ index, source }) => saveCasters(casterRows().map((row, i) => (i === Number(index) ? { ...row, source } : row))),
  names: () => act("names"),
  async copy({ text }) { toast((await copy(text)) ? words.copied : words.copy_failed, "good") },

  countdown: ({ which, ...rest }) => act("countdown", { which, ...rest }),
  hide: () => act("hide", { on: state.state.screen !== "cameras" }),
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
  scope({ scope }) { ui.scope = scope; render() },
  brand() { ui.panel = "brand"; render() },
  async saveBrand({ all }) {
    const everywhere = all === "true" || (ui.scope === "all" && state.mine) || state.practice || !state.kit
    if (await once(() => send("/brand", brandForm(everywhere)))) { forgetBrand(); if (!state.kit) ui.panel = null; toast(words.saved, "good") }
  },
  sponsor() { ui.sponsor = !ui.sponsor; render(); field("sponsor.name")?.focus() },
  async addSponsor() {
    const form = new FormData()
    form.append("name", ui.drafts["sponsor.name"] || "")
    if (ui.sponsorLogo) form.append("logo", ui.sponsorLogo)
    if (!(await once(() => send("/sponsors", form)))) return
    delete ui.drafts["sponsor.name"]
    Object.assign(ui, { sponsor: false, sponsorLogo: null })
    delete ui.previews.sponsor
    render()
  },
  removeSponsor: ({ id }) => once(() => send(`/sponsors/${id}`, {}, "DELETE")),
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

const drawn = {}
const REGIONS = ["head", "screens", "body", "foot", "over"]
root.replaceChildren(...REGIONS.map((name) => Object.assign(document.createElement("div"), { className: `r-${name}` })))
const region = (name) => root.children[REGIONS.indexOf(name)]

const put = (name, piece) => {
  const text = (piece || html``).toString()
  if (drawn[name] === text) return
  drawn[name] = text
  const element = region(name)
  const active = element.contains(document.activeElement) ? document.activeElement : null
  const kept = active && { name: active.name, key: active.dataset?.key, from: active.selectionStart, to: active.selectionEnd }
  const scrolls = [...element.querySelectorAll("[data-scroll]")].map((one) => [one.dataset.scroll, one.scrollTop])
  draw(element, piece || html``)
  scrolls.forEach(([key, top]) => { const one = element.querySelector(`[data-scroll="${key}"]`); if (one) one.scrollTop = top })
  if (!kept) return
  const again = kept.name ? field(kept.name) : kept.key && element.querySelector(`[data-key="${CSS.escape(kept.key)}"]`)
  again?.focus({ preventScroll: true })
  if (again && kept.from !== null && kept.from !== undefined) try { again.setSelectionRange(kept.from, kept.to) } catch { /* an e-mail field has no selection */ }
}

const render = () => {
  const page = view.page(state, ui, { words, live: boot.live, mark: boot.mark, countries: boot.countries, site: boot.site, sponsorsMax: boot.sponsors_max })
  REGIONS.forEach((name) => put(name, page[name]))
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

root.addEventListener("click", (event) => {
  const button = event.target.closest("[data-do]")
  if (!button || button.disabled || button.type === "submit") return
  const { do: name, key: _key, ...params } = button.dataset
  ACTIONS[name]?.(params)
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
  ui.drafts[name] = value
  if (name === "brand.colour" || name === "brand.name") render()
})
root.addEventListener("change", (event) => {
  const { name, files, value } = event.target
  if (name?.startsWith("caster.")) return saveCasters(casterRows())
  if (name === "life") return send("/act", { do: "life", id: event.target.dataset.id, to: value })
  if (event.target.type !== "file" || !files[0]) return
  const which = name === "sponsor.logo" ? "sponsor" : "logo"
  if (files[0].size > 4 * 1024 * 1024) { event.target.value = ""; return toast(words.errors.file_big) }
  if (which === "sponsor") ui.sponsorLogo = files[0]
  else ui.logo = files[0]
  if (ui.previews[which]) URL.revokeObjectURL(ui.previews[which])
  ui.previews[which] = URL.createObjectURL(files[0])
  render()
})
root.addEventListener("keydown", (event) => { if (event.key === "Escape" && (ui.panel || ui.editing || ui.sure)) ACTIONS.close() })
addEventListener("error", (event) => errors.push(`${event.message} ${event.filename?.split("/").pop()}:${event.lineno}`))
addEventListener("unhandledrejection", (event) => errors.push(String(event.reason).slice(0, 200)))

setInterval(tick, 250)
render()
sync.start()
