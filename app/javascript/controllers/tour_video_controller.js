import { Controller } from "@hotwired/stimulus";

// Landing, how it works: two recorded films of the site, the organizer's and the player's (each a computer and a
// phone version, picked by the video's sources). The two buttons (shown only with JavaScript) swap them; the picked
// film starts from the beginning and the other stops.
// With reduced motion the picked film waits for its play button.
export default class extends Controller {
  static targets = ["video", "modes"];

  connect() {
    this.modesTarget.hidden = false;
  }

  pick(event) {
    const side = event.currentTarget.dataset.side;
    this.modesTarget.querySelectorAll("button").forEach((button) => button.setAttribute("aria-pressed", button.dataset.side === side));
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.videoTargets.forEach((video) => {
      const on = video.dataset.side === side;
      video.hidden = !on;
      if (!on) return video.pause();
      video.currentTime = 0;
      if (!still) video.play().catch(() => {});
    });
  }
}
