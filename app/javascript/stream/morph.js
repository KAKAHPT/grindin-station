// Turns what is on the page into the new page by changing only what is different. A field someone is typing in, the
// button under a finger and a scrolled list stay the same elements, so news from the server never disturbs them.
// data-key (or data-scroll, or a field's name) says which element is which when the ones around it come and go.
const FIELDS = ["INPUT", "SELECT", "TEXTAREA"]
const UNTOUCHED = ["password", "file"] // never written by the page

const keyOf = (node) => (node.nodeType === 1 ? node.dataset.key || node.dataset.scroll || node.getAttribute("name") || "" : "")
const kindOf = (node) => `${node.nodeName}.${node.nodeType === 1 ? (node.getAttribute("class") || "").split(" ")[0] : ""}`

const attributes = (from, to) => {
  [...from.attributes].forEach(({ name }) => { if (!to.hasAttribute(name)) from.removeAttribute(name) })
  ;[...to.attributes].forEach(({ name, value }) => {
    if (name === "value" && from === document.activeElement) return // it would change the text and drop the selection
    if (from.getAttribute(name) !== value) from.setAttribute(name, value)
  })
}

const change = (from, to) => {
  if (from.nodeType !== 1) { if (from.data !== to.data) from.data = to.data; return }
  attributes(from, to)
  if (from.nodeName !== "TEXTAREA") children(from, to)
  if (FIELDS.includes(from.nodeName) && !UNTOUCHED.includes(from.type) && from !== document.activeElement && from.value !== to.value) from.value = to.value
}

const children = (from, to) => {
  const keyed = new Map([...from.childNodes].filter(keyOf).map((node) => [keyOf(node), node]))
  let at = from.firstChild
  ;[...to.childNodes].forEach((next) => {
    const key = keyOf(next)
    let match = key ? keyed.get(key) : at
    if (key) keyed.delete(key)
    else while (match && (keyOf(match) || kindOf(match) !== kindOf(next))) match = match.nextSibling
    if (!match || match.nodeName !== next.nodeName) return from.insertBefore(next, at)
    // What stands between is gone, or comes back in its place later: the match itself is never moved.
    if (match.parentNode === from && at && at.compareDocumentPosition(match) & Node.DOCUMENT_POSITION_FOLLOWING) {
      while (at !== match) { const gone = at; at = at.nextSibling; gone.remove() }
    }
    if (match !== at) from.insertBefore(match, at)
    change(match, next)
    at = match.nextSibling
  })
  while (at) { const gone = at; at = at.nextSibling; gone.remove() }
}

export const morph = (element, piece) => {
  const page = document.createElement("template")
  page.innerHTML = piece.toString()
  children(element, page.content)
}
