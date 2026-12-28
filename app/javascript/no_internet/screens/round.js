// The round, as the organizer's round page: its menu, clock and next step, then a card per table. Tap the winner (or
// Draw) and confirm.
import { button, h, icon } from "no_internet/dom"
import { roundName } from "no_internet/words"

export function bar(app) {
  const { words, desk, screen } = app
  const shown = shownRound(app)
  const tool = (name, label) => h("button", { type: "button", class: "ob-tool", key: `tool_${name}`,
    "aria-current": screen === name ? "page" : null, onclick: () => app.go(name) }, label)

  return h("div", { class: "ob-bar ni-round-bar" },
    h("div", { class: "ob-top" }, menu(app, shown), clock(app, desk.latest)),
    h("div", { class: "ob-tools" },
      tool("standings", words("bar.standings")), tool("players", words("bar.players")), tool("print", words("bar.print"))),
    h("div", { class: "ob-acts" }, screen === "round" ? shown === desk.latest && [step(app), undoing(app)] : step(app)))
}

// From Players, Standings and Print to the round being played.
export function toRound(app) {
  return button("secondary", [icon("caret-left"), app.words("round.back_to", { round: roundName(app.desk.latest, app.words) })],
    () => app.go("round", { round: null }), { size: "sm", key: "to_round" })
}

export function shownRound({ desk, view }) {
  return desk.state.rounds.find((round) => round.number === view.round) ?? desk.latest
}

function menu(app, shown) {
  const { words, desk } = app
  const pick = (round) => app.go("round", { round: round === desk.latest ? null : round.number })
  const details = h("details", { class: "round-menu" },
    h("summary", { class: "round-menu-btn", key: "rounds", "aria-label": `${words("bar.rounds")}: ${roundName(shown, words)}` },
      h("span", { class: "truncate" }, roundName(shown, words)), icon("caret-right", "round-menu-caret")),
    h("div", { class: "round-menu-panel" }, desk.state.rounds.map((round) =>
      h("button", { type: "button", class: "round-menu-item", onclick: () => pick(round),
        "aria-current": round !== shown ? null : app.screen === "round" ? "page" : "true" }, roundName(round, words)))))
  details.addEventListener("keydown", (event) => { if (event.key === "Escape") details.open = false })
  // Away from it by the keyboard, or pressed outside. Not whenever it loses the focus: in Safari a pressed button does not
  // take it (what is around does, or nothing), so the list would close before the press counts.
  details.addEventListener("focusout", ({ relatedTarget: to }) => { if (to && !details.contains(to) && !to.contains(details)) details.open = false })
  const outside = ({ target }) => { if (!details.contains(target)) details.open = false }
  details.addEventListener("toggle", () => document[details.open ? "addEventListener" : "removeEventListener"]("pointerdown", outside))
  return details
}

// The latest round's, whatever is on the screen. Pressed, it fills the screen for the room; pressed again, Escape or
// the browser's Back make it small.
function clock(app, round) {
  const from = app.desk.startedAt(round, app.facts.clock ?? 0)
  if (!from || round.closed_at) return null

  const big = app.view.clock
  return h("button", { type: "button", class: `ob-clock tabular ${big ? "fixed inset-0 z-50" : ""}`, key: "clock", onclick: () => app.bigClock(!big),
    "data-clock": from, "data-seconds": (round.minutes ?? 0) * 60, "data-over": app.words("round.overtime") },
  h("span", { class: "sr-only" }, app.words("round.clock"), " "), h("span", { "data-time": true }),
  big && h("span", { class: "ni-clock-close" }, icon("x"), app.words("round.clock_close")))
}

// Every second (main.js): the time left, then Overtime counting up, as the site's clocks (controllers/clock_face.js);
// the time gone when the round has no limit.
export function tick() {
  for (const element of document.querySelectorAll("[data-clock]")) {
    const gone = Math.max(0, Math.floor((Date.now() - Number(element.dataset.clock)) / 1000))
    const seconds = Number(element.dataset.seconds)
    const over = seconds > 0 && gone > seconds
    const shown = seconds ? Math.min(Math.abs(seconds - gone), over ? 5999 : Infinity) : gone
    const time = [Math.floor(shown / 60), shown % 60].map((part) => String(part).padStart(2, "0")).join(":")
    const place = element.querySelector("[data-time]")
    if (over) place.replaceChildren(h("span", { class: "clk clk-over" }, h("span", { class: "clk-word" }, element.dataset.over), ` ${time}`))
    else place.textContent = time
  }
}

