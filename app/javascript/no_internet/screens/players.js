// Everybody in the tournament, A to Z: dropping a player, and bringing one back.
import { button, h } from "no_internet/dom"
import { answer, bar, plain, search, toRound, who } from "no_internet/screens/round"
import { roundName } from "no_internet/words"

export function players(app) {
  const { words, desk, view, busy, locale } = app
  const query = plain(view.query ?? "")
  const rows = Object.entries(desk.state.players).filter(([, player]) => plain(player.name).includes(query))
    .sort(([, a], [, b]) => a.name.localeCompare(b.name, locale, { numeric: true }))
  const playing = Object.values(desk.state.players).filter((player) => player.status === "playing").length

  return [
    bar(app),
    h("div", { class: "ni-line" }, h("h1", {}, words("players.title", { count: playing })), toRound(app)),
    h("div", { class: "ni-find" }, search(app, words("players.search")), answer(app)),
    rows.length === 0 ? h("p", { class: "ni-none" }, words("round.nobody")) : h("ul", { class: "px-card ni-list" }, rows.map(([id, player]) =>
      h("li", { class: "px-row", "data-name": player.name },
        who(player.name, { line: [player.status !== "playing" && words(`players.${player.status}`), words("players.points", { count: player.points })].filter(Boolean).join(" · ") }),
        player.status === "dropped"
          ? button("secondary", words("players.undo_drop"), () => change(app, "undo_drop", id, player), { size: "sm", key: `player_${id}`, disabled: busy !== null })
          : player.status === "playing" && button("danger", words("players.drop"), () => change(app, "drop", id, player), { size: "sm", key: `player_${id}`, disabled: busy !== null }))))
  ]
}

// The tables of a round that is not out yet are made again, without or with the player: said before and after.
async function change(app, what, id, { name }) {
  const { words, desk } = app
  const latest = desk.latest
  const round = roundName(latest, words)
  const remade = !latest.published
  if (!await app.ask(what, { name, more: words(remade ? "ask.remade" : "ask.next_round", { round }) }, what === "drop" ? "danger" : "primary")) return

  const said = words(`said.${what}`, { name })
  await app.act({ do: what, player: id }, remade ? `${said} ${words("said.remade", { round })}` : said)
}
