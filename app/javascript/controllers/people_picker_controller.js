import { Controller } from "@hotwired/stimulus"

const SHOWN = 6
const HEIGHT = 326 // of the list, at most
const TOP_BAR = 76
const ALIKE = 4 // letters: a shorter text is one letter away from too many names
const PLAIN = { ø: "o", ł: "l", đ: "d", ð: "d", ħ: "h", ı: "i" }

// A field where a person is picked by name (people/_picker, people/_select). The people come from the site while one
// types (url), from the page (items) or from the options of a select. Up, down, Enter and Escape work, and so does a
// tap; the person picked takes the field's place. The same rules as People::Search for the lists that are in the page.
// free: what is typed is an answer too, so nobody is chosen until one is picked. lines: free, one person per line, and
// the one picked is written in the line being typed.
export default class extends Controller {
  static targets = ["input", "id", "chosen", "face", "name", "again", "list", "status"]
  static values = { url: String, items: Array, min: { type: Number, default: 2 }, mode: String, was: String, free: Boolean, lines: Boolean, pick: String, empty: String, found: String }

  connect() {
    this.answers = new Map()
    this.required = this.inputTarget.required
    this.select = this.element.querySelector("select")
    this.listen(this.inputTarget, "input", () => this.typed())
    this.listen(this.inputTarget, "keydown", (event) => this.key(event))
    this.listen(this.inputTarget, "focus", () => this.focused())
    this.listen(this.inputTarget, "change", () => this.settle())
    if (this.linesValue) this.listen(this.inputTarget, "click", () => this.close()) // another line
    this.listen(this.listTarget, "pointerdown", (event) => event.preventDefault()) // the field keeps the keyboard
    this.listen(this.listTarget, "click", (event) => this.tapped(event))
    this.listen(document, "pointerdown", (event) => { if (!this.element.contains(event.target)) this.close() })
    this.listen(document, "focusin", (event) => { if (!this.element.contains(event.target)) this.close() })
    this.listen(document, "turbo:before-cache", () => { this.close(); if (!this.select && !this.linesValue) this.empty() }) // Back asks anew
    this.listen(document, "turbo:morph", () => this.redrawn())
    this.listen(this.element.closest("form") || this.element, "submit", () => { this.sent = true })
    const place = () => this.place()
    this.listen(window, "scroll", place, { capture: true, passive: true })
    this.listen(window, "resize", place)
    // The keyboard comes up after the list of a field that opens at once.
    if (window.visualViewport) this.listen(window.visualViewport, "resize", () => { if (this.open) this.makeRoom(); place() })
    if (this.select) this.fromSelect()
    const was = this.wasValue && this.itemsValue.find((person) => person.id === this.wasValue)
    if (was) this.put(was)
    this.check()
  }

  disconnect() {
    clearTimeout(this.timer)
    this.asking?.abort()
    this.listening?.forEach((stop) => stop())
    this.listening = []
    this.close()
  }

  listen(target, name, handler, options) {
    target.addEventListener(name, handler, options)
    this.listening = [...(this.listening || []), () => target.removeEventListener(name, handler, options)]
  }

  // What is typed ------------------------------------------------------------------------------------------------------

  // A name typed and not picked is no answer: the form says so instead of sending it as nobody, or as somebody else.
  // A whole e-mail or an @handle is one, where the field itself is sent.
  check() {
    const { value, name } = this.inputTarget
    const answers = this.freeValue || this.modeValue === "email" || this.modeValue === "both" || (name && value.includes("@"))
    this.inputTarget.setCustomValidity(this.picked || !value.trim() || answers ? "" : this.pickValue)
  }

  // Left with the whole name of one of the page's people: that person. Not so for the site's: it shows only some, and
  // another may have the same name.
  settle() {
    if (this.picked || this.freeValue || this.hasUrlValue || !this.text) return
    const same = (this.select ? this.options : this.itemsValue).filter((person) => plain(person.name) === this.text && !taken(person))
    if (same.length !== 1) return
    this.close()
    this.put(same[0])
    this.tell(same[0])
  }

  typed() {
    this.check()
    this.waiting = this.eager = false
    clearTimeout(this.timer)
    this.asking?.abort()
    const text = this.text
    if (text.length < this.minValue || this.wholeEmail) return this.close()
    if (!this.hasUrlValue) return this.show(this.here(text))
    if (this.answers.get(text)?.length) return this.show(this.answers.get(text))
    this.waiting = true
    this.timer = setTimeout(() => this.ask(text), 200)
  }

