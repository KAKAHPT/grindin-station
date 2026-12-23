import { Controller } from "@hotwired/stimulus";

// Public top-cut bracket: draws the wires between the stages' table cards (an SVG overlay sized to the layout)
// and, under 640 px, shows one stage at a time: the round the page is on (the round buttons change it). Redrawn on resize, after a live morph refresh
// and when the pairings search hides cards. A morph (a live refresh, or a change of round in place) drops the stages'
// data-open marks, so the open stage is put back after it; a change of round opens that round's stage.
export default class extends Controller {
  static targets = ["wires", "stage"];
  static values = { open: Number };

  connect() {
    this.redraw = this.redraw.bind(this);
    this.reshow = () => { this.show(this.current); this.redraw(); this.bringBack(); };
    this.show(this.openValue);
    addEventListener("resize", this.redraw);
    document.addEventListener("turbo:morph", this.reshow);
    document.addEventListener("input", this.redraw);
    if (document.fonts?.ready) document.fonts.ready.then(this.redraw);
    this.redraw();
  }

  disconnect() {
    removeEventListener("resize", this.redraw);
    document.removeEventListener("turbo:morph", this.reshow);
    document.removeEventListener("input", this.redraw);
  }

  openValueChanged(number, before) {
    this.moved = before !== undefined && before !== number;
    this.show(number);
  }

  // A shorter stage came out while the reader was further down: with no table left on the screen, back to the top of
  // the pairings instead of the page's footer.
  bringBack() {
    if (!this.moved) return;
    this.moved = false;
    const seen = [...this.element.querySelectorAll("[data-bracket-card]")].some((card) => {
      const box = card.getBoundingClientRect();
      return box.height > 0 && box.bottom > 120 && box.top < window.innerHeight;
    });
    if (!seen) document.querySelector("[data-to-top-anchor]")?.scrollIntoView({ block: "start" });
  }

  show(number) {
    this.current = number;
    this.stageTargets.forEach((stage) => { stage.dataset.open = Number(stage.dataset.bracketStage) === number; });
  }

  redraw() {
    if (!this.hasWiresTarget) return;
    const svg = this.wiresTarget;
    if (getComputedStyle(svg).display === "none") return;
    const origin = this.element.getBoundingClientRect();
    const box = (el) => {
      const r = el.getBoundingClientRect();
      return { x: r.left - origin.left + r.width / 2, top: r.top - origin.top, bottom: r.bottom - origin.top };
    };
    const groups = this.stageTargets.map((stage) =>
      [...stage.querySelectorAll("[data-bracket-card]")].filter((card) => !card.hidden)
    );
    let d = "";
    for (let i = 0; i < groups.length - 1; i++) {
      const from = groups[i].map(box);
      const to = groups[i + 1].map(box);
      if (!from.length || !to.length) continue;
      const y = Math.max(...from.map((b) => b.bottom)) + 28;
      // A 1v1 bracket wires each pair of tables to its own next table; a reseeded cut shares one bus.
      const pairs = from.length === to.length * 2 && !groups[i].some((card) => card.hasAttribute("data-byes"));
      const sets = pairs ? to.map((t, j) => [[from[2 * j], from[2 * j + 1]], [t]]) : [[from, to]];
      for (const [f, t] of sets) {
        const xs = [...f, ...t].map((b) => b.x);
        d += `M${Math.min(...xs)} ${y}H${Math.max(...xs)}`;
        f.forEach((b) => { d += `M${b.x} ${b.bottom}V${y}`; });
        t.forEach((b) => { d += `M${b.x} ${y}V${b.top}`; });
      }
    }
    svg.querySelector("path").setAttribute("d", d);
  }
}
