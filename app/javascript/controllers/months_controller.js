import { Controller } from "@hotwired/stimulus";

// The bar of events per month: how many of its 24 months show (CSS, data-span). A page drawn in place leaves what was
// chosen (a year picked, Show all): it would write the first one back.
export default class extends Controller {
  static targets = ["span", "list"];

  connect() {
    this.show();
  }

  show() {
    this.listTarget.dataset.span = this.spanTarget.value;
  }

  keep(event) {
    if (["selected", "data-span"].includes(event.detail.attributeName)) event.preventDefault();
  }
}
