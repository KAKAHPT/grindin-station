// Before the internet goes, and the moment it does: this computer is prepared here, and emergency mode starts here.
import { button, h, link } from "no_internet/dom"
import { hour } from "no_internet/words"
import { SIGN_IN } from "no_internet/screens/message"

// A clock more than this off is said to the person.
const WRONG_CLOCK = 3 * 60_000

export function start(app) {
  if (!app.kept) return nothing(app)

  const { site, status } = app.watch
  // The module is off, the event is over, or it is not this person's: nothing starts. Said only when the site said it.
  if (["not_found", "switched_off"].includes(site) || (site === "here" && !status.fits)) return over(app)
  return app.facts?.ready ? ready(app) : unprepared(app)
}

function nothing(app) {
  const { words } = app
  return h("section", { class: "ni-one" },
    h("h1", {}, words("title")),
    h("p", {}, words("start.nothing")),
    app.others.length > 0 && h("ul", { class: "ni-events" }, app.others.map((event) =>
      h("li", {}, h("a", { href: `#${event.id}` },
        h("strong", {}, event.name), h("span", {}, words(event.running ? "start.running" : "start.copy", { time: hour(event.taken_at, app.locale) })))))),
    file(app))
}

function over(app) {
  const { words, watch } = app
  return h("section", { class: "ni-one" },
    h("h1", {}, words(watch.site === "here" ? "start.not_running" : watch.site === "switched_off" ? "trouble.prepare_no_page" : "start.not_here")),
    h("div", { class: "ni-one-acts" }, link("primary", words("trouble.to_event"), app.back)),
    file(app))
}

// Arriving from the round page's button, the work starts by itself (App#siteChanged).
function unprepared(app) {
  const { words, watch } = app
  if (watch.site === "unknown") return h("section", { class: "ni-one", role: "status" }, h("h1", {}, words("wait.opening")))
  if (watch.site === "sign_in") {
    return h("section", { class: "ni-one" }, h("h1", {}, words("trouble.prepare_sign_in")),
      h("div", { class: "ni-one-acts" }, link("primary", words("trouble.sign_in"), SIGN_IN)))
  }

  const away = watch.site === "away"
  return h("section", { class: "ni-one" },
    h("h1", {}, words(away ? "start.unprepared_away" : "start.unprepared")),
    h("p", {}, words(away ? "start.unprepared_away_note" : "start.unprepared_note")),
    h("div", { class: "ni-one-acts" }, button(away ? "secondary" : "primary", words(away ? "trouble.again" : "start.prepare"),
      () => (away ? app.watch.check().then(() => app.draw()) : app.prepare()), { key: "prepare" })),
    file(app))
}

function ready(app) {
  const { words, facts, watch, view } = app
  const here = ["here", "sign_in"].includes(watch.site)
  const internet = here ? "internet_works" : watch.site === "unknown" ? "looking" : "no_internet"
  const time = hour(facts.taken_at, app.locale)
  const go = button(here ? "secondary" : "primary", words("start.go"), () => app.toStart(), { key: "go" })
  // Just prepared, the site opens beside this tab, which stays: when the internet goes a page of the site cannot even
  // be loaded again. Without internet there is no site to go to.
  const back = watch.site === "away" ? button("secondary", words("start.try_again"), () => app.watch.check(), { key: "again" })
    : link(here ? "primary" : "secondary", words("start.back"), app.back, view.prepared ? { target: "_blank", rel: "noopener" } : {})

  return h("section", { class: "ni-one" },
    h("h1", {}, view.prepared ? words("start.prepared") : words("start.stands", { done: facts.tables - facts.open, tables: facts.tables, count: facts.tables, round: facts.round })),
    h("p", {}, words(view.prepared ? "start.prepared_note" : "start.copy_note", { time })),
    view.prepared && [h("p", { class: "ni-address" }, `${location.host}/no-internet`), h("p", {}, words("start.address_note")),
      h("p", {}, words("start.second_note"))],
    !view.prepared && h("p", { class: "ni-note" }, words(`start.${internet}`)),
    watch.site === "away" && h("p", {}, words("start.phones")),
    here && elsewhere(app) && h("p", { class: "ni-note" }, words("strip.taken")),
    clock(app),
    // Always in this order: the site's answer may come while somebody is about to press.
    h("div", { class: "ni-one-acts ni-pair" }, go, back),
    view.not_renewed && h("p", { class: "ni-small" }, words("start.not_renewed")),
    view.newer && h("p", { class: "ni-small" }, words("start.newer"), " ", button("ghost", words("start.prepare_again"), () => app.prepare(), { size: "sm" })),
    (view.leftover ?? []).map((event) => leftover(app, event)),
    file(app, button("ghost", words("start.remove"), () => app.remove(), { size: "sm", key: "remove" })))
}

// Another tournament is still being run here, perhaps since a practice: the page it runs on cannot be changed under it.
function leftover(app, event) {
  const { words } = app
  return h("div", { class: "ni-leftover" },
    h("p", {}, words("start.leftover", { name: event.name })),
    h("div", { class: "ni-one-acts" },
      link("secondary", words("start.leftover_open"), `#${event.id}`, { size: "sm" }),
      button("ghost", words("start.leftover_remove"), () => app.discard(event), { size: "sm", key: `leftover_${event.id}` })))
}

// Another computer has the event.
function elsewhere({ watch, store }) {
  const laptop = watch.status?.hold?.laptop
  return Boolean(laptop) && laptop !== store.laptop
}

function clock({ words, facts }) {
  const off = facts.clock ?? 0
  if (Math.abs(off) < WRONG_CLOCK) return null

  return h("p", { class: "ni-note" }, words(off > 0 ? "start.clock_slow" : "start.clock_fast", { count: Math.round(Math.abs(off) / 60_000) }))
}

export function file(app, also = null) {
  const { words } = app
  const input = h("input", { type: "file", accept: ".json,application/json", class: "sr-only", id: "ni_file", key: "file",
    onchange: (event) => app.openFile(event.target.files[0]) })
  return h("div", { class: "ni-small ni-file" }, input, h("label", { for: "ni_file" }, words("start.open_file")), also)
}
