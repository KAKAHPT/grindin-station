// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import { Turbo } from "@hotwired/turbo-rails";
import "controllers";
import { ask } from "ask";
import "choice_list";

Turbo.config.forms.confirm = (message, _form, submitter) => ask(message, submitter);

// Links marked data-keep-scroll (Previous / Next under a list) open the next page at the same scroll position
// instead of the top: the place is noted on the click and put back once the new page is drawn.
// The buttons themselves stay where they were under the finger (2026-12-23, as the standings do): the new page may be
// shorter, and the same scroll then showed only the site's footer. A phone's group on /events that was open (See all)
// opens again. Pagers and groups are found again by their group's title, or by their order where there is none.
let keptScroll = null;
const pagers = () => [...document.querySelectorAll("nav.pagination")];
const slideTitle = (slide) => slide?.querySelector("h2")?.textContent.trim();
const groupOf = (pager) => slideTitle(pager?.closest("[data-ticket-grid]"));
document.addEventListener("turbo:click", (event) => {
  const link = event.target.closest("[data-keep-scroll]");
  if (!link) return void (keptScroll = null);
  const pager = link.closest("nav.pagination");
  const slide = link.closest(".ev-slide-open");
  keptScroll = { y: window.scrollY, pager: pagers().indexOf(pager), group: groupOf(pager),
                 top: pager?.getBoundingClientRect().top, slide: slideTitle(slide) };
});
document.addEventListener("turbo:load", () => {
  const kept = keptScroll;
  keptScroll = null;
  if (!kept) return;
  if (kept.slide) {
    const slide = [...document.querySelectorAll(".ev-slide:not(.ev-slide-open)")].find((el) => slideTitle(el) === kept.slide);
    slide?.querySelector("[aria-expanded=false][data-open-label]")?.click();
  }
  window.scrollTo(0, kept.y);
  const pager = kept.group ? pagers().find((el) => groupOf(el) === kept.group) : pagers()[kept.pager];
  if (pager?.getClientRects().length) window.scrollBy(0, pager.getBoundingClientRect().top - kept.top);
});

// A link to another part of the same page (the rules beside Register, a circuit's shortcuts) only moves there. Turbo asked
// for the whole page again, which took away an alert on screen and what was typed in the form.
document.addEventListener("turbo:click", (event) => {
  if (event.target.getAttribute("href")?.startsWith("#")) event.preventDefault();
});

// No page is shown from Turbo's stored copy while the real one loads (the Back button still shows the stored copy).
// Coming back to a page through a link, that copy was drawn first and the fresh page over it: with tabs the page
// shook up and down (Organizer mode), and on a phone every picture and banner blinked, drawn
// twice (My events, Events, any page from the menu).
// Marked when the page is shown, because Turbo takes its copy before turbo:before-cache.
const noPreview = () => Turbo.cache.exemptPageFromPreview();
document.addEventListener("turbo:load", noPreview);
document.addEventListener("turbo:render", noPreview);

// Search boxes filter as you type (2026-12-06): no Enter needed. A search box of a GET form whose address is
// this page (filter bars, standings, admin lists) sends the form 300 ms after the last letter, and deleting the text
// (or the ✕) brings the whole list back. The page is refreshed in place (morph, scroll kept), so the box stays the
// same element with its focus and the phone keeps its keyboard; letters typed while the answer was on its way are
// kept. A form aimed at a turbo-frame on the page refreshes only that frame. A form that leads to another page (the landing's
// search, which opens /events) still waits for Enter. Filters run in the browser (pairings, Judge Center, profile)
// are not in such a form and keep their own input handlers.
const LIVE_SEARCH_DELAY = 300;
let liveSearchTimer = null;
document.addEventListener("input", (event) => {
  const input = event.target;
  if (!(input instanceof HTMLInputElement) || input.type !== "search") return;
  const form = input.form;
  if (!form || form.method !== "get") return;
  const url = new URL(form.action, window.location.href);
  if (url.pathname !== window.location.pathname) return;
  clearTimeout(liveSearchTimer);
  liveSearchTimer = setTimeout(() => {
    const frame = form.dataset.turboFrame;
    if (frame && frame !== "_top" && document.getElementById(frame)) return form.requestSubmit();
    url.search = new URLSearchParams(new FormData(form)).toString();
    Turbo.visit(url, { action: "replace", refresh: { method: "morph", scroll: "preserve" } });
  }, LIVE_SEARCH_DELAY);
});
// Enter still submits at once; the pending live search is dropped so the page is not asked for twice.
document.addEventListener("submit", () => clearTimeout(liveSearchTimer), true);
// The refresh would write the box's value back to what was sent; the box being typed in keeps its own text.
document.addEventListener("turbo:before-morph-attribute", (event) => {
  const target = event.target;
  if (event.detail.attributeName === "value" && target === document.activeElement && target.type === "search") {
    event.preventDefault();
  }
});

