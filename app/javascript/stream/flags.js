import { html, raw } from "stream/html"

// Flags as small drawings, the same on every computer: Windows has no flag emoji, OBS there would write "PT". A country
// without a drawing here gets its two letters in a small plate.
const rows = (...colours) => colours.map((c, i) => `<rect y="${(i * 20) / colours.length}" width="30" height="${20 / colours.length + 0.1}" fill="${c}"/>`).join("")
const cols = (...colours) => colours.map((c, i) => `<rect x="${(i * 30) / colours.length}" width="${30 / colours.length + 0.1}" height="20" fill="${c}"/>`).join("")
const nordic = (ground, cross, inner) =>
  `<rect width="30" height="20" fill="${ground}"/><rect x="8" width="5" height="20" fill="${cross}"/><rect y="7.5" width="30" height="5" fill="${cross}"/>` +
  (inner ? `<rect x="9.4" width="2.2" height="20" fill="${inner}"/><rect y="8.9" width="30" height="2.2" fill="${inner}"/>` : "")
const star = (x, y, r, fill) => {
  const points = Array.from({ length: 10 }, (_, i) => {
    const reach = i % 2 ? r * 0.382 : r
    const turn = (Math.PI / 5) * i - Math.PI / 2
    return `${(x + reach * Math.cos(turn)).toFixed(2)},${(y + reach * Math.sin(turn)).toFixed(2)}`
  })
  return `<path d="M${points.join("L")}Z" fill="${fill}"/>`
}