// The one next thing of the tournament, on every screen: pressed, the round is what is seen. key: there are two of them
// on a long page (low).
function step(app, key = "step") {
  const { words, desk, busy } = app
  const { can, step: now } = desk.state
  const { number } = desk.latest
  const shown = desk.latest
  // The arrow and the scissors stand after the word, as on the site's round page.
  const next = (kind, name, glyph, act) => {
    const label = [icon(glyph), words(busy === name ? `busy.${name}` : `step.${name}`)]
    const press = ({ detail }) => {
      if (detail > 1) return // the second half of a double click: by now this is another button
      if (app.screen !== "round" || app.view.round) app.go("round", { round: null })
      act()
    }
    return button(kind, ["close", "cut"].includes(name) ? label.reverse() : label, press, { size: "sm", key, disabled: busy !== null })
  }
  return {
    publish: () => next("primary", "publish", "megaphone", () => app.act({ do: "publish", round: number }, words("said.publish", { round: roundName(shown, words) }))),
    clock: () => next("primary", "clock", "play", () => app.act({ do: "clock", round: number }, words("said.clock"))),
    results: () => next("secondary", "close", "arrow-right", () => { app.view.refused = app.refusal({ error: "tables_open", ...can.close }); app.draw() }),
    close: () => next("primary", "close", "arrow-right", () => close(app, { do: "close", round: number })),
    cut: () => next("primary", "cut", "scissors", () => close(app, { do: "cut" })),
  }[now]?.()
}

function undoing(app) {
  const { words, desk, busy } = app
  return desk.state.can.undo_round.ok && button("danger", [icon("arrow-counter-clockwise"), words("step.undo_round")], () => undo(app, desk.latest), { size: "sm", key: "undo", disabled: busy !== null })
}

// At the foot of a long page, once the bar above is out of sight (App#deep): where the round stands, or what came of
// the last press, and the next step.
function low(app) {
  const { view, desk } = app
  return h("div", { class: "ni-low" },
    h("div", { class: "ni-low-in" },
      h("p", { class: view.refused ? "ni-refused" : "" }, view.refused ?? view.said ?? status(app, desk.latest)), step(app, "step_low")))
}

async function close(app, what) {
  if (!await app.act(what)) return

  // The next round is already there, and the page's first line says what to do with it.
  app.go("round", { round: null, query: "" })
  app.say(status(app, app.desk.latest))
}

async function undo(app, round) {
  if (await app.ask("undo_round", { round: roundName(round, app.words) }, "danger")) {
    await app.act({ do: "undo_round", round: round.number }, app.words("said.undo_round", { round: roundName(round, app.words) }))
  }
}

export function round(app) {
  const { words, desk, view } = app
  const shown = shownRound(app)
  const old = shown !== desk.latest

  return [
    bar(app),
    h("div", { class: "ni-line" },
      h("h1", { key: "status" }, old ? words("round.old", { round: roundName(shown, words) }) : status(app, shown)),
      old && button("secondary", words("round.to_latest", { round: roundName(desk.latest, words) }), () => app.go("round", { round: null }), { size: "sm" }),
      desk.actions.length === 0 && button("ghost", words("round.leave"), () => app.leave(), { size: "sm", key: "leave" })),
    h("div", { class: "ni-find" }, search(app, words("round.search")),
      answer(app, desk.state.step === "clock" && !old && button("secondary", words("bar.print"), () => app.go("print"), { size: "sm" }))),
    h("div", { class: "grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 2xl:grid-cols-4 gap-3 content-start" }, cards(app, shown)),
    !old && low(app),
  ]
}

// What came of the last press, beside the search: its place is always there, so the tables under it never move.
export function answer({ view }, also = null) {
  if (view.refused) return h("p", { class: "ni-answer ni-refused", role: "alert" }, view.refused)
  return h("p", { class: "ni-answer" }, view.said, view.said && also)
}

function status({ words, desk, watch }, { tables }) {
  const name = roundName(desk.latest, words)
  const done = tables.filter((table) => !table.open).length
  const step = desk.state.step ?? "results"
  return words(`status.${step === "close_online" && watch.back ? "close_online_now" : step}`, { round: name, done, tables: tables.length, count: tables.length })
}

// A name, or a table's number.
export function search(app, label) {
  const input = h("input", { type: "search", class: "ni-search", placeholder: label, "aria-label": label, autocomplete: "off", key: "query",
    value: app.view.query ?? "", oninput: () => { app.view.query = input.value; app.draw() } })
  return h("div", { class: "ni-search-box" }, icon("magnifying-glass"), input)
}

export function plain(text) {
  return text.normalize("NFKD").replace(/\p{M}/gu, "").toLowerCase().trim()
}

function cards(app, shown) {
  const { words, desk, view } = app
  const query = plain(view.query ?? "")
  const found = (table) => !query || String(table.number) === query || table.seats.some((seat) => plain(seat.name).includes(query))
  const tables = shown.tables.filter(found).map((table) => card(app, shown, table))
  const byes = shown.byes.filter((id) => !query || plain(desk.state.players[id].name).includes(query))
  if (query && !tables.length && !byes.length) return h("p", { class: "ni-none" }, words("round.nobody"))

  return [tables, byes.length > 0 && h("section", { class: "px-card ni-card" },
    h("div", { class: "px-head" }, h("h2", {}, words("round.byes"))),
    h("ul", {}, byes.map((id) => h("li", { class: "px-row" }, who(desk.state.players[id].name)))))]
}

