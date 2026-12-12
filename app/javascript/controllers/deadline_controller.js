import { Controller } from "@hotwired/stimulus";

// Judge Center: counts down to the moment a table's time ends (round time plus its extra time). Past it, the
// element gets data-over="true" (styles show the alert) and the countdown reads the over label.
export default class extends Controller {
  static targets = ["left"];
  static values = { at: String, overLabel: String };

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

  tick() {
    const left = Math.floor((new Date(this.atValue) - Date.now()) / 1000);
    const over = left <= 0;
    this.element.dataset.over = String(over);
    if (!this.hasLeftTarget) return;

    this.leftTarget.textContent = over
      ? this.overLabelValue
      : `${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}`;
  }
}
