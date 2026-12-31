import { plain } from "plain_text";

// The list a <select> opens: the site's own instead of the one of each phone and browser. Nothing changes in the pages:
// the select stays in its form with its name, its value and its change event, and is still what the form sends. A long
// list has a search on top. Without JavaScript, or in a browser with no popovers, the browser's own list opens.
const MANY = 12; // choices from which there is a search
const HEIGHT = 340; // of the list, at most
const ROOM = 180; // under this much on both sides, the list goes over the field
const EDGE = 8;
const GAP = 4;
const TAP = 10; // px a finger may move and still be a tap
const LETTERS = 700; // ms between the letters of one word
const DOUBLE = 400; // ms in which a second tap still belongs to the one that opened the list
const STOP = 100; // ms: a tap this soon after the page moved only stops it
const canOpen = "popover" in HTMLElement.prototype;
// On an iPhone or iPad a select that gets the focus opens the phone's own list.
const iphone = () => CSS.supports("-webkit-touch-callout", "none");
const text = (name) => document.querySelector(`meta[name=${name}]`)?.content || "";

let open = null;
let finger = null;
let pressed = null;
let moved = -Infinity;

const fieldIn = (target) => {
  const select = canOpen && target instanceof Element && target.closest("select");
  return select && !select.multiple && select.size <= 1 && !select.matches(":disabled") ? select : null;
};

document.addEventListener("scroll", (event) => { moved = event.timeStamp; }, { capture: true, passive: true });

// A finger: the tap is taken before the phone makes a click of it. One that stops a page still moving opens nothing.
document.addEventListener("touchstart", (event) => {
  const select = event.touches.length === 1 && event.timeStamp - moved > STOP && fieldIn(event.target);
  finger = select ? { select, x: event.touches[0].clientX, y: event.touches[0].clientY } : null;
}, { capture: true, passive: true });

document.addEventListener("touchend", (event) => {
  const began = finger;
  finger = null;
  const { clientX, clientY } = event.changedTouches[0];
  if (!began || !event.cancelable || Math.hypot(clientX - began.x, clientY - began.y) > TAP) return;
  event.preventDefault();
  show(began.select, { touch: true });
}, { capture: true, passive: false });

// A mouse: the press is kept from the browser, the click opens.
document.addEventListener("mousedown", (event) => {
  pressed = event.button === 0 ? fieldIn(event.target) : null;
  if (!pressed) return;
  event.preventDefault();
  if (!iphone()) pressed.focus({ preventScroll: true });
}, true);

document.addEventListener("click", (event) => {
  const select = fieldIn(event.target);
  if (select && select === pressed) show(select, { touch: event.pointerType === "touch" });
  pressed = null;
  if (select || !iphone() || !(event.target instanceof Element)) return;
  // The field's label, which would give it the focus.
  const labelled = fieldIn(event.target.closest("label")?.control);
  if (!labelled || event.target.closest("a, button, input, textarea")) return;
  event.preventDefault();
  show(labelled, { touch: true });
}, true);

document.addEventListener("keydown", (event) => {
  if (event.ctrlKey || event.metaKey || ![" ", "ArrowDown", "ArrowUp", "F4"].includes(event.key)) return;
  const select = fieldIn(event.target);
  if (!select) return;
  event.preventDefault();
  if (!event.repeat) show(select, { keys: true }); // a key held down is one press
}, true);

// Inside a window the list would be stored with the page. Elsewhere it stays: a filter's answer only draws the page again.
document.addEventListener("turbo:before-cache", () => { if (document.body.contains(open?.layer)) open.close(); });

function show(select, { touch = false, keys = false } = {}) {
  open?.close();
  open = new ChoiceList(select, { touch, keys });
  open.follow();
}

class ChoiceList {
  constructor(select, { touch, keys }) {
    this.select = select;
    this.keys = keys;
    this.born = performance.now();
    this.typed = "";
    this.draw();
    // In a window over the page the rest of the page is out of reach, so the list goes inside it.
    (select.closest("dialog") || document.documentElement).append(this.layer);
    this.layer.showPopover();
    this.place();
    this.activate(this.rows.find(chosen) || this.usable[0], { center: true });
    (this.search && !touch ? this.search : this.list).focus({ preventScroll: true });
  }

