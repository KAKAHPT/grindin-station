import { Controller } from "@hotwired/stimulus"

const COOKIE = "closed_notices"

// The strip at the top of the site (shared/_site_notice). Closed once, it stays closed on this device: the server reads
// the cookie and draws the next one, if any. A page Turbo stored before that (Back) takes its own off as it is shown.
export default class extends Controller {
  static values = { id: String }

  connect() {
    if (this.closed.includes(this.idValue)) this.element.remove()
  }

  close() {
    const ids = [this.idValue, ...this.closed].slice(0, 10).join(".")
    const secure = location.protocol === "https:" ? ";secure" : ""
    document.cookie = `${COOKIE}=${ids};path=/;max-age=${90 * 24 * 3600};samesite=lax${secure}`
    this.element.remove()
  }

  get closed() {
    const pair = document.cookie.split("; ").find((cookie) => cookie.startsWith(`${COOKIE}=`))
    return pair ? pair.slice(COOKIE.length + 1).split(".") : []
  }
}