  focused() {
    if (this.select && !this.picked) this.typed()
  }

  async ask(text) {
    this.asking = new AbortController()
    const url = new URL(this.urlValue, window.location.origin)
    url.searchParams.set("q", text)
    try {
      const response = await fetch(url, { headers: { Accept: "application/json" }, signal: this.asking.signal })
      if (!response.ok) return this.close()
      const people = await response.json()
      this.answers.set(text, people)
      if (!people.length && this.modeValue === "email") return this.close() // an e-mail with no account yet
      if (this.text === text && !this.picked && this.element.contains(document.activeElement)) this.show(people)
    } catch (error) {
      if (error.name !== "AbortError") this.close() // no network: the field still takes what is typed
    }
  }

  get text() {
    return plain(this.typedText).replace(/^@/, "")
  }

  get typedText() {
    if (!this.linesValue) return this.inputTarget.value
    const [start, end] = this.line
    return this.inputTarget.value.slice(start, end)
  }

  // Where the line being typed starts and ends.
  get line() {
    const { value, selectionStart } = this.inputTarget
    const end = value.indexOf("\n", selectionStart)
    return [value.lastIndexOf("\n", selectionStart - 1) + 1, end < 0 ? value.length : end]
  }

  // A whole e-mail (or one on its way) is not looked up by name; where the list goes by e-mail, only a whole one is.
  get wholeEmail() {
    const typed = this.typedText.trim()
    const whole = /^\S+@\S+\.\S+$/.test(typed)
    if (this.modeValue === "email") return !whole
    return /\S@/.test(typed) && !(this.modeValue === "both" && whole)
  }

  // The people in the page: with every word typed, the ones that start with it first; else one letter away.
  here(text) {
    const people = this.select ? this.options : this.itemsValue
    if (text === "") return people
    const words = text.split(" ")
    const known = people.map((person) => ({ person, has: plain(`${person.name} ${person.line || ""}`) }))
    const rank = ({ has }) => has.startsWith(text) ? 0 : ` ${has}`.includes(` ${text}`) ? 1 : 2
    const found = known.filter(({ has }) => words.every((word) => has.includes(word)))
    if (found.length || text.length < ALIKE) return found.sort((a, b) => rank(a) - rank(b)).map(({ person }) => person)
    const near = known.map(({ person }) => ({ person, away: lettersAway(text, plain(person.name)) }))
    return near.filter(({ away }) => away <= (text.length < 8 ? 1 : 2)).sort((a, b) => a.away - b.away).map(({ person }) => person)
  }

  // The list -----------------------------------------------------------------------------------------------------------

  show(people) {
    if (this.freeValue && !people.length) return this.close()
    this.answered = this.text
    this.people = this.select ? people : people.slice(0, SHOWN)
    this.listTarget.replaceChildren(...(this.people.length ? this.people.map((person, at) => this.row(person, at)) : [this.nobody()]))
    this.activate(this.freeValue ? -1 : this.people.findIndex((person) => !taken(person)))
    this.statusTarget.textContent = this.people.length ? this.foundValue.replace("%{count}", this.people.length) : this.emptyValue
    if (!this.open) {
      this.listTarget.hidden = false
      this.listTarget.showPopover?.()
      this.inputTarget.setAttribute("aria-expanded", "true")
      this.makeRoom()
    }
    this.place()
    const first = this.eager && this.people[this.at]
    this.waiting = this.eager = false
    if (first) this.pick(first)
  }

  close() {
    if (!this.hasListTarget || !this.open) return
    if (this.listTarget.showPopover && this.listTarget.matches(":popover-open")) this.listTarget.hidePopover()
    this.listTarget.hidden = true
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.inputTarget.removeAttribute("aria-activedescendant")
    this.statusTarget.textContent = ""
  }

  get open() {
    return !this.listTarget.hidden
  }

  row(person, at) {
    const row = element("button", "pk-row")
    row.type = "button"
    row.tabIndex = -1
    row.id = `${this.listTarget.id}_${at}`
    row.dataset.at = at
    row.dataset.person = person.id
    row.setAttribute("role", "option")
    if (taken(person)) row.setAttribute("aria-disabled", "true")
    const words = element("span", "pk-words")
    words.append(element("b", "", person.name))
    if (person.line) words.append(element("small", "", person.line))
    row.append(face(person), words)
    if (person.note) row.append(element("em", "", person.note))
    return row
  }