  // The layer covers the screen without being seen, so a tap outside the list closes it and presses nothing else.
  draw() {
    this.layer = element("div", "cl");
    this.layer.popover = "manual";
    this.layer.dataset.choiceList = "";
    this.box = element("div", "cl-box");
    this.list = element("div", "cl-rows");
    this.list.setAttribute("role", "listbox");
    this.list.tabIndex = -1;
    this.list.id = "choice-list";
    this.list.setAttribute("aria-label", nameOf(this.select));
    this.none = element("p", "cl-none");
    this.none.setAttribute("role", "status");
    this.fill();
    if (this.rows.length > MANY) this.box.append(this.searchField());
    this.box.append(this.list, this.none);
    this.layer.append(this.box);
  }

  // Each row keeps the value and the words it was drawn with: a live refresh writes others into the same options.
  fill() {
    this.rows = [];
    this.list.replaceChildren();
    let group = null;
    for (const option of this.select.options) {
      if (option.hidden) continue;
      const inside = option.parentElement instanceof HTMLOptGroupElement ? option.parentElement : null;
      if (inside && inside !== group) this.list.append(element("p", "cl-group", inside.label));
      group = inside;
      const row = element("div", "cl-row", option.label.trim() || "—");
      row.id = `choice-${this.rows.length}`;
      row.dataset.value = option.value;
      row.index = option.index;
      row.words = plain(`${group?.label || ""} ${row.textContent}`); // a group's name finds all of its choices
      row.start = plain(row.textContent.replace(/^[^\p{L}\p{N}]+/u, "")); // past a flag or a #
      row.setAttribute("role", "option");
      row.setAttribute("aria-selected", String(option.selected));
      if (option.disabled || inside?.disabled) row.setAttribute("aria-disabled", "true");
      this.rows.push(row);
      this.list.append(row);
    }
  }

  // The page behind changed the choices: the list says the new ones, where it was.
  refill() {
    const value = this.active?.dataset.value;
    const { scrollTop } = this.list;
    this.fill();
    if (this.search?.value) this.filter();
    else this.place();
    this.activate(this.usable.find((row) => row.dataset.value === value) || this.usable[0], { still: true });
    this.list.scrollTop = scrollTop;
  }

  searchField() {
    const label = element("label", "cl-search");
    this.search = element("input");
    Object.assign(this.search, { type: "text", autocomplete: "off", autocapitalize: "none", spellcheck: false, enterKeyHint: "done", placeholder: text("choice-search") });
    this.search.setAttribute("role", "combobox");
    this.search.setAttribute("aria-expanded", "true");
    this.search.setAttribute("aria-controls", "choice-list");
    this.search.setAttribute("aria-label", text("choice-search"));
    this.search.addEventListener("input", () => this.filter());
    label.append(this.search);
    return label;
  }

  follow() {
    this.stop = new AbortController();
    const { signal } = this.stop;
    // What is done in the list is no news to the page behind it: a menu that closes on a tap outside stays open.
    // (Not touchstart, which keeps an iPhone's swipe from the side of the screen away: application.js.)
    ["pointerdown", "mousedown", "click"].forEach((name) => this.layer.addEventListener(name, (event) => event.stopPropagation(), { signal, passive: true }));
    ["input", "change"].forEach((name) => this.layer.addEventListener(name, (event) => event.stopPropagation(), { signal }));
    // Words selected in the search with the button let go outside are no click outside.
    let began = this.layer;
    this.layer.addEventListener("pointerdown", (event) => { began = event.target; }, { signal, passive: true });
    this.layer.addEventListener("click", (event) => {
      if (event.target === this.layer) return began === this.layer && this.close();
      const row = event.target.closest(".cl-row");
      // Drawn over its field, it is under the second tap of a double one.
      if (row && !(this.over && performance.now() - this.born < DOUBLE)) this.choose(row);
    }, { signal });
    // Safari also tells of a mouse that stands still while the list moves under it.
    let at = "";
    this.layer.addEventListener("pointermove", (event) => {
      const now = `${event.clientX} ${event.clientY}`;
      const still = !at || now === at;
      at = now;
      const row = !still && event.pointerType === "mouse" && event.target.closest(".cl-row");
      if (row && row !== this.active && !unusable(row)) this.activate(row, { still: true });
    }, { signal });
    this.layer.addEventListener("keydown", (event) => this.key(event), { signal });
    // The page behind stands still: on a phone it moves before a script can bring the list along with its field.
    ["touchmove", "wheel"].forEach((name) => this.layer.addEventListener(name, (event) => this.hold(event), { signal, passive: false }));
    this.layer.addEventListener("touchend", (event) => {
      if (!this.slid) return;
      if (event.cancelable) event.preventDefault(); // or the tap goes to what is under the list
      this.close();
    }, { signal, passive: false });
    document.addEventListener("close", () => this.close(), { signal, capture: true }); // the window it is in
    // Android's Back closes the list, not the page or the window it is in.
    if (window.CloseWatcher) {
      this.watcher = new CloseWatcher();
      this.watcher.onclose = () => this.close();
    }
    this.options = new MutationObserver(() => this.refill());
    this.options.observe(this.select, { childList: true, subtree: true, characterData: true, attributeFilter: ["value", "label", "disabled", "hidden"] });
    this.beside();
  }

