import { html, raw } from "stream/html"
import { flag } from "stream/flags"
import { fill, roundName } from "stream/screens"

// The dock's pages, drawn from the server's state (`s`, StreamKit::DockState) and what this dock is doing (`ui`). Each
// button says what it does in data-do (ACTIONS in dock.js). page() answers one piece per region, so typing in one part
// is never touched by news in another.
let w, k, ui

const button = (kind, name, label, data = {}, { off = false, key = "", on = null, label: aria = "" } = {}) =>
  html`<button type="button" class="${kind}" ${on === null ? "" : raw(`aria-pressed="${Boolean(on)}"`)} ${aria ? html`aria-label="${aria}"` : ""} data-do="${name}" data-key="${key || name + Object.values(data).join()}" ${raw(Object.entries(data).map(([n, v]) => `data-${n}="${String(v).replace(/[&"<]/g, (c) => `&#${c.charCodeAt(0)};`)}"`).join(" "))} ${off ? raw("disabled") : ""}>${label}</button>`
// One of several, the chosen one white.
const option = (on, name, label, data, { off = false } = {}) => button(on ? "on" : "", name, label, data, { on, off })
const draft = (name, saved) => ui.drafts[name] ?? saved ?? ""
const input = (name, saved, attributes = {}) =>
  html`<input class="fd" name="${name}" value="${draft(name, saved)}" ${raw(Object.entries({ type: "text", autocomplete: "off", ...attributes }).map(([n, v]) => `${n}="${String(v).replace(/[&"<]/g, (c) => `&#${c.charCodeAt(0)};`)}"`).join(" "))}>`
const labelled = (label, control) => html`<label class="lbd"><span class="lb">${label}</span>${control}</label>`
const person = (row) => html`<span class="nm">${flag(row.country)}<span>${row.name}</span></span>`
const picture = (address, name) => (address ? html`<img src="${address}" alt="">` : html`<b>${[...(name || "G")][0]}</b>`)
const mark = () => raw(k.mark)

export const page = (s, state, tools) => {
  k = tools
  w = tools.words
  ui = state
  if (!s) return { body: ui.lostSince ? lostBox() : html`<div class="center"><span class="mk">${mark()}</span></div>` }
  if (s.phase === "signed_out") return { body: ui.pairing ? pairing() : login(s), over: toast() }
  if (s.phase === "events") return { head: plainHead(s), body: s.first || ui.panel === "brand" ? firstBrand(s) : choice(s), over: html`${sure()}${toast()}` }
  return { head: head(s), screens: ui.panel === "report" ? "" : screens(s), body: body(s), foot: foot(s), over: over(s) }
}

// ---- signing in --------------------------------------------------------------------------------------------------

const login = (s) => html`<div class="center"><span class="mk">${mark()}</span><h1>Stream Kit</h1><p class="say">${w.login.lead}</p>
  ${s.site_user ? html`<div class="stack">${button("b1", "continue", fill(w.login.as, { name: s.site_user }))}</div><hr>` : ""}
  <form class="stack" data-do="signIn">
    ${labelled(w.login.email, input("login.email", "", { type: "email", required: "", autocomplete: "username", inputmode: "email" }))}
    ${labelled(w.login.password, html`<input class="fd" type="password" name="login.password" required autocomplete="current-password" maxlength="72">`)}
    <button class="${s.site_user ? "b2" : "b1"}" type="submit">${ui.busy ? w.wait : w.login.go}</button></form><hr>
  <p class="say">${w.login.other}</p><div class="stack">${button("b2", "pair", w.login.phone)}</div><hr>${dockLanguage()}</div>`

const pairing = () => html`<div class="center"><span class="mk">${mark()}</span><h1>${w.pair.title}</h1>
  <p class="say">${w.pair.lead} <b>${ui.pairing.short}</b> ${w.pair.and_type}</p><div class="qr">${raw(ui.pairing.qr)}</div>
  <b class="num code">${ui.pairing.code}</b><p class="dim" data-ends="${ui.pairing.ends_at}"></p><div class="stack">${button("b2", "stopPairing", w.back)}</div></div>`

// ---- choosing the event ------------------------------------------------------------------------------------------

