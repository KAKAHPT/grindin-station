import { Controller } from "@hotwired/stimulus";

// A new password written twice: says so when the two differ, once the person leaves the second field, and stops saying
// it as soon as they are the same (owner, 2026-12-28; the page came back with both fields empty). The form does not go
// while they differ.
export default class extends Controller {
  static targets = ["first", "again", "note"];

  get differ() {
    return this.againTarget.value !== "" && this.firstTarget.value !== this.againTarget.value;
  }

  left() {
    if (this.firstTarget.value) this.show(this.differ);
  }

  typed() {
    if (!this.differ) this.show(false);
  }

  send(event) {
    if (!this.differ) return;
    event.preventDefault();
    this.show(true);
    this.againTarget.focus();
  }

  show(on) {
    this.noteTarget.hidden = !on;
    on ? this.againTarget.setAttribute("aria-invalid", "true") : this.againTarget.removeAttribute("aria-invalid");
  }
}
