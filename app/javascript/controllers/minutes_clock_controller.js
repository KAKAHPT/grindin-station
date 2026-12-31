import { Controller } from "@hotwired/stimulus";

// Whole minutes to or since a moment, in words ("12 min left", then "Ended 6 min ago"), as the server wrote them
// (JudgeCenterHelper#minutes_clock). Values: at (ISO time), before and after ({ zero, one, other }, with %{count}).
export default class extends Controller {
  static values = { at: String, before: Object, after: Object };

  connect() {
    this.interval = setInterval(() => this.tick(), 1000);
  }

  disconnect() {
    clearInterval(this.interval);
  }

  tick() {
    const seconds = (new Date(this.atValue) - Date.now()) / 1000;
    const left = seconds > 0 && this.beforeValue.other;
    const count = left ? Math.ceil(seconds / 60) : Math.max(0, Math.floor(-seconds / 60));
    const words = left ? this.beforeValue : this.afterValue;
    const text = ((count === 0 && words.zero) || (count === 1 && words.one) || words.other).replace("%{count}", count);
    if (this.element.textContent !== text) this.element.textContent = text;
  }
}
