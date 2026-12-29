import { Controller } from "@hotwired/stimulus"

// The requests of Admin > Organizers: Approve opens the request's window (admin/organizers/_approve), and choosing
// another language there writes the usual text in it, unless the text was edited: what somebody wrote is never replaced.
export default class extends Controller {
  open({ params }) {
    document.getElementById(params.window).showModal()
  }

  translate({ target }) {
    const texts = JSON.parse(target.form.dataset.texts)
    const field = target.form.elements.text
    if (Object.values(texts).includes(field.value)) field.value = texts[target.value]
  }
}