// A page refreshed by someone else's change (a turbo stream refresh: another judge's call or note, a result from
// another table) never takes away what this person is doing ("each judge has their own control"):
// an open dialog stays open as it is (its text, its chosen names), an open menu (<details>) stays open, and a field
// they typed in or picked keeps it. Only that visit: the person's own actions redraw the page as the server sends it.
// The refresh is marked as Turbo starts it (only when Turbo will make it: the same tests as Session#refresh) and the
// mark is taken by the next visit.
let liveVisit = null;
let livePending = false;
let refreshAgain = false;
// A form on its way (a result tapped as the phone wakes, on a slow network) is never cut by a refresh: its answer brings
// the page anyway. If it gets none, or one that leaves the page as it is, the page catches up then.
let refreshMissed = false;
const sendingForm = () => {
  const form = Turbo.session.navigator.formSubmission;
  const turboForm = Boolean(form) && !["initialized", "stopped"].includes(form.state);
  return turboForm || document.querySelector("form[data-sent]") !== null; // or one sent whole (see SENT_FOR)
};
// Turbo starts the refresh 150 ms after it is asked for (debouncedRefresh; setting the wait makes the delayed one
// again, with this in it). What goes on is looked at then: a form may have been sent in between, or the refresh before
// this one stopped by it.
const startRefresh = Turbo.session.debouncedRefresh.bind(Turbo.session);
Turbo.session.debouncedRefresh = (url, options = {}) => {
  if (sendingForm()) return void (refreshMissed = true);
  const requestId = typeof options === "string" ? options : options.requestId;
  const ownRequest = requestId && Turbo.session.recentRequests.has(requestId);
  livePending = !ownRequest && !Turbo.session.navigator.currentVisit && url === document.baseURI;
  // Asked for while another refresh is on its way, whose answer may be older than this change (Turbo drops it: a second
  // judge call stayed off the page): the page is refreshed again after that one.
  if (!ownRequest && url === document.baseURI && inLiveRefresh()) refreshAgain = true;
  startRefresh(url, options);
};
Turbo.session.pageRefreshDebouncePeriod = Turbo.session.pageRefreshDebouncePeriod;
const askRefresh = Turbo.session.refresh;
Turbo.session.refresh = (url, options) => {
  if (sendingForm()) refreshMissed = true;
  else askRefresh(url, options);
};
document.addEventListener("turbo:visit", () => {
  liveVisit = livePending ? Turbo.session.navigator.currentVisit : null;
  livePending = false;
  refreshAgain = false;
});
document.addEventListener("turbo:load", () => {
  if (refreshAgain) Turbo.session.refresh(document.baseURI);
  refreshAgain = false;
});
const inLiveRefresh = () => liveVisit !== null && Turbo.session.navigator.currentVisit === liveVisit;
window.grindinLiveRefresh = inLiveRefresh; // read by the dialog controller, which then leaves an open dialog open
const changedByPerson = (el) => {
  if (el instanceof HTMLSelectElement) {
    const options = [...el.options];
    // A list with nothing chosen in the page shows its first line: that is no choice of the person's.
    if (!el.multiple && options.length) return el.selectedIndex !== Math.max(0, options.findLastIndex((option) => option.defaultSelected));
    return options.some((option) => option.selected !== option.defaultSelected);
  }
  if (el instanceof HTMLTextAreaElement) return el.value !== el.defaultValue;
  if (!(el instanceof HTMLInputElement) || el.type === "hidden") return false;
  if (el.type === "checkbox" || el.type === "radio") return el.checked !== el.defaultChecked;
  return el.value !== el.defaultValue;
};
document.addEventListener("turbo:before-morph-element", (event) => {
  if (!inLiveRefresh()) return;
  const el = event.target;
  // An open pop-up (turbo-frame#modal: Add player, a penalty) and the picture of a deck just chosen stay too.
  const inUse = (el.id === "modal" && el.childElementCount > 0) || el.matches("[data-deck-picker-target=frame][src]");
  // The live counter puts itself back after a redraw (its resync): it must show the judge called, the round started.
  const openDialog = el instanceof HTMLDialogElement && el.open && !el.matches(".lcx");
  if (inUse || openDialog || changedByPerson(el)) event.preventDefault();
});
document.addEventListener("turbo:before-morph-attribute", (event) => {
  if (!inLiveRefresh() || event.detail.attributeName !== "open") return;
  const el = event.target;
  if ((el instanceof HTMLDetailsElement || el instanceof HTMLDialogElement) && el.open) event.preventDefault();
});

