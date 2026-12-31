import { Controller } from "@hotwired/stimulus";

// The penalty form: while the penalty is a Warning and the player already has one of the chosen category today, its line
// says so (Infractions::Repeats, one hidden line per category). Its button puts the guide's penalty in the field.
export default class extends Controller {
  static targets = ["line"];

  connect() {
    this.show();
  }

  show() {
    this.lineTargets.forEach((line) => {
      line.hidden = this.penalty.value !== "warning" || line.dataset.repeat !== this.field("category").value;
    });
  }

  change({ params }) {
    this.penalty.value = params.penalty;
    this.show();
    // The button went with its line, so the keyboard goes on from the field; on an iPhone that would open its own list.
    if (!CSS.supports("-webkit-touch-callout", "none")) this.penalty.focus({ preventScroll: true });
  }

  field(name) {
    return this.element.elements[`infraction[${name}]`];
  }

  get penalty() {
    return this.field("penalty");
  }
}
