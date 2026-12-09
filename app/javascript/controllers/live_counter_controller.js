import { Controller } from "@hotwired/stimulus";

// The live counter of a table (shared/_live_counter): four life totals in seat order, the round clock and the
// report and judge buttons. The lives stay on this device only (sessionStorage, per pod), so a live refresh of the
// table (a result, extra time) redraws the counter with the same lives and, if it was open, opens it again.
//
// The counter opens only from its button (owner, 2026-12-05): leaving the page (a link, the back gesture) or
// reloading it closes it, so coming back to My table never brings it up again on its own. Its own buttons (call a
// judge, start the clock) post and come back to the page: the counter stays open across those.
//
// The clock: the round time from its start; once it is over, the table's extra time counts down on its own; then
// "Time's up". Without a start (a league table whose clock is not running) it shows the full time, stopped.
export default class extends Controller {
  static targets = ["dialog", "life", "delta", "clockLabel", "clockTime", "extra", "sheet", "quadrant", "corner", "seats",
    "seatsToggle"];
  static values = {
    key: String, startedAt: String, seconds: Number, extraMinutes: Number,
    roundLabel: String, extraLabel: String, upLabel: String, startLife: { type: Number, default: 40 },
    seats: { type: Array, default: [] }
  };

  connect() {
    this.state = this.load();
    this.lifeTargets.forEach((el, i) => { el.textContent = this.state.lives[i]; this.mark(el, i); });
    this.arrange();
    this.tick();
    this.interval = setInterval(() => this.tick(), 1000);
    this.forget = this.forget.bind(this);
    this.closeForCache = this.closeForCache.bind(this);
    document.addEventListener("turbo:visit", this.forget);
    document.addEventListener("turbo:before-cache", this.closeForCache);
    window.addEventListener("pagehide", this.forget);
    // Completely still (owner, 2026-12-09): no drag or pinch inside the counter (taps still count), and turned
    // back when the phone turns sideways.
    this.turn = this.turn.bind(this);
    window.addEventListener("resize", this.turn);
    window.addEventListener("orientationchange", this.turn);
    this.hold = (event) => event.preventDefault();
    this.dialogTarget.addEventListener("touchmove", this.hold, { passive: false });
    this.dialogTarget.addEventListener("gesturestart", this.hold);
    if (this.state.open) this.show();
  }

  disconnect() {
    clearInterval(this.interval);
    document.removeEventListener("turbo:visit", this.forget);
    document.removeEventListener("turbo:before-cache", this.closeForCache);
    window.removeEventListener("pagehide", this.forget);
    window.removeEventListener("resize", this.turn);
    window.removeEventListener("orientationchange", this.turn);
    document.documentElement.classList.remove("lcx-open");
  }

  // The screen's angle against the phone's own top (90 = turned to the left, 270 = to the right): the CSS turns the
  // counter back by it on a phone in landscape.
  turn() {
    const angle = ((screen.orientation?.angle ?? window.orientation ?? 0) + 360) % 360;
    const side = { 90: "left", 270: "right" }[angle];
    if (side) this.dialogTarget.dataset.turn = side;
    else delete this.dialogTarget.dataset.turn;
  }

  // A form of the counter is being sent (judge, start the clock): the visit it leads to keeps the counter open.
  submitting() {
    this.keepOpen = true;
  }

  // The page is being left or reloaded: the counter will not open on its own when the player comes back.
  forget() {
    if (this.keepOpen) { this.keepOpen = false; return; }
    if (this.state.open) { this.state.open = false; this.save(); }
  }

  // The page Turbo keeps for the back button is saved with the counter closed.
  closeForCache() {
    if (this.dialogTarget.open) this.dialogTarget.close();
  }

  open() {
    this.state.open = true;
    this.save();
    this.show();
  }

  close() {
    this.state.open = false;
    this.save();
    document.documentElement.classList.remove("lcx-open");
    this.closeSheet();
    if (this.dialogTarget.open) this.dialogTarget.close();
  }

  // Escape closes the dialog natively: remember it.
  closed() {
    document.documentElement.classList.remove("lcx-open");
    if (this.state.open) { this.state.open = false; this.save(); }
  }

  // A tap on the left half of a quadrant takes one life, on the right half gives one.
  minus(event) { this.change(event, -1); }
  plus(event) { this.change(event, 1); }

  // Once seat 1's place is chosen, the sheet shows only Change seats above the result (owner, 2026-12-09).
  openSheet() {
    this.foldSeats(Boolean(this.state.placed));
    this.sheetTarget.hidden = false;
  }

  changeSeats() { this.foldSeats(false); }

