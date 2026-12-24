// The menu of the live counter (shared/_live_counter_menu; owner's pick A, "the table turns", 2026-12-24). It draws
// itself from two numbers: `p`, how far the four quadrants have become cards round the ring (0 the counter, 1 the menu),
// and `a`, how many places the table has turned clockwise. Springs move both; everything on screen is placed from them
// in render(). The live counter controller owns the lives, the places and the forms; `host` is what it lends:
//   start          the corner of seat 1 now
//   place(corner)  puts seat 1 at a corner (0 top left, clockwise) in the counter underneath, and remembers it
const mod = (n, m) => ((n % m) + m) % m;
const lerp = (from, to, t) => from + (to - from) * t;
const clamp = (v, min = 0, max = 1) => Math.min(max, Math.max(min, v));
const smooth = (t) => { t = clamp(t); return t * t * (3 - 2 * t); };
// The corners, clockwise from the top left.
const SX = [-1, 1, 1, -1], SY = [-1, -1, 1, 1];
// A result waits this long for its second touch; touches closer together than HURRY are one hurried touch. Call a judge,
// which asks nothing, is deaf for FRESH after the menu was drawn again: the finger was on its way to what was there.
const ASK_MS = 5000, HURRY_MS = 450, FRESH_MS = 600;

export default class LiveCounterMenu {
  constructor(root, host) {
    this.root = root;
    this.host = host;
    this.p = this.pv = this.a = this.av = this.target = this.fade = 0;
    this.freshAt = -FRESH_MS;
    this.listeners = new AbortController();
    const on = (node, type, run) => node.addEventListener(type, run.bind(this), { signal: this.listeners.signal });
    on(root, "pointerdown", this.press);
    // On the window: a flick may leave the menu before its first move is seen.
    on(window, "pointermove", this.move);
    ["pointerup", "pointercancel", "lostpointercapture"].forEach((type) => on(window, type, this.release));
    on(root, "click", this.click);
    on(document, "keydown", this.key);
    // The back gesture of an Android phone asks the dialog to close: with the menu open it closes only the menu.
    on(root, "cancel", (event) => { if (this.isOpen) { event.preventDefault(); this.close(); } });
    this.watch = new ResizeObserver(() => { if (this.el && !this.el.hidden) { this.layout(); this.render(); } });
    this.watch.observe(root);
  }

  destroy() {
    this.reset();
    this.listeners.abort();
    this.watch.disconnect();
  }

  // The parts, looked up again each time: a page refreshed in place may have changed them.
  grab() {
    const $ = (selector) => this.root.querySelector(selector), all = (selector) => [...this.root.querySelectorAll(selector)];
    this.el = $(".lcx-menu");
    this.grid = $(".lcx-grid");
    this.mark = $(".lcx-mark");
    this.clocks = all(".lcx-clock");
    this.dial = $(".lcx-dial");
    this.knurl = $(".lcx-knurl");
    this.slots = all(".lcx-slot");
    this.turns = all(".lcx-turn");
    this.rims = all(".lcx-rim");
    this.looks = all(".lcx-look");
    const plates = all(".lcx-plate"), lives = all(".lcx-card-life"), whos = all(".lcx-card-who"), notches = all(".lcx-notch");
    let next = 0;
    this.seats = all(".lcx-q").map((quadrant, k) => {
      const seat = { quadrant, plate: plates[k], player: "quadrant" in quadrant.dataset, me: "me" in quadrant.dataset };
      if (!seat.player) return seat;
      const who = whos[next];
      Object.assign(seat, { life: lives[next], who, notch: notches[next], label: who.querySelector(".lcx-card-seat"),
        disc: who.querySelector(".lcx-seat"), name: who.querySelector(".lcx-name"), you: who.querySelector(".lcx-card-you"),
        commander: who.querySelector(".lcx-cmd") });
      next += 1;
      return seat;
    });
    this.me = Math.max(0, this.seats.findIndex((seat) => seat.me));
  }

