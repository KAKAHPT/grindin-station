import { Controller } from "@hotwired/stimulus";
import { digits, drawFace, faceOf } from "controllers/clock_face";

// Big-screen countdown and a league table's clock: computed from the client clock; once time is up, the table's extra time
// if it has some, then Overtime, counting up. On the TV
// screen the time and the line under it are apart (targets): the line says which of the two it is.
export default class extends Controller {
  static values = { startedAt: String, minutes: Number, extra: Number, roundLabel: String, extraLabel: String, overLabel: String };
  static targets = ["time", "word"];

  connect() {
    this.startedAtMs = new Date(this.startedAtValue).getTime();
    this.tick();
    this.interval = setInterval(() => this.tick(), 1000);
  }

  disconnect() {
    clearInterval(this.interval);
  }

  tick() {
    const elapsed = Math.floor((Date.now() - this.startedAtMs) / 1000);
    const face = faceOf(this.minutesValue * 60 - elapsed, this.extraValue);
    if (!this.hasTimeTarget) return drawFace(this.element, face, { extra: this.extraLabelValue, over: this.overLabelValue });
    const over = face.phase === "over";
    this.timeTarget.textContent = digits(face.seconds);
    this.wordTarget.textContent = over ? this.overLabelValue : this.roundLabelValue;
    [this.timeTarget, this.wordTarget].forEach((element) => element.classList.toggle("clk-over", over));
  }
}
