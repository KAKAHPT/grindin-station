import { Controller } from "@hotwired/stimulus";

// A share button (an event, a table): opens the page's share dialog with a large QR code of the link, Share… and
// Copy link (owner, 2026-12-11). On a page without the dialog it falls back to the phone's share sheet, or copies
// the link and says so for a moment.
export default class extends Controller {
  static values = { url: String, title: String, copied: String };

  open(event) {
    event.preventDefault();
    event.stopPropagation();
    const url = new URL(this.urlValue, window.location.href).href;
    const dialog = document.querySelector("[data-share-dialog]");
    const sheet = dialog && this.application.getControllerForElementAndIdentifier(dialog, "share-dialog");
    if (sheet) {
      sheet.show(url, this.titleValue);
    } else if (navigator.share) {
      navigator.share({ title: this.titleValue, url }).catch(() => {});
    } else if (navigator.clipboard) {
      navigator.clipboard.writeText(url).then(() => this.showCopied()).catch(() => {});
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
