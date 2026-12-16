import { Controller } from "@hotwired/stimulus";

// Road to Euro on the tournament form: the Tickets field shows while "This tournament gives tickets" is ticked;
// unticking empties it (saved as not a qualifier). The section hides when the Format select picks a 1v1 format.
export default class extends Controller {
  static targets = ["gives", "count", "number"];

  connect() {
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
    const pods = this.format.value === "commander";
    this.element.hidden = !pods;
    if (!pods && this.hasGivesTarget && this.givesTarget.checked) {
      this.givesTarget.checked = false;
      this.toggle();
    }
  }
}
