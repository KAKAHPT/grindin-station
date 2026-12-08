// Local preview only (never committed): the circuit page idea — info box and rotating tiers on the banner,
// Circuit info and Next events beside the standings.
(() => {
  if (document.getElementById("zz-hero-css")) return;
  const css = `
.circuit-hero{min-height:25rem!important;background-size:cover;background-position:center;box-shadow:none!important;border-radius:14px 14px 0 0!important}
.circuit-hero.zz::before{content:'';position:absolute;inset:0;background:linear-gradient(to bottom,rgb(37 41 46/0) 0%,rgb(37 41 46/0) 30%,rgb(37 41 46/.45) 58%,rgb(37 41 46/.85) 82%,#25292e 100%)!important}
.circuit-hero.zz::after{display:none}
.circuit-hero .circuit-hero-in{display:grid!important;grid-template-columns:minmax(0,1fr) 300px;gap:20px;align-items:start;justify-content:space-between;padding:20px}
.zz-info,.zz-pts{border-radius:14px;background:rgb(24 27 31/.72);backdrop-filter:blur(10px);-webkit-backdrop-filter:blur(10px);border:1px solid rgb(255 255 255/.12);box-shadow:inset 0 1px 0 rgb(255 255 255/.1),0 14px 30px -14px rgb(0 0 0/.9)}
.zz-info{max-width:560px;padding:14px 20px}.zz-pts{padding:14px 16px}
.zz-pts h2{font:600 13px var(--font-display);letter-spacing:.04em;color:var(--color-ink);margin:0 0 10px;display:flex;justify-content:space-between;align-items:center}
.zz-dots{display:flex;gap:6px}.zz-dots i{width:7px;height:7px;border-radius:99px;background:rgb(255 255 255/.22);transition:background .5s,box-shadow .5s}
.zz-dots i.on{background:var(--c);box-shadow:0 0 8px var(--c)}
.zz-stack{display:grid}.zz-stack>.tier-card{grid-area:1/1;opacity:0;transform:translateY(8px) scale(.97);transition:opacity .8s ease,transform .8s ease;padding:14px 16px;pointer-events:none}
.zz-stack>.tier-card.on{opacity:1;transform:none;pointer-events:auto}
.zz-stack .tier-card-rows{margin-top:10px}.zz-stack .tier-card-rows>div{padding:7px 0}
.zz-row{grid-column:1/-1;display:grid;grid-template-columns:340px minmax(0,1fr);gap:16px;align-items:start}
.zz-row .circuit-standings{grid-column:2!important;margin-top:0!important}
.zz-left{grid-column:1;display:flex;flex-direction:column;gap:16px;min-width:0}
.zz-left>.card{border:0;border-radius:12px!important;background:#464b51!important;box-shadow:0 6px 18px rgb(0 0 0/.3);overflow:hidden;margin:0!important}
.zz-left>.card>.card-title{background:#262b31!important;text-align:left!important;padding:12px 16px 10px!important}
.zz-meta{padding:14px 16px 4px;font-size:13px;color:var(--color-muted)}
.zz-meta [data-circuit-description]{margin:0 0 10px;color:var(--color-ink);font-size:13.5px}
.zz-meta [data-circuit-events]{margin-top:0;flex-direction:column;align-items:flex-start;gap:5px}
.zz-meta>div:last-child{margin-top:6px}
.zz-sub{margin:14px 16px 0;padding-top:12px;border-top:1px solid rgb(255 255 255/.12);font:600 11px var(--font-display);letter-spacing:.12em;text-transform:uppercase;color:var(--color-muted)}
.zz-left [data-circuit-rules]{padding-top:10px}
.zz-left .circuit-points [data-circuit-rules]>.grid{display:none}
.zz-left .circuit-points [data-circuit-rules]>.flex{margin-top:0;flex-direction:column;align-items:stretch;gap:8px}
.zz-left .circuit-points [data-circuit-rules]>.flex>span{border-radius:8px;padding:8px 10px;color:var(--color-ink);background:rgb(255 255 255/.05)}
.zz-left .circuit-points [data-circuit-ties]{text-align:left!important;margin-top:14px}
.zz-ev{display:grid;grid-template-columns:52px minmax(0,1fr) auto;gap:12px;align-items:center;padding:10px 16px;color:inherit;text-decoration:none}
.zz-ev+.zz-ev{border-top:1px solid rgb(255 255 255/.08)}.zz-ev:nth-child(even){background:rgb(255 255 255/.04)}.zz-ev:hover{background:rgb(255 255 255/.09)}
.zz-ev-d{text-align:center;font:700 12px/1.15 var(--font-display);color:var(--color-ink);padding:6px 4px;border-radius:8px;background:#262b31}
.zz-ev-d div+div{font-size:9.5px;letter-spacing:.1em;color:var(--color-muted)}
.zz-ev-n{font:600 13.5px var(--font-display);color:var(--color-ink);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.zz-ev-m{font-size:12px;color:var(--color-muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.zz-ev-c{font:700 12px var(--font-display);color:var(--color-ink);white-space:nowrap}
/* compact info so Next events ends level with the standings */
.zz-row{align-items:stretch}
.zz-meta{padding:12px 16px 0;font-size:12.5px}
.zz-meta [data-circuit-description]{margin:0 0 8px;font-size:13px;line-height:1.4}
.zz-meta [data-circuit-events]{flex-direction:row!important;flex-wrap:wrap;gap:2px 12px!important}
.zz-meta>div:last-child{margin-top:4px}
.zz-sub{margin:10px 16px 0;padding-top:10px}
.zz-left [data-circuit-rules]{padding:8px 16px 12px!important}
.zz-left .circuit-points [data-circuit-rules]>.flex{gap:0!important}
.zz-left .circuit-points [data-circuit-rules]>.flex>span{border:0!important;border-radius:0!important;background:none!important;padding:3px 0 3px 14px!important;position:relative;font-size:12.5px}
.zz-left .circuit-points [data-circuit-rules]>.flex>span::before{content:'';position:absolute;left:2px;top:10px;width:5px;height:5px;border-radius:99px;background:var(--color-muted)}
.zz-left .circuit-points [data-circuit-ties]{margin-top:8px!important;font-size:11.5px!important;line-height:1.45!important}
.zz-left>.card:last-child{flex:1;display:flex;flex-direction:column}
.zz-left>.card:last-child .zz-ev{flex:1}
/* each event's banner coming in from the left of its row, fading out towards the text */
.zz-ev{position:relative;isolation:isolate;overflow:hidden}
.zz-ev::before{content:'';position:absolute;z-index:-1;inset:0 38% 0 0;background:var(--art) center/cover;opacity:.75;-webkit-mask-image:linear-gradient(90deg,#000 0%,rgb(0 0 0/.75) 30%,transparent 100%);mask-image:linear-gradient(90deg,#000 0%,rgb(0 0 0/.75) 30%,transparent 100%);transition:opacity .3s}
.zz-ev:hover::before{opacity:1}
.zz-ev-d{background:rgb(24 27 31/.82)!important;box-shadow:0 2px 8px rgb(0 0 0/.5)}
.zz-ev-n,.zz-ev-m{text-shadow:0 1px 3px rgb(0 0 0/.75)}
.zz-ev-m{color:#c9cfd6!important}
/* Circuit info in the profile's colours: dark name block, white text, a stats strip with big numbers */
.zz-left>.circuit-points{background:color-mix(in srgb,#49505a 90%,white)!important}
.zz-meta{padding:14px 16px 12px!important;background:linear-gradient(180deg,#2a2e34,#3a4047);color:#c9cfd6!important;font-size:13px!important}
.zz-meta [data-circuit-description]{color:#fff!important;font-size:13.5px!important;line-height:1.45!important;margin-bottom:8px!important}
.zz-meta [data-circuit-organizer]{color:#c9cfd6}.zz-meta [data-circuit-organizer] a{color:#fff;font-weight:600}
.zz-stats{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));border-top:1px solid #5f6771;border-bottom:1px solid #5f6771}
.zz-stats>div{padding:10px 6px;text-align:center}.zz-stats>div+div{border-left:1px solid #5f6771}
.zz-stats b{display:block;font:700 24px/1.1 var(--font-display);color:#fff;text-shadow:0 2px 6px rgb(0 0 0/.55),0 0 14px rgb(255 255 255/.12)}
.zz-stats span{font:700 9.5px var(--font-display);letter-spacing:.12em;text-transform:uppercase;color:#c3c9d0}
.zz-next{margin:10px 16px 0!important;font-size:13px;color:#c9cfd6}.zz-next span{color:#c9cfd6!important}.zz-next a{color:#fff!important;font-weight:600}
.zz-sub{color:#c3c9d0!important;border-top-color:#5f6771!important}
.zz-left .circuit-points [data-circuit-rules]>.flex>span{color:#fff!important;font-size:13px!important}
.zz-left .circuit-points [data-circuit-rules]>.flex>span::before{background:#c3c9d0!important}
.zz-left .circuit-points [data-circuit-ties]{color:#c9cfd6!important;font-size:12px!important}
.zz-left .circuit-points [data-circuit-ties] span{color:#fff!important}
.zz-ev{padding:5px 16px!important}.zz-ev-d{padding:4px 4px!important}.zz-stats>div{padding:8px 6px!important}.zz-meta{padding:12px 16px 10px!important}
/* the lower part of Circuit info (numbers, next event, how points are given) a lighter grey */
.zz-row .zz-left>.card.circuit-points{background:#606872!important}
.zz-stats,.zz-stats>div+div{border-color:#7a838e!important}.zz-sub{border-top-color:#7a838e!important;color:#dfe3e8!important}
.zz-stats span{color:#dfe3e8!important}.zz-next,.zz-next span{color:#e3e7eb!important}
.zz-left .circuit-points [data-circuit-ties]{color:#e3e7eb!important}
.zz-left .circuit-points [data-circuit-rules]>.flex>span::before{background:#dfe3e8!important}
/* long texts scroll inside the box instead of stretching it */
.zz-meta [data-circuit-description]{max-height:102px;overflow-y:auto;padding-right:6px}
.zz-left [data-circuit-rules]{max-height:186px;overflow-y:auto}
.zz-meta [data-circuit-description],.zz-left [data-circuit-rules]{scrollbar-width:thin;scrollbar-color:#8a939e transparent}
/* phone: one column; name, then the deck; info, standings, next events */
@media (max-width:767px){
.circuit-hero{min-height:0!important}
html .circuit-hero .circuit-hero-in{grid-template-columns:minmax(0,1fr)!important;padding:14px!important;gap:14px!important}
.zz-info{max-width:none!important}
html .zz-zone{width:100%!important;height:238px!important}
html .zz-zone .tier-card{width:calc(100% - 44px)!important;padding:14px 16px!important}
html .zz-zone .tier-card-rows{margin-top:8px!important}html .zz-zone .tier-card-rows>div{padding:7px 0!important}
html .zz-zone .tier-card-name{font-size:16px!important}html .zz-zone .tier-card-rows dt{font-size:13.5px!important}html .zz-zone .tier-card-rows dd{font-size:15.5px!important}
html .zz-row{grid-template-columns:minmax(0,1fr)!important}
html .zz-left{display:contents!important}
html .zz-left>*{grid-column:1!important}
html .zz-left>.circuit-points{order:1}
html .zz-row .circuit-standings{grid-column:1!important;order:2}
html .zz-left>.card:not(.circuit-points){order:3}
}
/* tiers as a deck on the banner */
.circuit-hero .circuit-hero-in{grid-template-columns:minmax(0,1fr) 400px!important}
.zz-cap{margin:0 0 0 0;font:600 11px var(--font-display);letter-spacing:.12em;text-transform:uppercase;color:#fff;text-shadow:0 1px 4px rgb(0 0 0/.9)}
.zz-zone{position:relative;width:400px;height:316px}
.zz-zone .tier-card{position:absolute;left:0;bottom:0;width:350px;padding:20px 24px;background-color:rgb(24 27 31/.78);backdrop-filter:blur(8px);-webkit-backdrop-filter:blur(8px);transition:transform .7s cubic-bezier(.3,.7,.2,1),filter .7s,opacity .7s}
.zz-zone .tier-card-rows{margin-top:14px}.zz-zone .tier-card-rows>div{padding:11px 0}.zz-zone .tier-card-name{font-size:19px}.zz-zone .tier-card-range{font-size:14px}.zz-zone .tier-card-rows dt{font-size:15px}.zz-zone .tier-card-rows dd{font-size:18px}
.zz-zone .tier-card[data-pos="0"]{z-index:3}
.zz-zone .tier-card[data-pos="1"]{z-index:2;transform:translate(24px,-20px) scale(.95);filter:brightness(.62)}
.zz-zone .tier-card[data-pos="2"]{z-index:1;transform:translate(48px,-40px) scale(.9);filter:brightness(.4)}
.zz-zone .tier-card[data-pos="3"]{z-index:0;transform:translate(54px,-48px) scale(.85);filter:brightness(.3)}
.zz-zone .tier-card.fly{transform:translate(-70px,30px) rotate(-7deg) scale(1.02);opacity:0}
/* same lighter title band on the three boxes, and a thin grey line around each for depth */
.zz-left>.card,.zz-row .circuit-standings{border:1px solid #6b737d!important;border-radius:12px!important;background:#464b51!important;box-shadow:0 10px 24px -12px rgb(0 0 0/.75)!important;overflow:hidden}
.zz-left>.card>.card-title,.zz-row .circuit-standings>.card-title{background:#353b43!important;border-bottom:1px solid #5a626c!important;padding:12px 16px 10px!important}
`;
  const st = document.createElement("style"); st.id = "zz-hero-css"; st.textContent = css; document.head.append(st);

  const hero = document.querySelector("[data-circuit-hero]");
  hero.classList.add("zz"); hero.style.backgroundImage = "url('/assets/landing/c13-c5175b59.jpg')";
  const inn = hero.querySelector(".circuit-hero-in");
  const info = document.createElement("div"); info.className = "zz-info";
  while (inn.firstChild) info.append(inn.firstChild);
  inn.append(info);

  const pts = document.querySelector("[data-circuit-points]");
  const cards = [...pts.querySelectorAll(".tier-card")].map((c) => c.cloneNode(true));
  // Owner's option 3 of 4: the tiers as a deck straight on the banner; the front one flies off and goes to the back.
  const box = document.createElement("div"); box.className = "zz-deck";
  const cap = document.createElement("p"); cap.className = "zz-cap"; cap.textContent = pts.querySelector(".card-title").textContent;
  const zone = document.createElement("div"); zone.className = "zz-zone";
  cards.forEach((c) => zone.append(c));
  box.append(cap, zone); inn.append(box);
  let order = cards.map((_, k) => k), hold = false;
  const place = () => order.forEach((c, pos) => (cards[c].dataset.pos = pos));
  place();
  setInterval(() => {
    if (hold || cards.length < 2) return;
    const front = cards[order[0]]; front.classList.add("fly");
    setTimeout(() => { order.push(order.shift()); place(); front.classList.remove("fly"); }, 600);
  }, 3000);
  box.addEventListener("mouseenter", () => (hold = true));
  box.addEventListener("mouseleave", () => (hold = false));

  // Local pictures 404 in this worktree: temporary arts so the avatars can be judged.
  const arts = ["c1-7e2d9e95", "c10-1b227c80", "c11-7576465f", "c12-ca95901f", "c14-78c569a2", "c15-f49e3eaa", "c16-fd31e1d8"];
  document.querySelectorAll("[data-standings-avatar]").forEach((img, k) => (img.src = "/assets/landing/" + arts[k % arts.length] + ".jpg"));
  const frame = document.querySelector("turbo-frame#circuit_standings");
  const row = document.createElement("div"); row.className = "zz-row"; frame.before(row);
  const left = document.createElement("div"); left.className = "zz-left";
  row.append(left, frame); left.append(pts);
  pts.querySelector(".card-title").textContent = "Circuit info";
  const meta = document.createElement("div"); meta.className = "zz-meta";
  [...info.children].slice(2).forEach((el) => meta.append(el));
  meta.querySelectorAll(".mt-2,.mt-3,.mt-4").forEach((e) => e.classList.remove("mt-2", "mt-3", "mt-4"));
  // Profile look: events and ranked players as big numbers in a strip, like the profile's stats band.
  const spans = [...meta.querySelectorAll("[data-circuit-events] > span")];
  const strip = document.createElement("div"); strip.className = "zz-stats";
  spans.filter((el) => !el.hasAttribute("data-circuit-organizer")).forEach((el) => {
    const m = el.textContent.trim().match(/^(\d+)\s+(.*)$/);
    if (!m) return;
    const cell = document.createElement("div");
    cell.innerHTML = "<b></b><span></span>";
    cell.querySelector("b").textContent = m[1]; cell.querySelector("span").textContent = m[2];
    strip.append(cell); el.remove();
  });
  const next = meta.lastElementChild; next.classList.add("zz-next");
  const sub = document.createElement("p"); sub.className = "zz-sub"; sub.textContent = "How points are given";
  pts.querySelector("[data-circuit-rules]").before(meta, strip, next, sub);

  const sec = document.createElement("section"); sec.className = "card";
  sec.innerHTML = '<h2 class="card-title">Next events</h2>';
  [...document.querySelectorAll("[data-upcoming-event]")].slice(0, 5).forEach((t, n) => {
    const a = document.createElement("a"); a.className = "zz-ev"; a.href = "/t/" + t.dataset.upcomingEvent;
    const arts = ["c1-7e2d9e95", "c12-ca95901f", "c15-f49e3eaa", "c10-1b227c80", "c16-fd31e1d8"];
    a.style.setProperty("--art", "url('/assets/landing/" + arts[n % arts.length] + ".jpg')");
    const tx = (s) => (t.querySelector(s)?.innerText || "").trim();
    const l = tx(".lp-evr-date").split("\n");
    a.innerHTML = '<span class="zz-ev-d"></span><span style="min-width:0"><div class="zz-ev-n"></div><div class="zz-ev-m"></div></span><span class="zz-ev-c"></span>';
    (l[0] === "TBA" ? ["TBA"] : l.slice(0, 2)).forEach((s) => {
      const e = document.createElement("div"); e.textContent = s; a.querySelector(".zz-ev-d").append(e);
    });
    a.querySelector(".zz-ev-n").textContent = tx(".lp-evr-t").split("\n")[0];
    a.querySelector(".zz-ev-m").textContent = [tx(".lp-evr-m").split(" · ")[0], tx(".tier-word")].filter(Boolean).join(" · ");
    a.querySelector(".zz-ev-c").textContent = tx(".lp-evr-n").replace(/\s*registered/, "").replace("of", " / ");
    sec.append(a);
  });
  left.append(sec);
  window.scrollTo(0, 0);
})();
