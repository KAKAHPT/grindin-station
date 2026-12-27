import { Controller } from "@hotwired/stimulus";

// The bar of events per month: how many of its 24 months show (CSS, data-span). Asked again after a page is drawn in
// place, which writes the first span back.
export default class extends Controller {
  static targets = ["span", "list"];

  connect() {
    this.show();
  }

  show() {
    this.listTarget.dataset.span = this.spanTarget.value;
  }
}
