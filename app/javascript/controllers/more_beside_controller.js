import { Controller } from "@hotwired/stimulus";

// A row that slides sideways: data-more while there is more of it to the right, so its end can fade (the chosen filters
// on a phone; owner, 2026-12-28).
export default class extends Controller {
  connect() {
    this.sized = new ResizeObserver(() => this.look());
    this.sized.observe(this.element);
    // A filter taken out redraws the row in place, without the mark.
    this.redrawn = () => this.look();
    document.addEventListener("turbo:morph", this.redrawn);
  }

  disconnect() {
    this.sized.disconnect();
    document.removeEventListener("turbo:morph", this.redrawn);
  }

  look() {
    const { scrollWidth, clientWidth, scrollLeft } = this.element;
    this.element.toggleAttribute("data-more", scrollWidth - clientWidth - scrollLeft > 1);
  }
}
