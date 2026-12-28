import { Controller } from "@hotwired/stimulus";

// A row that slides sideways: data-more while there is more of it to the right, so its end can fade (the chosen filters
// on a phone; owner, 2026-12-28).
export default class extends Controller {
  connect() {
    this.sized = new ResizeObserver(() => this.look());
    this.sized.observe(this.element);
  }

  disconnect() {
    this.sized.disconnect();
  }

  look() {
    const { scrollWidth, clientWidth, scrollLeft } = this.element;
    this.element.toggleAttribute("data-more", scrollWidth - clientWidth - scrollLeft > 1);
  }
}
