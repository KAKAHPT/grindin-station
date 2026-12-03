import { Controller } from "@hotwired/stimulus";

// A note the reader can close with its ×. Remembered in this browser under its key, so a live refresh of the
// page does not bring it back; a new key (new extra time on the table) shows it again.
export default class extends Controller {
  static values = { key: String };

  connect() {
    if (this.dismissed()) this.element.remove();
  }

  close() {
    try {
      localStorage.setItem(this.storageKey, "1");
    } catch {
      // Storage blocked (private window): the note still goes away until the next refresh.
    }
    this.element.remove();
  }

  dismissed() {
    try {
      return localStorage.getItem(this.storageKey) === "1";
    } catch {
      return false;
    }
  }

  get storageKey() {
    return `dismissed:${this.keyValue}`;
  }
}
