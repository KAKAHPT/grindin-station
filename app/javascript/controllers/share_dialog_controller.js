import { Controller } from "@hotwired/stimulus";

// The share dialog (shared/_share_dialog, owner 2026-12-11): a large QR code of the link, the link itself, Share…
// (the phone's share sheet, shown only where the browser has one) and Copy link. Closes before Turbo swaps or
// stores the page, as every dialog does (an open modal swapped out froze an iPhone's page).
export default class extends Controller {
  static targets = ["title", "qr", "link", "native", "copy"];
  static values = { copied: String, qrUrl: String };

  connect() {
    // Someone else's change (a player joins the shared table) leaves the QR on the screen, as in dialog_controller.
    this.closeForSwap = (event) => {
      const kept = event.type === "turbo:before-render" && event.detail?.renderMethod === "morph" &&
        window.grindinLiveRefresh?.();
      if (!kept && this.element.open) this.element.close();
    };
    document.addEventListener("turbo:before-render", this.closeForSwap);
    document.addEventListener("turbo:before-cache", this.closeForSwap);
  }

  disconnect() {
    document.removeEventListener("turbo:before-render", this.closeForSwap);
    document.removeEventListener("turbo:before-cache", this.closeForSwap);
    clearTimeout(this.timer);
  }

  show(url, title) {
    this.url = url;
    this.title = title;
    const link = new URL(url, window.location.href);
    this.titleTarget.textContent = title;
    this.linkTarget.textContent = link.host + link.pathname + link.search;
    this.qrTarget.src = `${this.qrUrlValue}?path=${encodeURIComponent(link.pathname + link.search + link.hash)}`;
    this.nativeTarget.hidden = !navigator.share;
    delete this.copyTarget.dataset.copied;
    this.element.showModal();
  }

  native() {
    navigator.share?.({ title: this.title, url: this.url }).catch(() => {});
  }

  copy() {
    navigator.clipboard?.writeText(this.url).then(() => {
      this.copyTarget.dataset.copied = this.copiedValue;
      clearTimeout(this.timer);
      this.timer = setTimeout(() => delete this.copyTarget.dataset.copied, 2000);
    }).catch(() => {});
  }

  close() {
    this.element.close();
  }

  backdrop(event) {
    if (event.target === this.element) this.close();
  }
}
