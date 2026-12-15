import { Controller } from "@hotwired/stimulus";

// Up next on Organizer mode's dashboard (owner's option A, 2026-12-15): List · Calendar · Week. The pick shows its
// panel and is kept on this device. The Calendar opens on this month (data-current), moves month by month, and a tap
// on a day with events shows only that day's lines; a second tap on it shows the whole month again.
const KEY = "grindin:up-next-view";

export default class extends Controller {
  static targets = ["pick", "panel", "month"];

  connect() {
    let view = "list";
    try { view = localStorage.getItem(KEY) || "list"; } catch { /* storage refused: the List */ }
    this.show(view);
    const current = this.monthTargets.findIndex((month) => month.dataset.current !== undefined);
    this.showMonth(current < 0 ? 0 : current);
  }

  pick(event) {
    const view = event.currentTarget.dataset.viewPick;
    this.show(view);
    try { localStorage.setItem(KEY, view); } catch { /* not kept, still shown */ }
  }

  show(view) {
    if (!this.panelTargets.some((panel) => panel.dataset.viewPanel === view)) view = "list";
    this.pickTargets.forEach((button) => button.setAttribute("aria-pressed", String(button.dataset.viewPick === view)));
    this.panelTargets.forEach((panel) => { panel.hidden = panel.dataset.viewPanel !== view; });
  }

  previous() { this.showMonth(this.index - 1); }

  next() { this.showMonth(this.index + 1); }

  showMonth(index) {
    if (!this.hasMonthTarget) return;
    this.index = Math.max(0, Math.min(this.monthTargets.length - 1, index));
    this.monthTargets.forEach((month, i) => { month.hidden = i !== this.index; });
    this.pickDay(this.monthTargets[this.index], null);
  }

  day(event) {
    const cell = event.currentTarget;
    const month = cell.closest("[data-cal-month]");
    this.pickDay(month, cell.getAttribute("aria-pressed") === "true" ? null : cell.dataset.calDay);
  }

  pickDay(month, day) {
    month.querySelectorAll("[data-cal-day]").forEach((cell) => {
      cell.setAttribute("aria-pressed", String(cell.dataset.calDay === day));
    });
    month.querySelectorAll("li[data-day]").forEach((line) => { line.hidden = day !== null && line.dataset.day !== day; });
  }
}
