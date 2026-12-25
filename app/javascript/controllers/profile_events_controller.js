import { Controller } from "@hotwired/stimulus";

// Public profile: filters (search, year, season, tournaments or leagues), sorts and pages the events table, opens an
// event's detail row with the "+" and recomputes the figures (stats, achievements), events per month and the most
// played commanders from the matching rows, with the same figures as Profiles::Summary; the Tournaments · Leagues
// switch also shows that kind's feats. Without JavaScript the server-rendered table and totals stay as they are.
// The toolbar and the "+" buttons sit in partials, so their clicks and changes reach this element and are picked
// out by what was clicked. Rows past PAGE stay hidden until "Show all"; filtering closes details and resets it.
const PAGE = 6;
const OPEN = ["bg-ink", "text-ground", "border-ink"];
const CLOSED = ["border-line-strong", "text-muted"];
const DEFAULT_DIR = { date: -1, name: 1, position: 1 };

export default class extends Controller {
  static targets = ["search", "table", "more", "noMatch", "header"];

  connect() {
    if (!this.hasTableTarget) return;
    this.rows = [...this.tableTarget.querySelectorAll("tr[data-event]")];
    this.details = new Map(this.rows.map((row) => [row, row.nextElementSibling]));
    this.count = this.element.querySelector("[data-count]");
    // Turbo can restore a cached page whose controls keep their state, so read it back instead of assuming defaults (the search box is read live by matches()).
    this.yearFilter = this.element.querySelector("button[data-year][aria-pressed=\"true\"]")?.dataset.year || "all";
    // Tournaments · Leagues (owner, 2026-12-10): only shown to a player with both; without it every row counts.
    this.kindFilter = this.element.querySelector("[data-profile-kinds] button[aria-pressed=\"true\"]")?.dataset.kind || null;
    const season = this.element.querySelector("select[data-season]");
    this.seasonFilter = season?.value || "all";
    this.expanded = false;
    const sorted = this.headerTargets.find((th) => th.hasAttribute("aria-sort"));
    this.sortKey = sorted?.dataset.sort || "date";
    this.sortDir = sorted ? (sorted.getAttribute("aria-sort") === "ascending" ? 1 : -1) : -1;
    this.render();
    this.tableTarget.toggleAttribute("data-ready", true); // the styles hid the rows past PAGE until now
  }

  search(event) {
    if (event.target !== this.searchTarget) return;
    this.filtered();
  }

  year(event) {
    // Only the toolbar's year buttons: the event rows carry data-year too, and a click on their "+" must not refilter.
    const button = event.target.closest("button[data-year]");
    if (!button) return;
    this.yearFilter = button.dataset.year;
    this.element.querySelectorAll("button[data-year]").forEach((b) => {
      const on = b === button;
      b.classList.toggle("seg-on", on);
      b.setAttribute("aria-pressed", String(on));
    });
    this.filtered();
  }

  kind(event) {
    const button = event.target.closest("[data-profile-kinds] button[data-kind]");
    if (!button) return;
    this.kindFilter = button.dataset.kind;
    this.element.querySelectorAll("[data-profile-kinds] button[data-kind]").forEach((b) => {
      const on = b === button;
      b.classList.toggle("seg-on", on);
      b.setAttribute("aria-pressed", String(on));
    });
    this.element.querySelectorAll("[data-feats][data-kind]").forEach((feats) => {
      feats.hidden = feats.dataset.kind !== this.kindFilter;
    });
    this.filtered();
  }

  season(event) {
    if (!event.target.matches("[data-season]")) return;
    this.seasonFilter = event.target.value;
    this.filtered();
  }

  sort(event) {
    if (event.type === "keydown") {
      if (event.key !== "Enter" && event.key !== " ") return;
      event.preventDefault();
    }
    const key = event.currentTarget.dataset.sort;
    this.sortDir = key === this.sortKey ? -this.sortDir : DEFAULT_DIR[key];
    this.sortKey = key;
    this.headerTargets.forEach((th) => {
      const on = th.dataset.sort === key;
      th.classList.toggle("text-ink", on);
      if (on) th.setAttribute("aria-sort", this.sortDir > 0 ? "ascending" : "descending");
      else th.removeAttribute("aria-sort");
    });
    const body = this.tableTarget.tBodies[0];
    this.rows.sort((a, b) => this.compare(a, b));
    this.rows.forEach((row) => {
      body.insertBefore(row, this.noMatchTarget);
      body.insertBefore(this.details.get(row), this.noMatchTarget);
    });
    this.render();
  }

  toggle(event) {
    const button = event.target.closest("button[aria-controls]");
    if (!button || !button.closest("tr[data-event]")) return;
    this.setOpen(button.closest("tr[data-event]"), button.getAttribute("aria-expanded") !== "true");
  }

