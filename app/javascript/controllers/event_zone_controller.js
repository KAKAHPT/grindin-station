import { Controller } from "@hotwired/stimulus";

// The Time zone field of the event form: on a new event, picking a country picks its main zone, until the organizer
// picks a zone by hand. On a saved event the country moves nothing: players may already be registered for that time.
export default class extends Controller {
  static targets = ["zone"];
  static values = { follow: Boolean };

  connect() {
    this.country = this.element.closest("form")?.querySelector("select[name$='[country]']");
    this.followCountry = () => this.moveToCountry();
    this.country?.addEventListener("change", this.followCountry);
  }

  disconnect() {
    this.country?.removeEventListener("change", this.followCountry);
  }

  picked() {
    this.followValue = false;
  }

  moveToCountry() {
    if (!this.followValue || !this.country.value) return;
    const zone = this.zoneTarget.querySelector(`option[data-countries~="${this.country.value}"]`);
    if (zone) this.zoneTarget.value = zone.value;
  }
}
