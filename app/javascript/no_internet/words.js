// The page's sentences (locale keys no_internet.page, .update and .errors), from the page itself: they are there
// without internet, in the language the computer was prepared in.

// words("round.done", { count: 3 }): %{…} filled in, one/other by count.
export function sentences(tree) {
  const words = (key, values = {}) => {
    let text = key.split(".").reduce((found, part) => found?.[part], tree)
    if (text && typeof text === "object") text = values.count === 1 ? text.one : text.other
    // A missing one shows its name: a test finds it, and no button is ever empty.
    return String(text ?? key).replace(/%\{(\w+)\}/g, (_, name) => values[name] ?? "")
  }
  words.has = (key) => typeof key.split(".").reduce((found, part) => found?.[part], tree) === "string"
  return words
}

// What the update screen gets as `texts` (store.js): the function above, texts.error("sign_in"), and the tree itself.
export function updateTexts({ update, errors }) {
  const texts = sentences(update)
  const error = sentences(errors)
  for (const [name, value] of Object.entries(update)) Object.defineProperty(texts, name, { value, configurable: true })
  return Object.defineProperty(texts, "error", { value: (key) => error(key), configurable: true })
}

// "15:42", with the day when it is not today's.
export function hour(time, locale) {
  const date = new Date(time)
  const clock = { hour: "2-digit", minute: "2-digit", hourCycle: "h23" }
  const today = date.toDateString() === new Date().toDateString()
  // "2 Jan", as the site writes it.
  return date.toLocaleString(locale === "en" ? "en-GB" : locale, today ? clock : { day: "numeric", month: "short", ...clock })
}

// "Round 4", "Top 16", "Finals", as the site names them.
export function roundName(round, words) {
  if (round.final) return words("round.finals")
  return round.kind === "cut" ? `Top ${round.top}` : words("round.name", { number: round.number })
}
