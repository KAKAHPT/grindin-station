import { Controller } from "@hotwired/stimulus";
import { drawFace, faceOf } from "controllers/clock_face";

export default class extends Controller {
  static values = { startedAt: String, finishedAt: String, roundTime: Number, finishedLabel: String,
    extra: Number, follow: String, extraLabel: String, overLabel: String };
  connect() {
    this.fullscreen = false;
    // Someone else's change refreshes the page in place: a clock filling the screen stays so.
    this.keepFull = (event) => {
      if (this.fullscreen && event.target === this.element && event.detail.attributeName === "class") event.preventDefault();
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keepFull);
    this.render();
  }

  disconnect() {
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepFull);
    clearInterval(this.interval);
  }

  // A live refresh morphs the attribute in place without reconnecting: closing the round must stop the clock.
  finishedAtValueChanged() {
    if (this.finishedAtValue !== "" && this.fullscreen) this.setFullscreen(false);
    this.render();
  }

  // The same when it goes straight to the next round: the clock counts from the new start.
  startedAtValueChanged() {
    this.render();
  }

  render() {
    clearInterval(this.interval);
    const started_at = new Date(this.startedAtValue);
    if (this.finishedAtValue == "") {
      this.updateTimer(started_at);
      this.interval = setInterval(() => {
        this.updateTimer(started_at);
      }, 1000);
    } else {
      const finished_at = new Date(this.finishedAtValue);
      const ellapsed = ~~((finished_at - started_at) / 1000);
      const minutes = ~~(ellapsed / 60);
      const seconds = Math.abs(ellapsed % 60);

      this.element.innerHTML = `
        <svg class="w-2.5 h-2.5 me-1.5" aria-hidden="true" xmlns="http://www.w3.org/2000/svg" fill="currentColor" viewBox="0 0 20 20">
          <path d="M10 0a10 10 0 1 0 10 10A10.011 10.011 0 0 0 10 0Zm3.982 13.982a1 1 0 0 1-1.414 0l-3.274-3.274A1.012 1.012 0 0 1 9 10V6a1 1 0 0 1 2 0v3.586l2.982 2.982a1 1 0 0 1 0 1.414Z"/>
        </svg>
        ${this.finishedLabelValue.replace("%{time}", `${minutes}:${seconds < 10 ? "0" + seconds : seconds}`)}
        `;
    }
  }

  updateTimer(started_at) {
    const ellapsed = ~~((Date.now() - started_at) / 1000);
    const face = this.roundTimeValue == 0 ? faceOf(Math.max(ellapsed, 0)) : faceOf(this.roundTimeValue - ellapsed, this.extra);
    drawFace(this.element, face, { extra: this.extraLabelValue, over: this.overLabelValue });
  }

  // The table's extra time, in seconds. The banner's clock reads it off the table under it (follow), which changes by
  // itself when a judge gives time.
  get extra() {
    const table = this.followValue && document.querySelector(this.followValue);
    return table ? Number(table.dataset.roundTimerExtraValue || 0) : this.extraValue;
  }

  toggleFullscreen() {
    if (this.finishedAtValue !== "") {
      return;
    }
    this.setFullscreen(!this.fullscreen);
  }

  setFullscreen(on) {
    this.fullscreen = on;
    if (this.fullscreen) {
      this.element.classList.remove("cursor-zoom-in", "inline-flex");
      this.element.classList.add(
        "cursor-zoom-out",
        "fixed",
        "inset-0",
        "z-50",
        "bg-black",
        "font-black",
        "text-[392px]",
        "text-accent",
        "text-center",
        "font-mono",
        "flex",
        "justify-center",
      );
    } else {
      this.element.classList.remove(
        "cursor-zoom-out",
        "fixed",
        "inset-0",
        "z-50",
        "bg-black",
        "font-black",
        "text-[392px]",
        "text-accent",
        "text-center",
        "font-mono",
        "flex",
        "justify-center",
      );
      this.element.classList.add("cursor-zoom-in", "inline-flex");
    }
  }
}
