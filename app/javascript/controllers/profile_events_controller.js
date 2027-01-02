import { Controller } from "@hotwired/stimulus";

// The profile's events: a year and Tournaments · Leagues narrow them, six show until "Show all", and the figures, the
// months, the commanders and the feats follow (the same sums as Profiles::Summary and Profiles::Months; the markup of
// profiles/_figures, _months and _columns). Without JavaScript the page stays as the server wrote it.
const PAGE = 6;
const MONTHS = 24;
const COMMANDERS = 6;

export default class extends Controller {
  static targets = ["list", "more", "noMatch"];

  connect() {
    if (!this.hasListTarget) return;
    this.rows = [...this.listTarget.querySelectorAll("li[data-event]")];
    this.words = JSON.parse(this.listTarget.dataset.words);
    this.expanded = false;
    // Turbo can bring a page back with its controls as they were left: what they say is read each time.
    this.render();
    this.listTarget.toggleAttribute("data-ready", true); // the styles hid the rows past PAGE until now
  }

  year(event) {
    if (event.target.matches("select[data-year]")) this.filtered();
  }

  kind(event) {
    const button = event.target.closest("[data-profile-kinds] button[data-kind]");
    if (!button) return;
    this.kindButtons.forEach((other) => other.setAttribute("aria-pressed", String(other === button)));
    this.filtered();
  }

  more() {
    this.expanded = !this.expanded;
    this.render();
  }

  // private

  get kindButtons() {
    return [...this.element.querySelectorAll("[data-profile-kinds] button[data-kind]")];
  }

  filtered() {
    this.expanded = false;
    this.rows.forEach((row) => { row.querySelector("details").open = false; });
    this.render();
  }

  render() {
    const year = this.element.querySelector("select[data-year]")?.value || "all";
    const kind = this.kindButtons.find((button) => button.getAttribute("aria-pressed") === "true")?.dataset.kind || this.rows[0].dataset.kind;
    const inYear = this.rows.filter((row) => year === "all" || row.dataset.year === year);
    const matched = inYear.filter((row) => row.dataset.kind === kind);
    const shown = new Set(this.expanded ? matched : matched.slice(0, PAGE));
    this.rows.forEach((row) => { row.hidden = !shown.has(row); });
    this.element.querySelectorAll("[data-kind-count]").forEach((node) => {
      node.textContent = inYear.filter((row) => row.dataset.kind === node.dataset.kindCount).length;
    });
    this.element.querySelectorAll("[data-feats][data-kind]").forEach((feats) => { feats.hidden = feats.dataset.kind !== kind; });
    this.noMatchTarget.hidden = matched.length > 0;
    if (this.hasMoreTarget) {
      const more = this.moreTarget;
      more.hidden = matched.length <= PAGE;
      more.textContent = this.expanded ? more.dataset.showLess : more.dataset.showAll.replace("%{count}", matched.length);
    }
    const data = matched.map((row) => row.dataset);
    this.renderFigures(data, this.words[kind]);
    this.renderMonths(data, this.words[kind]);
    this.renderCommanders(data, this.words[kind]);
  }

  renderFigures(rows, words) {
    const sum = (key) => rows.reduce((total, row) => total + Number(row[key]), 0);
    const show = (key, hidden, value, label) => {
      const figure = this.element.querySelector(`[data-figure=${key}]`);
      figure.hidden = hidden;
      figure.querySelector("b").textContent = value;
      if (label) figure.querySelector("span").textContent = label[0].toUpperCase() + label.slice(1);
    };
    const record = [sum("wins"), sum("losses"), sum("draws")];
    const games = record.reduce((a, b) => a + b, 0);
    show("events", false, rows.length, rows.length === 1 ? words.one : words.other);
    show("win_rate", games === 0, percent(record[0], games));
    show("conversion", rows.length === 0, percent(sum("cut"), rows.length));
    const line = this.element.querySelector("[data-profile-line]");
    line.hidden = games === 0;
    line.querySelector("[data-stat=record]").textContent = record.join("-");

    const marked = (key) => rows.filter((row) => row.mark === key).length;
    const marks = { wins: marked("wins"), finals: marked("finals"), cuts: marked("cuts") };
    this.element.querySelector("[data-profile-marks]").hidden = Object.values(marks).every((count) => count === 0);
    Object.entries(marks).forEach(([key, count]) => {
      const mark = this.element.querySelector(`[data-mark=${key}]`), label = mark.querySelector("span");
      mark.hidden = count === 0;
      mark.querySelector("b").textContent = count;
      label.textContent = count === 1 ? label.dataset.one : label.dataset.other;
    });
  }

