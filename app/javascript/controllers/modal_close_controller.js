import { Controller } from "@hotwired/stimulus";

// Cancel inside the sign-in modal: empties the modal frame. A link would load its page into the frame, and a
// page without that frame leaves Turbo's "Content missing" behind and an error in the console.
// The Judge Center tools use it too (2026-12-12): Escape never throws away what someone typed (a field with text
// keeps the dialog open; a search box clears itself first), and opened as a whole page (no frame) it goes back.
export default class extends Controller {
  close() {
    const frame = this.element.closest("turbo-frame");
    if (!frame) {
      window.history.back();
      return;
    }
    frame.removeAttribute("src");
    frame.innerHTML = "";
  }

  escape(event) {
    const field = event.target;
    const typed = field instanceof HTMLTextAreaElement || field instanceof HTMLInputElement;
    if (typed && field.type !== "radio" && field.type !== "checkbox" && field.value !== "") return;
    this.close();
  }
}