  // Only a list longer than its box moves. A finger that slides outside the box wants the page: the list closes once it
  // is lifted, and the next slide moves the page. Two fingers, or a wheel with Ctrl, enlarge.
  hold(event) {
    if (event.ctrlKey || event.touches?.length > 1) return;
    if (this.list.contains(event.target) && this.list.scrollHeight > this.list.clientHeight) return;
    if (event.cancelable) event.preventDefault();
    if (event.type === "touchmove" && event.target === this.layer) this.slid = true;
  }

  // It goes along with its field (a drawer still sliding in, a phone's keyboard, the page's scrollbar) and leaves with
  // it, when the page is drawn again without it.
  beside() {
    if (open !== this) return;
    if (!this.select.isConnected || !this.layer.isConnected) return this.close();
    const { left, top, width, height } = this.select.getBoundingClientRect();
    const seen = window.visualViewport;
    const now = [left, top, width, height, window.innerWidth, seen?.width, seen?.height, seen?.offsetLeft, seen?.offsetTop].join();
    if (now !== this.stood) this.place();
    this.stood = now;
    this.frame = requestAnimationFrame(() => this.beside());
  }

  // Under the field, over it when there is more room there, and on top of it when a phone's keyboard leaves none.
  place() {
    const field = this.select.getBoundingClientRect();
    const seen = window.visualViewport;
    const top = seen?.offsetTop || 0;
    const bottom = top + (seen?.height || window.innerHeight);
    const start = seen?.offsetLeft || 0;
    const end = start + Math.min(seen?.width || Infinity, document.documentElement.clientWidth);
    const wide = end - start - 2 * EDGE;
    const { style } = this.box;
    style.minWidth = `${Math.min(field.width, wide)}px`;
    style.maxWidth = `${Math.min(Math.max(field.width, 380), wide)}px`;
    style.maxHeight = `${HEIGHT}px`;
    const wanted = this.box.offsetHeight;
    const below = bottom - field.bottom - GAP - EDGE;
    const above = field.top - top - GAP - EDGE;
    const under = below >= wanted || below >= above;
    const room = under ? below : above;
    this.over = room < Math.min(wanted, ROOM);
    style.maxHeight = `${Math.min(HEIGHT, this.over ? bottom - top - 2 * EDGE : room)}px`;
    const height = this.box.offsetHeight;
    const at = under ? field.bottom + GAP : field.top - GAP - height;
    style.top = `${Math.max(top + EDGE, Math.min(at, bottom - EDGE - height))}px`;
    // From the field's left edge, or from its right one where that would leave the screen.
    const width = this.box.offsetWidth;
    style.left = `${Math.max(start + EDGE, field.left + width > end - EDGE ? Math.min(field.right, end - EDGE) - width : field.left)}px`;
  }

  get usable() {
    return this.rows.filter((row) => !row.hidden && !unusable(row));
  }

  activate(row, { center = false, still = false } = {}) {
    this.active?.removeAttribute("data-active");
    this.active = row || null;
    const reader = this.search || this.list;
    [this.search, this.list].forEach((el) => el?.removeAttribute("aria-activedescendant"));
    if (!row) return;
    row.setAttribute("data-active", "");
    reader.setAttribute("aria-activedescendant", row.id);
    this.list.setAttribute("aria-activedescendant", row.id);
    if (still) return;
    const { offsetTop: top, offsetHeight: height } = row;
    const { scrollTop, clientHeight } = this.list;
    if (center) this.list.scrollTop = top - (clientHeight - height) / 2;
    else if (top < scrollTop) this.list.scrollTop = top;
    else if (top + height > scrollTop + clientHeight) this.list.scrollTop = top + height - clientHeight;
  }

