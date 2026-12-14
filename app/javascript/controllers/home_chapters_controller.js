import { Controller } from "@hotwired/stimulus";

// The tour film's chapters beside it: the chapter being played is lit as the film runs, and a tap on a chapter
// moves the film there. Each chapter carries its start in seconds (data-from).
export default class extends Controller {
  static targets = ["video", "chapter"];

  connect() {
    this.follow();
  }

  follow() {
    const now = this.hasVideoTarget ? this.videoTarget.currentTime : 0;
    let current = this.chapterTargets[0];
    this.chapterTargets.forEach((chapter) => {
      if (now >= parseFloat(chapter.dataset.from)) current = chapter;
    });
    this.chapterTargets.forEach((chapter) => {
      const on = chapter === current;
      chapter.classList.toggle("on", on);
      chapter.querySelector("button")?.setAttribute("aria-current", on ? "true" : "false");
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
