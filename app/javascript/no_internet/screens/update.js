// The place of the update screen (no_internet/update/update.js, mountUpdate): it draws itself and asks the site; this
// only gives it what it needs and takes it away. Loaded when it is asked for.
import { h } from "no_internet/dom"

export function update(app) {
  const place = h("div", { class: "ni-update" })
  let stop = null
  let gone = false
  app.watch.quiet = true
  app.stopUpdate = () => { gone = true; app.watch.quiet = false; stop?.() }
  import("no_internet/update/update").then(({ mountUpdate }) => {
    if (gone) return
    stop = mountUpdate(place, { store: app.kept, engine: app.desk?.engine ?? null, texts: app.updateTexts,
      onLine: () => app.watch.check(), onGone: () => app.gone(), onDone: (how) => app.done(how) })
  }).catch((error) => app.trouble("cannot_open", error))
  return place
}
