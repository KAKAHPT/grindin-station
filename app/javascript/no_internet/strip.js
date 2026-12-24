// The strip over the page while an event is run here: it never goes away. Amber without internet, and while something is
// not right between this computer and the site; green when the site answers, with the way back. The copy on a USB stick
// is always one press away, and asked for after each closed round.
import { button, h, icon } from "no_internet/dom"
import { hour } from "no_internet/words"

const NEXT_ROUND = ["close", "cut"]

export function strip(app) {
  const { words, facts, watch } = app
  if (!facts?.running) return null

  const { back } = watch
  const updating = app.screen === "update"
  const wrong = watch.site === "switched_off" ? "switched_off" : watch.lost
  // The rounds closed since the last file. With the internet back the next thing is the site.
  const due = !back && app.desk?.actions.slice(facts.saved_count ?? 0).some((action) => NEXT_ROUND.includes(action.do))
  const saved = due ? words("strip.save_now")
    : facts.saved_at ? words("strip.saved", { time: hour(facts.saved_at, app.locale) }) : words("strip.not_saved")
  const note = !back ? "away_note" : watch.brought ? "brought" : "back_note"

  return h("section", { class: `ni-strip ${back && !wrong ? "ni-strip-back" : ""} ${back && !updating ? "ni-strip-two" : ""}`, "aria-label": words("title") },
    h("div", { class: "ni-strip-in" },
      h("p", { class: "ni-strip-words" },
        h("strong", {}, words(back ? "strip.back" : "strip.away")), " ",
        !updating && !wrong && h("span", {}, words(`strip.${note}`))),
      h("p", { class: "ni-strip-saved", "data-due": due }, saved),
      button(due ? "primary" : "secondary", [icon("download-simple"), words("strip.save")], () => app.save(), { size: "sm", key: "save" }),
      back && !updating && button(wrong ? "secondary" : "primary", words("strip.update"), () => app.toUpdate(), { size: "sm", key: "update" })),
    wrong && h("p", { class: "ni-strip-more" }, words(`strip.${wrong}`)),
    app.file && h("p", { class: "ni-strip-more", role: "status" }, words("strip.file", { file: app.file })))
}