  // ---- Opening and closing ------------------------------------------------------------------------------------------

  toggle() {
    if (this.isOpen) this.close();
    else this.open();
  }

  open() {
    this.isOpen = true;
    this.grab();
    // Pressed again while it was still closing, it goes on from where it is.
    if (!this.fade) {
      this.a = this.target = this.host.start;
      this.p = this.pv = this.av = this.fade = 0;
    }
    this.dress();
    this.ask(null);
    this.buzz(8);
    this.run();
    this.dial.focus({ preventScroll: true });
  }

  close() {
    if (!this.isOpen) return;
    this.isOpen = false;
    this.drop();
    this.ask(null);
    this.root.removeAttribute("data-menu");
    this.grid.inert = false;
    this.mark.setAttribute("aria-expanded", "false");
    this.measure();
    if (this.el.contains(document.activeElement)) this.mark.focus({ preventScroll: true });
    this.run();
  }

  // Shows the menu over the counter as it is now: its size, the lives and the places.
  dress() {
    this.el.hidden = false;
    this.root.setAttribute("data-menu", "");
    this.root.setAttribute("data-menu-shown", "");
    this.grid.inert = true;
    this.mark.setAttribute("aria-expanded", "true");
    this.seats.forEach((seat) => {
      if (!seat.player) return;
      const out = seat.quadrant.hasAttribute("data-out");
      seat.life.textContent = seat.quadrant.querySelector(".lcx-life").textContent;
      seat.life.toggleAttribute("data-out", out);
      seat.plate.toggleAttribute("data-out", out);
    });
    this.layout();
    this.say();
  }

  // After the page was refreshed in place (the menu's own Call a judge, a tablemate's change) or the lives or places
  // changed in another tab: an open menu goes on as it was, a closed one leaves nothing behind.
  refresh() {
    if (!this.isOpen) { this.reset(); return; }
    this.drop();
    this.grab();
    const moved = mod(this.host.start - this.target, 4);
    if (moved) this.a = this.target += moved;
    this.dress();
    this.ask(null);
    this.freshAt = performance.now();
    this.p = this.fade = 1;
    this.render();
    this.run();
  }

  // Gives the counter back exactly as it was, at once.
  reset() {
    cancelAnimationFrame(this.raf);
    clearTimeout(this.askTimer);
    this.raf = 0;
    this.isOpen = false;
    this.p = this.pv = this.fade = 0;
    if (!this.el) return;
    this.unsend();
    this.drop();
    this.el.hidden = true;
    this.root.removeAttribute("data-menu");
    this.root.removeAttribute("data-menu-shown");
    this.grid.inert = false;
    this.mark.setAttribute("aria-expanded", "false");
    [this.mark, ...this.clocks].forEach((node) => node.removeAttribute("style"));
  }

  // ---- Where things go ----------------------------------------------------------------------------------------------

