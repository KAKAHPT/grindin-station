// The standings after the closed rounds, in the site's order and with its tiebreakers.
import { h } from "no_internet/dom"
import { bar, plain, search, toRound } from "no_internet/screens/round"

export function standings(app) {
  const { words, desk, view } = app
  const query = plain(view.query ?? "")
  const rows = desk.state.standings.filter((row) => plain(row.name).includes(query))
  const column = (name, look = "") => h("th", { scope: "col", class: look }, words(`standings.${name}`))
  // An average or null; the site shows one decimal.
  const rate = (value) => (value == null ? "–" : `${(Number(value) * 100).toFixed(1)}%`)

  return [
    bar(app),
    h("div", { class: "ni-line" }, h("h1", {}, words("standings.title")), toRound(app)),
    h("div", { class: "ni-find" }, search(app, words("players.search"))),
    h("div", { class: "px-card ni-table-box" }, h("table", { class: "ni-table tabular" },
      h("thead", {}, h("tr", {}, column("place"), column("player", "ni-left"), column("points"), column("record"), column("owr"), column("beaten", "ni-wide"), column("unique", "ni-wide"))),
      h("tbody", {}, rows.map((row) => h("tr", { class: row.dropped ? "ni-dropped" : "" },
        h("td", {}, row.place), h("th", { scope: "row", class: "ni-left" }, row.name), h("td", { class: "ni-strong" }, row.points),
        h("td", {}, `${row.wins}-${row.losses}-${row.draws}`), h("td", {}, rate(row.owr)),
        h("td", { class: "ni-wide" }, row.beaten), h("td", { class: "ni-wide" }, row.unique)))))),
  ]
}
