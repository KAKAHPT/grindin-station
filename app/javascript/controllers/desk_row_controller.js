import { Controller } from "@hotwired/stimulus"

// A group of /events as one sliding row on a computer (1280 px and up; owner's pick A, 2026-12-15): the round
// arrows over the row's ends move it by a screenful and hide at its ends. Below 1280 px the arrows are hidden (CSS)
// and the track is the phone's slide or the grid, so nothing here moves anything.
export default class extends Controller {
  static targets = ["track", "back", "more"]

  connect() {
    this.update = this.update.bind(this)
    window.addEventListener("resize", this.update)
    document.addEventListener("turbo:morph", this.update)
    this.update()
  }

  disconnect() {
    window.removeEventListener("resize", this.update)
    document.removeEventListener("turbo:morph", this.update)
  }

  back() { this.move(-1) }

  more() { this.move(1) }

  move(direction) {
    const track = this.trackTarget
    const smooth = !matchMedia("(prefers-reduced-motion: reduce)").matches
    track.scrollBy({ left: direction * track.clientWidth * 0.98, behavior: smooth ? "smooth" : "auto" })
  }

  // Each arrow is enabled only while there is something on its side.
  update() {
    if (!this.hasTrackTarget) return
    const track = this.trackTarget
    const end = track.scrollWidth - track.clientWidth
    if (this.hasBackTarget) this.backTarget.disabled = track.scrollLeft <= 1
    if (this.hasMoreTarget) this.moreTarget.disabled = track.scrollLeft >= end - 1
  }
}