const plainHead = (s) => html`<header class="hd"><span class="mk sm">${mark()}</span><div><b>Stream Kit</b><p>${fill(w.signed_in, { name: s.user.name })}</p></div>${button("lnk", "signOut", w.sign_out)}</header>`

const when = (event) => {
  if (!event.when) return w.events.no_date
  const date = new Date(event.when)
  const today = date.toDateString() === new Date().toDateString()
  return today ? w.events.today : date.toLocaleDateString(document.documentElement.lang, { weekday: "short", day: "numeric", month: "short" })
}
const eventLine = (event) => {
  if (event.role === "caster" && !event.round) return w.events.caster
  if (event.state === "finished") return w.events.states.finished
  return event.round && event.state === "swiss" ? fill(w.events.running, { number: event.round }) : w.events.states[event.state] || ""
}
const eventRow = (event, now) => html`<button type="button" class="ev ${event.round && event.state !== "finished" ? "on" : ""}" data-do="open" data-id="${event.id}" data-key="ev${event.id}">
  <span class="pic">${picture(event.logo, event.name)}</span><span class="t"><b>${event.name}</b><span>${[when(event), count(w.events.players, event.players)].join(", ")}</span>
  <em class="${event.round && event.state !== "finished" ? "run" : ""}">${now === event.id ? w.events.this_one : event.open ? w.events.on_obs : eventLine(event)}</em></span><i class="go"></i></button>`
const count = (forms, number) => fill(number === 1 ? forms.one : forms.other, { count: number })

const events = (s, now) => html`${s.events.length ? html`<div class="evs">${s.events.map((event) => eventRow(event, now))}</div>` : html`<p class="say left">${s.none ? w.events.no_kit : w.events.empty}</p>`}
  ${s.own ? html`<button type="button" class="ev quiet" data-do="open" data-id="practice" data-key="evpractice"><span class="pic"><span class="mk xs">${mark()}</span></span><span class="t"><b>${w.events.practice}</b><span>${w.events.practice_hint}</span></span><i class="go"></i></button>` : ""}`

const choice = (s) => html`<div class="bd" data-scroll="events"><h1 class="left">${w.events.title}</h1>${events(s)}
  ${s.own ? html`<div class="line"><span class="pic sm">${picture(s.brand?.logo, s.brand?.name)}</span><b>${w.events.brand}</b>${button("b2 sm", "brand", w.edit)}</div>` : ""}${dockLanguage()}</div>`

// ---- the brand ---------------------------------------------------------------------------------------------------

const COLOURS = ["#f07a4a", "#7fa8ff", "#94c9a8", "#e9d58c", "#d58ae0", "#eef0f2"]
const logoField = (brand) => html`<div class="logo"><span class="pic big">${picture(ui.previews.logo || brand?.logo, brand?.name)}</span><div><p class="dim">${w.brand.logo_hint}</p>
  <label class="b2 sm file">${brand?.logo || ui.previews.logo ? w.brand.change_logo : w.brand.add_logo}<input type="file" name="logo" accept="image/png,image/webp,image/jpeg"></label></div></div>`
