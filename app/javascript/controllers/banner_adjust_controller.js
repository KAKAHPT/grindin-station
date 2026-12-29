import { Controller } from "@hotwired/stimulus"

// Edit banner, on the account. The first picture chosen opens the window at once, the banner already there with its
// button; Change picture in the window takes another. The window shows the top of the profile as a phone or a computer draws it; the picture is dragged, or
// moved with the arrow keys, and zoomed. The sums are the CSS's (pp-crop in application.css, BannerPosition): the
// picture covers the box, times the zoom; x is the share of what hangs over the sides, y the point of the picture on the
// line just above the name. A screen nobody touched is not sent, so it keeps the automatic cut. Closing saves nothing.
const VIEWS = ["wide", "phone"];
const ARROWS = { ArrowLeft: [-10, 0], ArrowRight: [10, 0], ArrowUp: [0, -10], ArrowDown: [0, 10] };
const PHONE = "(max-width: 639.98px)";
const within = (value, low, high) => Math.min(high, Math.max(low, value));

export default class extends Controller {
  static targets = ["input", "dialog", "view", "frame", "cover", "image", "more", "error", "zoom", "file", "place", "unreadable"];

  connect() {
    this.fit = () => { if (this.hasDialogTarget && this.dialogTarget.open) this.draw(); };
    // A window taken off the page while open froze an iPhone's page (see dialog_controller).
    this.leave = (event) => {
      const kept = event.detail?.renderMethod === "morph" && window.grindinLiveRefresh?.();
      if (!kept && this.hasDialogTarget) this.dialogTarget.close();
    };
    window.addEventListener("resize", this.fit);
    document.addEventListener("turbo:before-render", this.leave);
    document.addEventListener("turbo:before-cache", this.leave);
  }

  disconnect() {
    window.removeEventListener("resize", this.fit);
    document.removeEventListener("turbo:before-render", this.leave);
    document.removeEventListener("turbo:before-cache", this.leave);
    this.forget();
  }

  pick() {
    this.inputTarget.click();
  }

  // The field is emptied at once, so the same picture can be chosen again. One the browser cannot open is said so, and
  // the window, if it is open, goes on with the picture it has.
  async chosen() {
    const file = this.inputTarget.files[0];
    if (!file) return;

    this.inputTarget.value = "";
    this.say(false);
    const address = URL.createObjectURL(file), before = this.shown;
    if (await this.load(address)) {
      this.forget();
      this.local = address;
      this.file = file;
      this.open({}, address);
    } else if (this.wanted === address) {
      URL.revokeObjectURL(address);
      if (this.dialogTarget.open) await this.load(before);
      this.say(true);
    }
  }

  async adjust() {
    this.say(false);
    const address = this.dialogTarget.dataset.picture;
    if (await this.load(address)) this.open(JSON.parse(this.dialogTarget.dataset.place || "{}"), address);
  }

  say(unreadable) {
    const open = this.dialogTarget.open;
    this.unreadableTarget.hidden = !unreadable || open;
    if (open) this.errorTarget.textContent = unreadable ? this.unreadableTarget.textContent : "";
  }

  load(address) {
    const image = this.imageTarget;
    this.wanted = address;
    return new Promise((resolve) => {
      const done = (loaded) => {
        image.onload = image.onerror = null;
        resolve(loaded && this.wanted === address && image.naturalWidth > 0);
      };
      image.onload = () => done(true);
      image.onerror = () => done(false);
      image.src = address;
    });
  }

  // file: the chosen picture on show, which Save banner sends and closing gives up; none while the banner that is
  // already there is moved.
  open(place, address) {
    this.shown = address;
    this.ratio = within(this.imageTarget.naturalWidth / this.imageTarget.naturalHeight, 0.1, 10);
    this.places = {};
    this.set = new Set(VIEWS.filter((view) => place[view]));
    this.set.forEach((view) => { this.places[view] = { ...place[view] }; });
    this.errorTarget.textContent = "";
    if (!this.dialogTarget.open) this.dialogTarget.showModal();
    this.turnTo(window.matchMedia(PHONE).matches ? "phone" : "wide");
  }

  show(event) {
    this.turnTo(event.currentTarget.dataset.view);
  }

  turnTo(view) {
    this.view = view;
    this.frameTarget.dataset.view = view;
    this.viewTargets.forEach((button) => button.setAttribute("aria-pressed", String(button.dataset.view === view)));
    const style = getComputedStyle(this.frameTarget);
    const [height, line] = ["--pp-h", "--pp-line"].map((name) => parseFloat(style.getPropertyValue(name)));
    const width = view === "phone" ? 390 : within(document.documentElement.clientWidth, 1440, 1920);
    this.frameTarget.style.setProperty("--bn-w", `${width}px`);
    this.box = { width, height, line };
    this.places[view] ||= this.automatic(view);
    this.zoomTarget.value = this.places[view].zoom;
    this.draw();
  }

