import { html, raw } from "stream/html"
import { flag } from "stream/flags"
import { reading, leftOf, minutes, serverNow } from "stream/clock"

// The kit's screens, drawn from the server's state (StreamKit::LiveState). Each is a function of `s` (the state) and
// `k` (words of the stream's language, pictures, options) and answers the page as text; the clocks inside are filled by
// tick() four times a second. The layout is closed: an organizer changes only what StreamKit::Brand holds.

export const fill = (text, values = {}) => String(text ?? "").replace(/%\{(\w+)\}/g, (_, name) => values[name] ?? "")
const plural = (forms, count) => fill(count === 1 ? forms.one : forms.other, { count })

const initials = (name) => {
  const words = String(name || "?").split(/\s+/).filter(Boolean)
  return [words[0], words.length > 1 ? words[words.length - 1] : ""].map((word) => [...word][0] || "").join("").toUpperCase()
}

// "Tymna the Weaver / Kraum, Ludevic's Opus" is "Tymna / Kraum" in a plate: how players say a pair. A single commander
// keeps its whole name.
export const commander = (name) => {
  const pair = String(name || "").split(" / ")
  if (pair.length < 2) return name || ""
  return pair.map((one) => one.split(",")[0].split(/ (?:the|of) /)[0]).join(" / ")
}

export const roundName = (round, words) => {
  if (!round) return ""
  if (round.kind === "swiss") return fill(words.round, { number: round.number })
  return round.final ? words.final : fill(words.top, { count: round.size })
}

const place = (number, words) => {
  if (!number) return ""
  if (words.ordinal !== "en") return `${number}.º`
  const tail = number % 100 > 10 && number % 100 < 14 ? "th" : { 1: "st", 2: "nd", 3: "rd" }[number % 10] || "th"
  return `${number}${tail}`
}

const points = (count, words) => plural(words.points_short, count)
const record = (row) => (row.won === undefined ? "" : `${row.won}-${row.lost}-${row.drawn}`)
const percent = (rate) => (rate === null || rate === undefined ? "–" : `${rate}%`)

const pips = (colours, k) => (colours ? html`<span class="pips">${[...colours].map((c) => html`<img src="${k.mana[c]}" alt="">`)}</span>` : "")
const named = (row, extra = "") => html`<div class="nm ${extra}">${flag(row.country)}<span data-fit="20" data-name>${row.name}</span></div>`
// An opponent whose profile is private comes without a name (LiveState#others).
const known = (row, k) => (row.private && !row.name ? { ...row, name: k.words.private } : row)
const face = (row, size) =>
  row.photo
    ? html`<img class="face" style="width:${size}px;height:${size}px" src="${row.photo}" alt="">`
    : html`<span class="face" style="width:${size}px;height:${size}px;font-size:${Math.round(size * 0.34)}px">${initials(row.name)}</span>`
const logo = (s) => (s.brand.logo ? html`<img class="logo" src="${s.brand.logo}" alt="">` : "")
const mark = (k) => raw(k.mark)
const figure = (value, label, size = 54) =>
  value === "" || value === undefined || value === null ? "" : html`<div class="fig"><b class="num" style="font-size:${size}px">${value}</b><p>${label}</p></div>`

// The line under the event's name: "Table 2 · Swiss · Round 4 of 6". The table's round on the screens with the table,
// the latest one on the others.
const roundLine = (s, k, round = s.event.latest) => {
  if (!round) return s.event.city || ""
  if (round.kind === "cut") return `${k.words.top_cut} · ${roundName(round, k.words)}`
  return `${k.words.swiss} · ${fill(k.words.round_of, { number: round.number, total: Math.max(s.event.swiss_rounds, round.number) })}`
}

const top = (s, k, { line = roundLine(s, k), clock = "latest" } = {}) => html`
  <header class="top">
    ${s.brand.logo ? html`<div class="lg">${logo(s)}</div>` : ""}
    <div class="who"><h1 data-fit="22">${s.brand.name}</h1><p>${line}</p></div>
    ${clock ? html`<b class="num clk" data-clock="${clock}"></b>` : ""}
  </header>`

