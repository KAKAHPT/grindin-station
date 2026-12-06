import { Controller } from "@hotwired/stimulus";

// An event's share button: the phone's own share sheet (copy link, WhatsApp, Instagram, …) with the event's link;
// where the browser has none, the link is copied and the button says so for a moment.
export default class extends Controller {
  static values = { url: String, title: String, copied: String };

  open(event) {
    event.preventDefault();
    event.stopPropagation();
    if (navigator.share) {
      navigator.share({ title: this.titleValue, url: this.urlValue }).catch(() => {});
    } else if (navigator.clipboard) {
      navigator.clipboard.writeText(this.urlValue).then(() => this.showCopied()).catch(() => {});
    }
  }

  showCopied() {
    this.element.dataset.copied = this.copiedValue;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => delete this.element.dataset.copied, 2000);
  }

  disconnect() {
    clearTimeout(this.timer);
  }
}
