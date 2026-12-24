import { roundName } from "no_internet/words"

// The sentences (locale keys no_internet.update.*): what differs and what a choice throws away, by round, table and
// player names. Every value is text for textContent, never HTML.

// In the order they happen.
const STATES = ["swiss", "single_elimination"]
const STAGES = ["not_published", "published", "started", "closed"]

export class Words {
  #texts
  #here

  constructor(texts) {
    this.#texts = texts
  }

  // The engine's state, for the names of the cut's rounds.
  set here(state) {
    this.#here = state
  }

  t(key, values) {
    return this.#texts(key, values)
  }

  has(key) {
    return this.#texts.has(key)
  }

  // "3 rounds, 36 tables, 2 drops", without the ones there are none of; "" with none at all.
  counts(report) {
    return ["rounds", "tables", "drops"].filter((name) => report[name] > 0)
      .map((name) => this.t(`counts.${name}`, { count: report[name] })).join(", ")
  }

  round(number) {
    const known = this.#here?.rounds.find((one) => one.number === number)
    return roundName(known?.top || known?.final ? known : { number }, this.#texts)
  }

  tables(numbers) {
    return this.t("table", { count: numbers.length, numbers: numbers.join(", ") })
  }

  // [["Round 4", [2, 7]], ...] -> "Round 4: tables 2, 7. Round 5: table 1."
  places(rows) {
    return byRound(rows).map(([round, numbers]) => `${this.round(round)}: ${this.tables(numbers)}`).join("; ")
  }

  // What differs, in groups: [{ title, rows: [{ label, computer, site }] }]. A side is a text or a list of names (seats
  // in order); a row about the site alone has only a `text`.
  groups(differences) {
    const groups = new Map()
    const add = (title, row) => groups.set(title, [...(groups.get(title) ?? []), row])
    for (const one of inOrder(differences)) {
      const both = { computer: this.#side(one, "computer"), site: this.#side(one, "site") }
      switch (one.kind) {
        case "more": break
        case "penalty": break // the table's result says it; what it means is said with the choice (losses) and after it
        case "state": add(this.t("group.tournament"), { label: this.t("label.state"), ...both }); break
        case "player":
        case "fixed_table": add(this.t("group.players"), { label: one.player, ...both }); break
        case "only_site":
        case "only_computer": add(this.t("group.rounds"), { label: this.round(one.round), ...both }); break
        case "refused": add(this.t("group.site"), { text: this.#refused(one) }); break
        case "round": add(this.t("group.site"), { text: this.t("other_round", { round: this.round(one.round) }) }); break
        default: add(this.round(one.round), { label: this.#label(one), ...both })
      }
    }
    return [...groups].map(([title, rows]) => ({ title, rows }))
  }

  more(differences) {
    const more = differences.find((one) => one.kind === "more")
    return more ? this.t("more", { count: more.count }) : null
  }

  // What one side ("site" or "computer") loses when the other is chosen, a sentence each, round by round. A side that is
  // only behind loses nothing by it.
  losses(differences, side) {
    const other = side === "site" ? "computer" : "site"
    const lost = []
    const add = (round, key, values) => lost.push({ round: round ?? 0, text: this.t(`lost.${key}`, { round: this.round(round), ...values }) })
    const tables = { seats: [], result: [] }
    for (const one of differences) {
      const turns = (what) => add(one.round, "turns", { what, from: this.#side(one, side), to: this.#side(one, other) })
      if (one.kind === `only_${side}`) add(one.round, "round")
      else if (one.kind === "penalty") side === "site" && add(one.round, one.site ? "penalty_given" : "penalty_taken_back", { name: one.player })
      else if (tables[one.kind]) one[side] && tables[one.kind].push(one)
      else if (one.kind === "byes" && one[side].length) add(one.round, "byes", { names: one[side].join(", ") })
      else if (one.kind === "state" && !behind(STATES, one[side], one[other])) turns(this.t("label.state"))
      else if (one.kind === "stage" && !behind(STAGES, one[side], one[other])) turns(this.round(one.round))
      else if (one.player) turns(one.player)
    }
    for (const [kind, rows] of Object.entries(tables)) {
      for (const [round, numbers] of byRound(rows)) add(round, kind, { tables: this.tables(numbers) })
    }
    const texts = lost.sort((a, b) => a.round - b.round).map((one) => one.text)
    return [...texts, this.more(differences)].filter(Boolean)
  }

  // What a judge has to put right on the site once this computer's version is there: penalties are given and taken back
  // only there.
  penalties(differences = []) {
    return differences.filter((one) => one.kind === "penalty")
      .map((one) => this.t(one.site ? "done.given" : "done.taken_back", { round: this.round(one.round), name: one.player }))
  }

  #label(one) {
    if (one.kind === "seats") return this.tables([one.table])
    if (one.kind === "result") return this.t("label.result", { table: this.tables([one.table]) })
    return this.t(one.kind === "byes" ? "label.byes" : "label.stage")
  }

  #side(one, side) {
    const value = one[side]
    switch (one.kind) {
      case "only_site":
      case "only_computer": return this.t(one.kind === `only_${side}` ? "side.has_round" : "side.no_round")
      case "seats": return value ?? this.t("side.no_table")
      case "byes": return value.length ? value.join(", ") : this.t("side.nobody")
      case "result": return this.#result(value)
      case "fixed_table": return value ? this.t("side.fixed_table", { number: value }) : this.t("side.no_fixed_table")
      case "state": return this.t(this.has(`state.${value}`) ? `state.${value}` : "state.other")
      case "stage": return this.t(`stage.${value}`)
      case "player": return this.t(`player.${value}`)
    }
  }

  #result(value) {
    if (!value) return this.t("result.none")
    const text = value.winner ? this.t(value.type === "Win" ? "result.win" : "result.advance", { name: value.winner })
      : this.t(value.type === "Draw" ? "result.draw" : "result.no_winner")
    return value.penalties ? `${text}. ${this.t("result.penalty", { names: value.penalties.join(", ") })}` : text
  }

  #refused(one) {
    const place = [one.round && this.round(one.round), one.table && this.tables([one.table])].filter(Boolean).join(", ")
    const what = this.t(`did.${one.do}`)
    return this.t("refused", { what: place ? `${what} (${place})` : what })
  }
}

function byRound(rows) {
  const rounds = new Map()
  for (const { round, table } of rows) rounds.set(round, [...(rounds.get(round) ?? []), table])
  return [...rounds]
}

// The rounds one by one, and before them what is about the whole tournament.
function inOrder(differences) {
  const whole = (one) => one.kind.startsWith("only_") || !one.round
  return [...differences.filter(whole).sort((a, b) => (a.round ?? 0) - (b.round ?? 0)), ...differences.filter((one) => !whole(one))]
}

function behind(order, value, other) {
  return order.includes(value) && order.indexOf(value) < order.indexOf(other)
}