const ticker = (s, k) => {
  if (!s.ticker) return ""
  const said = s.ticker.draw ? k.words.table_draw : wins(s.ticker.winner, k)
  return html`<em>${fill(k.words.table, { number: s.ticker.table })}</em><span>${said}</span>`
}

const sponsors = (s) => s.brand.sponsors.map((one) =>
  one.logo ? html`<img class="spn" src="${one.logo}" alt="${one.name}">` : html`<b class="spn">${one.name}</b>`)

const foot = (s, k, said = ticker(s, k)) => html`
  <footer class="foot g">
    <span class="gs ${said ? "" : "alone"}">${mark(k)}<span>grindinstation.gg</span></span>
    <span class="t" data-fit="18">${said}</span>
    <span class="s">${s.brand.link ? html`<span>${s.brand.link}</span>` : ""}${sponsors(s)}</span>
  </footer>`

// ---- the table -------------------------------------------------------------------------------------------------

const lifeOf = (s, seat, k) => (s.table.life_on && !k.stale ? seat.life : null)
const standing = (row, k) => [place(row.rank, k.words), row.points === undefined ? "" : points(row.points, k.words)].filter(Boolean).join(", ")

const CORNERS = ["tl", "tr", "br", "bl"] // clockwise, as the seats go round a table

const plate = (s, seat, corner, k) => {
  const life = lifeOf(s, seat, k)
  return html`<div class="plate ${corner} ${s.table.done && !seat.winner && !s.table.draw ? "out" : ""}">
    <span class="seat">${seat.seat}</span>
    <div class="txt">${named(seat)}${seat.commander ? html`<div class="cmd" data-fit="15">${commander(seat.commander)}</div>` : ""}</div>
    ${seat.winner ? html`<b class="won">${k.words.winner}</b>` : life === null || life === undefined ? "" : html`<b class="num life">${life}</b>`}
  </div>`
}

// "Marta Reis wins", the name apart: a long one is shortened there (fitTexts), never the word.
const wins = (name, k) => {
  const [before, after] = k.words.wins.split("%{name}")
  return html`${before}<span data-name>${name}</span>${after}`
}

const result = (s, k) => {
  if (!s.table?.done) return ""
  const winner = s.table.seats.find((seat) => seat.winner)
  return s.table.draw ? k.words.draw : winner ? wins(winner.name, k) : k.words.finished
}

const casterNames = (s) => {
  const names = s.casters.filter((caster) => caster.name)
  return names.length ? html`<div class="lower" data-until="${s.names_until}">
    ${names.map((caster) => html`<div><b>${caster.name}</b>${caster.handle ? html`<span>${caster.handle}</span>` : ""}</div>`)}</div>` : ""
}

const tableFull = (s, k) => html`
  <div class="mid">${logo(s)}${result(s, k) ? html`<b class="said" data-fit="20">${result(s, k)}</b>` : html`<b class="num" data-clock="table"></b>`}</div>
  ${(s.table?.seats || []).map((seat) => plate(s, seat, CORNERS[(seat.seat - 1 + s.table.rotate) % 4], k))}
  <div class="gsmid">${mark(k)}</div>${casterNames(s)}`

const sideCard = (s, seat, y, h, tall, k) => {
  const life = lifeOf(s, seat, k)
  const right = seat.winner
    ? html`<b class="won">${k.words.winner}</b>`
    : life !== null && life !== undefined
      ? html`<b class="num" style="font-size:${tall ? 72 : 46}px">${life}</b>`
      : seat.rank ? html`<div class="rk"><b class="num">${place(seat.rank, k.words)}</b><p>${points(seat.points, k.words)}</p></div>` : ""
  return html`<div class="g card ${s.table.done && !seat.winner && !s.table.draw ? "out" : ""}" style="top:${y}px;height:${h}px">
    <span class="seat">${seat.seat}</span>
    <div class="txt">${named(seat)}${seat.commander ? html`<div class="cmd ${tall ? "two" : ""}" data-fit="16">${commander(seat.commander)}</div>` : ""}
      ${tall ? pips(seat.colors, k) : ""}</div>${right}</div>`
}

