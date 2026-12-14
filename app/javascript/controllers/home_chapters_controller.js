import { Controller } from "@hotwired/stimulus";

// The tour film's chapters under it: each chapter's bar fills while the film plays through it (data-from to data-to,
// in seconds), the ones already played stay full, the one playing is lit, and a tap on a chapter moves the film there.
export default class extends Controller {
  static targets = ["video", "chapter"];

  connect() {
    this.follow();
  }

  disconnect() {
    this.stop();
  }

  // While the film plays the bars follow it every frame; timeupdate alone moves them in jumps of a quarter second.
  run() {
    this.stop();
    const tick = () => {
      this.follow();
      this.frame = requestAnimationFrame(tick);
    };
    this.frame = requestAnimationFrame(tick);
  }

  stop() {
    if (this.frame) cancelAnimationFrame(this.frame);
    this.frame = null;
  }

  follow() {
    const now = this.hasVideoTarget ? this.videoTarget.currentTime : 0;
    this.chapterTargets.forEach((chapter, index) => {
      const from = parseFloat(chapter.dataset.from);
      const to = parseFloat(chapter.dataset.to);
      const last = index === this.chapterTargets.length - 1;
      const on = now >= from && (now < to || last);
      const part = Math.min(1, Math.max(0, (now - from) / (to - from)));
      chapter.classList.toggle("on", on);
      chapter.querySelector("button")?.setAttribute("aria-current", on ? "true" : "false");
      const bar = chapter.querySelector("[data-chapter-bar]");
      if (bar) bar.style.transform = `scaleX(${part})`;
    });
  }

  jump(event) {
    if (!this.hasVideoTarget) return;
    const chapter = event.currentTarget.closest("[data-chapter]");
    this.videoTarget.currentTime = parseFloat(chapter.dataset.from);
    this.videoTarget.play()?.catch(() => {});
    this.follow();
  }
}