// The same for a part of the page redrawn by a stream replace from someone else's change (My table
// when a tablemate reports or a judge gives a penalty, a pod on the round page): an open <details> inside it stays
// open and a field the person typed in keeps its text, and the focus and caret come back to it. Each one is found
// again in the new part by the same key: its form's address and its name for a field, its data attributes for a menu.
const keyOf = (el) => {
  if (el instanceof HTMLDetailsElement) {
    return `details|${el.id}|${[...el.attributes].map((a) => a.name).filter((n) => n.startsWith("data-")).sort().join(",")}`;
  }
  return `field|${el.form?.getAttribute("action") || ""}|${el.name || el.id}`;
};
const keyedIn = (root, selector) => {
  const seen = new Map();
  return [...root.querySelectorAll(selector)].map((el) => {
    const key = keyOf(el);
    const n = seen.get(key) || 0;
    seen.set(key, n + 1);
    return [`${key}|${n}`, el];
  });
};
// Not a chosen file: a page may not write one back, and trying is an error.
const FIELDS = "input:not([type=hidden], [type=file]), textarea, select";
document.addEventListener("turbo:before-stream-render", (event) => {
  const stream = event.target;
  if (stream.action !== "replace" || stream.getAttribute("method") === "morph") return;
  const old = stream.target && document.getElementById(stream.target);
  if (!old) return;
  const open = keyedIn(old, "details[open]").map(([key]) => key);
  const typed = keyedIn(old, FIELDS).filter(([, el]) => changedByPerson(el));
  const focused = old.contains(document.activeElement) ? document.activeElement : null;
  if (!open.length && !typed.length) return;
  const render = event.detail.render;
  event.detail.render = async (element) => {
    await render(element);
    const fresh = document.getElementById(stream.target);
    if (!fresh) return;
    const details = new Map(keyedIn(fresh, "details"));
    open.forEach((key) => details.get(key)?.setAttribute("open", ""));
    const fields = new Map(keyedIn(fresh, FIELDS));
    typed.forEach(([key, was]) => {
      const now = fields.get(key);
      if (!now) return;
      if (now instanceof HTMLSelectElement) [...now.options].forEach((o, i) => { o.selected = was.options[i]?.selected ?? o.selected; });
      else if (now.type === "checkbox" || now.type === "radio") now.checked = was.checked;
      else now.value = was.value;
      if (was === focused) {
        now.focus({ preventScroll: true });
        try { now.setSelectionRange(was.selectionStart, was.selectionEnd); } catch { /* not a text field */ }
      }
    });
  };
});