const tableSide = (withCamera) => (s, k) => {
  const seats = s.table?.seats || []
  const [from, step, height] = withCamera ? [404, 123, 119] : [136, 192, 180]
  const round = roundLine(s, k, s.event.round)
  const line = s.table ? `${fill(k.words.table, { number: s.table.number })} · ${round}` : round
  const said = result(s, k)
  return html`${top(s, k, { line, clock: "table" })}${seats.map((seat, i) => sideCard(s, seat, from + i * step, height, !withCamera, k))}
    ${foot(s, k, said ? html`<em>${fill(k.words.table, { number: s.table.number })}</em><span>${said}</span>` : ticker(s, k))}${casterNames(s)}`
}

// ---- the player ------------------------------------------------------------------------------------------------

const playerHead = (p, k) => html`
  <div class="phead">${face(p, 184)}
    <div class="txt"><div class="nm huge">${flag(p.country)}<span data-fit="44" data-name>${p.name}</span></div>
      ${p.commander ? html`<div class="pcmd">${pips(p.colors, k)}<span data-fit="20">${p.commander}</span></div>` : ""}</div>
    ${p.rank ? html`<div class="prank"><b class="num">${place(p.rank, k.words)}</b><p>${p.after_round
      ? fill(k.words.of_after, { players: p.players, round: p.after_round }) : fill(k.words.of, { players: p.players })}</p></div>` : ""}
  </div>`

const playing = (p, k) => html`<div class="sec"><p class="cap">${fill(k.words.playing_now, { table: p.now.number })}</p>
  <div class="ops">${p.now.others.map((o) => html`<div>${named(known(o, k), "mid2")}<span>${standing(o, k)}</span></div>`)}</div></div>`

// Between rounds: how the latest ones went, in place of who is at the table.
const lately = (s, k) => {
  const steps = (s.road || []).slice(-4)
  return steps.length ? html`<div class="sec"><p class="cap">${k.words.road}</p><div class="ops">${steps.map((step) => html`<div><b>${roundName(step, k.words)}</b>
    <span class="grow">${step.table ? fill(k.words.table_seat, { table: step.table, seat: step.seat }) : ""}</span><span class="res ${RESULTS[step.result] || ""}">${outcome(step, k)}</span></div>`)}</div></div>` : ""
}

const thisEvent = (p, k, wide, s) => html`<section class="g box" style="left:96px;${wide ? "right:96px" : "width:852px"}">
  <h3>${k.words.this_event}</h3>
  <div class="figs">${figure(p.points, plural(k.words.points_word, p.points))}${figure(record(p), k.words.record)}
    ${p.rate === undefined || p.rate === null ? "" : figure(percent(p.rate), k.words.win_rate)}
    ${p.points === undefined ? figure(p.players, k.words.players_word) : ""}</div>${p.now ? playing(p, k) : lately(s, k)}</section>`

const career = (c, k) => html`<section class="g box" style="right:96px;width:852px">
  <h3>${k.words.on_grindin}</h3>
  <div class="figs four">${figure(c.events, plural(k.words.events_word, c.events))}${figure(c.won, k.words.events_won)}${figure(c.cuts, k.words.top_cuts)}${figure(percent(c.rate), k.words.win_rate)}</div>
  ${c.games ? html`<div class="sec"><p class="cap">${plural(k.words.by_seat, c.games)}</p><div class="bars">${c.seats.map(([seat, rate]) => html`
    <div><span>${fill(k.words.seat, { number: seat })}</span><span class="bar"><i style="width:${rate || 0}%"></i></span><b class="num">${percent(rate)}</b></div>`)}</div></div>` : ""}</section>`

