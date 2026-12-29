import { Controller } from "@hotwired/stimulus";
import { onApple } from "apple_device";

// The account's part on having the site on the Home screen. application.js keeps the question Chrome, Edge and Samsung's
// browser on Android have ready (window.grindinInstall), and that it was added (window.grindinInstalled), for as long as
// the tab is open. With a question the button asks the phone; without it the words say where it is in the browser's menu.
// On an iPhone there are only words, on a computer both.
export default class extends Controller {
  static targets = ["android", "iphone", "button", "done"];

  connect() {
    this.show = () => this.draw();
    document.addEventListener("install:ready", this.show);
    this.draw();
  }

  disconnect() {
    document.removeEventListener("install:ready", this.show);
  }

  draw() {
    const android = /Android/.test(navigator.userAgent);
    const added = window.grindinInstalled === true;
    this.element.hidden = !added && (navigator.standalone === true || matchMedia("(display-mode: standalone)").matches);
    this.buttonTarget.hidden = added || !window.grindinInstall;
    this.androidTarget.hidden = added || onApple() || Boolean(window.grindinInstall);
    this.iphoneTarget.hidden = android;
    this.doneTarget.hidden = !added;
  }

  // A question can be asked once; the browser has another ready later. One that no longer works leaves the words.
  async add() {
    const question = window.grindinInstall;
    if (!question) return;
    window.grindinInstall = null;
    this.draw();
    try {
      await question.prompt();
      window.grindinInstalled = (await question.userChoice).outcome === "accepted";
    } catch {
      window.grindinInstalled = false;
    }
    this.draw();
  }
}
