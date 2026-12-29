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
const canOpen = "popover" in HTMLElement.prototype;
// On an iPhone or iPad a select that gets the focus opens the phone's own list.
const iphone = () => CSS.supports("-webkit-touch-callout", "none");
const text = (name) => document.querySelector(`meta[name=${name}]`)?.content || "";

let open = null;
let finger = null;
let pressed = null;

const fieldIn = (target) => {
  const select = canOpen && target instanceof Element && target.closest("select");
  return select && !select.multiple && select.size <= 1 && !select.matches(":disabled") ? select : null;
};

// A finger: the tap is taken before the phone makes a click of it.
document.addEventListener("touchstart", (event) => {
  const select = event.touches.length === 1 && fieldIn(event.target);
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
  if (select && select === pressed) show(select);
  pressed = null;
  if (select || !iphone() || !(event.target instanceof Element)) return;
  // The field's label, which would give it the focus.
  const labelled = fieldIn(event.target.closest("label")?.control);
  if (!labelled || event.target.closest("a, button, input, textarea")) return;
  event.preventDefault();
  show(labelled, { touch: true });
}, true);

document.addEventListener("keydown", (event) => {
  if (open || event.ctrlKey || event.metaKey || ![" ", "ArrowDown", "ArrowUp", "F4"].includes(event.key)) return;
  const select = fieldIn(event.target);
  if (!select) return;
  event.preventDefault();
  show(select);
}, true);

document.addEventListener("turbo:before-cache", () => open?.close());

function show(select, { touch = false } = {}) {
  open?.close();
  open = new ChoiceList(select, touch);
  open.follow();
}

class ChoiceList {
  constructor(select, touch) {
    this.select = select;
    this.touch = touch;
    this.typed = "";
    this.draw();
    // In a window over the page the rest of the page is out of reach, so the list goes inside it.
    (select.closest("dialog") || document.documentElement).append(this.layer);
    this.layer.showPopover();
    this.place();
    this.activate(this.rows.find((row) => row.option.selected) || this.usable[0], { center: true });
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
    this.rows = [];
    let group = null;
    for (const option of this.select.options) {
      if (option.hidden) continue;
      const inside = option.parentElement instanceof HTMLOptGroupElement ? option.parentElement : null;
      if (inside && inside !== group) this.list.append(element("p", "cl-group", inside.label));
      group = inside;
      const row = element("div", "cl-row", option.label.trim() || "—");
      row.id = `choice-${this.rows.length}`;
      row.option = option;
      row.setAttribute("role", "option");
      row.setAttribute("aria-selected", String(option.selected));
      if (option.disabled || inside?.disabled) row.setAttribute("aria-disabled", "true");
      this.rows.push(row);
      this.list.append(row);
    }
    if (this.rows.length > MANY) this.box.append(this.searchField());
    this.box.append(this.list, this.none);
    this.layer.append(this.box);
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
    ["pointerdown", "mousedown", "touchstart", "click"].forEach((name) => this.layer.addEventListener(name, (event) => event.stopPropagation(), { signal, passive: true }));
    ["input", "change"].forEach((name) => this.layer.addEventListener(name, (event) => event.stopPropagation(), { signal }));
    this.layer.addEventListener("click", (event) => {
      if (event.target === this.layer) return this.close();
      const row = event.target.closest(".cl-row");
      if (row) this.choose(row);
    }, { signal });
    this.layer.addEventListener("pointermove", (event) => {
      const row = event.pointerType === "mouse" && event.target.closest(".cl-row");
      if (row && row !== this.active && !unusable(row)) this.activate(row, { still: true });
    }, { signal });
    this.layer.addEventListener("keydown", (event) => this.key(event), { signal });
    document.addEventListener("close", () => this.close(), { signal, capture: true }); // the window it is in
    this.beside();
  }

  // It goes along with its field (a scroll, a drawer still sliding in, a phone's keyboard) and leaves with it, when the
  // page is drawn again without it.
  beside() {
    if (open !== this) return;
    if (!this.select.isConnected || !this.layer.isConnected) return this.close();
    const { left, top, width, height } = this.select.getBoundingClientRect();
    const seen = window.visualViewport;
    const now = [left, top, width, height, window.innerWidth, seen?.height, seen?.offsetTop].join();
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
    const screen = document.documentElement.clientWidth;
    const { style } = this.box;
    style.minWidth = `${Math.min(field.width, screen - 2 * EDGE)}px`;
    style.maxWidth = `${Math.min(Math.max(field.width, 380), screen - 2 * EDGE)}px`;
    style.maxHeight = `${HEIGHT}px`;
    const wanted = this.box.offsetHeight;
    const below = bottom - field.bottom - GAP - EDGE;
    const above = field.top - top - GAP - EDGE;
    const under = below >= wanted || below >= above;
    const room = under ? below : above;
    const over = room < Math.min(wanted, ROOM);
    style.maxHeight = `${Math.min(HEIGHT, over ? bottom - top - 2 * EDGE : room)}px`;
    const height = this.box.offsetHeight;
    const at = under ? field.bottom + GAP : field.top - GAP - height;
    style.top = `${Math.max(top + EDGE, Math.min(at, bottom - EDGE - height))}px`;
    // From the field's left edge, or from its right one where that would leave the screen.
    const width = this.box.offsetWidth;
    style.left = `${Math.max(EDGE, field.left + width > screen - EDGE ? Math.min(field.right, screen - EDGE) - width : field.left)}px`;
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
    this.rows.forEach((row) => {
      const has = plain(row.textContent);
      row.hidden = !words.every((word) => has.includes(word)) || (words.length > 0 && !row.option.value);
    });
    // A group's name stays while one of its choices does.
    this.list.querySelectorAll(".cl-group").forEach((group) => {
      let next = group.nextElementSibling;
      while (next?.matches(".cl-row[hidden]")) next = next.nextElementSibling;
      group.hidden = !next?.matches(".cl-row");
    });
    const { usable } = this;
    this.none.textContent = this.rows.every((row) => row.hidden) ? text("choice-none") : "";
    const start = words.length ? usable.find((row) => plain(row.textContent.replace(/^[^\p{L}\p{N}]+/u, "")).startsWith(words.join(" "))) : usable.find((row) => row.option.selected);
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
      this.close(); // the field has the focus again, and Tab goes on from it
    } else if (event.key === "Enter" || (event.key === " " && !typing && !this.typed)) {
      event.preventDefault();
      if (this.active) this.choose(this.active);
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
    const found = [...usable.slice(from), ...usable.slice(0, from)].find((row) => plain(row.textContent).startsWith(word));
    if (found) this.activate(found);
  }

  choose(row) {
    if (unusable(row)) return;
    const { select } = this;
    // A live refresh may have made the options anew.
    const options = [...select.options];
    const option = options.includes(row.option) ? row.option : options.find((one) => one.value === row.option.value);
    this.close();
    if (!option || option.index === select.selectedIndex) return;
    select.selectedIndex = option.index;
    ["input", "change"].forEach((name) => select.dispatchEvent(new Event(name, { bubbles: true })));
  }

  close() {
    if (open !== this) return;
    open = null;
    this.stop.abort();
    cancelAnimationFrame(this.frame);
    clearTimeout(this.timer);
    this.layer.remove();
    if (!this.touch && !iphone() && this.select.isConnected) this.select.focus({ preventScroll: true });
  }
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
