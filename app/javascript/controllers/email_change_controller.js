import { Controller } from "@hotwired/stimulus";

// The account's e-mail: the current password is asked for only once the address is another one.
export default class extends Controller {
  static targets = ["email", "password"];
  static values = { current: String };

  connect() {
    this.check();
  }

  check() {
    if (!this.hasPasswordTarget) return;
    const changed = this.emailTarget.value.trim().toLowerCase() !== this.currentValue;
    this.passwordTarget.hidden = !changed;
    this.passwordTarget.querySelector("input").required = changed;
  }
}
