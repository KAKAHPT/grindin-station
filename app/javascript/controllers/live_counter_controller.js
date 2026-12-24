import { Controller } from "@hotwired/stimulus";
import LiveCounterMenu from "controllers/live_counter_menu";

// How this page was loaded, read once per document: only a refresh brings an open counter back by itself.
const RELOADED = performance.getEntriesByType?.("navigation")?.[0]?.type === "reload";
let loadChecked = false;
// The counter whose menu was open when its part of the page was replaced (someone else's change), and when.
let menuLeftOpen = {};
// The counter whose own form (judge, start the clock) is being answered: the visit that follows keeps it open. Kept
// here because the broadcast of that same change may replace the counter before the answer comes.
let keepOpen = null;
// Lives of tables older than this are dropped from the phone's storage.
const KEEP_MS = 3 * 24 * 60 * 60 * 1000;

// A counter that goes away under the finger (a result sent, a tablemate's result) leaves the page deaf for a moment: one
// more touch on the same spot would press what lies underneath, such as the logo, and leave the page.
const DEAF_MS = 700;
const deafen = () => {
  const stop = (event) => {
    if (document.querySelector("dialog.lcx[open]")) return;
    event.preventDefault();
    event.stopPropagation();
  };
  window.addEventListener("click", stop, true);
  setTimeout(() => window.removeEventListener("click", stop, true), DEAF_MS);
};

// The live counter of a table (shared/_live_counter): four life totals in seat order, the round clocks and, from the
// mark in the centre, the menu that turns the table and holds the actions (live_counter_menu.js). The lives stay on
// this device (localStorage, per pod: every tab of the phone sees the same lives, and a refresh never loses them,
// owner 2026-12-11), so a live refresh of the table (a result, extra time) redraws the counter with the same lives
// and, if it was open, opens it again.
//
// The counter opens only from its button (owner, 2026-12-05): leaving the page (a link, the back gesture) closes
// it, so coming back to My table never brings it up again on its own. A refresh keeps it open (owner, 2026-12-11);
// the open state is per tab (sessionStorage). Its own buttons (call a judge, start the clock) post and come back to
// the page: the counter stays open across those.
//
// The clock: the round time from its start; once it is over, the table's extra time counts down on its own; then
// "Time's up". Without a start (a league table whose clock is not running) it shows the full time, stopped.
export default class extends Controller {
  static targets = ["dialog", "life", "delta", "clockLabel", "clockTime", "extra", "quadrant"];
  static values = {
    key: String, startedAt: String, seconds: Number, extraMinutes: Number,
    roundLabel: String, extraLabel: String, upLabel: String, judgeLabel: String, startLife: { type: Number, default: 40 }
  };

  connect() {
    this.state = this.load();
    this.showLives();
    this.arrange();
    this.tick();
    const counter = this;
    this.menu = new LiveCounterMenu(this.dialogTarget, {
      get start() { return counter.state.start || 0; },
      place: (corner) => this.placeSeatOne(corner)
    });
    this.interval = setInterval(() => this.tick(), 1000);
    this.forget = this.forget.bind(this);
    this.closeForCache = this.closeForCache.bind(this);
    this.answered = this.answered.bind(this);
    document.addEventListener("turbo:visit", this.forget);
    document.addEventListener("turbo:before-cache", this.closeForCache);
    document.addEventListener("turbo:submit-end", this.answered);
    // My table, the event page and the league page refresh in place after an action (owner, 2026-12-13): the morph
    // keeps this controller but redraws the counter as the server sends it, closed and with its starting lives.
    // The morph never takes the dialog's open mark away itself (a modal dialog losing it that way leaves the page
    // behind it unclickable); resync opens or closes it properly afterwards.
    this.resync = this.resync.bind(this);
    document.addEventListener("turbo:morph", this.resync);
    this.keepOpenMark = (event) => {
      if (event.target === this.dialogTarget && event.detail.attributeName === "open") event.preventDefault();
    };
    this.element.addEventListener("turbo:before-morph-attribute", this.keepOpenMark);
    // Another tab of this phone changed the lives: show them here too, so neither tab writes back old ones.
    this.synced = (event) => { if (event.key === this.storageKey) this.takeLives(); };
    window.addEventListener("storage", this.synced);
    // The browser drops the screen lock while the page is hidden: ask again when it comes back (owner, 2026-12-11).
    this.woke = () => { if (this.dialogTarget.open) this.keepAwake(); };
    document.addEventListener("visibilitychange", this.woke);
    // Completely still (owner, 2026-12-09): no drag or pinch inside the counter (taps still count), and turned
    // back when the phone turns sideways.
    this.turn = this.turn.bind(this);
    window.addEventListener("resize", this.turn);
    window.addEventListener("orientationchange", this.turn);
    this.hold = (event) => event.preventDefault();
    this.dialogTarget.addEventListener("touchmove", this.hold, { passive: false });
    this.dialogTarget.addEventListener("gesturestart", this.hold);
    if (this.state.open) this.show();
    // Redrawn under the finger (a judge called, a tablemate's result): the menu that was open goes on.
    if (this.state.open && menuLeftOpen.key === this.keyValue && Date.now() - menuLeftOpen.at < 1000) {
      this.menu.open();
      this.menu.refresh();
    }
  }

