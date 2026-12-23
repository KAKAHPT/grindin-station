import { Controller } from "@hotwired/stimulus";

// The dashboard's events table (owner's option A, 2026-12-16): the search (name and town, any case, accents ignored),
// State, Type and Date menus, sort by a column's head, Archived (the finished and canceled events in place of those to
// come; State and Date do not apply to them and hide), Columns (kept on this device) and See all: the first five events
// show until it is tapped, and a search or a filter always looks at them all. Everything is read from the page itself
// (the picked buttons, the search box), so a page put back by Turbo shows what its controls say.
const COLUMNS_KEY = "grindin:dashboard-columns";
const SHOWN = 5; // OrganizerDashboardTableHelper::TABLE_SHOWN
const STATE_ORDER = ["live", "open", "closed", "draft", "finished", "canceled"];

const plain = (text) => text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();

export default class extends Controller {
  static targets = ["search", "menu", "archive", "part", "table", "row"];

  connect() {
    let hidden = [];
    try { hidden = JSON.parse(localStorage.getItem(COLUMNS_KEY) || "[]"); } catch { /* storage refused: every column */ }
    if (!Array.isArray(hidden)) hidden = [];
    this.element.querySelectorAll("input[data-column]").forEach((box) => { box.checked = !hidden.includes(box.dataset.column); });
    this.columnsShown();
    this.apply();
  }

  filter() { this.apply(); }

  pick(event) {
    const button = event.currentTarget;
    const menu = button.closest("[data-dashboard-filter]");
    menu.querySelectorAll("[data-filter-value]").forEach((other) => other.setAttribute("aria-checked", String(other === button)));
    this.apply();
  }

  archive() {
    const on = !this.archived;
    this.archiveTargets.forEach((button) => button.setAttribute("aria-pressed", String(on)));
    if (on) {
      // The finished events are a list: the Calendar and the Week show only those to come.
      const list = document.querySelector("[data-view-pick='list']");
      if (list && list.getAttribute("aria-pressed") !== "true") list.click();
    }
    this.apply();
  }

  all(event) {
    const button = event.currentTarget;
    const open = button.getAttribute("aria-expanded") !== "true";
    button.setAttribute("aria-expanded", String(open));
    button.querySelector("[data-all-label]").textContent = open ? button.dataset.less : button.dataset.more;
    this.apply();
    // The rest folded away above the finger: back to the top of the events.
    if (!open && this.element.getBoundingClientRect().top < 0) this.element.scrollIntoView({ block: "start" });
  }

  get archived() {
    return this.archiveTargets.some((button) => button.getAttribute("aria-pressed") === "true");
  }

  apply() {
    const archived = this.archived;
    const query = this.hasSearchTarget ? plain(this.searchTarget.value) : "";
    const picks = {};
    this.menuTargets.forEach((menu) => {
      const picked = menu.querySelector("[data-filter-value][aria-checked='true']");
      const value = picked ? picked.dataset.filterValue : "";
      const off = archived && menu.dataset.upcomingOnly === "true";
      menu.hidden = off;
      if (off) menu.open = false;
      picks[menu.dataset.dashboardFilter] = off ? "" : value;
      menu.querySelector("summary").toggleAttribute("data-active", !off && value !== "");
      const label = menu.querySelector("[data-filter-label]");
      if (!label.dataset.name) label.dataset.name = label.textContent;
      label.textContent = value && picked ? picked.textContent : label.dataset.name;
    });

    const narrowed = query !== "" || Object.values(picks).some((value) => value !== "");
    this.partTargets.forEach((part) => {
      part.hidden = (part.dataset.dashboardPart === "archived") !== archived;
      const rows = [...part.querySelectorAll("tr[data-event]")];
      const all = part.querySelector("[data-dashboard-all]");
      const limit = narrowed || !all || all.getAttribute("aria-expanded") === "true" ? Infinity : SHOWN;
      if (all) all.hidden = narrowed;
      let shown = 0;
      rows.forEach((row) => {
        const match = (!query || plain(row.dataset.search || "").includes(query))
          && Object.entries(picks).every(([key, value]) => !value || row.dataset[key] === value);
        if (match) shown += 1;
        row.hidden = !match || shown > limit;
        delete row.dataset.over;
      });
      const none = part.querySelector("[data-dashboard-no-match]");
      if (none) none.hidden = rows.length === 0 || shown > 0;
    });
  }

  sort(event) {
    const head = event.currentTarget.closest("th");
    const table = head.closest("table");
    const key = head.dataset.sort;
    const ascending = head.getAttribute("aria-sort") !== "ascending";
    table.querySelectorAll("th[data-sort]").forEach((th) => th.setAttribute("aria-sort", "none"));
    head.setAttribute("aria-sort", ascending ? "ascending" : "descending");

    const body = table.tBodies[0];
    const value = (row) => {
      if (key === "name") return plain(row.querySelector("[data-event-name] b")?.textContent || "");
      if (key === "registered") return Number(row.dataset.registered || 0);
      if (key === "state") return STATE_ORDER.indexOf(row.dataset.state);
      return row.dataset.start ? Number(row.dataset.start) : null;
    };
    const rows = [...body.rows].sort((a, b) => {
      const x = value(a);
      const y = value(b);
      // Events without a date stay last whichever way the dates run.
      if (x === null || y === null) return (x === null) - (y === null) || Number(a.dataset.order) - Number(b.dataset.order);
      const order = typeof x === "string" ? x.localeCompare(y) : x - y;
      return (ascending ? order : -order) || Number(a.dataset.order) - Number(b.dataset.order);
    });
    rows.forEach((row) => body.appendChild(row));
    this.apply();
  }

  column() {
    const hidden = [...this.element.querySelectorAll("input[data-column]")]
      .filter((box) => !box.checked).map((box) => box.dataset.column);
    try { localStorage.setItem(COLUMNS_KEY, JSON.stringify(hidden)); } catch { /* not kept, still applied */ }
    this.columnsShown();
  }

  columnsShown() {
    const hidden = [...this.element.querySelectorAll("input[data-column]")]
      .filter((box) => !box.checked).map((box) => box.dataset.column);
    if (hidden.length) this.element.dataset.hide = hidden.join(" ");
    else delete this.element.dataset.hide;
  }
}
