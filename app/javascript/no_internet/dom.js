// Pieces of the emergency page, in the site's own classes. Names come from people: always text, never HTML.

// The look of PaletteHelper#button_classes and #icon.
const BUTTON = "btn inline-flex items-center justify-center gap-2 rounded-md whitespace-nowrap font-display font-semibold tracking-[0.01em]"
const SIZES = { md: "h-11 px-4 text-[13px]", sm: "h-8 px-3 text-[12px]" }
const SVG = "http://www.w3.org/2000/svg"
let icons = ""

export function useIcons(address) {
  icons = address
}

// h("p", { class: "x", key: "name", onclick: press }, "words", node, null). key: finds the element again after the
// screen is drawn anew, so the keyboard stays where it was (draw).
export function h(tag, attributes = {}, ...children) {
  const element = document.createElement(tag)
  for (const [name, value] of Object.entries(attributes)) {
    if (value == null || value === false) continue
    if (name.startsWith("on")) element.addEventListener(name.slice(2), value)
    else if (name === "key") element.dataset.key = value
    else if (name === "value") element.value = value
    else element.setAttribute(name, value === true ? "" : value)
  }
  element.append(...children.flat(Infinity).filter((child) => child != null && child !== false))
  return element
}

export function icon(name, look = "") {
  const svg = document.createElementNS(SVG, "svg")
  svg.setAttribute("class", `inline-block size-[1em] shrink-0 align-[-0.125em] ${look}`.trim())
  svg.setAttribute("fill", "currentColor")
  svg.setAttribute("aria-hidden", "true")
  const use = document.createElementNS(SVG, "use")
  use.setAttribute("href", `${icons}#${name}`)
  svg.append(use)
  return svg
}

export function buttonLook(kind, size = "md", extra = "") {
  return `${BUTTON} ${SIZES[size]} btn-${kind} ${extra}`.trim()
}

export function button(kind, words, onclick, { size = "md", look = "", ...attributes } = {}) {
  return h("button", { type: "button", class: buttonLook(kind, size, look), onclick, ...attributes }, words)
}

export function link(kind, words, href, { size = "md", look = "", ...attributes } = {}) {
  return h("a", { class: buttonLook(kind, size, look), href, ...attributes }, words)
}

// Where the keyboard goes when what it pressed is not there any more: a result given leads to its Change button.
const AFTER = [[/^ok_/, "change_"], [/^no_/, "draw_"]]
// What was pressed, while it cannot hold the keyboard because the work is being done.
let pressed = null

// Puts a new drawing in the place of the old one. The page keeps its scroll, the keyboard its element and its cursor.
export function draw(place, ...drawing) {
  const active = document.activeElement
  const mine = place.contains(active)
  const key = mine ? active.dataset.key : active === document.body && pressed?.place === place ? pressed.key : null
  const cursor = mine && active instanceof HTMLInputElement ? [active.selectionStart, active.selectionEnd] : null
  place.replaceChildren(...drawing.flat(Infinity).filter((child) => child != null && child !== false))
  if (pressed?.place === place) pressed = null
  if (!key) return

  const names = [key, ...AFTER.filter(([start]) => start.test(key)).map(([start, next]) => key.replace(start, next))]
  const again = names.map((name) => place.querySelector(`[data-key="${CSS.escape(name)}"]`)).find(Boolean)
  if (again?.disabled) pressed = { place, key }
  again?.focus({ preventScroll: true })
  if (cursor && again instanceof HTMLInputElement && again.type !== "file") again.setSelectionRange(...cursor)
}

// A question over the page: resolves true or false. Escape and a press outside are a no.
export function ask({ title, text, yes, no, kind = "primary" }) {
  return new Promise((resolve) => {
    const answer = (value) => { dialog.returnValue = value ? "yes" : ""; dialog.close() }
    const dialog = h("dialog", { class: "ni-ask card", "aria-labelledby": "ni_ask_title" },
      h("h2", { id: "ni_ask_title" }, title),
      [text].flat().filter(Boolean).map((line) => h("p", {}, line)),
      h("div", { class: "ni-ask-acts" },
        button("ghost", no, () => answer(false)),
        button(kind, yes, () => answer(true))))
    dialog.addEventListener("click", (event) => { if (event.target === dialog) answer(false) })
    dialog.addEventListener("close", () => { dialog.remove(); resolve(dialog.returnValue === "yes") })
    document.body.append(dialog)
    dialog.showModal()
  })
}
