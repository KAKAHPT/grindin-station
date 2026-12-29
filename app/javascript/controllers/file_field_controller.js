import { Controller } from "@hotwired/stimulus"

// Shows the chosen file's name in shared/_file_field (the native input is invisible over the box; the account's picture
// buttons have no name to show). A file bigger than the field's limit (max value, in bytes) is refused at once: the field
// is emptied, so it is never sent, and a dialog says the picture's size and the limit. The change event then stops here,
// so a picture preview never shows it, and "refused" tells the preview that nothing is chosen any more.
export default class extends Controller {
  static targets = ["name", "dialog", "message"]
  static values = { max: Number }

  connect() {
    this.show()
  }

  show(event) {
    const input = this.element.querySelector("input[type=file]")
    const file = input.files[0]
    if (file && this.hasMaxValue && file.size > this.maxValue) {
      event?.stopPropagation()
      input.value = ""
      this.dispatch("refused")
      this.refuse(file)
    }
    if (!this.hasNameTarget) return
    const kept = input.files[0]
    this.nameTarget.textContent = kept ? kept.name : this.nameTarget.dataset.empty
  }

  refuse(file) {
    // In the page's language: 6.0 MB in English, 6,0 MB in Portuguese and Spanish.
    const size = (file.size / 1048576).toLocaleString(document.documentElement.lang || undefined,
      { minimumFractionDigits: 1, maximumFractionDigits: 1 })
    this.messageTarget.textContent = this.dialogTarget.dataset.message.replace("%{size}", size)
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }
}