const FLAGS = {
  AR: `${rows("#74acdf", "#fff", "#74acdf")}<circle cx="15" cy="10" r="2.3" fill="#f6b40e"/>`,
  AU: `<rect width="30" height="20" fill="#012169"/><path d="M0 0 14 10M14 0 0 10" stroke="#fff" stroke-width="2.4"/><path d="M7 0v10M0 5h14" stroke="#fff" stroke-width="3.6"/><path d="M7 0v10M0 5h14" stroke="#c8102e" stroke-width="2"/>${star(7, 15, 2.6, "#fff")}${star(22.5, 4, 1.7, "#fff")}${star(26, 8.5, 1.7, "#fff")}${star(19, 9, 1.7, "#fff")}${star(22.5, 15.5, 1.7, "#fff")}`,
  AT: rows("#c8102e", "#fff", "#c8102e"),
  BE: cols("#000", "#fdda24", "#ef3340"),
  BG: rows("#fff", "#00966e", "#d62612"),
  BR: `<rect width="30" height="20" fill="#009c3b"/><path d="M15 2.5 27.5 10 15 17.5 2.5 10Z" fill="#ffdf00"/><circle cx="15" cy="10" r="4.2" fill="#002776"/>`,
  CA: `${cols("#d52b1e", "#fff", "#fff", "#d52b1e")}<path d="M15 5l1.4 3.4 2.6-.8-1.4 3.8 1.8.6-3.8 1.2v2.4h-1.2v-2.4L10.6 12l1.8-.6L11 7.6l2.6.8Z" fill="#d52b1e"/>`,
  CH: `<rect width="30" height="20" fill="#da291c"/><rect x="13" y="4" width="4" height="12" fill="#fff"/><rect x="9" y="8" width="12" height="4" fill="#fff"/>`,
  CL: `${rows("#fff", "#d52b1e")}<rect width="10" height="10" fill="#0039a6"/>${star(5, 5, 3, "#fff")}`,
  CN: `<rect width="30" height="20" fill="#ee1c25"/>${star(5.5, 5.5, 3.4, "#ffde00")}${star(11, 2.4, 1.2, "#ffde00")}${star(12.8, 5, 1.2, "#ffde00")}${star(12.8, 8.2, 1.2, "#ffde00")}${star(11, 10.6, 1.2, "#ffde00")}`,
  CO: `<rect width="30" height="10" fill="#fcd116"/><rect y="10" width="30" height="5" fill="#003893"/><rect y="15" width="30" height="5" fill="#ce1126"/>`,
  CZ: `${rows("#fff", "#d7141a")}<path d="M0 0 14 10 0 20Z" fill="#11457e"/>`,
  DE: rows("#000", "#dd0000", "#ffce00"),
  DK: nordic("#c8102e", "#fff"),
  EE: rows("#0072ce", "#000", "#fff"),
  ES: rows("#aa151b", "#f1bf00", "#f1bf00", "#aa151b"),
  FI: nordic("#fff", "#002f6c"),
  FR: cols("#0055a4", "#fff", "#ef4135"),
  GB: `<rect width="30" height="20" fill="#012169"/><path d="M0 0 30 20M30 0 0 20" stroke="#fff" stroke-width="4"/><path d="M0 0 30 20M30 0 0 20" stroke="#c8102e" stroke-width="1.6"/><rect x="12" width="6" height="20" fill="#fff"/><rect y="7" width="30" height="6" fill="#fff"/><rect x="13.2" width="3.6" height="20" fill="#c8102e"/><rect y="8.2" width="30" height="3.6" fill="#c8102e"/>`,
  GR: `${rows("#0d5eaf", "#fff", "#0d5eaf", "#fff", "#0d5eaf", "#fff", "#0d5eaf", "#fff", "#0d5eaf")}<rect width="11.1" height="11.1" fill="#0d5eaf"/><rect x="4.4" width="2.3" height="11.1" fill="#fff"/><rect y="4.4" width="11.1" height="2.3" fill="#fff"/>`,
  HR: `${rows("#ff0000", "#fff", "#171796")}<path d="M12 5h6v7a3 3 0 0 1-6 0Z" fill="#fff"/><path d="M12 5h2v2h-2zM16 5h2v2h-2zM14 7h2v2h-2zM12 9h2v2h-2zM16 9h2v2h-2zM14 11h2v2h-2z" fill="#ff0000"/>`,
  HU: rows("#ce2939", "#fff", "#477050"),
  ID: rows("#ce1126", "#fff"),
  IE: cols("#169b62", "#fff", "#ff883e"),
  IL: `<rect width="30" height="20" fill="#fff"/><rect y="2" width="30" height="3" fill="#0038b8"/><rect y="15" width="30" height="3" fill="#0038b8"/><path d="M15 6.6 18 11.7H12ZM15 13.4 12 8.3H18Z" fill="none" stroke="#0038b8" stroke-width=".8"/>`,
  IS: nordic("#02529c", "#fff", "#dc1e35"),
  IT: cols("#009246", "#fff", "#ce2b37"),
  JP: `<rect width="30" height="20" fill="#fff"/><circle cx="15" cy="10" r="6" fill="#bc002d"/>`,
  KR: `<rect width="30" height="20" fill="#fff"/><path d="M10.2 7.6a5 5 0 0 1 9.6 4.8 2.5 2.5 0 0 1-4.8-2.4 2.5 2.5 0 0 0-4.8-2.4Z" fill="#cd2e3a"/><path d="M10.2 7.6a5 5 0 1 0 9.6 4.8 2.5 2.5 0 0 1-4.8-2.4 2.5 2.5 0 0 0-4.8-2.4Z" fill="#0047a0"/><path d="M4.4 5.6 6.8 2.4M5.6 6.5 8 3.3M23.2 2.4l2.4 3.2M22 3.3l2.4 3.2M4.4 14.4l2.4 3.2M5.6 13.5 8 16.7M23.2 17.6l2.4-3.2M22 16.7l2.4-3.2" stroke="#000" stroke-width=".9"/>`,
  LT: rows("#fdb913", "#006a44", "#c1272d"),
  LU: rows("#ed2939", "#fff", "#00a1de"),
  LV: `<rect width="30" height="20" fill="#9e3039"/><rect y="8" width="30" height="4" fill="#fff"/>`,
  MC: rows("#ce1126", "#fff"),
  MT: cols("#fff", "#cf142b"),
  MX: `${cols("#006847", "#fff", "#ce1126")}<circle cx="15" cy="10" r="2.4" fill="#8c6d3f"/>`,
  NL: rows("#ae1c28", "#fff", "#21468b"),
  NO: nordic("#ba0c2f", "#fff", "#00205b"),
  NZ: `<rect width="30" height="20" fill="#012169"/><path d="M0 0 14 10M14 0 0 10" stroke="#fff" stroke-width="2.4"/><path d="M7 0v10M0 5h14" stroke="#fff" stroke-width="3.6"/><path d="M7 0v10M0 5h14" stroke="#c8102e" stroke-width="2"/>${star(22.5, 4, 1.7, "#cc142b")}${star(26, 8.5, 1.7, "#cc142b")}${star(19, 9, 1.7, "#cc142b")}${star(22.5, 15.5, 1.9, "#cc142b")}`,
  PE: cols("#d91023", "#fff", "#d91023"),
  PL: rows("#fff", "#dc143c"),
  PT: `<rect width="12" height="20" fill="#046a38"/><rect x="12" width="18" height="20" fill="#da291c"/><circle cx="12" cy="10" r="4.6" fill="#ffe000"/><rect x="10" y="7.4" width="4" height="5.2" rx="1.6" fill="#fff" stroke="#da291c" stroke-width=".9"/>`,
  RO: cols("#002b7f", "#fcd116", "#ce1126"),
  RS: rows("#c6363c", "#0c4076", "#fff"),
  SE: nordic("#006aa7", "#fecc00"),
  SI: rows("#fff", "#005da4", "#ed1c24"),
  SK: `${rows("#fff", "#0b4ea2", "#ee1c25")}<path d="M5 5h8v6a4 4 0 0 1-8 0Z" fill="#ee1c25" stroke="#fff" stroke-width=".8"/><path d="M9 6.5v6.5M7.2 8.2h3.6M6.7 10.2h4.6" stroke="#fff" stroke-width="1"/>`,
  TH: rows("#a51931", "#f4f5f8", "#2d2a4a", "#2d2a4a", "#f4f5f8", "#a51931"),
  TR: `<rect width="30" height="20" fill="#e30a17"/><circle cx="11.5" cy="10" r="5" fill="#fff"/><circle cx="12.9" cy="10" r="4" fill="#e30a17"/>${star(18, 10, 2.6, "#fff")}`,
  UA: rows("#0057b7", "#ffd700"),
  US: `${rows(...Array.from({ length: 13 }, (_, i) => (i % 2 ? "#fff" : "#b22234")))}<rect width="13" height="10.8" fill="#3c3b6e"/>`,
}

export const flag = (code) => {
  if (!code) return ""
  const drawing = FLAGS[code]
  return drawing
    ? html`<svg class="flag" viewBox="0 0 30 20" preserveAspectRatio="none" role="img" aria-label="${code}">${raw(drawing)}</svg>`
    : html`<span class="flag flag-letters">${code}</span>`
}