function card(app, shown, table) {
  const { words, view, busy } = app
  const editing = view.pick?.round === shown.number && view.pick.table === table.number ? view.pick : null
  const choosing = Boolean(shown.started_at) && (table.open || editing?.again)
  const pick = (winner) => { app.view.pick = { ...editing, round: shown.number, table: table.number, winner }; app.view.refused = null; app.draw() }
  const cancel = () => { app.view.pick = null; app.draw() }
  const id = `${shown.number}_${table.number}`

  const row = (seat) => {
    const won = !editing?.again && table.result?.winner === seat.player
    const on = editing?.winner === seat.player
    const press = () => (on ? cancel() : pick(seat.player))
    const inside = [who(seat.name, { seat: `${words("round.seat")} `, number: seat.seat }),
      seat.result === "Penalty" && h("span", { class: "pen-word" }, words("round.penalty")),
      (choosing || won) && h("span", { class: `ox-pick ${won ? "on" : ""}`, "aria-hidden": "true" }, icon("trophy")),
      won && h("span", { class: "sr-only" }, words("round.winner"))]
    return h("li", { class: `px-row ${won ? "px-win" : ""} ${choosing ? "ni-pick" : ""}`, "data-name": seat.name, "data-selected": on ? "true" : null },
      choosing ? h("button", { type: "button", class: "ni-press", "aria-pressed": String(on), key: `seat_${id}_${seat.seat}`, onclick: press }, inside) : inside)
  }

  return h("section", { class: "px-card ni-card", "data-table": table.number, "aria-label": words("round.table", { number: table.number }) },
    h("div", { class: "px-head" },
      h("div", { class: "ni-card-title" }, h("h2", {}, words("round.table", { number: table.number })), state(app, shown, table)),
      shown.started_at && !table.open && !editing?.again && h("button", { type: "button", class: "btn btn-ghost inline-flex size-8 shrink-0 items-center justify-center rounded-md",
        title: words("round.change"), key: `change_${id}`, onclick: () => { app.view.pick = { round: shown.number, table: table.number, again: true }; app.draw() } },
      icon("pencil"), h("span", { class: "sr-only" }, `${words("round.change")}: ${words("round.table", { number: table.number })}`))),
    h("ol", { class: "pod-rows ox-rows grow flex flex-col" }, table.seats.map(row)),
    choosing && h("div", { class: "ox-foot" }, foot()))

  function foot() {
    const sent = busy !== null
    const send = () => confirm(app, shown, table, editing.winner)
    if (editing?.winner) {
      const winner = editing.winner === "draw" ? words("round.confirm_draw") : words("round.confirm", { name: table.seats.find((seat) => seat.player === editing.winner).name })
      return [button("primary", h("span", { class: "truncate" }, winner), send, { size: "sm", look: "min-w-0", key: `ok_${id}`, disabled: sent }),
        button("ghost", words("round.cancel"), cancel, { size: "sm", look: "ni-fit", key: `no_${id}` })]
    }
    return [shown.kind === "swiss" ? button("secondary", words("round.draw"), () => pick("draw"), { size: "sm", key: `draw_${id}` }) : h("span", { class: "ni-tap" }, words("round.tap")),
      editing?.again && button("ghost", words("round.cancel"), cancel, { size: "sm", look: "ni-fit", key: `no_${id}` })]
  }
}

async function confirm(app, shown, table, winner) {
  const { words } = app
  const what = { do: "result", round: shown.number, table: table.number, type: winner === "draw" ? "Draw" : "Win" }
  if (winner !== "draw") what.winner = winner
  const later = shown.closed_at && app.desk.latest.number > shown.number
  if (later && !await app.ask("late_result", { round: roundName(shown, words), next: roundName(app.desk.latest, words) })) return

  const name = table.seats.find((seat) => seat.player === winner)?.name
  await app.act(what, words(winner === "draw" ? "said.draw" : "said.win", { table: table.number, name }))
}

function state({ words }, shown, table) {
  const tone = !shown.started_at ? "text-muted" : table.open ? "text-ok" : "text-ink"
  const word = !table.open ? (table.result?.type === "Draw" ? "draw" : "finished") : !shown.started_at ? "waiting" : table.open === "disputed" ? "disputed" : "playing"
  return h("span", { class: "ni-states" },
    h("span", { class: `ni-state ${tone}` }, words(`round.state.${word}`)),
    table.extra_time > 0 && h("span", { class: "ni-state text-ink" }, words("round.extra", { minutes: table.extra_time })))
}

// shared/_who without the picture: the copy has only names. line: what stands under the name.
export function who(name, { seat, number, line } = {}) {
  return h("span", { class: "sx-who" },
    h("span", { class: "px-picwrap" },
      h("span", { class: "sx-pic sx-ini", "aria-hidden": "true", "data-who-initial": [...name][0]?.toUpperCase() ?? "" }),
      seat && h("span", { class: "px-badge" }, h("span", { class: "sr-only" }, seat), number)),
    h("span", { class: "sx-txt" }, h("span", { class: "sx-name", title: name }, name), line && h("span", { class: "sx-cmd" }, line)))
}
