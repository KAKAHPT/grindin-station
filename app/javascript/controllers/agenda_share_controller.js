import { Controller } from "@hotwired/stimulus";

// Share on the phone's My events: the coming events as text through the phone's own share sheet; where there is none it
// copies the text and the button says so for a moment.
export default class extends Controller {
  static values = { text: String };

  async share() {
    const text = this.textValue;
    if (navigator.share) return navigator.share({ text }).catch(() => {});

    await navigator.clipboard?.writeText(text);
    this.element.dataset.copied = "";
    clearTimeout(this.timer);
    this.timer = setTimeout(() => delete this.element.dataset.copied, 2000);
  }

  disconnect() {
    clearTimeout(this.timer);
  }
}
