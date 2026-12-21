import { Controller } from "@hotwired/stimulus";

// The league player's sheet: picking a day in the date field chooses "Date…" among 1 / 3 / 7 days, so the date
// typed is the one sent (the server reads `until` only with days=date).
export default class extends Controller {
  static targets = ["preset", "dateChoice", "date"];

  pickDate() {
    if (this.dateTarget.value) this.dateChoiceTarget.checked = true;
  }
}
