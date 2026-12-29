import { Controller } from "@hotwired/stimulus";
import { onApple } from "apple_device";

// The account's part on having the site on the Home screen. application.js keeps the question Chrome, Edge and Samsung's
// browser on Android have ready (window.grindinInstall): with it the button asks the phone; without it the words say
// where it is in the browser's menu. On an iPhone there are only words, on a computer both.
export default class extends Controller {
  static targets = ["android", "iphone", "button", "done"];

  connect() {
    this.show = () => this.draw();
    this.added = () => { this.element.dataset.added = "true"; this.draw(); };
    document.addEventListener("install:ready", this.show);
    window.addEventListener("appinstalled", this.added);
    this.draw();
  }

  disconnect() {
    document.removeEventListener("install:ready", this.show);
    window.removeEventListener("appinstalled", this.added);
  }

  draw() {
    const android = /Android/.test(navigator.userAgent);
    const added = this.element.dataset.added === "true";
    this.element.hidden = !added && (navigator.standalone === true || matchMedia("(display-mode: standalone)").matches);
    this.buttonTarget.hidden = added || !window.grindinInstall;
    this.androidTarget.hidden = added || onApple() || Boolean(window.grindinInstall);
    this.iphoneTarget.hidden = android;
    this.doneTarget.hidden = !added;
  }

  // A question can be asked once; the browser has another ready later.
  async add() {
    const question = window.grindinInstall;
    if (!question) return;
    window.grindinInstall = null;
    await question.prompt();
    const { outcome } = await question.userChoice;
    if (outcome === "accepted") this.added();
    else this.draw();
  }
}
