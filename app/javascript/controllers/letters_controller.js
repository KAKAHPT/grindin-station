import { Controller } from "@hotwired/stimulus";

// How many letters are written of the most there may be ("92 of 300").
export default class extends Controller {
  static targets = ["field", "written"];

  connect() {
    this.count();
  }

  count() {
    this.writtenTarget.textContent = this.writtenTarget.dataset.text.replace("{n}", this.fieldTarget.value.length);
  }
}