// The page catches up when its live connection comes back (2026-12-23): a phone locked in a pocket, or without network,
// missed what was sent meanwhile and kept the old round, table and clock. A stream that lost its connection and has
// it again asks for the page once, as someone else's change does, a moment later so a whole room does not ask at once.
// The server is asked first: a page request that fails (the network gone again, a 502) would leave the browser's error
// page in place of the tournament.
const lostStreams = new WeakSet();
let catchUpTimer = null;
let catchUpTurn = 0;
const stopCatchUp = () => { catchUpTurn += 1; clearTimeout(catchUpTimer); };
const catchUp = (tries = 0) => {
  stopCatchUp();
  const turn = catchUpTurn;
  catchUpTimer = setTimeout(async () => {
    const up = await fetch("/up", { cache: "no-store" }).then((answer) => answer.ok, () => false);
    if (turn !== catchUpTurn) return;
    if (up) Turbo.session.refresh(document.baseURI);
    else if (tries < 10) catchUp(tries + 1);
  }, tries ? 3000 : 200 + Math.random() * 1500);
};
document.addEventListener("turbo:submit-end", (event) => {
  const answer = event.detail.fetchResponse; // a redirect draws the page again, a refusal shows its reason
  // The form itself stopped a refresh on its way, and its answer may leave the page as it was (a message sent).
  if (liveVisit?.state === "canceled") {
    refreshMissed = true;
    liveVisit = null;
  }
  if (refreshMissed && (!answer || (answer.succeeded && !answer.redirected))) catchUp();
  refreshMissed = false;
});
// The refresh itself may fail too (the network gone just then, a 502 as a round comes out): the page stays and asks again.
let refreshFailures = 0;
const refreshFailed = (event) => {
  if (!inLiveRefresh() || event.target !== document.documentElement) return;
  if (event.type === "turbo:before-fetch-response" && !event.detail.fetchResponse.serverError) return;
  event.preventDefault();
  Turbo.session.navigator.stop();
  refreshFailures += 1;
  if (refreshFailures < 10) catchUp(1);
};
document.addEventListener("turbo:fetch-request-error", refreshFailed);
document.addEventListener("turbo:before-fetch-response", refreshFailed);
document.addEventListener("turbo:load", () => { refreshFailures = 0; });
// Saving an event or a circuit fills its bookmark at the tap, wherever it is on the page; the answer then draws the buttons, and
// if it was not sent they go back (the notice below says so).
const pressSaves = (form, pressed) => {
  const { saveEvent, saveCircuit } = form.closest?.("[data-save-event], [data-save-circuit]")?.dataset ?? {};
  const place = saveCircuit ? `[data-save-circuit="${saveCircuit}"]` : `[data-save-event="${saveEvent}"]`;
  document.querySelectorAll(`${place} button`).forEach((button) => button.setAttribute("aria-pressed", String(pressed)));
};
document.addEventListener("turbo:submit-start", ({ target }) => {
  const button = target.querySelector(".save-btn");
  if (!button) return;
  target.dataset.wasPressed = button.getAttribute("aria-pressed");
  pressSaves(target, target.dataset.wasPressed !== "true");
});
document.addEventListener("turbo:submit-end", ({ target, detail }) => {
  // Cut by the next save, it has most likely arrived: only one that failed goes back.
  if (target.dataset.wasPressed && detail.success === false) pressSaves(target, target.dataset.wasPressed === "true");
});
// A button pressed without network (venue Wi-Fi) says it was not sent; before, nothing happened.
document.addEventListener("turbo:fetch-request-error", (event) => {
  const notices = document.getElementById("notices");
  if (!(event.target instanceof HTMLFormElement) || !notices) return;
  const notice = Object.assign(document.createElement("div"), { className: "notice notice-alert", role: "alert" });
  Object.assign(notice.dataset, { controller: "flash", flashAfterValue: "6000" });
  notice.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 5l14 14M19 5L5 19"/></svg>';
  notice.append(Object.assign(document.createElement("span"), { className: "notice-text", textContent: notices.dataset.noNetwork }));
  notices.replaceChildren(notice);
});
new MutationObserver((changes) => {
  changes.forEach(({ target }) => {
    if (!target.matches("turbo-cable-stream-source")) return;
    if (!target.hasAttribute("connected")) return void lostStreams.add(target);
    if (!lostStreams.delete(target) || !target.isConnected) return;
    if (!document.querySelector('meta[name="turbo-refresh-method"][content="morph"]')) return;
    catchUp();
  });
}).observe(document.documentElement, { subtree: true, attributes: true, attributeFilter: ["connected"] });
// Back shows the page as Turbo stored it, and its streams connect as if nothing was missed: the round before stayed on
// screen with its clock running. A live page asks for itself again once it is shown.
let cameBack = false;
document.addEventListener("turbo:visit", (event) => {
  stopCatchUp();
  cameBack = event.detail.action === "restore";
});
document.addEventListener("turbo:load", () => {
  const live = document.querySelector('meta[name="turbo-refresh-method"][content="morph"]') &&
    document.querySelector("turbo-cable-stream-source");
  if (cameBack && live) {
    // Its streams are new: one that connects late (no network yet) asks for the page again then.
    document.querySelectorAll("turbo-cable-stream-source:not([connected])").forEach((source) => lostStreams.add(source));
    catchUp();
  }
  cameBack = false;
});