  disconnect() {
    menuLeftOpen = this.menu.isOpen ? { key: this.keyValue, at: Date.now() } : {};
    this.menu.destroy();
    if (this.dialogTarget.open) deafen();
    clearInterval(this.interval);
    document.removeEventListener("turbo:visit", this.forget);
    document.removeEventListener("turbo:before-cache", this.closeForCache);
    document.removeEventListener("turbo:submit-end", this.answered);
    document.removeEventListener("turbo:morph", this.resync);
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepOpenMark);
    window.removeEventListener("storage", this.synced);
    document.removeEventListener("visibilitychange", this.woke);
    this.letSleep();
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
    keepOpen = this.keyValue;
  }

  // An answer that draws no page (the network gone, an error): the counter is still here, and so is its result to send.
  answered(event) {
    if (event.detail.fetchResponse?.redirected) return;
    keepOpen = null;
    this.menu.unsend();
    if (this.dialogTarget.open) { this.state.open = true; this.save(); }
  }

  // The page is being left by a link or the back gesture: the counter will not open on its own when the player
  // comes back.
  forget(event) {
    const own = keepOpen === this.keyValue;
    if (own) keepOpen = null;
    // The same page again is not leaving it: someone else's change (another table on the league page) refreshes it.
    if (own || event.detail.url === document.baseURI) return;
    if (this.state.open) { this.state.open = false; this.save(); }
  }

  // After a page refreshed in place: the lives, the seats' corners and, if it was open (the counter's own judge or
  // clock button), the counter itself come back as they were.
  resync() {
    if (!this.element.isConnected) return; // the table is gone from the page, and the counter with it
    this.state = this.load();
    this.showLives();
    this.arrange();
    this.tick();
    if (this.state.open) { this.show(); this.menu.refresh(); return; }
    // Closed (a result sent from the menu): nothing of the open counter stays on the page.
    document.documentElement.classList.remove("lcx-open");
    this.menu.reset();
    if (this.dialogTarget.open) { this.dialogTarget.close(); deafen(); }
    this.letSleep();
  }

  // The page Turbo keeps for the back button is saved with the counter closed.
  closeForCache() {
    this.menu.reset();
    if (this.dialogTarget.open) this.dialogTarget.close();
    this.letSleep();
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
    this.menu.reset();
    if (this.dialogTarget.open) this.dialogTarget.close();
    this.letSleep();
  }

  // Escape closes the dialog natively: remember it.
  closed() {
    this.menu.reset();
    document.documentElement.classList.remove("lcx-open");
    this.letSleep();
    if (this.state.open) { this.state.open = false; this.save(); }
  }

  // A tap on the left half of a quadrant takes one life, on the right half gives one.
  minus(event) { this.change(event, -1); }
  plus(event) { this.change(event, 1); }

  toggleMenu() { this.menu.toggle(); }

  // The table turned in the menu: seat 1 sits at this corner now, the others follow to its left.
  placeSeatOne(corner) {
    this.state.start = corner;
    this.state.placed = true;
    this.save();
    this.arrange();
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
  }

  // A result was sent from the menu: the counter closes (the page then shows the reported table).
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
    this.keepAwake();
  }

  // The phone's screen stays on while the counter is open (owner, 2026-12-11: it kept locking). A browser without
  // the Screen Wake Lock, or one that refuses it (battery saver), lets the screen sleep as before.
  async keepAwake() {
    if (!navigator.wakeLock || document.visibilityState !== "visible" || this.asking) return;
    if (this.wakeLock && !this.wakeLock.released) return;
    this.asking = true;
    try {
      this.wakeLock = await navigator.wakeLock.request("screen");
      if (!this.dialogTarget.open) this.letSleep();
    } catch {
      this.wakeLock = null;
    } finally {
      this.asking = false;
    }
  }

  letSleep() {
    const lock = this.wakeLock;
    this.wakeLock = null;
    if (lock && !lock.released) lock.release().catch(() => {});
  }

  change(event, step) {
    const index = Number(event.currentTarget.dataset.seatIndex);
    this.state.lives[index] += step;
    this.save();
    this.showLife(this.lifeTargets[index], index);
    this.press(event.currentTarget);
    const delta = this.deltaTargets[index];
    this.pending ??= {};
    this.pending[index] = (this.pending[index] || 0) + step;
    delta.textContent = (this.pending[index] > 0 ? "+" : "") + this.pending[index];
    delta.hidden = false;
    clearTimeout(this.deltaTimers?.[index]);
    this.deltaTimers ??= {};
    this.deltaTimers[index] = setTimeout(() => { delete this.pending[index]; delta.hidden = true; }, 1400);
  }

  // The half that was pressed lights up softly and goes back.
  press(half) {
    half.animate({ opacity: [1, 0] }, { duration: 420, easing: "ease-out", pseudoElement: "::after" });
  }

  showLives() { this.lifeTargets.forEach((el, i) => this.showLife(el, i)); }

  // The number of digits goes to the CSS, which keeps the number clear of the − and the +.
  showLife(el, index) {
    const life = this.state.lives[index];
    el.textContent = life;
    el.style.setProperty("--digits", Math.max(2, String(life).length));
    el.closest("[data-quadrant]").toggleAttribute("data-out", life <= 0);
  }

  tick() {
    if (!this.hasClockTimeTarget) return;
    const extra = this.extraMinutesValue * 60;
    const elapsed = this.startedAtValue ? Math.floor((Date.now() - new Date(this.startedAtValue).getTime()) / 1000) : 0;
    const left = this.secondsValue - Math.max(elapsed, 0);
    let label = this.roundLabelValue, shown = left, phase = "round";
    if (left <= 0 && left + extra > 0) { label = this.extraLabelValue; shown = left + extra; phase = "extra"; }
    else if (left <= 0) { label = this.upLabelValue; shown = 0; phase = "up"; }
    // A judge on the way comes first, on both clocks.
    this.clockLabelTargets.forEach((el) => { el.textContent = this.judgeLabelValue || label; });
    this.clockTimeTargets.forEach((el) => { el.textContent = this.format(shown); });
    this.element.dataset.clockPhase = phase;
    this.extraTargets.forEach((el) => { el.hidden = !(extra > 0 && phase === "round"); });
  }

  format(seconds) {
    const s = Math.max(seconds, 0);
    return `${String(Math.floor(s / 60)).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`;
  }

  load() {
    const state = { start: 0, lives: this.lifeTargets.map(() => this.startLifeValue) };
    try {
      this.prune();
      const saved = JSON.parse(localStorage.getItem(this.storageKey) || "null");
      if (saved && Array.isArray(saved.lives) && saved.lives.length === state.lives.length) Object.assign(state, saved);
    } catch { /* storage refused or broken: start fresh */ }
    state.open = this.wasOpen();
    return state;
  }

  takeLives() {
    const open = this.state.open;
    this.state = { ...this.load(), open };
    this.showLives();
    this.arrange();
    this.menu.refresh();
  }

  // Open in this tab before? Only after a refresh, or a redraw of the same page; a page loaded any other way (the
  // address typed, back from another site) starts closed.
  wasOpen() {
    try {
      if (!loadChecked) {
        loadChecked = true;
        if (!RELOADED) Object.keys(sessionStorage).filter((k) => k.startsWith("live-counter-open:"))
          .forEach((k) => sessionStorage.removeItem(k));
      }
      return sessionStorage.getItem(this.openKey) === "1";
    } catch { return false; }
  }

  save() {
    const { open, ...kept } = this.state;
    try {
      localStorage.setItem(this.storageKey, JSON.stringify({ ...kept, at: Date.now() }));
      if (open) sessionStorage.setItem(this.openKey, "1");
      else sessionStorage.removeItem(this.openKey);
    } catch { /* storage refused */ }
  }

  // Forget the lives of tables not touched for days, so the phone's storage does not fill up.
  prune() {
    const now = Date.now();
    Object.keys(localStorage).filter((k) => k.startsWith("live-counter:") && k !== this.storageKey).forEach((k) => {
      try {
        if (now - (JSON.parse(localStorage.getItem(k))?.at || 0) > KEEP_MS) localStorage.removeItem(k);
      } catch { localStorage.removeItem(k); }
    });
  }

  get storageKey() {
    return `live-counter:${this.keyValue}`;
  }

  get openKey() {
    return `live-counter-open:${this.keyValue}`;
  }
}
