import { Controller } from "@hotwired/stimulus";

// Judge Center: how long a call has waited (m:ss, counting up) and, for a call nobody took yet, how long until it
// leaves the queue, with a bar that empties. Values: since (ISO time the count starts), window (seconds, 0 for none).
export default class extends Controller {
  static targets = ["elapsed", "left", "bar"];
  static values = { since: String, window: Number };

  connect() {
    this.tick();
    this.interval = setInterval(() => this.tick(), 1000);
    // A live refresh writes the server's text back (0:00); the real time goes back in before the page is painted.
    this.retick = () => this.tick();
    document.addEventListener("turbo:morph", this.retick);
  }

  disconnect() {
    clearInterval(this.interval);
    document.removeEventListener("turbo:morph", this.retick);
  }

  sinceValueChanged() {
    this.tick();
  }

  tick() {
    const elapsed = Math.max(0, Math.floor((Date.now() - new Date(this.sinceValue)) / 1000));
    if (this.hasElapsedTarget) this.elapsedTarget.textContent = this.clock(elapsed);
    if (!this.windowValue) return;

    const left = Math.max(0, this.windowValue - elapsed);
    if (this.hasLeftTarget) this.leftTarget.textContent = this.clock(left);
    if (this.hasBarTarget) this.barTarget.style.width = `${(left / this.windowValue) * 100}%`;
  }

  clock(seconds) {
    return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
  }
}
