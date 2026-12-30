import { Controller } from "@hotwired/stimulus";

const PODS = ["commander", "bracket_4", "bracket_3", "bracket_2", "bracket_1", "casual"]; // Event::POD_FORMATS

// Tournament form: the Format select (cEDH, a bracket or casual = pods, any other game format = 1v1). On a new
// tournament Commander | 1v1 over it leaves only that kind's formats in the select, each kind keeping the one picked
// in it. The match length shows only for 1v1, the pairing mode only for multiplayer; switching the format resets the points to that side's defaults (unless the organiser already typed some) and
// swaps the top cut sizes it allows. Under Pairing and Uneven field only the line of the option picked shows, and under
// Points for a bye the word that they count only with byes, while the field has none.
export default class extends Controller {
  static targets = ["format", "kind", "matchGames", "pairing", "standingsExtras", "points", "topCut", "rule", "help", "byeHelp"];
  static values = { points: Object, cutOptions: Object, formats: Object };

  // Points that came back from the server off the format's defaults (a failed create) count as typed.
  connect() {
    const defaults = this.pointsValue[this.format] || {};
    this.pointsTargets.forEach((input) => {
      const value = defaults[input.dataset.attribute];
      if (value !== undefined && input.value !== String(value)) input.dataset.touched = "true";
    });
    this.pickedIn = {};
    if (this.hasKindTarget) this.showKind(this.format, this.formatTarget.value);
    // A browser going back to the page puts back the options picked, not what they show.
    if (this.matchGamesTarget.hidden === (this.format === "one_v_one")) this.change();
    this.explain();
  }

  touch(event) {
    event.currentTarget.dataset.touched = "true";
  }

  pickKind(event) {
    this.pickedIn[this.format] = this.formatTarget.value;
    const kind = event.currentTarget.value;
    this.showKind(kind, this.pickedIn[kind]);
    this.formatTarget.dispatchEvent(new Event("change", { bubbles: true }));
  }

  showKind(kind, value) {
    this.kindTargets.forEach((radio) => { radio.checked = radio.value === kind; });
    this.formatTarget.replaceChildren(...this.formatsValue[kind].map(([label, format]) => new Option(label, format)));
    if (value) this.formatTarget.value = value;
  }

  get format() {
    return PODS.includes(this.formatTarget.value) ? "multiplayer" : "one_v_one";
  }

  change() {
    const format = this.format;
    this.matchGamesTarget.hidden = format !== "one_v_one";
    this.pairingTarget.hidden = format === "one_v_one";
    if (this.hasStandingsExtrasTarget) this.standingsExtrasTarget.hidden = format === "one_v_one";

    if (!this.pointsTargets.some((input) => input.dataset.touched)) {
      const defaults = this.pointsValue[format] || {};
      this.pointsTargets.forEach((input) => {
        if (input.dataset.attribute in defaults) input.value = defaults[input.dataset.attribute];
      });
    }

    if (this.hasTopCutTarget) this.swapCutOptions(this.cutOptionsValue[format] || []);
    this.explain();
  }

  explain() {
    const picked = this.ruleTargets.map((select) => select.value);
    this.helpTargets.forEach((line) => { line.hidden = !picked.includes(line.dataset.option); });
    this.byeHelpTarget.hidden = this.format === "one_v_one" || picked.includes("byes");
  }

  // Keeps the blank "Suggested" option and the current pick when the new format allows it.
  swapCutOptions(options) {
    const select = this.topCutTarget;
    const current = select.value;
    [...select.options].filter((option) => option.value !== "").forEach((option) => option.remove());
    options.forEach(([label, value]) => select.add(new Option(label, value)));
    select.value = options.some(([, value]) => String(value) === current) ? current : "";
  }
}
