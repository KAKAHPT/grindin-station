// The latest round on paper: the tables with their seats, the names A to Z for the wall, or a slip per table where the
// players write the result (they cannot report on their phones). As the site's own sheets, without the QR code.
import { button, h } from "no_internet/dom"
import { bar, toRound } from "no_internet/screens/round"
import { hour, roundName } from "no_internet/words"

const SHEETS = { tables, names, slips }
const TABLES_A_PAGE = 12
const NAMES_A_PAGE = 72
const SLIPS_A_PAGE = 6

export function print(app) {
  const { words, view } = app
  const chosen = view.sheet ?? "tables"
  return [
    bar(app),
    h("div", { class: "ni-line" },
      h("div", { class: "ni-sheets", role: "group", "aria-label": words("print.title") }, Object.keys(SHEETS).map((sheet) =>
        h("button", { type: "button", class: "ob-tool", key: `sheet_${sheet}`, "aria-pressed": String(sheet === chosen), onclick: () => { view.sheet = sheet; app.draw() } }, words(`print.${sheet}`)))),
      button("primary", words("print.button"), () => app.print(), { size: "sm", key: "print" }), toRound(app)),
    h("p", { class: "ni-small" }, words("print.note")),
    h("div", { class: "ni-preview" }, paper(app)),
  ]
}

// What the printer gets (main.js puts it in #ni_paper), also with the browser's own Print.
export function paper(app) {
  return SHEETS[app.view.sheet ?? "tables"](app, app.desk.latest)
}

// On every page: once on the wall the sheets of two rounds hang side by side.
function heading({ words, facts, locale }, round, title) {
  return h("header", { class: "ni-sheet-head" }, h("h1", {}, facts.name), h("p", {}, `${roundName(round, words)} · ${title}`),
    h("p", { class: "ni-sheet-time" }, words("print.time", { time: hour(new Date(), locale) })))
}

const pages = (list, size) => Array.from({ length: Math.ceil(list.length / size) }, (_, page) => list.slice(page * size, (page + 1) * size))

const seats = (table) => h("ol", { class: "ni-seats" }, table.seats.map((seat) => h("li", {}, h("b", {}, seat.seat), h("span", {}, seat.name))))

function tables(app, round) {
  const { words, desk } = app
  const byes = round.byes.map((id) => desk.state.players[id].name)
  return h("div", { class: "ni-sheet" },
    pages(round.tables, TABLES_A_PAGE).map((group) => h("section", { class: "ni-page" }, heading(app, round, words("print.tables")),
      h("div", { class: "ni-page-tables" }, group.map((table) =>
        h("div", { class: "ni-paper-table" }, h("h2", {}, words("round.table", { number: table.number })), seats(table)))))),
    byes.length > 0 && h("p", {}, h("b", {}, `${words("round.byes")}: `), byes.join(", ")))
}

function names(app, round) {
  const { words, desk } = app
  return h("div", { class: "ni-sheet" }, pages(desk.state.print.names, NAMES_A_PAGE).map((group) =>
    h("section", { class: "ni-page" }, heading(app, round, words("print.names")),
      h("div", { class: "ni-names" }, group.map((row) => h("p", {}, h("span", {}, row.name),
        row.table ? h("b", {}, words("print.place", { table: row.table, seat: row.seat })) : h("b", {}, words("print.bye"))))))))
}

// A box to tick beside each name, and one for a draw where there are draws: an empty line would not say which it was.
function slips(app, round) {
  const { words, facts } = app
  const box = (label, look = "") => h("li", { class: look }, h("i", { class: "ni-box" }), label)
  return h("div", { class: "ni-sheet" }, pages(round.tables, SLIPS_A_PAGE).map((group) => h("section", { class: "ni-page ni-page-slips" }, group.map((table) =>
    h("div", { class: "ni-slip" }, h("h2", {}, words("round.table", { number: table.number })),
      h("p", { class: "ni-slip-round" }, `${facts.name} · ${roundName(round, words)}`),
      h("p", {}, words("print.tick")),
      h("ul", { class: "ni-seats ni-ticks" }, table.seats.map((seat) => box([h("b", {}, seat.seat), h("span", {}, seat.name)])),
        round.kind === "swiss" && box(h("span", {}, words("round.draw")), "ni-tick-draw")),
      h("p", { class: "ni-write" }, words("print.signature")))))))
}