// The notices in the corner (shared/_notices). A page redrawn in place draws them anew, so each has its whole time and is
// read out; someone else's change leaves the ones on screen alone unless it brings its own. The browser's own stored page
// (Back) shows none again; Turbo's is the flash controller's.
document.addEventListener("turbo:before-morph-element", (event) => {
  const { newElement } = event.detail;
  if (event.target.id !== "notices" || !newElement) return;
  event.preventDefault();
  if (inLiveRefresh() && !newElement.childElementCount) return;
  event.target.replaceChildren(...newElement.children);
});
const clearNotices = () => document.getElementById("notices")?.replaceChildren();
window.addEventListener("pagehide", clearNotices);
if (performance.getEntriesByType("navigation")[0]?.type === "back_forward") clearNotices(); // drawn from the browser's store

// A form sent whole (data-turbo="false": sign-up, a new event, a penalty) goes once: on a slow network a second tap
// sent it again, so two events were made or a penalty counted twice (2026-12-23). Turbo's own forms already do this.
// The mark goes when the page shows again (Back) and after a while (a form that answers with a file).
const SENT_FOR = 20000;
// Meanwhile its button is dimmed and says what it does (data-sending: "Signing in"), at the width it had, or on a slow
// network it looked broken (2026-12-28).
const working = new Map();
const sending = (button) => {
  if (!button) return;
  const field = button.matches("input");
  working.set(button, field ? button.value : [...button.childNodes]);
  button.setAttribute("data-sending-now", "");
  if (!button.dataset.sending) return;
  button.style.minWidth = `${button.offsetWidth}px`;
  field ? button.value = button.dataset.sending : button.textContent = button.dataset.sending;
};
const stopSending = () => {
  working.forEach((words, button) => {
    button.removeAttribute("data-sending-now");
    button.style.minWidth = "";
    button.matches("input") ? button.value = words : button.replaceChildren(...words);
  });
  working.clear();
};
document.addEventListener("submit", (event) => {
  const form = event.target;
  if (event.defaultPrevented || !(form instanceof HTMLFormElement) || form.method === "get") return;
  if (form.closest("[data-turbo]")?.dataset.turbo !== "false" && event.submitter?.dataset.turbo !== "false") return;
  if (form.hasAttribute("data-sent")) return event.preventDefault();
  form.setAttribute("data-sent", "");
  sending(event.submitter);
  // A refresh on its way is stopped: Safari cuts it, Turbo then loads the page whole, and that cut the form itself.
  stopCatchUp();
  Turbo.session.navigator.stop();
  setTimeout(() => {
    form.removeAttribute("data-sent");
    stopSending();
    if (refreshMissed) catchUp();
    refreshMissed = false;
  }, SENT_FOR);
});
const unsend = () => {
  document.querySelectorAll("form[data-sent]").forEach((form) => form.removeAttribute("data-sent"));
  stopSending();
};
window.addEventListener("pageshow", unsend);
document.addEventListener("turbo:before-cache", unsend);

// On a phone the keyboard covers half the page: a search box that filters a list under it goes up to the held bars when
// it is tapped, so its results are in sight (standings, pairings; 2026-12-23).
document.addEventListener("focusin", (event) => {
  // An iPhone brings the field into sight by itself.
  if (CSS.supports("-webkit-touch-callout", "none") || !window.matchMedia("(max-width: 639.98px) and (pointer: coarse)").matches) return;
  const box = event.target.matches?.("input[type=search]") && event.target.closest("[data-to-top-anchor], [data-standings-search]");
  if (!box) return;
  setTimeout(() => {
    if (document.activeElement !== event.target) return;
    window.scrollBy({ top: event.target.getBoundingClientRect().top - 135, behavior: "smooth" });
  }, 300);
});

// The Judge Center's modal frame stays through its own refreshes (data-turbo-permanent), but a visit to another page
// starts it empty: a sheet of one tournament never follows the judge into another tournament's Judge Center.
document.addEventListener("turbo:before-visit", (event) => {
  if (new URL(event.detail.url, location.href).pathname === location.pathname) return;
  const frame = document.querySelector("turbo-frame#modal[data-turbo-permanent]");
  if (!frame) return;
  frame.removeAttribute("src");
  frame.innerHTML = "";
});