  layout() {
    const W = this.root.clientWidth, H = this.root.clientHeight;
    // On a phone every seat is turned to its player (the CSS says so); on a computer everything stands upright.
    const turned = getComputedStyle(this.root).getPropertyValue("--lcx-turned").trim() === "1";
    const u = clamp(Math.min(W / 390, H / 760), 0.6, turned ? 1.14 : 1.5);
    const rim = Math.round(clamp(H * 0.112, 68, 98)), T = H / 2 - 16 - rim, r = 150 * u, ring = r + 6;
    const cw = (W - 24) / 2, ch = T - 4;
    const L = this.L = { W, H, turned, u, r, cw, ch, square: Math.min(Math.sqrt(cw * ch) * 0.86, T / 1.42) };
    Object.entries({ cw, ch, r, rim }).forEach(([name, px]) => this.el.style.setProperty(`--${name}`, `${px}px`));
    this.el.style.setProperty("--u", u);
    this.el.style.setProperty("--fs", turned && (W < 350 || rim < 78) ? "11.5px" : "15px");
    this.slots.forEach((slot, c) => { slot.style.transform = `translate(${SX[c] * (cw / 2 + 4)}px, ${SY[c] * (ch / 2 + 4)}px)`; });
    this.turns.forEach((button) => {
      const x = Number(button.dataset.x), y = Number(button.dataset.y), angle = (22 * Math.PI) / 180, away = r - 15.5 * u;
      button.style.left = `${x * Math.cos(angle) * away}px`;
      button.style.top = `${y * Math.sin(angle) * away}px`;
      button.firstElementChild.style.transform = `rotate(${x * y * 22}deg) scale(${x}, ${-y})`;
    });

    // The names have what the ring leaves free of each card: along the phone when turned; upright, beside the ring or,
    // on a narrow and tall screen (a tablet), over and under it.
    const edge = W / 2 - 8, nameX = Math.max(48 * u, 40) + 8 * u;
    const free = Math.sqrt(ring ** 2 - (nameX - 8 * u - 14) ** 2);
    L.over = !turned && edge - ring < 260 && T - ring > 170;
    const room = turned ? T - free - 14 : (L.over ? cw - 32 : edge - ring - 24);
    this.el.removeAttribute("data-two");
    const players = this.seats.filter((seat) => seat.player);
    players.forEach((seat) => { seat.who.style.removeProperty("--one"); seat.commander.style.maxWidth = ""; });
    const chip = (seat) => (seat.you ? seat.you.offsetWidth + 6 : 0);
    const scale = clamp(Math.min(...players.map((seat) => room / Math.max(seat.name.offsetWidth + chip(seat), seat.commander.offsetWidth))), 0.9, 1.1);
    // Where a name with its chip would be cut, all of them take two lines instead (first name, surname), as large as
    // their longest word allows.
    L.two = turned && players.some((seat) => (seat.name.offsetWidth + chip(seat)) * scale > room + 2);
    players.forEach((seat) => {
      seat.chip = L.two ? 0 : chip(seat);
      seat.lead = (seat.disc.offsetWidth + 7) / 2;
      seat.commander.style.maxWidth = `${room / scale + 2}px`;
      seat.who.style.setProperty("--one", `${L.two ? seat.quadrant.querySelector(".lcx-name").offsetWidth + 1 : room / scale - seat.chip + 2}px`);
      seat.scale = scale;
    });
    if (L.two) {
      this.el.setAttribute("data-two", "");
      players.forEach((seat) => {
        seat.who.style.setProperty("--two", "min-content");
        seat.scale = clamp(room / seat.name.offsetWidth, 0.7, 0.9);
        seat.who.style.setProperty("--two", `${room / seat.scale + 2}px`);
      });
    }
    L.commander = !L.two && room >= 110;

    // Three or four digits shrink to the card: up to its outer edge, down to the ring.
    const closed = parseFloat(getComputedStyle(players[0].quadrant.querySelector(".lcx-life")).fontSize) || 90;
    players.forEach((seat) => {
      seat.from = parseFloat(getComputedStyle(seat.quadrant.querySelector(".lcx-life")).fontSize) / closed;
      seat.life.style.fontSize = `${closed}px`;
    });
    if (turned) {
      const size = 92 * clamp(0.8 * u, 0.56, 0.86), x = edge - 47 * u, y = (T + free) / 2 + 1;
      const under = Math.sqrt(Math.max(0, ring ** 2 - Math.max(0, x - size * 0.37) ** 2)), half = Math.min(T - 12 - y, y - under - 8);
      players.forEach((seat) => { seat.to = Math.min(size / closed, (2 * half) / seat.life.offsetWidth); });
      const side = W / 2 - Math.max(15, (W / 2 - ring) / 2);
      Object.assign(L, { life: { x, y, top: ring + 58 * u, side }, name: { x: nameX, y, top: ring + 18 * u, side } });
    } else {
      const size = clamp((L.over ? T - ring : ch) * 0.34, 44, 120), side = (ring + edge) / 2, top = (ring + T) / 2;
      const place = { x: L.over ? cw / 2 + 4 : side, y: L.over ? top : T / 2 + 2, top, side };
      players.forEach((seat) => { seat.to = Math.min(size / closed, room / seat.life.offsetWidth); });
      Object.assign(L, { life: { ...place, down: 32 }, name: { ...place, down: -8 - size / 2 } });
    }
    // Inside the ring the clocks come first, their middle `away` from the centre, their outer corners (`corner` to each
    // side: the time's digits, or the league's Start round) clear of the arc's words; the mark takes what is left.
    const words = Math.max(8.4, 9.6 * u), [clock] = this.clocks, center = this.mark.parentElement;
    this.el.style.setProperty("--arc", `${words / u}px`);
    L.clock = clamp(1.1 * u, 0.94, 1.3);
    const button = clock?.classList.contains("lcx-clock-start");
    const half = (clock ? clock.offsetHeight / 2 - (button ? 0 : 6) : 16) * L.clock, corner = button ? (clock.offsetWidth / 2) * L.clock : 28;
    const away = Math.sqrt((112.5 * u - words - 5) ** 2 - corner ** 2) - half;
    L.mark = Math.min(0.96 * u + 0.02, (away - half - 9) / (this.mark.offsetHeight / 2 - 12));
    if (clock) L.pull = away - (clock.offsetTop + clock.offsetHeight / 2 - center.offsetHeight / 2);
    this.measure();
  }

