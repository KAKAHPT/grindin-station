import { Controller } from "@hotwired/stimulus";

// The deck check dialog (Judge Center, 2026-12-12). The clock counts from the moment the dialog opened (kept in
// started_at, so a form drawn again with an error keeps the same start); the search hides the cards whose name does
// not match (accents and capitals ignored). Each card has a box to tick and "Only the missing ones" hides the ticked,
// but a search always looks through the whole list. The ticks stay on this device until the check is saved, so closing
// the window by mistake loses nothing (KEPT_FOR is how long a check left halfway is remembered): the clock goes on
// with them from where it was, without the time the window was closed. Problem found makes
// "What was wrong" required and the button say that the penalty comes next. The minutes the table gets back follow the
// clock, with the few extra ones, until the judge types a number; the switch beside them says whether it gets any.
const PREFIX = "grindin:deck-check:";
const KEPT_FOR = 24 * 60 * 60 * 1000;
// The player's sheet, or the penalty form after a problem.
const SAVED = /\/judge_sheets\/|\/infractions?\/new/;

export default class extends Controller {
  static targets = ["clock", "startedAt", "search", "none", "problem", "body", "hint", "submit",
                    "list", "card", "ticked", "missing", "all", "minutes", "give", "line"];
  static values = { optional: String, required: String };

  connect() {
    const kept = this.hasListTarget ? this.recall() : 0;
    if (!this.startedAtTarget.value) this.startedAtTarget.value = new Date(Date.now() - kept).toISOString();
    this.start = Date.parse(this.startedAtTarget.value) || Date.now();
    this.tick();
    this.timer = setInterval(() => this.tick(), 1000);
    this.outcome();
  }

  disconnect() {
    clearInterval(this.timer);
    if (this.hasListTarget && !this.done) this.keep();
  }

  tick() {
    const seconds = Math.max(0, Math.floor((Date.now() - this.start) / 1000));
    this.clockTarget.textContent = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
    if (this.hasMinutesTarget) this.tableTime(Math.max(1, Math.ceil(seconds / 60)));
  }

  tableTime(minutes) {
    const field = this.minutesTarget;
    const wanted = String(Math.min(minutes + Number(field.dataset.extra), Number(field.max)));
    if (!("typed" in field.dataset) && field.value !== wanted) field.value = wanted;
    if (!this.hasLineTarget) return;
    const { one, other } = this.lineTarget.dataset;
    const line = minutes === 1 ? one : other.replace("#", minutes);
    if (this.lineTarget.textContent !== line) this.lineTarget.textContent = line;
  }

  typed() {
    this.minutesTarget.dataset.typed = "";
  }

  give() {
    this.minutesTarget.disabled = !this.giveTarget.checked;
  }

  outcome() {
    const problem = this.problemTarget.checked;
    this.element.dataset.problem = String(problem);
    this.bodyTarget.required = problem;
    if (this.hasHintTarget) this.hintTarget.textContent = problem ? this.requiredValue : this.optionalValue;
    const button = this.submitTarget;
    button.value = problem ? button.dataset.problemLabel : button.dataset.okLabel;
  }

  mark(event) {
    this.keep();
    this.show();
    // A card that leaves the list takes the keyboard's place with it: the card after it gets it, else the last one left.
    if (!event.target.closest("li").hidden) return;
    const at = this.cardTargets.indexOf(event.target);
    const left = this.cardTargets.filter((card) => !card.closest("li").hidden);
    (left.find((card) => this.cardTargets.indexOf(card) > at) ?? left.at(-1))?.focus();
  }

  // Which cards are in sight, how many each group has there and how many are ticked.
  show() {
    const words = this.plain(this.searchTarget.value);
    const missing = this.missingTarget.checked && words === "";
    let shown = 0;
    this.element.querySelectorAll("[data-deck-group]").forEach((group) => {
      let inSight = 0;
      group.querySelectorAll("li").forEach((row) => {
        const card = row.querySelector("input");
        row.hidden = missing ? card.checked : !this.plain(row.textContent).includes(words);
        if (!row.hidden) inSight += Number(card.value);
      });
      group.hidden = group.querySelector("li:not([hidden])") === null;
      group.querySelector("[data-group-count]").textContent = inSight;
      shown += inSight;
    });
    const ticked = this.cardTargets.filter((card) => card.checked);
    this.tickedTarget.textContent = ticked.reduce((sum, card) => sum + Number(card.value), 0);
    this.noneTarget.hidden = missing || shown > 0;
    this.allTarget.hidden = !missing || shown > 0;
  }

  // Saved: the next check of this player starts with nothing ticked. Only when the answer is one of the pages that follow
  // a saved check: a session that was over also answers well, with the sign-in page.
  saved(event) {
    const page = event.detail.fetchResponse?.response.url ?? "";
    if (!event.detail.success || !SAVED.test(page) || !this.hasListTarget) return;
    this.done = true;
    this.store((storage) => storage.removeItem(this.key));
  }

  keep() {
    const ticks = this.cardTargets.flatMap((card, index) => (card.checked ? [index] : []));
    const kept = JSON.stringify({ at: Date.now(), ticks, took: Date.now() - this.start });
    this.store((storage) => (ticks.length ? storage.setItem(this.key, kept) : storage.removeItem(this.key)));
  }

  // Ticks the cards again and says how long the check had taken (0 for a new one).
  recall() {
    let took = 0;
    this.store((storage) => {
      Object.keys(storage).filter((key) => key.startsWith(PREFIX)).forEach((key) => {
        if (!(Date.now() - JSON.parse(storage.getItem(key)).at < KEPT_FOR)) storage.removeItem(key);
      });
      const kept = JSON.parse(storage.getItem(this.key) || "null");
      kept?.ticks.forEach((index) => { if (this.cardTargets[index]) this.cardTargets[index].checked = true; });
      if (kept?.ticks.length) took = kept.took || 0;
    });
    this.show();
    return took;
  }

  // A browser that keeps nothing (private window, full storage) still ticks.
  store(work) {
    try { work(window.localStorage); } catch { /* nothing kept */ }
  }

  get key() {
    return PREFIX + this.listTarget.dataset.key;
  }

  plain(text) {
    return text.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().trim();
  }
}
