import { Sync } from "stream/sync"

// One caster at home as a source in OBS (camera and voice, through VDO.Ninja). The server says which address is in use:
// none while this caster is at the venue, another one after "New link for OBS".
const page = document.querySelector("[data-caster]")
const boot = JSON.parse(page.dataset.boot)
const parts = new URLSearchParams(location.hash.slice(1))
let open = null

const show = (url) => {
  if (url === open) return
  open = url
  page.replaceChildren()
  if (!url) return
  const frame = document.createElement("iframe")
  frame.allow = "autoplay; camera; microphone"
  frame.src = url
  page.append(frame)
}

new Sync({
  url: `${boot.url}?number=${encodeURIComponent(parts.get("n") || "1")}`,
  headers: () => ({ Authorization: `Bearer ${parts.get("t") || ""}` }),
  onState: (state) => show(state.url),
  onRefused: () => show(null),
}).start()