  // Where each name is in the counter itself, from the middle of its quadrant, unturned (the numbers are in the middle).
  measure() {
    this.seats.forEach((seat) => {
      if (!seat.player) return;
      const name = seat.quadrant.querySelector(".lcx-name"), who = name.offsetParent, inner = who.offsetParent;
      seat.at = [who.offsetLeft + name.offsetLeft + (name.offsetWidth - inner.offsetWidth) / 2,
        who.offsetTop + name.offsetTop + (name.offsetHeight - inner.offsetHeight) / 2];
    });
  }

  // Where a word is when its player is `c` corners round: the corners at (x, y), over the top and the bottom at `top`, past the
  // sides at `side`.
  spot(c, { x, y, top, side, down = 0 }) {
    const i = Math.floor(c), t = c - i, s = mod(i, 4), cos = Math.cos(Math.PI * t), sin = Math.sin(Math.PI * t), sign = s < 2 ? 1 : -1;
    return s % 2 === 0 ? [-sign * x * cos, down - sign * lerp(y, top, sin * sin)] : [sign * lerp(x, side, sin), down - sign * y * cos];
  }

  // On a phone a word always looks outwards: it turns half round over the top and over the bottom, never on the sides.
  facing(c) {
    if (!this.L.turned) return 0;
    const i = Math.floor(c), t = smooth(c - i);
    return 90 + 360 * Math.floor(i / 4) + [180 * t, 180, 180 + 180 * t, 360][mod(i, 4)];
  }

