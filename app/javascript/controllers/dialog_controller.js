import { Controller } from "@hotwired/stimulus"

// Opens and closes a <dialog> (the /rankings "How is it calculated?" modals). Escape closes it natively;
// a click on the backdrop (the dialog element itself, outside its content) closes it too. It also closes before Turbo
// swaps or stores the page: a modal dialog taken off the page while open left an iPhone's page frozen (nothing could
// be tapped until a reload; owner, 2026-12-06), and a stored copy would come back open but not modal.
export default class extends Controller {
  static targets = ["dialog"]

  connect() {
    this.closeForSwap = () => { if (this.hasDialogTarget && this.dialogTarget.open) this.dialogTarget.close() }
    document.addEventListener("turbo:before-render", this.closeForSwap)
    document.addEventListener("turbo:before-cache", this.closeForSwap)
  }

  disconnect() {
    document.removeEventListener("turbo:before-render", this.closeForSwap)
    document.removeEventListener("turbo:before-cache", this.closeForSwap)
  }

  open() {
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }
}
