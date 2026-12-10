import { Controller } from "@hotwired/stimulus"

// The deck box on a registration form (Moxfield decks, 2026-12-09): picking one of My decks loads its preview into
// the frame; Import sends a pasted link to My decks (the deck appears as importing and is picked); while the picked
// deck is importing the preview reloads every 3 s (a local read, never Moxfield) and the form's buttons wait.
export default class extends Controller {
  static targets = ["select", "link", "frame", "error"]
  static values = { previewUrl: String, importUrl: String, failed: String, tooMany: String }

  connect() {
    this.loaded = () => this.settle()
    this.frameTarget.addEventListener("turbo:frame-load", this.loaded)
    this.settle()
  }

  disconnect() {
    this.frameTarget.removeEventListener("turbo:frame-load", this.loaded)
    clearTimeout(this.timer)
  }

  pick() {
    this.showError("")
    const id = this.selectTarget.value
    if (id) {
      this.frameTarget.src = this.previewUrlValue.replace("ID", id)
    } else {
      this.frameTarget.removeAttribute("src")
      this.frameTarget.innerHTML = ""
    }
    this.settle()
  }

  async import() {
    const link = this.linkTarget.value.trim()
    if (!link) return
    this.showError("")
    const token = document.querySelector("meta[name='csrf-token']")?.content
    const body = new FormData()
    body.append("deck[link]", link)
    const response = await fetch(this.importUrlValue, {
      method: "POST", body, headers: { Accept: "application/json", "X-CSRF-Token": token || "" }
    }).catch(() => null)
    if (!response?.ok) {
      const data = await response?.json().catch(() => null)
      this.showError(response?.status === 429 ? this.tooManyValue : (data?.error || this.failedValue))
      return
    }
    const deck = await response.json()
    let option = [...this.selectTarget.options].find((o) => o.value === deck.id)
    if (!option) {
      option = new Option(deck.label, deck.id)
      this.selectTarget.add(option)
    }
    this.selectTarget.value = deck.id
    this.linkTarget.value = ""
    this.pick()
  }

  // Refresh / Try again inside the preview (plain buttons: the preview sits inside the registration form).
  async refresh(event) {
    this.showError("")
    const token = document.querySelector("meta[name='csrf-token']")?.content
    const response = await fetch(event.currentTarget.dataset.url, {
      method: "PATCH", headers: { Accept: "application/json", "X-CSRF-Token": token || "" }
    }).catch(() => null)
    if (!response?.ok) {
      const data = await response?.json().catch(() => null)
      this.showError(response?.status === 429 ? this.tooManyValue : (data?.error || this.failedValue))
      return
    }
    this.reloadPreview()
  }

  // The registered deck comes drawn with the page, so its frame may have no src yet: give it the picked deck's.
  reloadPreview() {
    const id = this.selectTarget.value
    if (this.frameTarget.src || !id) this.frameTarget.reload()
    else this.frameTarget.src = this.previewUrlValue.replace("ID", id)
  }

  // After each preview: name the option, keep reloading while importing, let the form go only when it may.
  settle() {
    clearTimeout(this.timer)
    const preview = this.frameTarget.querySelector("[data-deck-preview]")
    const state = preview?.dataset.deckPreview
    const option = this.selectTarget.selectedOptions[0]
    if (preview?.dataset.deckLabel && option?.value) option.text = preview.dataset.deckLabel
    if (state === "importing") this.timer = setTimeout(() => this.reloadPreview(), 3000)
    const waiting = Boolean(this.selectTarget.value) && state !== "ready"
    this.element.closest("form")?.querySelectorAll("button[type=submit], input[type=submit]").forEach((button) => {
      button.disabled = waiting
    })
  }

  showError(text) {
    if (!this.hasErrorTarget) return
    this.errorTarget.textContent = text
    this.errorTarget.hidden = !text
  }
}
