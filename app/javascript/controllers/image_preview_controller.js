import { Controller } from "@hotwired/stimulus"

// Shows the picture chosen in a file field at once, before the form is saved: the image target takes the local file
// and the placeholder target (the initial, when there was no picture yet) hides.
// reset puts back what the page had, once the field is empty again.
export default class extends Controller {
  static targets = ["image", "placeholder"]

  connect() {
    this.before = { src: this.imageTarget.getAttribute("src"), hidden: this.imageTarget.hidden }
  }

  show(event) {
    const file = event.target.files[0]
    if (!file || !file.type.startsWith("image/")) return

    this.imageTarget.src = URL.createObjectURL(file)
    this.imageTarget.hidden = false
    this.placeholderTargets.forEach((placeholder) => { placeholder.hidden = true })
  }

  reset() {
    if (this.before.src) this.imageTarget.src = this.before.src
    else this.imageTarget.removeAttribute("src")
    this.imageTarget.hidden = this.before.hidden
    this.placeholderTargets.forEach((placeholder) => { placeholder.hidden = false })
  }
}
