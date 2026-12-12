import { Controller } from "@hotwired/stimulus";

// The deck check dialog (Judge Center, 2026-12-12). The clock counts from the moment the dialog opened (kept in
// started_at, so a form drawn again with an error keeps the same start); the search hides the cards whose name does
// not match (accents and capitals ignored); Problem found makes "What was wrong" required and the button say that
// the penalty comes next.
export default class extends Controller {
  static targets = ["clock", "startedAt", "search", "none", "problem", "body", "hint", "submit"];
  static values = { optional: String, required: String };

  connect() {
    if (!this.startedAtTarget.value) this.startedAtTarget.value = new Date().toISOString();
    this.start = Date.parse(this.startedAtTarget.value) || Date.now();
    this.tick();
    this.timer = setInterval(() => this.tick(), 1000);
    this.outcome();
  }

  disconnect() {
    clearInterval(this.timer);
  }

  tick() {
    const seconds = Math.max(0, Math.floor((Date.now() - this.start) / 1000));
    this.clockTarget.textContent = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
  }

  outcome() {
    const problem = this.problemTarget.checked;
    this.element.dataset.problem = String(problem);
    this.bodyTarget.required = problem;
    if (this.hasHintTarget) this.hintTarget.textContent = problem ? this.requiredValue : this.optionalValue;
    const button = this.submitTarget;
    button.value = problem ? button.dataset.problemLabel : button.dataset.okLabel;
  }

  filter() {
    const words = this.plain(this.searchTarget.value);
    let shown = 0;
    this.element.querySelectorAll("[data-deck-group]").forEach((group) => {
      let inGroup = 0;
      group.querySelectorAll("li").forEach((row) => {
        const match = words === "" || this.plain(row.textContent).includes(words);
        row.hidden = !match;
        if (match) inGroup += 1;
      });
      group.hidden = inGroup === 0;
      shown += inGroup;
    });
    if (this.hasNoneTarget) this.noneTarget.hidden = shown > 0;
  }

  plain(text) {
    return text.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().trim();
  }
}
