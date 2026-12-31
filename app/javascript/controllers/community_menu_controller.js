import { Controller } from "@hotwired/stimulus";

// The menu of a player on the Community page: Invite to an event shows the events, beside the menu on a computer and in
// place of its lines on a phone (application.css, data-events). Opened again, it starts from its lines.
export default class extends Controller {
  static targets = ["panel", "opener"];

  toggle() {
    this.show(!this.panelTarget.hasAttribute("data-events"));
  }

  reset() {
    this.show(false);
  }

  show(events) {
    this.panelTarget.toggleAttribute("data-events", events);
    this.openerTarget.setAttribute("aria-expanded", String(events));
  }
}