  render() {
    const { L, a, seats } = this, e = this.p, shown = clamp((e - 0.25) / 0.6), gap = lerp(1, 4, e);
    // A name of two lines changes over while nobody sees it.
    this.el.toggleAttribute("data-two", L.two && e > 0.4);
    seats.forEach((seat, k) => {
      const c = k + a, nearest = Math.round(c), f = c - nearest, corner = mod(nearest, 4), m = smooth(Math.abs(f) * 2), d = (f * Math.PI) / 2;
      const w = lerp(L.W / 2 - 1, lerp(L.cw, L.square, m), e), h = lerp(L.H / 2 - 1, lerp(L.ch, L.square, m), e);
      const x = SX[corner] * (w / 2 + gap), y = SY[corner] * (h / 2 + gap);
      seat.plate.style.transform = `translate(${x * Math.cos(d) - y * Math.sin(d)}px, ${x * Math.sin(d) + y * Math.cos(d)}px) `
        + `rotate(${f * 90}deg) scale(${w / L.cw}, ${h / L.ch})`;
      seat.plate.style.setProperty("--e", clamp(e));
      if (!seat.player) return;
      const turn = this.facing(c), t = Math.sin(Math.PI * (c - Math.floor(c))), passing = mod(Math.floor(c), 4) % 2;
      const over = passing ? 0 : t, thin = (L.turned || L.over) && passing ? 1 - smooth(t * 2.2) : 1;
      const from = [SX[corner] * (L.W / 4 + 0.5), SY[corner] * (L.H / 4 + 0.5)];
      const put = (node, start, to, scale) => {
        node.style.transform = `translate(${lerp(start[0], to[0], e)}px, ${lerp(start[1], to[1], e)}px) rotate(${turn}deg) scale(${scale}) translate(-50%, -50%)`;
      };
      put(seat.life, from, this.spot(c, L.life), lerp(seat.from, seat.to * (1 - 0.22 * over), e));
      seat.life.style.opacity = thin;
      const rad = (turn * Math.PI) / 180, [ax, ay] = seat.at;
      const name = this.spot(c, L.name), back = -seat.chip / 2 * seat.scale;
      put(seat.who, [from[0] + ax * Math.cos(rad) - ay * Math.sin(rad), from[1] + ax * Math.sin(rad) + ay * Math.cos(rad)],
        [name[0] + back * Math.cos(rad), name[1] + back * Math.sin(rad)], lerp(1, seat.scale, e));
      // The small disc of the counter gives way to the seat in words and the chip, which keep the middle of their line.
      seat.who.style.setProperty("--off", `${lerp(-seat.lead, seat.chip / 2, e)}px`);
      seat.disc.style.opacity = 1 - clamp(e * 2.5);
      seat.label.style.opacity = clamp(e * 2 - 1) * thin;
      seat.name.style.opacity = L.two ? clamp(Math.abs(e - 0.4) * 4) : 1;
      if (seat.you) seat.you.style.opacity = clamp(e * 2 - 1);
      seat.commander.style.opacity = Math.min(1 - smooth(over * 2.2), L.commander ? thin : 1 - clamp(e * 2));
      const angle = ((-135 + 90 * c) * Math.PI) / 180, away = L.r - 15.5 * L.u;
      seat.notch.style.transform = `translate(${Math.cos(angle) * away}px, ${Math.sin(angle) * away}px) rotate(${turn}deg)`;
    });
    this.dial.style.transform = `scale(${lerp(0.3, 1, e)}) rotate(${(1 - clamp(e)) * -50}deg)`;
    this.dial.style.opacity = clamp(e * 3);
    this.knurl.style.transform = `rotate(${a * 90}deg)`;
    this.turns.forEach((button) => { button.firstElementChild.style.opacity = clamp((e - 0.88) / 0.1); });
    this.mark.style.scale = lerp(1, L.mark, e);
    // The clocks step aside for the instant the ring passes through them.
    this.clocks.forEach((clock, i) => {
      clock.style.transform = `translate(-50%, ${(i ? -1 : 1) * L.pull * e}px) rotate(${i * 180}deg) scale(${lerp(1, L.clock, e)})`;
      clock.style.opacity = Math.max(1 - clamp(e * 7), smooth((e - 0.8) / 0.16));
    });
    // The actions turn to the viewer, wherever the viewer sits now.
    const look = this.facing(this.me + a);
    this.looks.forEach((node) => { node.style.transform = `translate(-50%, -50%) rotate(${look}deg)`; });
    this.rims.forEach((rim, i) => {
      rim.style.opacity = shown;
      rim.style.transform = `translateY(${(i ? -1 : 1) * (1 - shown) * 34}px)`;
    });
    this.el.style.opacity = this.fade;
  }

