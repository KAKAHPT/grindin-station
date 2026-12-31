import { Controller } from "@hotwired/stimulus";

// Pairings search: hides the table cards without a player whose name contains the typed text. A card with a
// data-table-number (the Judge Center's tables) also stays when the text is its table number.
// cards: the card selector (default the organizer round page's pod cards; public pairings pass [data-pairing-table]).
// Buttons with a data-view (view targets) also choose which cards are listed: "all", or those with that word in their
// data-table-views. The choice goes on the element (data-view, for the styles) and stays in this browser's session under
// the keep value; a list with no card at all shows its viewNone line.
// A live morph refresh puts the cards back as the server sent them: the filter runs again on turbo:morph
// (the public search input is data-turbo-permanent, so its text survives the morph).
export default class extends Controller {
  static targets = ["input", "none", "view", "viewNone"];
  static values = { cards: { type: String, default: "[id^='pod_']" }, keep: String };

  connect() {
    this.filter = this.filter.bind(this);
    document.addEventListener("turbo:morph", this.filter);
    if (this.hasViewTarget) this.filter();
  }

  disconnect() {
    document.removeEventListener("turbo:morph", this.filter);
  }

  pick(event) {
    this.view = event.currentTarget.dataset.view;
    this.filter();
  }

  get view() {
    if (!this.hasViewTarget) return "all";
    try {
      return sessionStorage.getItem(this.keepValue) || "all";
    } catch {
      return this.picked || "all"; // storage blocked (private window)
    }
  }

  set view(name) {
    this.picked = name;
    try {
      sessionStorage.setItem(this.keepValue, name);
    } catch {
      // It lasts until the page is left.
    }
  }

  filter() {
    // A morph that removes this controller's element fires turbo:morph before Stimulus disconnects it.
    if (!this.hasInputTarget) return;

    const q = this.inputTarget.value.trim().toLowerCase();
    const view = this.view;
    let listed = 0;
    let shown = 0;
    document.querySelectorAll(this.cardsValue).forEach((card) => {
      const names = [...card.querySelectorAll("[data-name]")].map((el) => el.dataset.name.toLowerCase());
      const table = card.dataset.tableNumber === q;
      const inView = view === "all" || (card.dataset.tableViews || "").split(" ").includes(view);
      card.hidden = !inView || (q !== "" && !table && !names.some((n) => n.includes(q)));
      if (inView) listed += 1;
      if (!card.hidden) shown += 1;
    });
    if (this.hasNoneTarget) this.noneTarget.hidden = q === "" || shown > 0 || (view !== "all" && listed === 0);
    if (!this.hasViewTarget) return;

    this.element.dataset.view = view;
    this.viewTargets.forEach((button) => button.setAttribute("aria-pressed", String(button.dataset.view === view)));
    this.viewNoneTargets.forEach((line) => { line.hidden = line.dataset.view !== view || listed > 0; });
  }
}