// A profile that is not public: who it is, and nothing about how the event goes.
const only = (s, k) => html`${top(s, k)}<div class="only">${face(s.player, 230)}<div class="nm huge">${flag(s.player.country)}<span data-fit="44" data-name>${s.player.name}</span></div>
  ${s.player.commander ? html`<div class="pcmd">${pips(s.player.colors, k)}<span data-fit="20">${s.player.commander}</span></div>` : ""}</div>${foot(s, k)}`

const player = (s, k) => {
  const p = s.player
  if (!p) return holding(s, k)
  if (p.private) return only(s, k)
  return html`${top(s, k)}${playerHead(p, k)}${thisEvent(p, k, !p.career, s)}${p.career ? career(p.career, k) : ""}${foot(s, k)}`
}

const RESULTS = { win: "win", draw: "draw", advance: "win", bye: "win", playing: "run" }
const outcome = (step, k) => (step.kind === "cut" && step.result === "advance" ? k.words.results.win : k.words.results[step.result] || "–")

// The rounds in one box; past five they are drawn on one line each, past nine only the latest nine.
const ROAD_ROWS = 9
const road = (s, k) => {
  const p = s.player
  if (!p) return holding(s, k)
  if (p.private) return only(s, k)
  const steps = (s.road || []).slice(-ROAD_ROWS)
  const others = Math.max(3, ...steps.map((step) => step.others.length))
  return html`${top(s, k)}
    <div class="rhead">${face(p, 112)}<div class="txt"><h2>${k.words.road}</h2>${named(p, "sub")}</div>
      <div class="figs flat">${figure(place(p.rank, k.words), k.words.standing)}${figure(p.points, plural(k.words.points_word, p.points))}${figure(record(p), k.words.record)}</div></div>
    ${steps.length ? html`<section class="g steps ${steps.length > 5 ? "tight" : ""}" style="--others:${others};grid-template-rows:repeat(${Math.max(steps.length, 4)},1fr)">${steps.map((step) => html`
      <div><div><b>${roundName(step, k.words)}</b>${step.table ? html`<p>${fill(k.words.table_seat, { table: step.table, seat: step.seat })}</p>` : ""}</div>
        ${step.others.length ? Array.from({ length: others }, (_, i) => step.others[i]).map((o) => o ? html`<div>${named(known(o, k))}${o.rank ? html`<p class="in">${fill(k.words.place_now, { place: place(o.rank, k.words) })}</p>` : ""}</div>` : html`<div></div>`)
          : html`<div class="wide">${k.words.bye_line}</div>`}
        <span class="res ${RESULTS[step.result] || ""}">${outcome(step, k)}</span></div>`)}</section>`
      : html`<section class="g empty">${k.words.not_started}</section>`}${foot(s, k)}`
}

// ---- the others ------------------------------------------------------------------------------------------------

const casters = (s, k, holes) => {
  const seats = s.table?.seats || []
  return html`${top(s, k, { line: roundLine(s, k, s.event.round), clock: "table" })}${holes.map(([x, y, w, h], i) => {
    const caster = s.casters[i] || {}
    return caster.name ? html`<div class="g tagc" style="left:${x + 20}px;top:${y + h - 20}px;max-width:${w - 40}px"><b>${caster.name}</b>${caster.handle ? html`<p>${caster.handle}</p>` : ""}</div>` : ""
  })}${seats.length ? html`<section class="g ftable" style="top:${holes.length === 1 ? 700 : 642}px;height:${holes.length === 1 ? 246 : 304}px">
      <h3>${fill(k.words.feature_table, { number: s.table.number })}</h3>
      <div style="grid-template-columns:repeat(${seats.length},1fr)">${seats.map((seat) => html`<div>${named(seat)}
        ${seat.commander ? html`<div class="cmd" data-fit="16">${commander(seat.commander)}</div>` : ""}
        <div class="st">${pips(seat.colors, k)}${standing(seat, k)}</div></div>`)}</div></section>` : ""}${foot(s, k)}`
}