  more() {
    this.expanded = !this.expanded;
    this.render();
  }

  // private

  filtered() {
    this.expanded = false;
    this.rows.forEach((row) => this.setOpen(row, false));
    this.render();
  }

  compare(a, b) {
    const x = a.dataset[this.sortKey];
    const y = b.dataset[this.sortKey];
    if (this.sortKey === "position") {
      if (x === "" || y === "") return (x === "") - (y === "");
      return (Number(x) - Number(y)) * this.sortDir;
    }
    if (this.sortKey === "name") return x.localeCompare(y) * this.sortDir;
    return (x < y ? -1 : x > y ? 1 : 0) * this.sortDir;
  }

  matches(row) {
    const q = this.hasSearchTarget ? this.searchTarget.value.trim().toLowerCase() : "";
    const d = row.dataset;
    const text = [d.name, d.organizer, d.commander, d.format].join(" ").toLowerCase();
    return this.ofKind(row) && (q === "" || text.includes(q)) &&
      (this.yearFilter === "all" || d.year === this.yearFilter) &&
      (this.seasonFilter === "all" || d.season === this.seasonFilter);
  }

  ofKind(row) {
    return !this.kindFilter || row.dataset.kind === this.kindFilter;
  }

  setOpen(row, open) {
    const button = row.querySelector("button[aria-controls]");
    this.details.get(row).hidden = !open;
    button.setAttribute("aria-expanded", String(open));
    button.classList.remove(...(open ? CLOSED : OPEN));
    button.classList.add(...(open ? OPEN : CLOSED));
    button.querySelector("[data-sign]").textContent = open ? "–" : "+";
  }

  render() {
    const matched = this.rows.filter((row) => this.matches(row));
    const shown = this.expanded ? matched : matched.slice(0, PAGE);
    this.rows.forEach((row) => {
      const index = shown.indexOf(row);
      row.hidden = index < 0;
      if (row.hidden) this.setOpen(row, false);
      row.toggleAttribute("data-odd", index % 2 === 0);
      row.toggleAttribute("data-last", index >= 0 && index === shown.length - 1);
    });
    this.noMatchTarget.hidden = matched.length > 0;
    this.count.textContent = this.count.dataset.template
      .replace("%{shown}", matched.length).replace("%{total}", this.rows.filter((row) => this.ofKind(row)).length);
    if (this.hasMoreTarget) {
      const more = this.moreTarget;
      more.parentElement.hidden = matched.length <= PAGE;
      more.textContent = this.expanded ? more.dataset.showLess : more.dataset.showAll.replace("%{count}", matched.length);
    }
    this.renderSummary(matched);
  }

  renderSummary(rows) {
    const sum = (key) => rows.reduce((total, row) => total + Number(row.dataset[key]), 0);
    const positions = rows.map((row) => Number(row.dataset.position || 0)).filter((p) => p > 0);
    const cuts = rows.filter((row) => row.dataset.cut === "1").length;
    // Each figure is optional: the judge view and hidden results have none.
    const set = (selector, value) => {
      const node = this.element.querySelector(selector);
      if (node) node.textContent = value;
    };
    set("[data-stat=events]", rows.length);
    set("[data-stat=record]", [sum("wins"), sum("losses"), sum("draws")].join("-"));
    set("[data-stat=win_rate]", percent(sum("wins"), sum("wins") + sum("losses") + sum("draws")));
    set("[data-stat=conversion]", percent(cuts, rows.length));
    set("[data-ach=wins]", positions.filter((p) => p === 1).length);
    set("[data-ach=top4]", positions.filter((p) => p >= 2 && p <= 4).length); // a win is not also a top 4
    const top4 = (row) => { const p = Number(row.dataset.position || 0); return p >= 1 && p <= 4; };
    // cuts outside the top 4: a win or a top 4 is already counted beside it
    set("[data-ach=cuts]", rows.filter((row) => row.dataset.cut === "1" && !top4(row)).length);
    this.renderCommanders(rows);
    this.renderMonths(rows);
  }