// A link that changes one filter (a season, Upcoming · Past, a chip's ✕) keeps the other choices as they are in the bar
// now, not as they were when the page was drawn: on a slow network a second choice made before the first was answered
// lost one of them (2026-12-23). What the link changes is written in the bar too, for a choice that follows.
let shownParams = new URLSearchParams(location.search);
document.addEventListener("turbo:load", () => { shownParams = new URLSearchParams(location.search); });
const IN_PLACE = { action: "replace", refresh: { method: "morph", scroll: "preserve" } };
// These refreshes keep their own scroll: the place keep_scroll_controller noted at the same tap would wait for the next
// page of this address and take it there.
const inPlace = (url) => {
  sessionStorage.removeItem("keep-scroll");
  Turbo.visit(url, IN_PLACE);
};
const filterHref = (link) => {
  const url = new URL(link.href, location.href);
  const form = link.closest("[data-filter-bar]") || document.querySelector("form[data-filter-bar]");
  if (!form || url.pathname !== location.pathname || new URL(form.action, location.href).pathname !== location.pathname) return url.href;
  const wanted = url.searchParams;
  const now = new URLSearchParams(new FormData(form));
  new Set([...shownParams.keys(), ...wanted.keys()]).forEach((name) => {
    const value = wanted.get(name) || null; // the bar sends its empty fields too: empty is the same as not there
    if ((shownParams.get(name) || null) === value) return;
    // Near me is only sent while it is on, so in the bar it was turned on; only its chip and Clear all take it off.
    if (name === "near" && value === null && now.has(name) && !link.closest("[data-filter-chips]")) return;
    if (value === null) now.delete(name); else now.set(name, value);
    const field = form.elements.namedItem(name);
    if (field && "value" in field) field.value = value ?? "";
    else if (value !== null) form.append(Object.assign(document.createElement("input"), { type: "hidden", name, value }));
  });
  // Left out: empty fields, and a select still on its first choice that the address never named (sort by date).
  const untouched = (name) => {
    const field = form.elements.namedItem(name);
    return name !== "near" && !shownParams.has(name) && !wanted.has(name) && field instanceof HTMLSelectElement && !changedByPerson(field);
  };
  [...now].forEach(([name, value]) => { if (value === "" || untouched(name)) now.delete(name); });
  url.search = now.toString();
  return url.href;
};

// Upcoming · Past on the event lists refreshes the page in place (2026-12-06): as a plain visit, Turbo first
// painted its stored copy of the other list at the top, then swapped the whole page and scrolled back down, which
// flashed on a phone. Morphing keeps the page, its banner art and the scroll position; only what changed is redrawn.
// Grid · List ([data-view-switch]) does the same: on an iPhone it still jumped to the top for a frame and came back.
// So does any link marked data-in-place (the Road page's tabs and Upcoming · Played: the floating
// logo jumped back to the start of its float and the footer jumped; morphed, the head stays the same element).
document.addEventListener("click", (event) => {
  const link = event.target.closest?.("[data-list-filter] a[href], [data-view-switch] a[href], a[data-in-place]");
  if (!link || event.defaultPrevented || event.button !== 0) return;
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  inPlace(link.matches("a[data-in-place]") && !link.closest("[data-filter-bar]") ? link.href : filterHref(link));
});

// The filters refresh in place as well (2026-12-07): a select, a season button or a chip's ✕ loaded a whole new
// page, so on a computer the open filters drawer was drawn closed and opened again, a flash. A filter bar whose
// address is this page is sent as the same in-place refresh the search uses; its buttons and chips are links to this
// page and go the same way. A bar aimed at a turbo-frame, or at another page, is left alone. A GET form marked
// data-in-place (the Road page's country) goes the same way.
document.addEventListener("submit", (event) => {
  const form = event.target;
  if (!(form instanceof HTMLFormElement) || !form.matches("[data-filter-bar], [data-in-place]") || form.method !== "get") return;
  const frame = form.dataset.turboFrame;
  if (frame && frame !== "_top") return;
  const url = new URL(form.action, window.location.href);
  if (url.pathname !== window.location.pathname) return;
  event.preventDefault();
  url.search = new URLSearchParams(new FormData(form)).toString();
  inPlace(url);
});
document.addEventListener("click", (event) => {
  const link = event.target.closest?.("[data-filter-bar] .seg a[href], [data-filter-chips] a[href]");
  if (!link || event.defaultPrevented || event.button !== 0) return;
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  if (link.closest("turbo-frame") || new URL(link.href).pathname !== window.location.pathname) return;
  event.preventDefault();
  inPlace(filterHref(link));
});

