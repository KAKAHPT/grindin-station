// What the person sees at each step: one big line, what it means, and only the buttons the site offers.
import { ask, button, h as element, link } from "no_internet/dom"
import { counts } from "no_internet/update/parcel"
import { hour } from "no_internet/words"

// The look of the emergency page's other sentences (.ni-one, no_internet.css); a comparison takes the whole width.
const LINE = "mx-auto max-w-2xl text-[15px] leading-relaxed text-[#c3c9d0]"
const NOTE = "ni-note mx-auto max-w-2xl text-[15px] font-semibold leading-relaxed text-ink"
const HEAD = "bg-transparent px-4 py-2.5 text-start text-[11px] font-semibold uppercase tracking-wide text-[#aab1b9]"
const CELL = "px-4 py-2.5 align-top text-[13.5px] break-words"
const TAB = { target: "_blank", rel: "noopener" } // this page stays: what was played is here until the site has it
const CONFLICTS = ["changed", "different"]

const h = (tag, look, ...children) => element(tag, { class: look || null }, ...children)

export class Screens {
  #element
  #words
  #press
  #said = h("p", "sr-only")
  #body = h("div")
  #asking = false
  #shown = null
  #event

  // event: its id. press: again(), resume(), choose(choice), leave(outcome)
  constructor(element, event, words, press) {
    this.#event = event
    this.#element = element
    this.#words = words
    this.#press = press
    // The line is also read out: it changes by itself, with nobody pressing anything.
    this.#said.setAttribute("role", "status")
    element.replaceChildren(this.#said, this.#body)
  }

  clear() {
    if (this.#asking) document.querySelector("dialog[open]")?.close()
    this.#element.replaceChildren()
    delete this.#element.dataset.update
  }

  working(state, { slow = false } = {}) {
    if (this.#shown === `${state}/${slow}`) return

    const bar = h("div", "mx-auto mt-7 h-1 w-56 max-w-full rounded-full bg-muted animate-pulse motion-reduce:animate-none")
    this.#draw(state, this.#t(`working.${state}`), [this.#line(slow ? "working.slow" : "working.safe"), bar])
    this.#shown = `${state}/${slow}`
  }

  // facts: log, here (the engine's state), takenBack, note, ready (whether this computer could go on again: true, false
  // or nothing to say)
  show(update, facts) {
    this.#words.here = facts.here
    const notes = [update.report.brought && update.state !== "further" && "brought", facts.note, facts.takenBack && [...CONFLICTS, "ready", "failed"].includes(update.state) && "taken_back"]
      .filter(Boolean).map((note) => h("p", NOTE, this.#t(`note.${note}`)))
    if (CONFLICTS.includes(update.state)) this.#conflict(update, facts, notes)
    else this.#simple(update, facts, notes)
  }

  // The site has this list and more: its own page says what comes next.
  further(facts) {
    this.show({ state: "further", report: {} }, facts)
  }

  // Another computer runs the event: this one is compared, and waits for a person.
  taken(update, facts) {
    const name = `taken/${update.state}/${update.taken_by.number}`
    if (this.#shown === name) return

    this.#words.here = facts.here
    const { by, taken_at: at } = update.taken_by
    const time = hour(at, document.documentElement.lang)
    const conflict = CONFLICTS.includes(update.state)
    const parts = [
      h("p", LINE, this.#t(by ? "taken.by" : "taken.by_nobody", { name: by, time })),
      this.#line("taken.how"),
      this.#actions(this.#open("primary", "open_event"), this.#button("ghost", "again", this.#press.again), this.#back()),
      conflict && this.#differences(update, facts)
    ]
    this.#draw("taken", this.#t("taken.title"), parts, { wide: conflict })
    this.#shown = name
  }

  // The site said no, or is not there. sent: whether it has the list already.
  refused(word, outdated = false, { sent = false } = {}) {
    const name = outdated ? "too_old" : { sign_in: "signed_out", invalid: "unreadable" }[word] ?? word
    const known = this.#words.has(`refused_by.${name}.title`) ? name : "trouble"
    if (this.#shown === known) return // tried again by itself, with the same answer

    if (known === "nothing") {
      const done = this.#open("primary", "open_event", () => this.#press.leave("updated"))
      return this.#draw(known, this.#t("refused_by.nothing.title"), [this.#actions(done)])
    }

    const waiting = ["lost", "trouble", "try_later"].includes(known)
    const main = known === "signed_out"
      ? link("primary", this.#t("button.sign_in"), "/session/new?return_to=/organizer/tournaments", TAB)
      : this.#button("primary", waiting ? "now" : "again", () => this.#press.resume())
    this.#draw(known, this.#t(`refused_by.${known}.title`), [
      this.#line(`refused_by.${known}.text`),
      waiting && this.#line(sent ? "refused_by.sent" : "refused_by.not_sent"),
      this.#actions(main, known === "signed_out" && this.#button("ghost", "signed_in", () => this.#press.resume()), this.#back())
    ])
  }

  #simple(update, facts, notes) {
    const { title, lines = [], actions = [] } = this.#parts(update, facts)
    this.#draw(update.state, title, [...notes, ...lines, this.#overruled(update), this.#actions(...actions)])
  }

  #parts(update, { log, here, ready }) {
    const { position = 0 } = update.report
    const round = this.#words.round(here.rounds.at(-1).number)
    switch (update.state) {
      case "ready": {
        const what = this.#words.counts(counts(log.actions.slice(position)))
        return {
          title: this.#t("ready.title"),
          lines: [h("p", NOTE, what ? `${what}.` : this.#t("ready.small")), position > 0 && this.#line("ready.already"), this.#line("ready.after")],
          actions: [this.#button("primary", "update", () => this.#press.choose("apply")), this.#back()]
        }
      }
      case "done":
      case "up_to_date":
      case "further": {
        const last = update.state !== "further" && here.step === "close_online"
        const penalties = this.#words.penalties(update.report.differences)
        return {
          title: this.#t(`done.${update.state}`, { round }),
          lines: [last && h("p", NOTE, this.#t("done.close_last")),
                  penalties.length > 0 && [h("p", NOTE, this.#t("done.penalties")), this.#list(penalties, "mx-auto w-fit max-w-2xl text-start")],
                  !update.taken_by && this.#line("done.free"),
                  ready === true && this.#line("done.ready"), ready === false && this.#line("done.unprepared")].flat(),
          actions: [this.#open("primary", "open_round", () => this.#press.leave("updated"))]
        }
      }
      default: // failed
        return {
          title: this.#t("failed.title"), lines: [this.#line("failed.text")],
          actions: [this.#button("primary", "try_again", this.#press.again),
                    update.choices.includes("keep_site") && this.#button("ghost", "keep_site", () => this.#keep(update, log)),
                    this.#back()]
        }
    }
  }

  // Two versions, side by side, and one of them whole.
  #conflict(update, facts, notes) {
    const { state, choices, report } = update
    const last = facts.here.rounds.at(-1)
    const results = last.tables.filter((table) => !table.open).length
    const here = this.#t("choice.here", { round: this.#words.round(last.number), done: results, count: last.tables.length })
    const site = state === "different" ? this.#t("choice.site_other") : this.#siteAt(facts.here, report.differences)
    const blocked = report.blocked && (this.#words.has(`blocked.${report.blocked}`) ? report.blocked : "other")
    // Results given on both sides, or some of them only here: nobody has to choose what to lose. Not after the site had
    // all of this once: there somebody took it back.
    const behind = state === "changed" && !blocked && !report.brought && this.#words.losses(report.differences, "site").length === 0
    // Nor when the site only made other tables. When somebody changed it, no choice is the usual one.
    const usual = behind || state === "different" ? "primary" : "secondary"
    const words = behind ? "behind" : state
    this.#draw(state, this.#t(`${words}.title`), [
      this.#line(`${words}.text`), ...notes,
      h("div", "mt-6 grid gap-3 sm:grid-cols-2 text-start",
        this.#choice("this_computer", here, blocked ? h("p", "text-[13.5px] text-ink", this.#t(`blocked.${blocked}`))
          : choices.includes("use_this_computer") && this.#button(usual, "use_this_computer", () => this.#use(update))),
        this.#choice("the_site", site, choices.includes("keep_site") &&
          this.#button("secondary", "keep_site", () => this.#keep(update, facts.log)))),
      this.#differences(update, facts),
      this.#actions(this.#open("ghost", "open_event"), this.#button("ghost", "again", this.#press.again), this.#back())
    ], { wide: true })
  }

  #choice(name, text, action) {
    return h("section", "px-card flex flex-col gap-3 p-4",
      h("h2", "font-display text-[15px] font-semibold text-ink", this.#t(`side_name.${name}`)),
      h("p", "text-[13.5px] text-[#c3c9d0]", text), action && h("div", "mt-auto pt-1 grid", action))
  }

  // The site's latest round, from what differs; when not all of that came, only that it is another version.
  #siteAt(here, differences) {
    if (differences.some((one) => one.kind === "more")) return this.#t("choice.site_changed")

    const rounds = (kind) => differences.filter((one) => one.kind === kind).map((one) => one.round)
    const missing = rounds("only_computer")
    const latest = Math.max(...here.rounds.map((round) => round.number).filter((number) => !missing.includes(number)), ...rounds("only_site"))
    return this.#t("choice.site", { round: this.#words.round(latest) })
  }

  // One table: what, this computer, the site; the rounds one under the other.
  #differences(update, { here }) {
    this.#words.here = here
    const { differences } = update.report
    const more = this.#words.more(differences)
    const groups = this.#words.groups(differences)
    const sides = [this.#t("side_name.this_computer"), this.#t(update.state === "different" ? "side_name.site_makes" : "side_name.the_site")]
    const alone = groups.flatMap(({ rows }) => rows).every((row) => row.text)
    return h("section", "mt-6 text-start",
      h("h2", "mb-3 font-display text-[15px] font-semibold text-ink", this.#t("what_differs")),
      alone ? groups.map(({ rows }) => rows.map((row) => h("p", "text-[14px] text-ink", row.text)))
        : h("div", "px-card", h("table", "w-full table-fixed border-collapse",
          h("thead", "", h("tr", "", h("td", "w-24 sm:w-44"), sides.map((side) => element("th", { scope: "col", class: HEAD }, side)))),
          groups.map((group) => this.#group(group)))),
      more && h("p", "mt-3 text-[13.5px] text-[#c3c9d0]", more))
  }

  #group({ title, rows }) {
    return h("tbody", "",
      h("tr", "border-t border-line-strong", element("th", { scope: "rowgroup", colspan: 3, class: `${CELL} pb-1 text-start font-display font-semibold text-ink` }, title)),
      rows.map((row) => this.#row(row)))
  }

  #row({ label, computer, site }) {
    return h("tr", "border-t border-line", element("th", { scope: "row", class: `${CELL} text-start font-normal text-[#aab1b9]` }, label),
      h("td", `${CELL} text-ink`, this.#value(computer, site)), h("td", `${CELL} text-ink`, this.#value(site, computer)))
  }

  // Seats in order; who sits elsewhere on the other side stands out.
  #value(value, other) {
    if (!Array.isArray(value)) return value

    return h("ol", "flex flex-col gap-0.5", value.map((name, seat) => {
      const same = Array.isArray(other) && other[seat] === name
      return h("li", "flex gap-2", h("span", "w-3 shrink-0 text-[#aab1b9]", String(seat + 1)),
        h("span", same ? "min-w-0 text-[#aab1b9]" : "min-w-0 font-semibold text-ink", name))
    }))
  }

  #use(update) {
    const lost = update.state === "different" ? [] : this.#words.losses(update.report.differences, "site")
    return this.#choose("use_this_computer", lost.length ? "text" : "nothing", lost)
  }

  #keep(update, log) {
    const lost = update.state === "changed" ? this.#words.losses(update.report.differences, "computer") : []
    return this.#choose("keep_site", "text", [this.#played(log), ...lost])
  }

  // What was played here since the internet went: all of it, however much of it the site has.
  #played(log) {
    const what = this.#words.counts(counts(log.actions))
    return this.#t(what ? "lost.played" : "lost.small", { what })
  }

  async #choose(choice, text, lost) {
    if (await this.#sure(choice, text, lost, text === "nothing" ? "primary" : "danger")) this.#press.choose(choice)
  }

  // Says what is thrown away, one by one, before it is.
  async #sure(key, text, lost, kind = "danger") {
    this.#asking = true
    const list = lost.length > 0 && this.#list(lost, "mt-2")
    const yes = await ask({
      title: this.#t(`confirm.${key}.title`), text: [this.#t(`confirm.${key}.${text}`), list, this.#t(`confirm.${key}.after`)],
      yes: this.#t(`confirm.${key}.button`), no: this.#t("button.cancel"), kind
    })
    this.#asking = false
    return yes
  }

  #list(texts, look) {
    return h("ul", `list-disc ps-5 text-[14px] leading-relaxed text-ink ${look}`, texts.map((one) => h("li", "", one)))
  }

  #overruled({ report }) {
    return report.overruled?.length > 0 && h("p", LINE, this.#t("overruled", { where: this.#words.places(report.overruled) }))
  }

  #draw(name, title, parts, { wide = false } = {}) {
    // The button that was pressed goes away with its screen: the new line takes the focus from it.
    const pressed = this.#body.contains(document.activeElement)
    const heading = h("h1", "font-display text-[26px]/[1.3] font-semibold text-balance outline-none", title)
    heading.tabIndex = -1
    this.#element.dataset.update = name
    this.#shown = name
    this.#body.className = wide ? "mx-auto mt-10 flex max-w-5xl flex-col gap-3 text-center" : "ni-one"
    this.#body.replaceChildren(...[heading, parts].flat().filter(Boolean))
    this.#said.textContent = title
    if (pressed) heading.focus()
  }

  #actions(...buttons) {
    return h("div", "ni-one-acts", buttons)
  }

  #button(kind, key, press) {
    return button(kind, this.#t(`button.${key}`), press)
  }

  #back() {
    return this.#button("ghost", "back", () => this.#press.leave(null))
  }

  // The site's Rounds address shows the latest one.
  #open(kind, key, onclick) {
    return link(kind, this.#t(`button.${key}`), `/organizer/tournaments/${this.#event}/rounds`, { ...TAB, onclick })
  }

  #line(key) {
    return h("p", LINE, this.#t(key))
  }

  #t(key, values) {
    return this.#words.t(key, values)
  }
}
