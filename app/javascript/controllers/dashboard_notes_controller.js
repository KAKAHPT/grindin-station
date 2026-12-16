import { Controller } from "@hotwired/stimulus";

// The dashboard's notices bar (owner's option A, 2026-12-16): two halves, Needs you and What happened. A tap opens
// that half's list under the bar and closes the other; a second tap closes it. The open half is data-open on the bar's
// section (CSS shows its list); the halves are drawn again by the dismiss streams, so each new one is told whether it
// is open (halfTargetConnected).
export default class extends Controller {
  static targets = ["half"];

  toggle(event) {
    const half = event.currentTarget.dataset.notesHalf;
    this.open(this.element.dataset.open === half ? null : half);
  }

  open(half) {
    if (half) this.element.dataset.open = half;
    else delete this.element.dataset.open;
    this.halfTargets.forEach((button) => this.mark(button));
  }

  halfTargetConnected(button) {
    // A half redrawn empty while open (its last notice dismissed): its list closes with it.
    if (button.dataset.empty !== undefined && this.element.dataset.open === button.dataset.notesHalf) {
      delete this.element.dataset.open;
      this.halfTargets.forEach((other) => this.mark(other));
    }
    this.mark(button);
  }

  mark(button) {
    button.setAttribute("aria-expanded", String(this.element.dataset.open === button.dataset.notesHalf));
  }
}