  nobody() {
    return element("p", "pk-nobody", this.emptyValue)
  }

  activate(at) {
    this.at = at
    this.listTarget.querySelectorAll(".pk-row").forEach((row, index) => row.setAttribute("aria-selected", String(index === at)))
    const row = this.listTarget.querySelectorAll(".pk-row")[at]
    if (!row) return this.inputTarget.removeAttribute("aria-activedescendant")
    this.inputTarget.setAttribute("aria-activedescendant", row.id)
    row.scrollIntoView({ block: "nearest" })
  }

  // Under the field, as wide as it or as a row needs. With little room there (the end of the screen, a phone's
  // keyboard) the page first moves up; only at the end of a page does the list go over the field.
  room() {
    const field = this.linesValue ? this.lineBox : this.inputTarget.getBoundingClientRect()
    const seen = window.visualViewport
    const top = seen ? seen.offsetTop : 0
    const bottom = top + (seen ? seen.height : window.innerHeight)
    return { field, below: bottom - field.bottom - 14, above: field.top - top - 14 }
  }

  get lineBox() {
    const box = this.inputTarget.getBoundingClientRect()
    const style = getComputedStyle(this.inputTarget)
    const height = parseFloat(style.lineHeight) || parseFloat(style.fontSize) * 1.5
    const before = this.inputTarget.value.slice(0, this.inputTarget.selectionStart).split("\n").length - 1
    const top = box.top + parseFloat(style.paddingTop) + before * height - this.inputTarget.scrollTop
    return { left: box.left, width: box.width, top, bottom: Math.min(top + height, box.bottom) }
  }

  // In a window over the page (Add player) the page behind does not move the field.
  get inWindow() {
    for (let box = this.element; box; box = box.parentElement) if (getComputedStyle(box).position === "fixed") return true
    return Boolean(this.element.closest("dialog"))
  }

  makeRoom() {
    const { below, above } = this.room()
    const wanted = Math.min(HEIGHT, this.listTarget.scrollHeight + 2) - below
    const page = document.scrollingElement
    const left = this.inWindow ? 0 : page.scrollHeight - page.clientHeight - page.scrollTop
    const move = Math.max(0, Math.min(wanted, left, above - TOP_BAR))
    this.over = below + move < 170 && above > below + move
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (move > 0 && !this.over) window.scrollBy({ top: move, behavior: still ? "auto" : "smooth" })
  }

  place() {
    if (!this.hasListTarget || !this.open) return
    const { field, below, above } = this.room()
    const screen = document.documentElement.clientWidth
    const width = Math.min(Math.max(field.width, 340), screen - 32)
    const style = this.listTarget.style
    style.width = `${width}px`
    style.left = `${Math.max(16, Math.min(field.left, screen - width - 16))}px`
    style.maxHeight = `${Math.max(110, Math.min(HEIGHT, this.over ? above : below))}px`
    style.top = this.over ? `${field.top - 6 - this.listTarget.offsetHeight}px` : `${field.bottom + 6}px`
  }

