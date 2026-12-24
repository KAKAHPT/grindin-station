// A sentence that takes the whole page: something is being done (view.wait), or cannot be, or is over (view.trouble).
import { button, h, link } from "no_internet/dom"

// Signing in leads back to this page, which remembers the event.
export const SIGN_IN = `/session/new?return_to=${encodeURIComponent("/no-internet/")}`

export function message(app) {
  const { words, view } = app
  if (view.wait) return waiting(words(view.wait), view.share)

  const again = view.yes && words(view.yes)
  const kind = view.sign_in ? "secondary" : "primary"
  return h("section", { class: "ni-one", role: view.good ? "status" : "alert" },
    h("h1", {}, words(view.trouble)),
    words.has(`${view.trouble}_note`) && h("p", {}, words(`${view.trouble}_note`)),
    h("div", { class: "ni-one-acts" },
      again && (view.href ? link(kind, again, view.href) : button(kind, again, view.press, { key: "yes" })),
      view.sign_in && link("primary", words("trouble.sign_in"), SIGN_IN),
      // What was done here can always be saved, whatever is wrong with the page.
      app.facts?.running && button("secondary", words("strip.save"), () => app.save(), { key: "save_here" })))
}

function waiting(text, share) {
  const known = typeof share === "number"
  return h("section", { class: "ni-one", role: "status" },
    h("h1", {}, text),
    known && h("progress", { class: "ni-bar", max: "1", value: share, "aria-label": text }))
}