  // Where the picture sits while nobody moves it: the phone's file is cut at its middle, a computer shows it from 30%.
  automatic(view) {
    const { height, line } = this.box, drawn = this.size(1);
    return { x: 0.5, y: (line - (height - drawn.height) * (view === "phone" ? 0.5 : 0.3)) / drawn.height, zoom: 1 };
  }

  size(zoom) {
    const width = Math.max(this.box.width, this.box.height * this.ratio) * zoom;
    return { width, height: width / this.ratio };
  }

  // The picture's corner in the box, from its place.
  corner({ x, y, zoom }) {
    const { width, height, line } = this.box, drawn = this.size(zoom);
    return { left: (width - drawn.width) * x, top: within(line - y * drawn.height, height - drawn.height, 0), drawn };
  }

  place(left, top, zoom) {
    const { width, height, line } = this.box, drawn = this.size(zoom);
    const spare = width - drawn.width;
    this.places[this.view] = {
      x: spare < -0.5 ? within(left / spare, 0, 1) : 0.5,
      y: within((line - within(top, height - drawn.height, 0)) / drawn.height, 0, 1),
      zoom
    };
    this.set.add(this.view);
    this.draw();
  }

  draw() {
    const at = this.places[this.view], { width, height } = this.box, { drawn } = this.corner(at);
    // Before the window is measured: the sentence takes a line or two.
    this.moreTarget.hidden = drawn.width - width > 1 && drawn.height - height > 1;
    const room = this.dialogTarget.querySelector(".bn-top").clientWidth;
    const rest = this.dialogTarget.scrollHeight - this.frameTarget.offsetHeight;
    const tall = Math.max(220, window.innerHeight - 32 - rest);
    this.scale = Math.min(1, room / width, tall / height);
    this.frameTarget.style.setProperty("--bn-scale", this.scale);
    const style = this.coverTarget.style;
    style.setProperty("--ratio", this.ratio);
    style.setProperty("--x", at.x);
    style.setProperty("--y", at.y);
    style.setProperty("--zoom", at.zoom);
  }

  grab(event) {
    if (event.button !== 0 || this.held) return;
    this.held = { id: event.pointerId, x: event.clientX, y: event.clientY, ...this.corner(this.places[this.view]) };
    this.frameTarget.setPointerCapture(event.pointerId);
  }

  drag(event) {
    if (this.held?.id !== event.pointerId) return;
    this.place(this.held.left + (event.clientX - this.held.x) / this.scale,
               this.held.top + (event.clientY - this.held.y) / this.scale, this.places[this.view].zoom);
  }

  drop(event) {
    if (this.held?.id === event.pointerId) this.held = null;
  }

  nudge(event) {
    const step = ARROWS[event.key];
    if (!step) return;
    event.preventDefault();
    const { left, top } = this.corner(this.places[this.view]);
    this.place(left + step[0], top + step[1], this.places[this.view].zoom);
  }

  // The point at the middle of the box stays where it is.
  zoomed() {
    const { width, height } = this.box, { left, top, drawn } = this.corner(this.places[this.view]);
    const zoom = Number(this.zoomTarget.value), grown = this.size(zoom).width / drawn.width;
    this.place(width / 2 - (width / 2 - left) * grown, height / 2 - (height / 2 - top) * grown, zoom);
  }

  fill() {
    const set = VIEWS.filter((view) => this.set.has(view));
    this.placeTarget.value = set.length
      ? JSON.stringify({ ratio: this.ratio, ...Object.fromEntries(set.map((view) => [view, this.places[view]])) })
      : "";
    this.fileTarget.value = "";
    if (this.file) {
      const sent = new DataTransfer();
      sent.items.add(this.file);
      this.fileTarget.files = sent.files;
    }
    this.errorTarget.textContent = "";
  }

  sending(event) {
    this.submission = event.detail.formSubmission;
  }

  // Closed before the answer draws the window anew.
  answered(event) {
    this.submission = null;
    if (event.detail.fetchResponse.succeeded) this.dialogTarget.close();
  }

  sent(event) {
    this.submission = null;
    if (!event.detail.success && !event.detail.fetchResponse) this.errorTarget.textContent = this.errorTarget.dataset.failed;
  }

  close() {
    this.dialogTarget.close();
  }

  // Nothing is kept of a picture that was not saved, and one still on its way is stopped.
  closed() {
    this.submission?.stop();
    this.submission = this.held = null;
    this.fileTarget.value = "";
    this.forget();
  }

  forget() {
    if (this.local) URL.revokeObjectURL(this.local);
    this.local = this.file = null;
  }
}
