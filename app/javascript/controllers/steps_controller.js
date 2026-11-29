import { Controller } from "@hotwired/stimulus";

// The landing's four "seats" steps on one line: pointing at, focusing or tapping a name shows that step's text
// and hides the others. Without JavaScript the four texts are all listed.
export default class extends Controller {
  static targets = ["tab", "text"];

  connect() {
    this.element.classList.add("steps-on");
    this.show(0);
  }

  pick(event) {
    this.show(this.tabTargets.indexOf(event.currentTarget));
  }

  show(index) {
    this.tabTargets.forEach((tab, i) => tab.setAttribute("aria-pressed", i === index));
    this.textTargets.forEach((text, i) => text.classList.toggle("step-on", i === index));
  }
}