// "f07a4a" and "#F07A4A" are the same colour; anything else is none yet.
const hex = (text) => (/^#?[0-9a-f]{6}$/i.test(String(text).trim()) ? `#${String(text).trim().replace("#", "").toLowerCase()}` : "")
// Seat numbers and bars in this colour would not be seen on the dark screens: as StreamKit::Look#readable?.
const light = (colour) => {
  const [r, g, b] = [1, 3, 5].map((at) => parseInt(colour.slice(at, at + 2), 16) / 255).map((part) => (part <= 0.03928 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4))
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}
const dark = (colour) => (light(colour) + 0.05) / (light("#111315") + 0.05) < 3

const colourField = (brand) => {
  const now = hex(draft("brand.colour", brand?.colour))
  return html`<div class="lbd"><span class="lb">${w.brand.colour}</span><div class="colours">${COLOURS.map((c) => html`<button type="button" class="${c === now ? "on" : ""}" style="background:${c}" data-do="colour" data-colour="${c}" data-key="c${c}" aria-pressed="${c === now}" aria-label="${c}"></button>`)}${input("brand.colour", brand?.colour, { maxlength: 7, spellcheck: "false", "aria-label": w.brand.colour })}</div>${now && dark(now) ? html`<p class="say left warn">${w.brand.dark}</p>` : ""}</div>`
}
const sample = (brand) => html`<div class="sample" style="--c:${hex(draft("brand.colour", brand?.colour)) || "#eef0f2"}">
  <span class="pic">${picture(ui.previews.logo || brand?.logo, brand?.name)}</span><div><small>${draft("brand.name", brand?.name)}</small><b>${brand?.starting || k.live.starting_text}</b><i></i></div></div>`

const firstBrand = (s) => html`<div class="bd" data-scroll="first"><div><h1 class="left">${w.brand.first}</h1><p class="say left">${w.brand.first_lead}</p></div>${logoField(s.brand)}
  ${labelled(w.brand.name, input("brand.name", s.brand?.name, { maxlength: 80 }))}${colourField(s.brand)}${sample(s.brand)}
  <div class="end ${s.first ? "" : "pair"}">${s.first ? "" : button("b2", "notBrand", w.cancel)}${button("b1", "saveBrand", ui.busy === "brand" ? w.saving : s.first ? w.brand.save_first : w.save, { all: "true" })}</div></div>`

// The dock's own language, and the one people see: they are not the same thing.
const LANGUAGES = [["en", "English"], ["pt", "Português"], ["es", "Español"]]
const dockLanguage = () => html`<div class="lbd"><span class="lb">${w.language.dock}</span><div class="seg langs">${LANGUAGES.map(([code, name]) => option(document.documentElement.lang === code, "language", name, { code }))}</div></div>`
const streamLanguage = (s) => html`<div class="lbd"><span class="lb">${w.language.stream}</span><div class="seg langs">${LANGUAGES.map(([code, name]) => option(draft("brand.language", s.live.lang) === code, "streamLanguage", name, { code }))}</div></div>`

const SWITCHES = [["show_commanders", "commanders"], ["show_flags", "flags"], ["show_photos", "photos"], ["show_standing", "standing"]]
const settings = (s) => {
  if (!s.can_brand) return html`<div class="bd">${dockLanguage()}<p class="say left">${w.brand.only_organizers}</p></div>`
  const brand = s.live.brand
  return html`<div class="bd" data-scroll="settings">${logoField(brand)}${labelled(w.brand.name, input("brand.name", brand.name, { maxlength: 80 }))}${colourField(brand)}
    ${labelled(w.brand.link, input("brand.link", brand.link, { maxlength: 60, placeholder: w.brand.link_hint }))}
    <div class="lbd"><span class="lb">${fill(w.brand.sponsors, { count: brand.sponsors.length, max: k.sponsorsMax })}</span><div class="spons">${brand.sponsors.map((one) => html`<span>${one.logo ? html`<img src="${one.logo}" alt="${one.name}">` : html`<b>${one.name}</b>`}${s.mine ? html`<button type="button" class="${ui.removing === one.id ? "ask" : ""}" data-do="removeSponsor" data-id="${one.id}" data-key="rs${one.id}" aria-label="${w.brand.remove}: ${one.name}">${ui.removing === one.id ? `${w.brand.remove}?` : "×"}</button>` : ""}</span>`)}
      ${s.mine && brand.sponsors.length < k.sponsorsMax ? button("add", "sponsor", w.brand.add) : ""}</div>
      ${ui.sponsor ? html`<form class="box pad stack" data-do="addSponsor">${input("sponsor.name", "", { maxlength: 40, required: "", placeholder: w.brand.sponsor_name })}<div class="pair"><label class="b2 sm file">${ui.previews.sponsor ? w.brand.logo_ready : w.brand.sponsor_logo}<input type="file" name="sponsor.logo" accept="image/png,image/webp,image/jpeg"></label><button class="b1 sm" type="submit">${ui.busy === "sponsor" ? w.saving : w.brand.add}</button></div></form>` : ""}</div>
    <div class="lbd"><span class="lb">${w.brand.appears}</span><div class="box two">${SWITCHES.map(([name, word]) => toggle(w.brand[word], draft(`brand.${name}`, s.look[name]), "flip", { name }))}</div></div>
    ${streamLanguage(s)}${dockLanguage()}
    ${s.mine ? html`<p class="say left">${w.brand.more} <a href="/organizer/stream-kit" target="_blank" rel="noopener">${k.site}/organizer/stream-kit</a></p>` : ""}
    ${s.practice || !s.mine ? "" : html`<div class="seg">${["event", "all"].map((scope) => option(ui.scope === scope, "scope", w.brand.scopes[scope], { scope }))}</div>`}
    <div class="end">${button("b1", "saveBrand", ui.busy === "brand" ? w.saving : (ui.scope === "all" && s.mine) || s.practice ? w.brand.save_all : w.brand.save_event, {}, { key: "saveBrand" })}</div></div>`
}

const toggle = (label, on, name, data = {}, hint = "") => html`<button type="button" class="tg" role="switch" aria-checked="${on === true || on === "true" ? "true" : "false"}" data-do="${name}" ${data.name ? raw(`data-name="${data.name}"`) : ""} data-on="${on === true || on === "true" ? "true" : "false"}" data-key="tg${label}"><span><b>${label}</b>${hint ? html`<small>${hint}</small>` : ""}</span><i></i></button>`

// ---- the open event ----------------------------------------------------------------------------------------------

const TABS = ["table", "players", "casters", "settings"]
const head = (s) => {
  const round = s.round
  const line = round ? (round.kind === "swiss" ? fill(k.live.round_of, { number: round.number, total: Math.max(s.live.event.swiss_rounds, round.number) }) : roundName(round, k.live)) : w.no_round
  return html`<header class="hd"><span class="pic sm">${picture(s.live.brand.logo, s.live.brand.name)}</span><div><b>${s.event_name || w.events.practice}</b><p>${line} <span class="wh num" data-clock></span></p></div>${button("lnk", "events", w.change_event)}</header>
    ${ui.panel === "report" ? "" : html`<nav class="tabs">${TABS.map((name) => option(!ui.panel && ui.tab === name, "tab", w.tabs[name], { name }))}</nav>`}`
}

const SCREENS = ["starting", "table", "casters", "player", "road", "standings", "cut", "champion", "break", "end"]
const NEEDS = { player: "player", road: "road", standings: "standings", cut: "cut", champion: "champion" }
const screens = (s) => html`<section class="scs ${ui.lostSince ? "faded" : ""}"><p class="lb">${s.state.screen === "cameras" ? w.hidden_now : w.on_stream}</p><div class="sc five">${SCREENS.map((screen) =>
  option(s.state.screen === screen, "show", w.screens[screen], { screen }, { off: Boolean(ui.lostSince) || (NEEDS[screen] && !s.ready[NEEDS[screen]]) }))}</div></section>`

const body = (s) => {
  if (ui.panel === "report") return report()
  if (ui.lostSince) return html`<div class="bd">${lostBox()}</div>`
  if (ui.editing) return edit(s)
  if (ui.panel === "countdown") return countdown(s)
  return { table, players, casters, settings }[ui.tab](s)
}

// The table chosen in the grid: what was tapped, else the one on stream (while its round is the latest), else the first.
export const chosenTable = (s, state) => {
  const tables = s.round?.tables || []
  const live = s.state.table && s.state.table.round_id === s.round?.id ? s.state.table.number : null
  return [state.table, live, tables[0]?.number].find((number) => tables.some((table) => table.number === number)) ?? null
}

const ALERTS = { new_round: "", round_gone: "", seats_changed: "updateSeats" }
const alerts = (s) => s.alerts.map((name) => html`<div class="note"><p>${fill(w.alerts[name], { round: s.round ? roundName(s.round, k.live) : "", table: s.state.table?.number })}</p>${ALERTS[name] ? button("b1 sm", ALERTS[name], w.alerts.update) : ""}</div>`)

const table = (s) => {
  const tables = s.round?.tables || []
  if (!tables.length) return html`<div class="bd">${obsNote(s)}<p class="say left">${s.live.event.over ? w.table.over : w.table.none}</p></div>`
  const number = chosenTable(s, ui)
  const one = tables.find((candidate) => candidate.number === number)
  const live = s.state.table && s.state.table.round_id === s.round.id ? s.state.table.number : null
  const onStream = live === number
  const people = new Map(s.players.map((row) => [row.id, row]))
  return html`<div class="bd" data-scroll="table">${obsNote(s)}${alerts(s)}
    <div class="row"><p class="lb">${w.table.feature}</p>${s.state.table ? html`<span class="air"><i></i>${fill(w.table.on_air, { number: s.state.table.number })}</span>` : ""}</div>
    <div class="tb" data-scroll="grid">${tables.map((t) => html`<button type="button" class="${t.number === number ? "on" : ""} ${t.status === "completed" ? "fin" : ""}" data-do="choose" data-number="${t.number}" data-key="t${t.number}" aria-pressed="${t.number === number}" aria-label="${fill(k.live.table, { number: t.number })}">${t.number}${t.number === live ? html`<em></em>` : ""}</button>`)}</div>
    <div class="box">${one.seats.map((id, i) => seat(s, people.get(id) || { id, name: "?" }, i + 1, onStream, one))}</div>
    ${onStream ? html`${toggle(w.table.life, s.state.life_on, "lifeOn")}${layouts(s)}` : ""}
    <div class="end">${onStream ? (s.state.screen === "table" ? html`<p class="b0">${fill(w.table.on_air, { number })}</p>` : button("b1", "show", fill(w.table.back, { number }), { screen: "table" })) : button("b1", "take", fill(w.table.put, { number }))}</div></div>`
}

const seat = (s, row, number, onStream, table) => {
  const life = onStream && s.state.life_on ? s.live.table?.seats.find((one) => one.id === row.id)?.life : undefined
  return html`<div class="rw"><span class="num no">${number}</span><button type="button" class="who" data-do="edit" data-id="${row.id}" data-key="e${row.id}">${person(row)}<small class="${row.commander ? "" : "warn"}">${row.commander || w.table.no_commander}</small></button>
    ${life !== undefined ? html`<span class="life">${button("", "life", "−", { id: row.id, by: -1 })}<input class="num" data-life="1" data-key="life${row.id}" data-id="${row.id}" value="${life}" inputmode="numeric" aria-label="${w.table.life}: ${row.name}">${button("", "life", "+", { id: row.id, by: 1 })}</span>`
      : table.winner === row.id ? html`<span class="gold">${k.live.winner}</span>` : button("txt", "edit", row.edited ? w.edited : w.edit, { id: row.id }, { key: `ed${row.id}` })}</div>`
}

const layouts = (s) => html`<div class="row"><b>${w.table.layout}</b><div class="sc lay">${["full", "side", "side_cam"].map((layout) => option(s.state.layout === layout, "layout", w.table.layouts[layout], { layout }))}</div></div>
  ${s.state.layout === "full" ? html`<div class="row"><span><b>${w.table.corners}</b><small>${w.table.corners_hint}</small></span>${button("b2 sm", "rotate", w.table.rotate)}</div>` : ""}`

const edit = (s) => {
  const row = s.players.find((one) => one.id === ui.editing)
  if (!row) return html`<div class="bd"></div>`
  return html`<div class="bd"><div><h1 class="left">${row.site.name}</h1><p class="say left">${w.edits.lead}</p></div><form class="stack" data-do="saveEdit">
    ${labelled(w.edits.name, input("edit.name", row.name, { maxlength: 60 }))}
    ${labelled(w.edits.country, html`<select class="fd" name="edit.country"><option value="">–</option>${Object.entries(k.countries).map(([code, name]) => html`<option value="${code}" ${draft("edit.country", row.country) === code ? raw("selected") : ""}>${name}</option>`)}</select>`)}
    ${labelled(w.edits.commander, input("edit.commander", row.commander, { maxlength: 80 }))}
    <div class="pair">${button("b2", "close", w.cancel)}<button class="b1" type="submit">${w.save}</button></div></form>
    ${row.edited ? button("txt c", "resetEdit", w.edits.reset) : ""}</div>`
}

// ---- players and casters -----------------------------------------------------------------------------------------

const plain = (text) => String(text || "").normalize("NFD").replace(/\p{M}/gu, "").toLowerCase()
const MOST = 40
const players = (s) => {
  const now = s.live.player?.id
  const seated = s.live.table?.seats.map((one) => one.id) || []
  const asked = plain(ui.search).trim()
  const found = asked ? s.players.filter((row) => plain(`${row.name} ${row.commander}`).includes(asked)) : s.players
  const top = asked ? [] : seated.map((id) => s.players.find((row) => row.id === id)).filter(Boolean)
  const rest = found.filter((row) => !top.includes(row))
  const line = (row) => html`<button type="button" class="rw pk ${row.id === now ? "on" : ""}" data-do="pick" data-id="${row.id}" data-key="p${row.id}" aria-pressed="${row.id === now}"><span class="who">${person(row)}<small>${row.private ? w.players.private : row.rank ? fill(w.players.line, { place: row.rank, points: row.points }) : row.commander || ""}</small></span><span class="${row.id === now ? "run" : ""}">${row.id === now ? w.players.selected : w.players.select}</span></button>`
  const name = s.live.player?.name?.split(" ")[0]
  const hidden = Boolean(s.live.player?.private)
  if (!s.players.length) return html`<div class="bd"><p class="say left">${w.players.none}</p></div>`
  return html`<div class="bd fixed"><input class="fd" type="search" name="search" value="${ui.search}" placeholder="${count(w.players.search, s.players.length)}" aria-label="${count(w.players.search, s.players.length)}" autocomplete="off">
    <div class="grow" data-scroll="players">${top.length ? html`<p class="lb">${w.players.feature}</p><div class="box">${top.map(line)}</div><p class="lb">${w.players.all}</p>` : ""}
      ${rest.length ? html`<div class="box">${rest.slice(0, MOST).map(line)}</div>` : asked ? html`<p class="say left">${w.players.nobody}</p>` : ""}${rest.length > MOST ? html`<p class="dim c">${fill(w.players.more, { count: rest.length - MOST })}</p>` : ""}</div>
    <div class="stack">${button("b1", "showPlayer", name ? fill(w.players.profile, { name }) : w.players.profile_any, { screen: "player" }, { off: !name })}${button("b2", "showPlayer", name ? fill(w.players.road, { name }) : w.players.road_any, { screen: "road" }, { off: !name || hidden })}${hidden ? html`<p class="dim c">${w.players.private_hint}</p>` : ""}</div></div>`
}

const casters = (s) => html`<div class="bd" data-scroll="casters">${s.state.casters.map((caster, i) => html`<div class="box pad stack"><div class="row"><b>${fill(w.casters.one, { number: i + 1 })}</b>${s.state.casters.length > 1 ? button("txt", "removeCaster", w.casters.remove, { index: i }) : ""}</div>
    <div class="pair">${input(`caster.${i}.name`, caster.name, { maxlength: 40, placeholder: w.casters.name, "aria-label": w.casters.name })}${input(`caster.${i}.handle`, caster.handle, { maxlength: 40, placeholder: w.casters.handle, "aria-label": w.casters.handle })}</div>
    <div class="seg">${["camera", "remote"].map((source) => option(caster.source === source, "source", w.casters.sources[source], { index: i, source }))}</div>
    ${caster.source === "remote" ? html`${button("b2 sm", "copy", w.casters.copy, { text: s.caster_links[i] }, { key: `copy${i}` })}${ui.byHand === s.caster_links[i] ? html`<input class="fd" name="link" readonly value="${s.caster_links[i]}" aria-label="${w.casters.link}">` : ""}<p class="dim">${w.casters.copy_hint}</p>` : ""}</div>`)}
  ${s.state.casters.length < 3 ? button("b2", "addCaster", w.casters.add) : ""}
  <div class="stack">${button("b1", "names", w.casters.show_names, {}, { off: !s.state.casters.some((caster) => caster.name) || s.state.screen !== "table" })}<p class="dim c">${w.casters.names_hint}</p></div></div>`

// ---- countdown, report, no net -----------------------------------------------------------------------------------

const countdown = (s) => {
  const which = s.state.screen === "break" ? "break" : "starting"
  const clock = s.state[which]
  const running = Boolean(clock.ends_at)
  return html`<div class="bd"><div class="box pad c"><p class="lb">${w.countdown[which]}</p><b class="num cd" data-countdown="${which}"></b>
      <div class="three">${button("b2 sm", "countdown", w.countdown.less, { which, add: -1 }, { off: !running && !clock.left })}${button("b2 sm", "countdown", w.countdown.more, { which, add: 1 })}${running ? button("b2 sm", "countdown", w.countdown.stop, { which, stop: true }) : button("b2 sm", "countdown", w.countdown.start, { which, start: true }, { off: !clock.left })}</div></div>
    <div><p class="lb">${w.countdown.set}</p><div class="sc five">${[5, 10, 15, 20, 60].map((minutes) => button("", "countdown", fill(w.countdown.minutes, { count: minutes }), { which, minutes }))}</div></div>
    <p class="dim">${fill(w.countdown.zero, { text: k.now[s.live.lang] })}</p></div>`
}

const KINDS = ["players", "graphics", "clock", "casters", "sign_in", "other"]
const report = () => html`<div class="bd"><div><h1 class="left">${w.report.title}</h1><p class="say left">${w.report.lead}</p></div>
  <div><p class="lb">${w.report.what}</p><div class="sc two">${KINDS.map((kind) => option(ui.report === kind, "kind", w.report.kinds[kind], { kind }))}</div></div>
  ${labelled(w.report.more, html`<textarea class="fd" name="report.body" maxlength="1000" rows="5">${draft("report.body")}</textarea>`)}
  <p class="box pad say left"><b>${w.report.with}</b> ${w.report.with_what}</p><div class="end pair">${button("b2", "close", w.cancel)}${button("b1", "sendReport", w.report.send)}</div></div>`

const lostBox = () => html`<div class="note tall"><b>${w.lost.title}</b><p>${w.lost.lead}</p><p>${w.lost.hide} <b>Cameras only</b>.</p></div>`

// OBS never opened the kit, closed, or does not let the page change scenes.
const obsNote = (s) => {
  const obs = s.kit.obs
  if (!obs.on) return html`<div class="note tall"><b>${obs.ever ? w.obs.closed : w.obs.never}</b><p>${obs.ever ? w.obs.closed_lead : s.mine ? w.obs.never_lead : w.obs.never_staff} ${obs.ever || !s.mine ? "" : html`<a href="/organizer/stream-kit" target="_blank" rel="noopener">${k.site}/organizer/stream-kit</a>`}</p></div>`
  return obs.level !== undefined && obs.level !== null && obs.level < 4 ? html`<div class="note tall"><b>${w.obs.permission}</b><p>${w.obs.permission_lead}</p></div>` : ""
}

const foot = (s) => ui.lostSince
  ? html`<footer class="st"><i class="wa"></i><span data-since="${ui.lostSince}"></span></footer>`
  : html`<footer class="st"><i class="${s.kit.obs.on ? "" : "wa"}"></i><span>${s.kit.obs.on ? w.status.on : w.status.no_obs}</span><div>${button("b2 xs", "report", w.report.button)}${button("b2 xs", "undo", w.undo, {}, { off: !s.can_undo })}${button("b2 xs", "hide", s.state.screen === "cameras" ? w.show_graphics : w.hide_graphics)}</div></footer>`

const toast = () => (ui.toast ? html`<p class="toast ${ui.toast.kind}" role="status">${ui.toast.text}</p>` : "")

// "Lisbon Open is on stream now": the other event only opens after a yes.
const sure = () => (ui.sure ? html`<div class="ov"><div class="sheet" role="dialog" aria-label="${w.events.sure}"><h1 class="left">${w.events.sure}</h1><p class="say left">${fill(w.events.sure_lead, ui.sure)}</p><div class="pair">${button("b2", "notSure", w.cancel)}${button("b1", "open", w.events.sure_go, { id: ui.sure.id, sure: true })}</div></div></div>` : "")

const over = (s) => ui.sure ? html`${sure()}${toast()}` : html`${ui.panel === "events" ? html`<div class="ov"><div class="sheet" role="dialog" aria-label="${w.events.title}"><div class="row"><h1 class="left">${w.events.title}</h1>${button("x", "close", "×", {}, { label: w.close })}</div><div class="grow" data-scroll="sheet">${events({ ...s, own: s.own }, s.event_id)}</div>${button("txt c", "signOut", w.sign_out)}</div></div>` : ""}${toast()}`