// A standings page change (tournament and league standings) refreshes in place too, and so does
// a click on a column header that orders the tournament standings (2026-12-07). The page stays where it was,
// on phones too (going page by page he had to scroll back down to the pager every time; it used
// to move to the start of the standings under 640 px).
// Safari on an iPhone still moved the page (2026-12-13): while the rows are swapped the page is short for a
// moment and Safari shifts it, so it ended at the bottom. The place at the tap is kept and put back as soon as the new
// page is drawn, before it is painted, and only on the page that tap asked for.
// The last page has fewer rows (Next to the last page of a large event still went to
// the bottom): the same scroll left the pager above the screen there, and Previous from it put the pager below. A
// pager click keeps the pager where it was on the screen instead (under the finger); a column header keeps the scroll.
// The pairings' round buttons work the same way (Round 4, Round 5, the Top 10… sent the
// page to its top): the round changes in place and the buttons stay under the finger.
let standingsKeep = null;
const KEEP_ANCHORS = ["[data-standings-pages]", "[data-round-selector]", "[data-round-menu]"];
document.addEventListener("click", (event) => {
  const link = event.target.closest?.("[data-standings-pages] a[href], a[data-standings-sort], [data-round-selector] a[href], [data-round-menu] a[href]");
  if (!link || event.defaultPrevented || event.button !== 0) return;
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  const anchor = KEEP_ANCHORS.find((selector) => link.closest(selector));
  standingsKeep = { url: new URL(link.href, location.href).href, y: window.scrollY, anchor,
                    anchorTop: anchor ? link.closest(anchor).getBoundingClientRect().top : null };
  Turbo.visit(link.href, { action: "replace", refresh: { method: "morph", scroll: "preserve" } });
});
document.addEventListener("turbo:render", () => {
  const keep = standingsKeep;
  standingsKeep = null;
  if (!keep || keep.url !== location.href) return;
  const anchor = keep.anchor && document.querySelector(keep.anchor);
  const shown = anchor && anchor.getClientRects().length > 0;
  const y = shown ? window.scrollY + anchor.getBoundingClientRect().top - keep.anchorTop : keep.y;
  if (Math.abs(window.scrollY - y) > 1) window.scrollTo(0, y);
});

// iOS Safari's swipe from the side of the screen (back / forward) is off (2026-12-06): under a Turbo page
// Safari had no picture of the previous page and slid in a blank white one. A one-finger touch that starts within
// 24 px of the left or right edge has its default cancelled, which keeps Safari from starting the gesture; touches
// anywhere else, and pinches, are left alone. A touch that starts on a control (the organizer menu's tab sits on the
// left edge, 24 px wide) is a tap, not a swipe: cancelling it lost the tap on an iPhone; the same for the dark page
// beside an open menu or filters, which closes them. Only on iPhones and iPads (the ones that know -webkit-touch-callout):
// Android has no such gesture there, and a thumb that started near the side could not scroll the page (2026-12-23).
const SWIPE_EDGE = 24;
const EDGE_CONTROLS = "a, button, label, input, select, textarea, summary, [role=button], [role=option], [data-filter-fold-shade], .topbar-shade, .tabs-drawer-shade, dialog";
document.addEventListener("touchstart", (event) => {
  if (navigator.standalone) return; // opened from the Home Screen there is no Back button: the swipe is the way back
  if (!CSS.supports("-webkit-touch-callout", "none")) return;
  if (event.touches.length !== 1) return;
  if (event.target.closest?.(EDGE_CONTROLS)) return;
  const x = event.touches[0].clientX;
  if (x < SWIPE_EDGE || x > window.innerWidth - SWIPE_EDGE) event.preventDefault();
}, { passive: false });

// No enlarging with two fingers on an iPhone (application.css, touch-action on html): the page could then be dragged aside.
document.addEventListener("gesturestart", (event) => {
  if (CSS.supports("-webkit-touch-callout", "none")) event.preventDefault();
});

