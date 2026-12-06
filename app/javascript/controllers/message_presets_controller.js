import { Controller } from "@hotwired/stimulus"

// Message players (organizer/event_messages/_composer): a ready-made message fills the box, ready to be changed.
export default class extends Controller {
  static targets = ["body"]

  pick({ params: { text } }) {
    this.bodyTarget.value = text
    this.bodyTarget.focus()
  }
}