  // Same shape as profiles/_band: one square per event in the 12 months up to the newest matching one, best result
  // on top of each month.
  renderMonths(rows) {
    const box = this.element.querySelector("[data-profile-months]");
    if (!box) return;
    const dates = rows.map((row) => row.dataset.date).sort();
    box.classList.toggle("hidden", dates.length === 0);
    if (dates.length === 0) return;
    const [lastYear, lastMonth] = dates.at(-1).split("-").map(Number);
    const months = Array.from({ length: 12 }, (_, i) => {
      const index = lastYear * 12 + (lastMonth - 1) - (11 - i);
      return { year: Math.floor(index / 12), month: (index % 12) + 1, events: [] };
    });
    rows.forEach((row) => {
      const [year, month] = row.dataset.date.split("-").map(Number);
      const slot = months.find((m) => m.year === year && m.month === month);
      if (slot) slot.events.push(row);
    });
    const rank = { "": 0, cut: 1, top4: 2, win: 3 };
    const names = JSON.parse(box.dataset.names);
    const total = months.reduce((n, m) => n + m.events.length, 0);
    box.querySelector("[data-months-total]").textContent =
      (total === 1 ? box.dataset.one : box.dataset.other).replace("%{count}", total);
    box.querySelector("[data-months-grid]").replaceChildren(...months.map(({ month, events }) => {
      const dots = element("div", "pf-month-dots");
      events.sort((a, b) => rank[a.dataset.achievement] - rank[b.dataset.achievement]).forEach((row) => {
        const dot = element("i", `pf-dot pf-dot-${row.dataset.achievement || "played"}`);
        dot.title = row.dataset.name;
        dots.append(dot);
      });
      const cell = element("div", "pf-month");
      cell.append(dots, element("span", "pf-month-name", names[month - 1]));
      return cell;
    }));
  }

  // Same shape as profiles/_band: the most played commander as a band with its art, its events and win rate (wins
  // over games, as Profiles::Summary#commander_win_rates), the others as small round arts with their events and a bar
  // of their win rate. Arts come from data-arts ({ name: { urls, title } }); a name without one shows initials.
  renderCommanders(rows) {
    const tally = new Map();
    rows.forEach(({ dataset: d }) => {
      if (!d.commander) return;
      const t = tally.get(d.commander) || { count: 0, wins: 0, games: 0 };
      t.count += 1;
      t.wins += Number(d.wins);
      t.games += Number(d.wins) + Number(d.losses) + Number(d.draws);
      tally.set(d.commander, t);
    });
    const top = [...tally].sort(([a, x], [b, y]) => y.count - x.count || (a < b ? -1 : a > b ? 1 : 0)).slice(0, 6);
    const box = this.element.querySelector("[data-commanders]");
    if (!box) return; // no band when the player hides their results
    const arts = JSON.parse(box.dataset.arts || "{}");
    const rate = ({ wins, games }) => (games === 0 ? null : Math.round((wins * 100) / games));
    if (top.length === 0) {
      box.replaceChildren(element("p", "text-[11.5px] text-muted", "–"));
      return;
    }
    const [[name, first], ...rest] = top;
    const main = element("div", "pf-cmd-main");
    main.dataset.commanderMain = "";
    const cap = element("div", "pf-cmd-cap");
    const title = element("b", "font-display text-base font-bold leading-snug text-ink min-w-0");
    name.split(/\s+\/\s+/).forEach((part) => title.append(element("span", "block truncate", part)));
    const line = element("span", "pf-cmd-line tabular",
      (first.count === 1 ? box.dataset.eventsOne : box.dataset.eventsOther).replace("%{count}", first.count));
    const firstRate = rate(first);
    if (firstRate !== null) line.append(" · ", element("em", "", box.dataset.rate.replace("%{rate}", `${firstRate}%`)));
    cap.append(title, line);
    main.append(commanderArt(name, arts[name], "pf-cmd-arts"), cap);
    const list = element("ul", "pf-cmd-rest");
    rest.forEach(([other, stats]) => {
      const share = rate(stats);
      const li = document.createElement("li");
      const wr = element("span", "pf-cmd-wr tabular");
      const bar = element("i", "pf-cmd-bar");
      bar.style.setProperty("--w", `${share || 0}%`);
      wr.append(element("u", "", box.dataset.short.replace("%{count}", stats.count)), bar,
        element("span", "", share === null ? "–" : `${share}%`));
      li.append(commanderArt(other, arts[other], "pf-cmd-ava"), element("b", "pf-cmd-name", other), wr);
      list.append(li);
    });
    box.replaceChildren(main, list);
  }
}

function percent(part, whole) {
  return whole === 0 ? "–" : `${Math.round((part * 100) / whole)}%`;
}

function element(tag, className, text) {
  const node = document.createElement(tag);
  node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

// A commander's card art (partners side by side) or its initials, like ProfilesHelper#profile_commander_art.
function commanderArt(name, art, className) {
  if (!art) {
    const initials = name.split(/[\s/+&,]+/).filter(Boolean).map((word) => word[0]).join("").slice(0, 2).toUpperCase();
    const span = element("span", `${className} pf-cmd-ini`, initials);
    span.setAttribute("aria-hidden", "true");
    return span;
  }
  const span = element("span", className);
  span.title = art.title;
  span.dataset.commanderArt = "";
  art.urls.forEach((url) => {
    const img = element("img", "pf-cmd-img");
    img.src = url;
    img.alt = "";
    img.referrerPolicy = "no-referrer";
    span.append(img);
  });
  return span;
}