  filter() {
    const words = plain(this.search.value).split(" ").filter(Boolean);
    // A dash that stands for nothing is not found; "All countries" is.
    this.rows.forEach((row) => { row.hidden = words.length > 0 && !(row.start && words.every((word) => row.words.includes(word))); });
    // A group's name stays while one of its choices does.
    this.list.querySelectorAll(".cl-group").forEach((group) => {
      let next = group.nextElementSibling;
      while (next?.matches(".cl-row[hidden]")) next = next.nextElementSibling;
      group.hidden = !next?.matches(".cl-row");
    });
    const { usable } = this;
    this.none.textContent = this.rows.every((row) => row.hidden) ? text("choice-none") : "";
    const starts = usable.filter((row) => row.start.startsWith(words.join(" ")));
    const start = words.length ? starts.find((row) => row.dataset.value) || starts[0] : usable.find(chosen);
    this.place();
    this.activate(start || usable[0], { center: true });
  }

  key(event) {
    event.stopPropagation(); // a window around it stays open, and the page's own keys stay quiet
    if (event.isComposing || event.ctrlKey || event.metaKey || event.altKey) return;
    const typing = event.target === this.search;
    const { usable } = this;
    const at = usable.indexOf(this.active);
    const steps = { ArrowDown: at + 1, ArrowUp: at - 1, PageDown: at + 6, PageUp: at - 6, ...(typing ? {} : { Home: 0, End: usable.length - 1 }) };
    if (event.key in steps) {
      event.preventDefault();
      this.activate(usable[Math.max(0, Math.min(usable.length - 1, steps[event.key]))]);
    } else if (event.key === "Escape") {
      event.preventDefault();
      this.close();
    } else if (event.key === "Tab") {
      // The line reached is chosen; the field has the focus again, and Tab goes on from it.
      if (this.active) this.choose(this.active);
      else this.close();
    } else if (event.key === "Enter" || (event.key === " " && !typing && !this.typed)) {
      event.preventDefault();
      if (this.active && !event.repeat) this.choose(this.active);
    } else if (event.key.length === 1 && !typing) {
      if (this.search) return this.search.focus({ preventScroll: true }); // the letter goes there
      event.preventDefault();
      this.letter(event.key);
    }
  }

  // Letters go to the first choice that starts with them; the same one again, to the next.
  letter(key) {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => { this.typed = ""; }, LETTERS);
    this.typed += key;
    const same = [...this.typed].every((one) => one === this.typed[0]);
    const word = plain(same ? this.typed[0] : this.typed);
    const { usable } = this;
    const from = usable.indexOf(this.active) + (same ? 1 : 0);
    const found = [...usable.slice(from), ...usable.slice(0, from)].find((row) => row.start.startsWith(word));
    if (found) this.activate(found);
  }

  choose(row) {
    if (unusable(row)) return;
    const { select } = this;
    const same = (one) => one?.value === row.dataset.value;
    const option = same(select.options[row.index]) ? select.options[row.index] : [...select.options].find(same);
    this.close();
    if (!option || option.disabled || option.index === select.selectedIndex) return;
    select.selectedIndex = option.index;
    ["input", "change"].forEach((name) => select.dispatchEvent(new Event(name, { bubbles: true })));
  }

  close() {
    if (open !== this) return;
    open = null;
    this.stop.abort();
    this.options.disconnect();
    this.watcher?.destroy();
    cancelAnimationFrame(this.frame);
    clearTimeout(this.timer);
    this.layer.remove();
    if (!this.select.isConnected) return;
    if (!iphone()) this.select.focus({ preventScroll: true });
    else if (this.keys) afterField(this.select);
  }
}

const chosen = (row) => row.getAttribute("aria-selected") === "true";

// An iPad's keyboard: Tab goes on from a place right after the field, whose own focus would open the system's list.
function afterField(select) {
  const place = element("span");
  place.tabIndex = -1;
  place.style.position = "absolute";
  select.after(place);
  place.focus({ preventScroll: true });
  place.addEventListener("blur", () => setTimeout(() => place.remove()), { once: true });
}

const unusable = (row) => row.getAttribute("aria-disabled") === "true";

function element(tag, name, words) {
  const made = document.createElement(tag);
  if (name) made.className = name;
  if (words) made.textContent = words;
  return made;
}

// The field's name for a screen reader; a label around the field also holds the field's own words.
function nameOf(select) {
  if (select.ariaLabel) return select.ariaLabel;
  const label = select.labels?.[0]?.cloneNode(true);
  label?.querySelectorAll("select").forEach((el) => el.remove());
  return label?.textContent.trim() || "";
}
