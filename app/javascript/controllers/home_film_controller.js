import { Controller } from "@hotwired/stimulus";

// A landing film (always silent: the file has no sound and the tag is muted) plays only while it is on screen and
// stops when scrolled away or when the tab is hidden, so a phone does not spend battery on a film nobody sees.
// With reduced motion it never starts by itself: it gets the player's controls and waits for a tap.
export default class extends Controller {
  connect() {
    const video = this.element;
    video.muted = true; // Safari reads the property, not only the attribute, before it lets a film start alone.
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches || !("IntersectionObserver" in window)) {
      video.controls = true;
      return;
    }
    this.visible = false;
    this.observer = new IntersectionObserver(([entry]) => {
      this.visible = entry.isIntersecting;
      this.sync();
    }, { threshold: 0.35 });
    this.observer.observe(video);
    this.onVisibility = () => this.sync();
    document.addEventListener("visibilitychange", this.onVisibility);
  }

  disconnect() {
    this.observer?.disconnect();
    if (this.onVisibility) document.removeEventListener("visibilitychange", this.onVisibility);
    this.element.pause();
  }

  sync() {
    const video = this.element;
    if (this.visible && !document.hidden) {
      video.play()?.catch(() => { video.controls = true; }); // autoplay refused (power saving): let a tap start it
    } else {
      video.pause();
    }
  }
}