  // ---- Movement -----------------------------------------------------------------------------------------------------

  // Nothing coasts: a turn always ends on the nearest place. With reduced motion there is no movement, only the end.
  run() {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) {
      this.p = this.fade = this.isOpen ? 1 : 0;
      this.pv = this.av = 0;
      if (!this.drag) this.a = this.target;
      if (this.isOpen) this.render();
      else this.reset();
      return;
    }
    if (this.raf) return;
    this.last = performance.now();
    this.raf = requestAnimationFrame((now) => this.frame(now));
  }

  frame(now) {
    const dt = Math.min(0.032, (now - this.last) / 1000 || 0.016), goal = this.isOpen ? 1 : 0;
    this.last = now;
    for (let i = 0; i < 4; i += 1) {
      const h = dt / 4;
      if (!this.isOpen || this.fade === 1) {
        this.pv += ((goal - this.p) * (this.isOpen ? 260 : 340) - this.pv * (this.isOpen ? 25 : 37)) * h;
        this.p += this.pv * h;
      }
      if (!this.drag) {
        this.av += ((this.target - this.a) * 300 - this.av * 25) * h;
        this.a += this.av * h;
      }
    }
    // The menu takes over from the counter, and gives it back, in the instants when both pictures match.
    if (this.isOpen) this.fade = Math.min(1, this.fade + dt / 0.05);
    else this.fade = this.p < 0.03 ? Math.max(0, this.fade - dt / 0.11) : 1;
    const still = !this.drag && Math.abs(goal - this.p) < 0.0008 && Math.abs(this.pv) < 0.01
      && Math.abs(this.target - this.a) < 0.0006 && Math.abs(this.av) < 0.01;
    if (still) { this.p = goal; this.a = this.target; this.pv = this.av = 0; }
    this.render();
    this.raf = 0;
    if (!still || this.fade !== goal) this.raf = requestAnimationFrame((next) => this.frame(next));
    else if (!this.isOpen) this.reset();
  }

  // The counter underneath changes as soon as a place is nearer than the last one.
  settle(next) {
    if (next === this.target) return;
    this.target = next;
    this.host.place(mod(next, 4));
    this.buzz(8);
    this.say();
  }

  step(places) {
    this.ask(null);
    this.settle(this.target + places);
    this.run();
  }

  // The viewer's place in words, and its empty slot with a gold line.
  say() {
    const corner = mod(this.target + this.me, 4), seat = this.seats[this.me];
    this.dial.setAttribute("aria-valuenow", corner + 1);
    this.dial.setAttribute("aria-valuetext", `${seat.name?.textContent}: ${JSON.parse(this.el.dataset.places)[corner]}`);
    this.slots.forEach((slot, i) => slot.toggleAttribute("data-me", seat.me && i === corner));
  }

  buzz(ms) { navigator.vibrate?.(ms); }

  // ---- Fingers and keys ---------------------------------------------------------------------------------------------

  // The finger's place from the centre of the table. (A counter turned with its phone turns both alike.)
  pointOf(event) {
    const box = this.root.getBoundingClientRect();
    return [event.clientX - box.left - box.width / 2, event.clientY - box.top - box.height / 2];
  }

  press(event) {
    if (this.drag) return; // a second finger does nothing
    this.dragged = false;
    this.pressed = event.target.closest(".lcx-act");
    if (!this.isOpen || this.pressed || !event.target.closest(".lcx-menu") || (event.pointerType === "mouse" && event.button)) return;
    this.drag = { id: event.pointerId, at: this.pointOf(event), moving: false };
    this.av = 0;
  }

  move(event) {
    const { drag } = this;
    if (!drag || event.pointerId !== drag.id) return;
    const now = this.pointOf(event), [x, y] = now, [x0, y0] = drag.at;
    if (!drag.moving) {
      if (Math.hypot(x - x0, y - y0) < 5) return;
      drag.moving = this.dragged = true;
      this.ask(null);
      try { this.el.setPointerCapture(event.pointerId); } catch { /* the finger is already gone */ }
      this.el.setAttribute("data-drag", "");
    }
    // The angle under the finger; near the centre, where a hair would be a whole turn, it is held back.
    const across = x0 * y - y0 * x, along = Math.max(x0 * x + y0 * y, (this.L.r * 0.55) ** 2 - Math.abs(across));
    this.a += Math.atan2(across, along) / (Math.PI / 2);
    drag.at = now;
    if (Math.abs(this.a - this.target) > 0.53) this.settle(Math.round(this.a)); // past the middle: a trembling finger does not flicker
    this.run();
  }

  release(event) {
    if (!this.drag || event.pointerId !== this.drag.id) return;
    // A finger is first held by what it touched; passing it on to the menu is not letting go.
    if (event.type === "lostpointercapture" && event.target !== this.el) return;
    if (this.drag.moving) this.settle(Math.round(this.a));
    this.drop();
    this.run();
  }

  drop() {
    this.drag = null;
    this.el.removeAttribute("data-drag");
  }

  click(event) {
    if (!event.target.closest(".lcx-menu")) return;
    const act = event.target.closest(".lcx-act"), turn = event.target.closest(".lcx-turn"), result = act?.dataset.report;
    // The end of a turn is not a tap, and the closing menu takes none.
    if ((this.dragged && event.detail) || !this.isOpen) { this.dragged = false; event.preventDefault(); return; }
    if (act?.form && (this.sent || (!result && performance.now() - this.freshAt < FRESH_MS))) event.preventDefault();
    else if (result) this.answer(event, result);
    else if (turn) this.step(Number(turn.dataset.turnTable));
    else if (act) { this.ask(null); if ("counterBack" in act.dataset) this.close(); }
    else if (this.pressed && event.detail) return; // slid off a button: neither the button nor outside it
    else if (this.asked) this.ask(null);
    else if (!event.target.closest(".lcx-dial")) this.close();
  }

  // The first touch on a result asks; only the second one, on the bright plate, lets the button send its form. The
  // other plate cancels, until then: once sent, the plate says so and nothing here is sent again or taken back.
  answer(event, result) {
    const now = performance.now();
    if (this.asked === result && now - this.askedAt >= HURRY_MS) {
      this.buzz(16);
      clearTimeout(this.askTimer);
      this.sent = true;
      this.rims[0].setAttribute("aria-busy", "true");
      return;
    }
    event.preventDefault();
    if (this.asked === result) this.askedAt = now;
    else if (this.asked) this.ask(null);
    else { this.buzz(8); this.ask(result); }
  }

  // The result did not get through (or the counter is closing): the buttons are as they were.
  unsend() {
    if (!this.sent) return;
    this.sent = false;
    this.rims[0].removeAttribute("aria-busy");
    this.ask(null);
  }

  ask(result) {
    if (this.sent) return;
    clearTimeout(this.askTimer);
    this.asked = result;
    this.askedAt = performance.now();
    this.rims[0].toggleAttribute("data-asking", Boolean(result));
    this.rims[0].querySelectorAll("[data-report]").forEach((act) => act.toggleAttribute("data-asked", act.dataset.report === result));
    if (result) this.askTimer = setTimeout(() => this.ask(null), ASK_MS);
  }

  key(event) {
    if (!this.isOpen) return;
    const places = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[event.key];
    if (event.repeat && event.key === "Enter") event.preventDefault(); // a key held down is not a second touch
    else if (places) { event.preventDefault(); this.step(places); }
    else if (event.key === "Escape") {
      event.preventDefault(); // the first Escape is the menu's, not the counter's
      if (this.asked) this.ask(null);
      else this.close();
    }
  }
}