  renderMonths(rows, words) {
    const box = this.element.querySelector("[data-months]");
    if (!box) return;
    box.hidden = rows.length === 0;
    if (box.hidden) return;
    const index = (row) => Number(row.date.slice(0, 4)) * 12 + Number(row.date.slice(5, 7)) - 1;
    const last = Math.max(...rows.map(index));
    const list = box.querySelector("ol");
    const names = JSON.parse(list.dataset.names);
    box.querySelector("[data-months-title]").textContent = words.months;
    list.replaceChildren(...Array.from({ length: MONTHS }, (_, i) => {
      const month = last - (MONTHS - 1 - i);
      const bar = element("b");
      rows.filter((row) => index(row) === month).sort((a, b) => (b.position === "1") - (a.position === "1")).forEach((row) => {
        const part = element("i", row.position === "1" ? "won" : "on");
        part.title = row.name;
        bar.append(part);
      });
      const cell = element("li");
      cell.append(bar, names[month % 12]);
      return cell;
    }));
  }

  // The rows come newest first, so a pair written in both orders keeps the name of its newest event.
  renderCommanders(rows, words) {
    const box = this.element.querySelector("[data-commanders-box]");
    if (!box) return;
    const played = new Map();
    rows.filter((row) => row.commander).forEach((row) => {
      const one = played.get(row.pair) || { name: row.commander, count: 0, wins: 0, games: 0 };
      one.count += 1;
      one.wins += Number(row.wins);
      one.games += Number(row.wins) + Number(row.losses) + Number(row.draws);
      played.set(row.pair, one);
    });
    const list = box.querySelector("[data-commanders]");
    const arts = JSON.parse(list.dataset.arts);
    const top = [...played.values()].sort((a, b) => b.count - a.count || (a.name < b.name ? -1 : 1)).slice(0, COMMANDERS);
    box.hidden = top.length === 0;
    list.replaceChildren(...top.map(({ name, count, wins, games }) => {
      const title = element("b");
      name.split(/\s+\/\s+/).forEach((part) => title.append(element("span", "", part)));
      const facts = [`${count} ${count === 1 ? words.one : words.other}`];
      if (games > 0) facts.push(`${percent(wins, games)} ${this.words.won}`);
      const text = element("div");
      text.append(title, element("p", "", facts.join(" · ")));
      const line = element("li");
      line.append(commanderArt(name, arts[name]), text);
      return line;
    }));
  }
}

function percent(part, whole) {
  return whole === 0 ? "–" : `${Math.round((part * 100) / whole)}%`;
}

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

// ProfileBandHelper#profile_commander_art.
function commanderArt(name, art) {
  const box = element("span", "pp-art");
  if (!art) {
    box.textContent = name.split(/[\s/+&,]+/).filter(Boolean).map((word) => word[0]).join("").slice(0, 2).toUpperCase();
    box.setAttribute("aria-hidden", "true");
    return box;
  }
  box.title = art.title;
  box.dataset.commanderArt = "";
  art.urls.forEach((url) => {
    const img = element("img");
    img.src = url;
    img.alt = "";
    img.referrerPolicy = "no-referrer";
    box.append(img);
  });
  return box;
}
