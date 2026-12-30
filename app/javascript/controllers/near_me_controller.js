import { Controller } from "@hotwired/stimulus"

const ANY = "any"
const USUAL = "100"
const BLOCKED = 1 // GeolocationPositionError.PERMISSION_DENIED

// Near me in the filter bar (shared/_near_field). Turning it on asks the browser where it is, keeps that for an hour
// in a cookie, rounded to about a kilometre, and sends the filters nearest first; turning it off, there or by its chip,
// forgets it. Sort by: Distance turns it on too, at any distance.
export default class extends Controller {
  static targets = ["switch", "distance", "help"]
  static values = { lost: Boolean, help: String, asking: String, blocked: String, failed: String }

  connect() {
    this.form = this.element.closest("form")
    this.sorted = this.sorted.bind(this)
    this.form.addEventListener("change", this.sorted, true)
    this.look()
  }

  disconnect() {
    this.asking = null
    this.form.removeEventListener("change", this.sorted, true)
  }

  // Every time the page is drawn, again when another filter was answered.
  async look() {
    if (this.asking) return this.show(true, this.askingValue)
    const on = this.switchTarget.checked
    if (this.on && !on && !this.lostValue) this.forget()
    this.on = on
    if (on) this.tried = false
    // An address that asks for it when the place is no longer kept: once, and only if the browser would not ask.
    if (!this.lostValue || this.tried) return
    this.tried = true
    const allowed = await navigator.permissions?.query({ name: "geolocation" }).catch(() => null)
    if (allowed?.state === "granted" && this.lostValue && !this.asking && this.element.isConnected) {
      this.turnOn(this.distanceTarget.value, new URLSearchParams(location.search).get("sort"))
    }
  }

  // The copy of the page that Back shows is not asking for anything.
  rest() {
    if (this.asking) this.show(false, this.helpValue)
  }

  toggle() {
    if (this.switchTarget.checked) this.turnOn(this.distanceTarget.value)
    else this.turnOff()
  }

  // Before the select's own submit: without the place there is no distance to sort by, so until it comes the select
  // stays on the order of the list on the page.
  sorted(event) {
    if (event.target !== this.sort) return
    const order = event.target.value
    if (this.asking) this.asking.sort = order
    if (order !== "near" || (this.switchTarget.checked && !this.asking)) return
    event.stopPropagation()
    this.sortAsDrawn()
    if (!this.asking) this.turnOn(ANY)
  }

  async turnOn(distance, sort = "near") {
    const request = this.asking = { sort }
    this.show(true, this.askingValue)
    const problem = await this.findPlace(request)
    if (this.asking !== request) return
    this.asking = null
    if (problem) return this.show(false, problem, true)
    this.on = true
    this.show(true, this.helpValue)
    this.distanceTarget.disabled = false
    this.distanceTarget.value = distance || USUAL
    if (this.sort && request.sort) this.sort.value = request.sort
    this.form.requestSubmit()
  }

  turnOff() {
    const nothingSent = this.asking
    this.asking = null
    this.on = false
    this.forget()
    this.distanceTarget.disabled = true
    if (nothingSent) return this.show(false, this.helpValue)
    if (this.sort?.value === "near") this.sort.selectedIndex = 0
    this.form.requestSubmit()
  }

  // Writes the cookie; the words for the person when it could not.
  findPlace(request) {
    return new Promise((done) => {
      if (!navigator.geolocation) return done(this.failedValue)
      navigator.geolocation.getCurrentPosition(({ coords }) => {
        if (this.asking !== request) return done(null)
        const place = `${coords.latitude.toFixed(2)}_${coords.longitude.toFixed(2)}`
        this.write(place, 3600)
        done(document.cookie.includes(`near_me=${place}`) ? null : this.failedValue)
      }, (error) => done(error.code === BLOCKED ? this.blockedValue : this.failedValue),
      { enableHighAccuracy: false, timeout: 15000, maximumAge: 600000 })
    })
  }

  forget() {
    this.write("", 0)
  }

  write(value, seconds) {
    const secure = location.protocol === "https:" ? "; Secure" : ""
    document.cookie = `near_me=${value}; Path=/; Max-Age=${seconds}; SameSite=Lax${secure}`
  }

  show(on, text, problem = false) {
    this.switchTarget.checked = on
    this.helpTarget.textContent = text
    this.helpTarget.toggleAttribute("data-problem", problem)
  }

  sortAsDrawn() {
    this.sort.selectedIndex = Math.max(0, [...this.sort.options].findIndex((option) => option.defaultSelected))
  }

  get sort() {
    return this.form.elements.namedItem("sort")
  }
}