  foldSeats(folded) {
    this.seatsTarget.hidden = folded;
    this.seatsToggleTarget.hidden = !folded;
  }

  // A corner of the sheet's little table puts seat 1 there; the others follow to its left, and the sheet goes back
  // to the counter (owner, 2026-12-09).
  placeSeatOne(event) {
    this.state.start = Number(event.currentTarget.dataset.corner);
    this.state.placed = true;
    this.save();
    this.arrange();
    this.closeSheet();
  }

  // Corners are counted clockwise on the screen from the top left (0 top left, 1 top right, 2 bottom right,
  // 3 bottom left). The seat at index k sits at corner (k + start) % 4, facing its own side of the table.
  arrange() {
    const start = this.state.start || 0;
    this.quadrantTargets.forEach((quadrant, k) => {
      const corner = (k + start) % 4;
      quadrant.classList.remove("lcx-pos-1", "lcx-pos-2", "lcx-pos-3", "lcx-pos-4", "lcx-l", "lcx-r");
      quadrant.classList.add(`lcx-pos-${corner + 1}`, corner === 0 || corner === 3 ? "lcx-l" : "lcx-r");
    });
    this.cornerTargets.forEach((button) => {
      const k = (Number(button.dataset.corner) - start + 4) % 4, seat = this.seatsValue[k];
      button.querySelector("[data-corner-seat]").textContent = seat ? seat.label : "";
      button.querySelector("[data-corner-name]").textContent = seat ? seat.name : "";
      button.setAttribute("aria-pressed", String(k === 0));
    });
  }
  closeSheet() { this.sheetTarget.hidden = true; }

  // A result was sent from the sheet: the counter closes (the page then shows the reported table).
  reported() {
    this.state.open = false;
    this.save();
  }

  // showModal focuses the first button (seat 1's minus), which would draw a frame over seat 1: drop that focus.
  show() {
    if (this.dialogTarget.open) return;
    this.turn();
    document.documentElement.classList.add("lcx-open");
    this.dialogTarget.showModal();
    if (this.dialogTarget.contains(document.activeElement)) document.activeElement.blur();
  }

  change(event, step) {
    const index = Number(event.currentTarget.dataset.seatIndex);
    this.state.lives[index] += step;
    this.save();
    const life = this.lifeTargets[index];
    life.textContent = this.state.lives[index];
    this.mark(life, index);
    const delta = this.deltaTargets[index];
    this.pending ??= {};
    this.pending[index] = (this.pending[index] || 0) + step;
    delta.textContent = (this.pending[index] > 0 ? "+" : "") + this.pending[index];
    delta.hidden = false;
    clearTimeout(this.deltaTimers?.[index]);
    this.deltaTimers ??= {};
    this.deltaTimers[index] = setTimeout(() => { delete this.pending[index]; delta.hidden = true; }, 1400);
  }

  mark(life, index) {
    life.closest("[data-quadrant]").toggleAttribute("data-out", this.state.lives[index] <= 0);
  }

  tick() {
    if (!this.hasClockTimeTarget) return;
    const extra = this.extraMinutesValue * 60;
    const elapsed = this.startedAtValue ? Math.floor((Date.now() - new Date(this.startedAtValue).getTime()) / 1000) : 0;
    const left = this.secondsValue - Math.max(elapsed, 0);
    let label = this.roundLabelValue, shown = left, phase = "round";
    if (left <= 0 && left + extra > 0) { label = this.extraLabelValue; shown = left + extra; phase = "extra"; }
    else if (left <= 0) { label = this.upLabelValue; shown = 0; phase = "up"; }
    this.clockLabelTarget.textContent = label;
    this.clockTimeTarget.textContent = this.format(shown);
    this.element.dataset.clockPhase = phase;
    if (this.hasExtraTarget) this.extraTarget.hidden = !(extra > 0 && phase === "round");
  }

  format(seconds) {
    const s = Math.max(seconds, 0);
    return `${String(Math.floor(s / 60)).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`;
  }

  load() {
    const fresh = { open: false, start: 0, lives: this.lifeTargets.map(() => this.startLifeValue) };
    try {
      const saved = JSON.parse(sessionStorage.getItem(this.storageKey) || "null");
      if (saved && Array.isArray(saved.lives) && saved.lives.length === fresh.lives.length) return saved;
    } catch { /* storage refused or broken: start fresh */ }
    return fresh;
  }

  save() {
    try { sessionStorage.setItem(this.storageKey, JSON.stringify(this.state)); } catch { /* storage refused */ }
  }

  get storageKey() {
    return `live-counter:${this.keyValue}`;
  }
}
