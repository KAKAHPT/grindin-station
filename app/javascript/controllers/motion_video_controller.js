import { Controller } from "@hotwired/stimulus";

// A looping video that plays by itself (autoplay muted loop): for a visitor who asked for reduced motion it stops on
// its first frame and waits for the play button instead.
export default class extends Controller {
  connect() {
    if (!window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    this.element.autoplay = false;
    this.element.pause();
    this.element.currentTime = 0;
  }
}
