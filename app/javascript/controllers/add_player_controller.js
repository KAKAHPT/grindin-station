import { Controller } from "@hotwired/stimulus";

// The roster's Add player dialog: four tabs (by e-mail, by name, manually, several). The e-mail and name tabs pick an
// account from the list of names (people_picker_controller.js), which fills the hidden player_id; the fields of the
// hidden tabs are disabled so only the active tab is submitted.
export default class extends Controller {
  static targets = ["tab", "panel", "playerId", "mode", "table"];
  static values = { mode: String };

  connect() {
    this.show({ params: { mode: this.modeValue } });
  }

  show(event) {
    const mode = event.params?.mode || event.currentTarget?.dataset.mode;
    this.modeValue = mode;
    this.modeTarget.value = mode;
    this.tabTargets.forEach((tab) => {
      const active = tab.dataset.mode === mode;
      tab.setAttribute("aria-selected", String(active));
      tab.classList.toggle("segment-active", active);
      tab.classList.toggle("text-muted", !active);
    });
    this.panelTargets.forEach((panel) => {
      const active = panel.dataset.mode === mode;
      panel.hidden = !active;
      panel.querySelectorAll("input, textarea").forEach((field) => { field.disabled = !active; });
      if (active) this.playerIdTarget.value = panel.dataset.picked || "";
    });
    // A free seat in round 1 is for one player, not for a list of names.
    this.tableTargets.forEach((field) => {
      field.hidden = mode === "list";
      field.querySelector("select").disabled = field.hidden;
    });
  }

  // Each tab remembers who was picked in it.
  picked({ target, detail: { person } }) {
    const panel = target.closest("[data-add-player-target='panel']");
    panel.dataset.picked = person?.id || "";
    this.playerIdTarget.value = panel.dataset.picked;
  }
}
