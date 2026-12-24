import { draw, html } from "stream/html"
import { Sync } from "stream/sync"
import { bare, fitTexts, screenOf, tick } from "stream/screens"

// The page inside OBS: one source, the same in every scene. The server says which screen is on (seq grows when it must
// change) and this page asks OBS for that scene; when somebody changes the scene in OBS itself, the page follows OBS
// and tells the server. With no net it keeps the last picture and the clocks go on.
const stage = document.querySelector("[data-stage]")
const boot = JSON.parse(stage.dataset.boot)
const obs = window.obsstudio
const FADE = 180
const LIFE_WITHOUT_NEWS = 60_000
const PING = 30_000

let state = boot.state || null
let scene = null // the scene OBS is on, one of ours
let seq = null
let shown = ""
let lostSince = null
let level = null
let waiting = null // the picture to draw next
let fading = null

const kit = () => ({ words: boot.words[state.lang] || boot.words.en, lang: state.lang, mana: boot.mana, mark: boot.mark,
  stale: lostSince !== null && Date.now() - lostSince > LIFE_WITHOUT_NEWS })

const sceneFor = ({ screen, layout, casters }) =>
  boot.scenes.find((one) => one.screen === screen && (screen === "table" ? one.layout === layout : screen !== "casters" || one.layout === String(casters.length))) || boot.scenes[0]

const current = () => scene || sceneFor(state)

const SVG_GROUND = (holes, background) => html`<svg class="ground" viewBox="0 0 1920 1080" aria-hidden="true"><defs>
  <mask id="holes"><rect width="1920" height="1080" fill="#fff"/>${holes.map(([x, y, w, h, r]) => html`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="#000"/>`)}</mask>
  <radialGradient id="light" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="1" gradientTransform="translate(1690 -130) scale(1200 700)"><stop stop-color="#d5dae0" stop-opacity=".11"/><stop offset=".65" stop-color="#d5dae0" stop-opacity="0"/></radialGradient>
  <radialGradient id="light2" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="1" gradientTransform="translate(0 1190) scale(900 600)"><stop stop-color="#d5dae0" stop-opacity=".06"/><stop offset=".65" stop-color="#d5dae0" stop-opacity="0"/></radialGradient></defs>
  <g mask="url(#holes)"><rect width="1920" height="1080" fill="#121417"/>${background
    ? html`<image href="${background}" width="1920" height="1080" preserveAspectRatio="xMidYMid slice"/><rect width="1920" height="1080" fill="#0c0e10" opacity=".62"/>`
    : html`<rect width="1920" height="1080" fill="url(#light)"/><rect width="1920" height="1080" fill="url(#light2)"/>`}</g>
  ${holes.map(([x, y, w, h, r]) => html`<rect class="edge" x="${x - 0.5}" y="${y - 0.5}" width="${w + 1}" height="${h + 1}" rx="${r}"/>`)}</svg>`

const WAITING = ["starting", "break", "end"]

const paint = () => {
  const on = current()
  const words = kit()
  const page = html`${bare(on) ? "" : SVG_GROUND(on.holes, WAITING.includes(on.screen) ? state.brand.background : null)}
    ${boot.sample ? on.holes.map(([x, y, w, h, r]) => html`<div class="sample" style="left:${x}px;top:${y}px;width:${w}px;height:${h}px;border-radius:${r}px"></div>`) : ""}
    <div class="screen ${on.screen} ${on.layout || ""}">${screenOf(state, words, on)}</div>`
  const text = page.toString()
  // The colour is not in the text: alone, it must change the picture too.
  stage.style.setProperty("--brand", state.brand.colour)
  if (text === shown) return
  const change = stage.dataset.scene !== on.name && shown !== ""
  shown = text
  stage.dataset.scene = on.name
  waiting = { page, words }
  // News that comes during the fade is what the fade ends on, never what was there when it began.
  if (fading) return
  if (!change || boot.sample) return put()
  stage.classList.add("off")
  fading = setTimeout(() => { fading = null; put() }, FADE)
}

const put = () => {
  draw(stage, waiting.page)
  fitTexts(stage)
  tick(stage, state, waiting.words)
  stage.classList.remove("off")
}

const repaint = () => { if (state) paint() }

// ---- OBS ---------------------------------------------------------------------------------------------------------

const ours = (name) => boot.scenes.find((one) => one.name === name)

const ping = () => token && fetch(boot.urls.ping, { method: "POST", headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
  body: JSON.stringify({ scene: scene?.name, level, version: obs?.pluginVersion ? navigator.userAgent.match(/OBS\/([\d.]+)/)?.[1] : null, seq }) }).catch(() => {})

const follow = (name) => {
  scene = ours(name) || null
  repaint()
  ping()
}

const order = () => {
  const first = seq === null
  if (state.seq === seq) return
  seq = state.seq
  const wanted = sceneFor(state)
  // Just opened: OBS is where somebody left it, and the server follows it.
  if (first && scene) return ping()
  if (!obs?.setCurrentScene || wanted.name === scene?.name) return
  obs.setCurrentScene(wanted.name)
  if (scene) scene = wanted // draw it now; OBS says so itself once its own fade is over
}

if (obs?.getCurrentScene) {
  obs.getControlLevel?.((value) => { level = value })
  addEventListener("obsSceneChanged", (event) => follow(event.detail.name))
}

// ---- start -------------------------------------------------------------------------------------------------------

const token = boot.urls && (new URLSearchParams(location.hash.slice(1)).get("t") || "")

const start = () => new Sync({
  url: boot.urls.state,
  headers: () => ({ Authorization: `Bearer ${token}` }),
  onState: (news) => { state = news; lostSince = null; order(); repaint() },
  onLost: (since) => { lostSince = since; repaint() },
  // A replaced link, or the kit taken away: nothing of ours stays on the picture.
  onRefused: () => { clearTimeout(fading); fading = null; state = null; shown = ""; draw(stage, html``) },
}).start()

const sized = () => { stage.style.transform = innerWidth === 1920 && innerHeight === 1080 ? "" : `scale(${Math.min(innerWidth / 1920, innerHeight / 1080)})` }
sized()
addEventListener("resize", sized)
setInterval(() => state && tick(stage, state, kit()), 250)
document.fonts?.ready.then(() => fitTexts(stage))

if (boot.state) {
  repaint()
} else if (token) {
  if (obs?.getCurrentScene) obs.getCurrentScene((one) => { scene = ours(one?.name) || null; start() })
  else start()
  setInterval(ping, PING)
}
