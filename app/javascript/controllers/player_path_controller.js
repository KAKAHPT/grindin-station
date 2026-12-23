import { Controller } from "@hotwired/stimulus"

// The standings' player dialog: a name loads that player's path into the frame. The dialog opens as soon as the
// request starts (not when it renders, which could reopen a dialog the reader has just closed) and is emptied on
// close, so the next player never shows over the previous one. While it is open the page behind does not scroll
// (html.path-open), and a page left with it open is cached closed: a restored snapshot would bring it back open but
// no longer on top, sitting under the standings (owner, 2026-12-05).
export default class extends Controller {
  static targets = ["dialog", "frame"]

  connect() {
    this.closeForCache = this.closeForCache.bind(this)
    document.addEventListener("turbo:before-cache", this.closeForCache)
    // A live refresh (league standings, 2026-12-13) morphs the body: while the page is pinned behind the open dialog
    // its style stays, or the page would jump to its top under the dialog.
    this.keepPin = (event) => {
      if (this.scrollY !== undefined && event.target === document.body && event.detail.attributeName === "style") {
        event.preventDefault()
      }
    }
    document.addEventListener("turbo:before-morph-attribute", this.keepPin)
    if (this.dialogTarget.open && !this.dialogTarget.matches(":modal")) this.dialogTarget.close()
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.closeForCache)
    document.removeEventListener("turbo:before-morph-attribute", this.keepPin)
    this.unlock()
  }

  // showModal focuses the first button (the ×), which then shows a focus ring; the dialog takes the focus instead.
  open() {
    if (this.dialogTarget.open) return

    this.dialogTarget.showModal()
    this.dialogTarget.focus()
    this.lock()
  }

  close() {
    this.dialogTarget.close()
    this.unlock()
  }

  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  // The dialog's close event (the ×, the backdrop, Escape).
  clear() {
    this.frameTarget.innerHTML = ""
    this.frameTarget.removeAttribute("src")
    this.unlock()
  }

  closeForCache() {
    if (this.dialogTarget.open) this.dialogTarget.close()
    this.clear()
  }

  // iPhones scroll the page behind a dialog even with overflow hidden, so there the body is also pinned where the
  // reader was and put back there on close. Elsewhere it is not: Back from a profile would find the page at its top.
  lock() {
    if (this.scrollY !== undefined) return

    this.scrollY = window.scrollY
    document.documentElement.classList.add("path-open")
    if (!CSS.supports("-webkit-touch-callout", "none")) return
    Object.assign(document.body.style, { position: "fixed", top: `-${this.scrollY}px`, left: "0", right: "0" })
  }

  unlock() {
    if (this.scrollY === undefined) return

    const y = this.scrollY
    this.scrollY = undefined
    document.documentElement.classList.remove("path-open")
    Object.assign(document.body.style, { position: "", top: "", left: "", right: "" })
    window.scrollTo(0, y)
  }
}
