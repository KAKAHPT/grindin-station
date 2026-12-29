import { Controller } from "@hotwired/stimulus";

// The account's Phone notices switch (Push): it shows what this browser is really in, with the reason under it when the
// notices cannot be turned on here, and turns them on and off at once. Turning on asks for the permission first,
// straight from the tap (Safari refuses it otherwise); then the worker is registered and the browser's address and keys
// go to the site in a plain form. Anything that fails puts the switch back.
export default class extends Controller {
  static targets = ["switch", "state", "form", "off", "failed"];
  static values = { key: String, on: Boolean };

  connect() {
    this.show();
  }

  async show() {
    const now = await this.current();
    this.switchTarget.checked = now === "on";
    this.switchTarget.disabled = now !== "on" && now !== "off";
    this.stateTargets.forEach((block) => { block.hidden = block.dataset.state !== now; });
  }

  async current() {
    if (this.needsHomeScreen) return "install";
    if (!("serviceWorker" in navigator) || !("PushManager" in window) || !("Notification" in window)) return "unsupported";
    if (Notification.permission === "denied") return "blocked";
    const worker = await navigator.serviceWorker.getRegistration();
    const subscription = await worker?.pushManager.getSubscription();
    return this.onValue && subscription ? "on" : "off";
  }

  // An iPhone or iPad (which calls itself a Mac) gives notices only to a site opened from its Home Screen.
  get needsHomeScreen() {
    const apple = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
      (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1);
    return apple && !navigator.standalone;
  }

  turn() {
    this.failedTarget.hidden = true;
    this.switchTarget.disabled = true;
    if (this.switchTarget.checked) this.turnOn();
    else this.offTarget.requestSubmit();
  }

  async turnOn() {
    try {
      if (await Notification.requestPermission() !== "granted") return await this.show();
      const { endpoint, keys } = (await this.subscribe()).toJSON();
      const values = { endpoint, ...keys };
      this.formTarget.querySelectorAll("[data-phone-notices-field]").forEach((field) => {
        field.value = values[field.dataset.phoneNoticesField];
      });
      this.formTarget.requestSubmit();
    } catch {
      this.fail();
    }
  }

  // Sent, the page comes back with the answer; not sent, the switch goes back.
  sent(event) {
    if (!event.detail.success) this.fail();
  }

  fail() {
    this.failedTarget.hidden = false;
    this.show();
  }

  async subscribe() {
    await navigator.serviceWorker.register("/service-worker.js");
    const { pushManager } = await navigator.serviceWorker.ready;
    // One made with another key is of no use and stops a new one.
    await (await pushManager.getSubscription())?.unsubscribe();
    return pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: this.siteKey });
  }

  get siteKey() {
    const text = atob(this.keyValue.replace(/-/g, "+").replace(/_/g, "/"));
    return Uint8Array.from(text, (character) => character.charCodeAt(0));
  }
}