// Android: the browser's question about putting the site on the Home screen is kept for the account's button
// (home_screen_controller.js) and never shows by itself over a page. It comes once per page load, before any controller.
window.addEventListener("beforeinstallprompt", (event) => {
  if (!/Android/.test(navigator.userAgent)) return;
  event.preventDefault();
  window.grindinInstall = event;
  window.grindinInstalled = false;
  document.dispatchEvent(new Event("install:ready"));
});
// Added, from the button or from the browser's own menu: the question is of no more use.
window.addEventListener("appinstalled", () => {
  window.grindinInstall = null;
  window.grindinInstalled = true;
  document.dispatchEvent(new Event("install:ready"));
});

// A tapped phone notice brings this window to its page (app/views/pwa/service-worker.js).
navigator.serviceWorker?.addEventListener("message", (event) => {
  if (event.data?.visit) Turbo.visit(event.data.visit);
});

// A tapped ticket shows the tap was taken (on a phone nothing showed it while the event page
// loaded). A finished tap on one of its links (a click: a press that turns into a slide sends none) marks the ticket
// (data-tapped; CSS grows it a little and rings it in light, phones only) until the next page shows; the mark leaves
// Turbo's stored copy, so coming back shows the ticket as it was.
const TAPPABLE = ".lp-evr, .lp-feat-mini, .circuit-card";
document.addEventListener("click", (event) => {
  if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey) return;
  const link = event.target.closest?.("a[href]");
  const ticket = link?.closest(TAPPABLE);
  if (!ticket || link.target === "_blank") return;
  document.querySelectorAll("[data-tapped]").forEach((other) => other.removeAttribute("data-tapped"));
  ticket.setAttribute("data-tapped", "");
});
const untap = () => document.querySelectorAll("[data-tapped]").forEach((ticket) => ticket.removeAttribute("data-tapped"));
document.addEventListener("turbo:before-cache", untap);
window.addEventListener("pageshow", untap);

// Going back to a page the browser kept whole from before signing in showed Sign in to someone signed in (2026-12-23):
// such a page is asked for again.
window.addEventListener("pageshow", (event) => {
  if (event.persisted && document.querySelector("[data-topbar-sign-in]")) location.reload();
});

// A page picked from the event's menus on a phone (the Menu bar's drawer or My table beside it) opens with the banner
// out of sight: the page starts at the Menu bar held under the top bar (2026-12-13), except the event's own page (the
// bar's `data-menu-jump="off"`), which holds the registration. The jump is instant, made before the new page is
// painted. A short page is given room under it
// (html.menu-jump, until the next visit that is not someone else's live refresh) so the bar can always get there.
// Computers have no Menu bar (it is display:none there), so nothing moves.
// Organizer mode's Menu bar (.lg-tabs) does the same from its phone drawer (2026-12-15); its Overview has
// data-menu-jump="off". Its row of tabs on computers is not in MENU_LINKS, so nothing moves there.
const MENU_LINKS = ".event-bar a[href], .lg-tabs .tabs-drawer a[href]";
let menuJumpTo = null;
const pathOf = (url) => url.pathname + url.search;
document.addEventListener("click", (event) => {
  const link = event.target instanceof Element && event.target.closest(MENU_LINKS);
  if (!link || event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey) return;
  menuJumpTo = pathOf(new URL(link.href, location.href));
  sessionStorage.removeItem("keep-scroll"); // another page of the same address starts at its own start
}, true);
document.addEventListener("turbo:visit", () => {
  if (!inLiveRefresh()) document.documentElement.classList.remove("menu-jump");
});
document.addEventListener("turbo:load", () => {
  const wanted = menuJumpTo;
  menuJumpTo = null;
  if (!wanted || wanted !== pathOf(location)) return;
  const bar = document.querySelector(".event-bar, .lg-tabs");
  if (!bar || bar.dataset.menuJump === "off") return; // the event's own page (Event, a league's About) opens at its top
  if (getComputedStyle(bar).display === "none" || getComputedStyle(bar).position !== "sticky") return;
  window.scrollTo(0, 0);
  const target = Math.max(0, Math.round(bar.getBoundingClientRect().top - parseFloat(getComputedStyle(bar).top)));
  const html = document.documentElement;
  html.style.setProperty("--menu-jump-h", `${target + window.innerHeight}px`);
  html.classList.add("menu-jump");
  window.scrollTo(0, target);
});