const standings = (s, k) => {
  if (!s.standings) return holding(s, k, k.words.standings_later)
  const { rows, after_round: after, cut_size: cut } = s.standings
  const half = 8
  const lead = [after ? fill(k.words.after_round, { round: after }) : "", cut ? fill(k.words.cut_line, { count: cut }) : ""].filter(Boolean).join(". ")
  const column = (list, from) => html`<section class="g list" style="left:${from ? 972 : 96}px"><div class="hd"><span></span><span>${k.words.player}</span><span>${k.words.win_rate}</span><span>${k.words.points}</span></div>
    ${Array.from({ length: half }, (_, i) => list[i]).map((row, i) => row ? html`<div><b class="num">${from + i + 1}</b>
      <div class="nm">${flag(row.country)}<span data-fit="22" data-name>${row.name}</span>${row.on_table ? html`<em>${fill(k.words.table, { number: s.table?.number })}</em>` : ""}</div>
      <span class="num">${percent(row.rate)}</span><b class="num pts">${row.points ?? "–"}</b></div>` : html`<div></div>`)}</section>`
  return html`${top(s, k)}<div class="ttl"><h2>${s.event.over ? k.words.final_standings : k.words.standings}</h2><p>${lead}</p></div>
    ${column(rows.slice(0, half), 0)}${rows.length > half ? column(rows.slice(half, half * 2), half) : ""}${foot(s, k)}`
}

const cutTable = (table, k, big) => html`<section class="g pod ${big ? "last" : ""} ${table.seats.some((seat) => seat.seed) ? "" : "unseeded"}">
  <h3>${big ? k.words.final : fill(k.words.table, { number: table.number })}<span class="${table.status === "completed" ? "" : "run"}">${table.status === "completed" ? k.words.finished : table.status === "waiting" ? k.words.waiting : k.words.playing}</span></h3>
  ${table.seats.map((seat) => html`<div class="${table.status === "completed" && !seat.winner ? "out" : ""}"><span class="num">${seat.seed || ""}</span>${named(seat)}${seat.winner ? html`<b class="won">${big ? k.words.champion : k.words.results.win}</b>` : ""}</div>`)}</section>`

const cut = (s, k) => {
  if (!s.cut) return holding(s, k)
  const stages = s.cut.stages
  const at = stages.findLastIndex((stage) => stage.tables.length)
  const stage = stages[Math.max(at, 0)]
  const next = stages[at + 1]
  // With two rows of tables there is no room for the next step's box: the byes stand beside the title.
  const byes = stage.tables.length > 4 && stage.byes.length ? `${k.words.bye}: ${stage.byes.map((row) => row.name).join(", ")}` : ""
  const title = html`<div class="ttl"><h2>${stage.final ? k.words.final : fill(k.words.top, { count: stage.size })}</h2>${byes ? html`<p class="byes" data-fit="16">${byes}</p>` : ""}</div>`
  if (stage.final) return html`${top(s, k, { line: k.words.top_cut })}${title}<div class="pods one">${stage.tables.map((table) => cutTable(table, k, true))}</div>${foot(s, k)}`

  // Who is already in the next one: the byes and the winners so far; the tables still going fill the rest.
  const through = [...stage.byes.map((row) => ({ row, how: k.words.bye })),
    ...stage.tables.map((table) => {
      const winner = table.seats.find((seat) => seat.winner)
      return winner ? { row: winner, how: fill(k.words.won_table, { number: table.number }) }
        : { how: k.words.still_playing, table: fill(k.words.table, { number: table.number }) }
    })]
  const two = stage.tables.length > 4
  return html`${top(s, k, { line: k.words.top_cut })}${title}
    <div class="pods ${two ? "two" : ""}" style="--cols:${two ? 4 : stage.tables.length}">${stage.tables.map((table) => cutTable(table, k))}</div>
    ${two || !next ? "" : html`<section class="g next"><h3>${next.final ? k.words.final : fill(k.words.top, { count: next.size })}</h3>
      <div style="grid-template-columns:repeat(${through.length},1fr)">${through.map((one) => html`<div>${one.row ? named(one.row) : html`<div class="nm wait"><span>${one.table}</span></div>`}
        <p class="${one.row ? "" : "run"}">${one.how}</p></div>`)}</div></section>`}${foot(s, k)}`
}

