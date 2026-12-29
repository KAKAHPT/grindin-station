import { Controller } from "@hotwired/stimulus"

// The tour film on the whole screen, and back. The button shows only where the browser can do it. An iPhone gives the
// whole screen to the film alone, in its own player, and stops it on the way out: it goes on playing in the page.
export default class extends Controller {
  static targets = ["button", "video"]

  connect() {
    this.buttonTarget.hidden = !(this.whole || this.videoTarget.webkitEnterFullscreen)
    this.resume = () => this.videoTarget.play()?.catch(() => {})
    this.videoTarget.addEventListener("webkitendfullscreen", this.resume)
  }

  disconnect() {
    this.videoTarget.removeEventListener("webkitendfullscreen", this.resume)
  }

  get whole() {
    return document.fullscreenEnabled && Boolean(this.element.requestFullscreen)
  }

  toggle() {
    if (document.fullscreenElement) document.exitFullscreen()
    else if (this.whole) this.element.requestFullscreen().catch(() => {})
    else this.enterPlayer()
  }

  // Refused until the film's first bytes are here.
  enterPlayer() {
    try {
      this.videoTarget.webkitEnterFullscreen()
    } catch {
      this.resume()
    }
  }
}
