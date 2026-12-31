import { Controller } from "@hotwired/stimulus"

// The TV screen: a list taller than its window climbs slowly, without stopping, and comes in again from below once its
// last line has passed. A second copy of the lines follows the first, so there is never a gap or a jump. A list that
// fits stands still. seconds: how long a line takes to climb the whole window.
// A live refresh brings the lines back as the server has them: the line at the top of the window keeps its place.
export default class extends Controller {
  static targets = ["window", "track"]
  static values = { seconds: { type: Number, default: 20 } }

  connect() {
    this.note = () => { this.seen = this.top() }
    this.again = () => this.roll(this.seen)
    document.addEventListener("turbo:before-render", this.note)
    document.addEventListener("turbo:morph", this.again)
    // The first call comes at once; the next ones when the stage changes shape (a window turned upright).
    this.observer = new ResizeObserver(() => this.resized())
    this.observer.observe(this.windowTarget)
  }

  disconnect() {
    document.removeEventListener("turbo:before-render", this.note)
    document.removeEventListener("turbo:morph", this.again)
    this.observer.disconnect()
    this.animation?.cancel()
  }

  resized() {
    if (this.windowTarget.clientHeight !== this.height) this.roll(this.top())
  }

  roll(seen) {
    this.animation?.cancel()
    this.animation = null
    this.trackTarget.querySelectorAll("[data-roll-copy]").forEach((copy) => copy.remove())
    const lines = [...this.trackTarget.children]
    this.height = this.windowTarget.clientHeight
    // A window squeezed to nothing has nothing to show, nor a time to climb it in.
    this.element.toggleAttribute("data-rolling", this.height > 0 && this.trackTarget.offsetHeight > this.height + 1)
    if (!this.element.hasAttribute("data-rolling")) return

    const gap = parseFloat(getComputedStyle(this.trackTarget).rowGap) || 0
    this.loop = this.trackTarget.offsetHeight + gap
    this.trackTarget.append(...this.fill(lines), ...lines.map((line) => this.copy(line)))
    const duration = (this.loop / this.height) * this.secondsValue * 1000
    // Whoever asked for less motion gets one line at a time, with nothing moving in between.
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    const easing = still ? `steps(${Math.round(this.loop / (lines[0].offsetHeight + gap))})` : "linear"
    this.animation = this.trackTarget.animate(
      [{ transform: "translateY(0)" }, { transform: `translateY(${-this.loop}px)` }],
      { duration, easing, iterations: Infinity }
    )
    this.animation.currentTime = (this.offset(seen, lines) / this.loop) * duration
  }

  // A last row with free places is filled, so the copy starts on a row of its own.
  fill(lines) {
    const columns = lines.filter((line) => line.offsetTop === lines[0].offsetTop).length
    const free = (columns - (lines.length % columns)) % columns
    return Array.from({ length: free }, () => {
      const blank = document.createElement(lines[0].tagName)
      blank.dataset.rollCopy = "blank"
      blank.setAttribute("aria-hidden", "true")
      blank.style.visibility = "hidden"
      return blank
    })
  }

  copy(line) {
    const copy = line.cloneNode(true)
    ;[copy, ...copy.querySelectorAll("[id]")].forEach((part) => part.removeAttribute("id"))
    copy.classList.remove("screen-in")
    copy.dataset.rollCopy = "line"
    copy.setAttribute("aria-hidden", "true")
    copy.inert = true
    return copy
  }

  // Where the list is: the lines from the first one in the window on, and how far above its edge that one starts.
  top() {
    if (!this.animation) return null
    const progress = (this.animation.currentTime / this.animation.effect.getTiming().duration) % 1
    const gone = progress * this.loop
    const lines = [...this.trackTarget.children].filter((line) => !line.dataset.rollCopy)
    const first = lines.findIndex((line) => line.offsetTop + line.offsetHeight > gone)
    const from = first < 0 ? 0 : first
    return { ids: [...lines.slice(from), ...lines.slice(0, from)].map((line) => line.id),
             above: first < 0 ? 0 : gone - lines[from].offsetTop }
  }

  // The first of those lines that is still there takes the place the top one had.
  offset(seen, lines) {
    const line = seen?.ids.map((id) => lines.find((one) => one.id === id)).find(Boolean)
    return line ? (line.offsetTop + seen.above + this.loop) % this.loop : 0
  }
}