const champion = (s, k) => {
  const p = s.champion
  if (!p) return holding(s, k)
  return html`${top(s, k, { line: s.event.city || k.words.final, clock: false })}
    <div class="champ"><p>${k.words.champion}</p><h2 data-lines="2" data-fit="60">${p.name}</h2>
      <div class="ccmd">${flag(p.country)}${p.commander ? html`<span data-fit="20">${p.commander}</span>` : ""}</div>
      <div class="figs flat">${figure(record(p), k.words.record)}${p.seed ? figure(place(p.seed, k.words), k.words.in_swiss) : ""}${figure(p.players, k.words.players_word)}</div></div>
    ${foot(s, k, html`<span>${fill(k.words.congratulations, { name: p.name })}</span>`)}`
}

const wide = (s, k, title, middle, facts, said) => html`
  ${s.brand.logo ? html`<div class="biglogo">${logo(s)}</div>` : ""}
  <div class="big"><p>${s.brand.name}</p><h2 data-lines="2" data-fit="70">${title}</h2>${middle}</div>
  <div class="facts">${facts.filter(Boolean).map((fact) => html`<span>${fact}</span>`)}</div>${foot(s, k, said)}`

const countdown = (which, label) => html`<div class="cd" data-countdown="${which}"><b class="num"></b><span>${label}</span></div>`

// What comes next: the Swiss round after the one being played (or the one drawn and not started yet), then each step
// of the cut. Nothing after the final, and once the event is over. {name, left: Swiss rounds still to play}
const coming = (s, words) => {
  const { latest, swiss_rounds: total, cut_size: size, over } = s.event
  const waiting = latest && !latest.started && !latest.finished
  if (over) return {}
  if (latest?.kind === "cut") {
    const stages = s.cut?.stages || []
    const next = waiting ? latest : stages[stages.findLastIndex((stage) => stage.tables.length) + 1]
    return { name: next && roundName({ ...next, kind: "cut" }, words) }
  }
  const number = latest ? latest.number + (waiting ? 0 : 1) : 1
  if (!total || number <= total) return { name: roundName({ kind: "swiss", number }, words), left: total ? total - number + 1 : 0 }
  return { name: size ? roundName({ kind: "cut", size, final: size <= 4 }, words) : "" }
}
const until = (name, words) => (name ? fill(words.until, { what: name.startsWith("Top") ? name : name.toLowerCase() }) : "")

const starting = (s, k) => wide(s, k, s.brand.starting, countdown("starting", until(coming(s, k.words).name, k.words)),
  [plural(k.words.players, s.event.players), s.event.swiss_rounds ? plural(k.words.swiss_rounds, s.event.swiss_rounds) : "", s.event.cut_size ? fill(k.words.top, { count: s.event.cut_size }) : "", s.event.city],
  html`<span>${k.words.pairings}</span>`)

const pause = (s, k) => {
  const done = s.event.rounds_done
  const { name: next, left } = coming(s, k.words)
  return wide(s, k, s.brand.break, countdown("break", until(next, k.words)),
    [done && s.event.latest?.kind !== "cut" ? fill(k.words.after_round, { round: done }) : plural(k.words.players, s.event.players), left && done ? plural(k.words.rounds_to_go, left) : "", s.event.cut_size ? fill(k.words.top, { count: s.event.cut_size }) : ""],
    next ? html`<em>${k.words.next}</em><span>${next}</span>` : "")
}