  key(event) {
    if (event.isComposing) return
    if (event.key === "Enter") return this.enter(event)
    if (!this.open) {
      if (event.key === "ArrowDown") this.typed()
      return
    }
    if (event.key === "Escape") {
      event.preventDefault()
      event.stopPropagation() // a window around it stays open
      this.close()
    } else if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      this.move(event.key === "ArrowDown" ? 1 : -1)
    }
  }

  // A name still to be picked is never sent by Enter; a whole e-mail or an @handle is. The list may still be the one of
  // the letters before: then Enter waits for the new one and takes its first.
  enter(event) {
    const person = this.open && this.answered === this.text && this.people[this.at]
    if (person) this.pick(person)
    if (this.freeValue) return person ? event.preventDefault() : this.close()
    this.eager = !person && this.waiting && !this.inputTarget.value.includes("@")
    if (person || (this.inputTarget.value.trim() && !this.inputTarget.value.includes("@")) || this.select) event.preventDefault()
  }

  move(step) {
    let at = this.at < 0 && step < 0 ? 0 : this.at
    for (let tries = 0; tries < this.people.length; tries++) {
      at = (at + step + this.people.length) % this.people.length
      if (!taken(this.people[at])) return this.activate(at)
    }
  }

  tapped(event) {
    const row = event.target.closest(".pk-row")
    const person = row && this.people[row.dataset.at]
    if (person && !taken(person)) this.pick(person)
  }

  // The one picked -----------------------------------------------------------------------------------------------------

  pick(person) {
    this.close()
    if (this.linesValue) return this.write(person)
    this.put(person)
    this.againTarget.focus({ preventScroll: true })
    this.tell(person)
  }

  // The line becomes "Name @handle", and the next one is ready.
  write(person) {
    const field = this.inputTarget
    const [start, end] = this.line
    const last = end === field.value.length
    field.setRangeText(`${person.name} @${person.handle}${last ? "\n" : ""}`, start, end, "end")
    if (last) field.scrollTop = field.scrollHeight
    field.focus({ preventScroll: true })
  }

  put(person) {
    this.picked = person
    this.nameTarget.textContent = person.name
    this.faceTarget.replaceChildren(face(person))
    this.chosenTarget.hidden = false
    this.inputTarget.hidden = true
    this.inputTarget.required = false // the browser cannot ask for a field that is not seen
    if (this.hasIdTarget) this.idTarget.value = person.id
    this.check()
  }

  clear() {
    this.empty()
    this.inputTarget.focus()
    this.tell(null)
  }

  empty() {
    this.picked = null
    this.chosenTarget.hidden = true
    this.inputTarget.hidden = false
    this.inputTarget.value = ""
    this.inputTarget.required = this.required
    if (this.hasIdTarget) this.idTarget.value = ""
    this.check()
  }

  tell(person) {
    if (this.select) {
      this.select.value = person ? person.id : ""
      this.select.dispatchEvent(new Event("change", { bubbles: true }))
    }
    this.dispatch("changed", { detail: { person } })
  }

  // The page was redrawn in place: by this form's own answer, which empties the field, or by anything else, which keeps
  // the person picked.
  redrawn() {
    const { picked, sent } = this
    this.sent = false
    this.close()
    if (this.linesValue) return
    if (this.select) return this.fromSelect()
    if (sent) this.empty()
    else if (picked) this.put(picked)
  }

  // A select's people are its options; the empty one is the field's hint.
  fromSelect() {
    this.options = [...this.select.options].filter((option) => option.value)
      .map((option) => ({ id: option.value, name: option.dataset.name || option.text.trim(), line: option.dataset.line, pic: option.dataset.pic }))
    const chosen = this.options.find((person) => person.id === this.select.value)
    chosen ? this.put(chosen) : this.empty()
  }
}

// Already in: named, but not to be picked (open: it may be asked again).
function taken(person) {
  return person.note && !person.open
}

function element(tag, name, text) {
  const made = document.createElement(tag)
  if (name) made.className = name
  if (text) made.textContent = text
  return made
}

function face(person) {
  const initial = element("i", "pk-pic", [...person.name][0]?.toUpperCase())
  if (!person.pic) return initial
  const picture = element("img", "pk-pic")
  picture.addEventListener("error", () => picture.replaceWith(initial))
  Object.assign(picture, { src: person.pic, alt: "", width: 32, height: 32 })
  return picture
}

function plain(text) {
  return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[øłđðħı]/g, (letter) => PLAIN[letter]).replace(/\s+/g, " ").trim()
}

// How many letters apart the text and the start of one of the name's words are; two swapped neighbours count once.
function lettersAway(text, name) {
  const starts = [0, ...[...name].flatMap((letter, at) => letter === " " ? [at + 1] : [])]
  return Math.min(...starts.map((at) => distance(text, name.slice(at, at + text.length + 2))))
}

function distance(text, name) {
  let before = []
  let row = Array.from({ length: name.length + 1 }, (_, at) => at)
  for (let i = 1; i <= text.length; i++) {
    const line = [i]
    for (let j = 1; j <= name.length; j++) {
      const cost = text[i - 1] === name[j - 1] ? 0 : 1
      line[j] = Math.min(row[j] + 1, line[j - 1] + 1, row[j - 1] + cost)
      if (i > 1 && j > 1 && text[i - 1] === name[j - 2] && text[i - 2] === name[j - 1]) line[j] = Math.min(line[j], before[j - 2] + 1)
    }
    before = row
    row = line
  }
  return Math.min(...row)
}
