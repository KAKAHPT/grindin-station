import { Controller } from "@hotwired/stimulus";
import { Turbo } from "@hotwired/turbo-rails";

// Who is chosen on Organizer mode's Community page, by the boxes of its players and champions: kept for this tab of the
// browser (sessionStorage, per organizer), so a search, a filter, another page or another tab of the page loses nobody.
// The Actions menu sends them all in one field. Once sent from there, nobody is chosen any more.
export default class extends Controller {
  static targets = ["box", "page", "chosen", "words", "field", "opener", "offer", "limit"];
  static values = { key: String, most: Number, all: Array };

  connect() {
    this.ids = new Set(this.stored());
    this.draw();
  }

  toggle({ target }) {
    if (target.checked) this.add([target.value]);
    else this.ids.delete(target.value);
    this.keep();
  }

  togglePage({ target }) {
    const page = this.boxTargets.map((box) => box.value);
    if (target.checked) this.add(page);
    else page.forEach((id) => this.ids.delete(id));
    this.keep();
  }

  chooseAll() {
    this.add(this.allValue);
    this.keep();
  }

  clear() {
    this.ids.clear();
    this.keep();
  }

  // Never more than go at once.
  add(ids) {
    ids.forEach((id) => { if (this.ids.size < this.mostValue) this.ids.add(id); });
  }

  // Actions does not open while nobody is chosen.
  guard(event) {
    if (!this.ids.size) event.preventDefault();
  }

  // An invitation or a message went (its window sends the form): the page asks for itself again, in its place, with the
  // notice and the marks of who is invited.
  sent({ target, detail }) {
    if (!detail.success || !target.matches("[data-community-send]")) return;
    if (target.dataset.chosen) this.clear();
    Turbo.visit(location.href, { action: "replace", refresh: { method: "morph", scroll: "preserve" } });
  }

  // The page as the server draws it has nobody chosen, so this follows every redraw too.
  draw() {
    const size = this.ids.size;
    const onPage = this.boxTargets.filter((box) => (box.checked = this.ids.has(box.value))).length;
    const whole = onPage > 0 && onPage === this.boxTargets.length;
    this.pageTargets.forEach((box) => {
      box.checked = whole;
      box.indeterminate = onPage > 0 && !whole;
    });
    this.chosenTargets.forEach((line) => { line.hidden = !size; });
    this.wordsTargets.forEach((words) => { words.textContent = words.dataset[size === 1 ? "one" : "other"].replace("{n}", size); });
    this.fieldTargets.forEach((field) => { field.value = [...this.ids].join(" "); });
    this.openerTargets.forEach((opener) => {
      opener.setAttribute("aria-disabled", String(!size));
      opener.classList.toggle("btn-primary", size > 0);
      opener.classList.toggle("btn-secondary", !size);
    });
    this.offer(size, whole);
  }

  // Every match (when there are several), once the page is whole; under 1024 px, where no box chooses the page, once anybody is chosen.
  offer(size, whole) {
    const asked = whole || (size > 0 && !matchMedia("(min-width: 1024px)").matches);
    const more = this.allValue.length > 1 && size < this.mostValue && this.allValue.some((id) => !this.ids.has(id));
    this.offerTargets.forEach((line) => { line.hidden = !(asked && more); });
    this.limitTargets.forEach((line) => { line.hidden = size < this.mostValue; });
  }

  keep() {
    try { sessionStorage.setItem(this.keyValue, JSON.stringify([...this.ids])); } catch { /* storage refused: this page only */ }
    this.draw();
  }

  stored() {
    try { return JSON.parse(sessionStorage.getItem(this.keyValue)) || []; } catch { return []; }
  }
}
