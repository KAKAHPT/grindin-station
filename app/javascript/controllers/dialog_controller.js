import { Controller } from "@hotwired/stimulus"

// Opens and closes a <dialog> (the /rankings "How is it calculated?" modals). Escape closes it natively;
// a click on the backdrop (the dialog element itself, outside its content) closes it too. It also closes before Turbo
// swaps or stores the page: a modal dialog taken off the page while open left an iPhone's page frozen (nothing could
// be tapped until a reload; owner, 2026-12-06), and a stored copy would come back open but not modal. Not when the page
// morphs for someone else's change (window.grindinLiveRefresh, application.js): the dialog then stays on the page as it
// is, so it stays open with what was typed in it (owner, 2026-12-12).
export default class extends Controller {
  static targets = ["dialog", "focus"]

  connect() {
    this.closeForSwap = (event) => {
      const kept = event.type === "turbo:before-render" && event.detail?.renderMethod === "morph" &&
        window.grindinLiveRefresh?.()
      if (!kept && this.hasDialogTarget && this.dialogTarget.open) this.dialogTarget.close()
    }
    document.addEventListener("turbo:before-render", this.closeForSwap)
    document.addEventListener("turbo:before-cache", this.closeForSwap)
  }

  disconnect() {
    document.removeEventListener("turbo:before-render", this.closeForSwap)
    document.removeEventListener("turbo:before-cache", this.closeForSwap)
  }

  open() {
    this.dialogTarget.showModal()
    // The field the dialog is for, when it names one (the feed's text), instead of its first button.
    if (this.hasFocusTarget) this.focusTarget.focus()
  }

  close() {
    this.dialogTarget.close()
  }

  // A dialog that stands in the page on a wide screen (the feed's two boxes) is not left modal when the screen turns
  // that wide while it is open (a tablet turned on its side). Asked for with resize@window.
  widened() {
    if (this.dialogTarget.open && getComputedStyle(this.dialogTarget).position !== "fixed") this.close()
  }

  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }
}
