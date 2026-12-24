// What goes to the site: store.body(), the list of what was done here and the tournament as it ended here, with what
// the page needs to speak of it.

// here: the engine's state ({ rounds, step, ... }). held: whether this computer asked the site for the event and got it.
export async function pack(store, engine) {
  const { log, played } = await store.body()
  const kept = await store.kept()
  const answer = await engine?.state().catch(() => null)
  const here = answer?.ok && answer.fingerprint === log.end ? answer.state : without(played)
  return { log, played, here, held: Boolean(kept?.hold) }
}

// The little that can be said when the engine did not start: the rounds and which tables have their result.
function without(played) {
  const rounds = played.rounds.map(({ number, type, tables, results }) => ({
    number, kind: type === "SwissRound" ? "swiss" : "cut", top: null, final: false,
    tables: tables.map((table) => ({ number: table.number, open: table.seats.some((id) => !(id in results)) }))
  }))
  return { rounds, step: null }
}

// What a list brings, as a person counts it: rounds closed, tables with a result, players dropped. What was undone on
// the way is not counted.
export function counts(actions) {
  const rounds = new Set()
  const tables = new Map()
  const drops = new Set()
  for (const { do: what, round, table, player } of actions) {
    if (what === "close") rounds.add(round)
    else if (what === "result") tables.set(`${round}/${table}`, round)
    else if (what === "drop") drops.add(player)
    else if (what === "undo_drop") drops.delete(player)
    else if (what === "undo_round") {
      rounds.delete(round - 1) // open again
      for (const [key, number] of tables) if (number === round) tables.delete(key)
    }
  }
  return { rounds: rounds.size, tables: tables.size, drops: drops.size }
}