const end = (s, k) => {
  const winner = s.champion && html`${k.words.champion}: <b>${s.champion.name}</b><br>`
  const date = s.event.next_event && new Date(`${s.event.next_event}T12:00:00`).toLocaleDateString(k.lang, { day: "numeric", month: "long" })
  return html`${wide(s, k, s.brand.end, html`<p class="after">${winner || ""}${k.words.results_on}</p>`,
    [plural(k.words.players, s.event.players), date ? fill(k.words.next_event, { date }) : ""], html`<span>${k.words.see_you}</span>`)}
    <p class="legal">${k.words.legal}</p>`
}

// A screen whose data is not there yet, reached by changing the scene by hand in OBS: the event, never a hole.
const holding = (s, k, said = "") => wide(s, k, s.brand.name, said ? html`<p class="after">${said}</p>` : "", [plural(k.words.players, s.event.players), s.event.city], ticker(s, k))

const SCREENS = { starting, casters, player, road, standings, cut, champion, break: pause, end, cameras: () => html`` }
const TABLES = { full: tableFull, side: tableSide(false), side_cam: tableSide(true) }

export const screenOf = (s, k, scene) => (scene.screen === "table" ? TABLES[scene.layout] || tableFull : SCREENS[scene.screen] || holding)(s, k, scene.holes)

// The screens drawn over a camera that fills the picture have no ground of their own.
export const bare = (scene) => scene.screen === "cameras" || (scene.screen === "table" && scene.layout === "full")

// ---- after drawing ---------------------------------------------------------------------------------------------

// "Maximiliano Vasconcelos de Albuquerque": the first and last name, then only the initial of the first.
const shorter = (name) => {
  const words = name.split(/\s+/).filter(Boolean)
  if (words.length < 2) return []
  const [first, last] = [words[0], words[words.length - 1]]
  return [...(words.length > 2 ? [`${first} ${last}`] : []), `${[...first][0]}. ${last}`]
}

// Text too long for its place takes smaller letters. A person's name (data-name) is shortened rather than made small:
// each form may lose a fifth of its size before the next is tried; the last goes down to data-fit, then ends in "…".
export const fitTexts = (root) => {
  root.querySelectorAll("[data-fit]").forEach((element) => {
    const least = Number(element.dataset.fit)
    const lines = Number(element.dataset.lines || 0)
    element.style.fontSize = ""
    const whole = parseFloat(getComputedStyle(element).fontSize)
    let size = whole
    const tooBig = () => element.scrollWidth > element.clientWidth + 1 || (lines && element.scrollHeight > size * 1.12 * lines + 4)
    const shrink = (to) => {
      element.style.fontSize = ""
      size = whole
      while (size > to && tooBig()) element.style.fontSize = `${(size = Math.max(to, size - 2))}px`
      return !tooBig()
    }
    const name = element.hasAttribute("data-name") ? element : element.querySelector("[data-name]")
    if (!name) return shrink(least)
    const full = (name.dataset.name ||= name.textContent)
    const forms = [full, ...shorter(full)]
    if (forms.some((form) => { name.textContent = form; return shrink(whole * 0.8) })) return
    shrink(least)
  })
}

const write = (element, text) => { if (element.textContent !== text) element.textContent = text }

export const tick = (root, s, k) => {
  root.querySelectorAll("[data-clock]").forEach((element) => {
    const clock = element.dataset.clock === "table" ? s.clock : s.latest_clock
    const text = reading(clock)
    write(element, text)
    element.classList.toggle("over", clock?.kind === "down" && clock.ends_at <= serverNow())
    element.hidden = !text
    element.parentElement.classList.toggle("quiet", !text)
  })
  root.querySelectorAll("[data-countdown]").forEach((element) => {
    const left = leftOf(s.countdown[element.dataset.countdown])
    element.hidden = left === null
    if (left === null) return
    write(element.firstElementChild, left > 0 ? minutes(left) : k.words.starting_now)
    element.classList.toggle("now", left <= 0)
  })
  root.querySelectorAll("[data-until]").forEach((element) => element.classList.toggle("on", Number(element.dataset.until) > serverNow()))
}
