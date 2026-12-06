import { Controller } from "@hotwired/stimulus"

// Opens the link in its own window (the organizer's Open clock): one to drag to a second monitor or a TV.
// With a mouse the window keeps the link's name, so a later click loads the clock in that same window (it may sit on
// the TV) and brings it to the front. On a touch screen (iPhone, iPad) the window is a browser tab, and Safari loaded
// a second tap into the old named tab behind the page, so nothing seemed to open (owner, 2026-12-06): there every tap
// closes the clock tab it opened before and opens a fresh one, which comes to the front.
// A blocked popup falls back to the link's own target.
let touchClock = null

export default class extends Controller {
  open(event) {
    const touch = window.matchMedia("(pointer: coarse)").matches
    if (touch && touchClock && !touchClock.closed) touchClock.close()
    const target = touch ? "_blank" : (this.element.target || "_blank")
    const opened = window.open(this.element.href, target, "popup,width=1280,height=720")
    if (!opened) return
    event.preventDefault()
    if (touch) touchClock = opened
    else opened.focus()
  }
}
