import { Controller } from "@hotwired/stimulus";

// Road to Euro on the tournament form: the Tickets field shows while "This tournament gives tickets" is ticked;
// unticking empties it (saved as not a qualifier). The section shows only while the Format select says cEDH.
export default class extends Controller {
  static targets = ["gives", "count", "number"];
  static values = { kept: String };

  connect() {
    if (this.keptValue) this.kept = this.keptValue;
    this.format = this.element.closest("form")?.querySelector("select[name='tournament[game_format]']");
    this.followFormat = () => this.showForFormat();
    this.format?.addEventListener("change", this.followFormat);
    this.showForFormat();
  }

  disconnect() {
    this.format?.removeEventListener("change", this.followFormat);
  }

  toggle() {
    if (!this.hasCountTarget) return;
    const gives = this.givesTarget.checked;
    this.countTarget.hidden = !gives;
    this.numberTarget.required = gives;
    if (gives) {
      this.numberTarget.focus();
    } else {
      this.numberTarget.value = "";
    }
  }

  showForFormat() {
    if (!this.format || this.format.disabled) return;
    const cedh = this.format.value === "commander";
    this.element.hidden = !cedh;
    if (!this.hasGivesTarget) return;
    if (!cedh && this.givesTarget.checked) {
      this.kept = this.numberTarget.value || this.kept;
      this.givesTarget.checked = false;
      this.toggle();
    } else if (cedh && this.kept !== undefined) {
      // Back to cEDH: the tickets as they were.
      this.givesTarget.checked = true;
      this.countTarget.hidden = false;
      this.numberTarget.required = true;
      this.numberTarget.value = this.kept;
      this.kept = undefined;
    }
  }
}
