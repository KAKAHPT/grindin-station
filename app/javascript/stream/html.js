// html`<b>${name}</b>`: a piece of page as text, everything put into it escaped. Only another html`` piece, raw() and
// lists of them go in as they are; null, undefined and false write nothing. Names, texts and links on the stream are
// typed by other people, so no string reaches innerHTML any other way.
class Piece {
  constructor(text) { this.text = text }
  toString() { return this.text }
}

const MARKS = { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }

const write = (value) => {
  if (value === null || value === undefined || value === false || value === true) return ""
  if (value instanceof Piece) return value.text
  if (Array.isArray(value)) return value.map(write).join("")
  return String(value).replace(/[&<>"']/g, (mark) => MARKS[mark])
}

export const html = (parts, ...values) =>
  new Piece(parts.reduce((text, part, index) => text + write(values[index - 1]) + part))

// Text this code wrote itself (a drawing), never something typed by a person.
export const raw = (text) => new Piece(text)

export const draw = (element, piece) => { element.innerHTML = write(piece) }
