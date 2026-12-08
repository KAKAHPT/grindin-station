// Local preview only (never committed): /events featured strip as a 3D row on a computer.
// Few events: they stand still, spaced out, and take turns facing the viewer. Many: slow endless row, right to left.
// window.zzDemo = [1, 2, 3] stacks one example per count (extra events are copies, temporary arts).
(() => {
  const strip = document.querySelector("[data-featured-strip]");
  if (!strip || document.getElementById("zz-f3d-css") || !matchMedia("(min-width: 768px)").matches) return;
  const st = document.createElement("style"); st.id = "zz-f3d-css"; st.textContent = `
[data-featured-strip]>[data-autoslide-target]{display:none!important}
.zz-cap{margin:18px 0 0;font:700 11px var(--font-display);letter-spacing:.12em;text-transform:uppercase;color:#aab2bb}
.zz-stage{position:relative;height:326px;overflow:hidden;margin:0 -8px}
.zz-stage.run{-webkit-mask-image:linear-gradient(90deg,transparent,#000 6%,#000 94%,transparent);mask-image:linear-gradient(90deg,transparent,#000 6%,#000 94%,transparent)}
.zz-track{position:absolute;top:26px;left:0;display:flex;gap:6px;width:max-content}
.zz-stage.run .zz-track{animation:zz-pass var(--dur) linear infinite}
.zz-stage.run:hover .zz-track{animation-play-state:paused}
.zz-stage.still .zz-track{left:0;right:0;width:auto;justify-content:center;gap:clamp(24px,calc((100% - var(--n)*250px)/(var(--n) + 1)),120px)}
@keyframes zz-pass{from{transform:translateX(0)}to{transform:translateX(-50%)}}
.zz-fc{position:relative;flex:none;width:250px;height:268px;border-radius:16px;overflow:hidden;background:#3f454d;color:#eef0f2;text-decoration:none;border:1px solid rgb(255 255 255/.14);box-shadow:26px 30px 40px -22px rgb(0 0 0/.9);transform:perspective(900px) rotateY(-30deg);transition:transform .7s cubic-bezier(.2,.8,.2,1),box-shadow .7s,filter .7s;filter:brightness(.82)}
.zz-fc:hover,.zz-fc.on{transform:perspective(900px) rotateY(0) scale(1.08);filter:none;box-shadow:0 34px 50px -20px #000,0 0 0 1px rgb(242 201 76/.55);z-index:5}
.zz-fc .art{position:absolute;inset:0 0 90px;background-size:cover;background-position:center}
.zz-fc .art::after{content:"";position:absolute;inset:0;background:linear-gradient(to bottom,rgb(0 0 0/.05) 40%,#3f454d)}
.zz-fc .feat{position:absolute;z-index:1;top:12px;left:12px;padding:3px 8px;border-radius:4px;background:rgb(17 19 21/.78);font:700 10px var(--font-display);letter-spacing:.1em;text-transform:uppercase;color:#f2c94c}
.zz-fc .date{position:absolute;z-index:1;top:10px;right:12px;text-align:right;text-shadow:0 2px 8px rgb(0 0 0/.8)}
.zz-fc .date b{display:block;font:800 26px/1 var(--font-display)}.zz-fc .date span{font:700 9.5px var(--font-display);letter-spacing:.12em;text-transform:uppercase}
.zz-fc .bd{position:absolute;inset:auto 0 0;padding:0 16px 14px}
.zz-fc .n{font:700 16px/1.2 var(--font-display);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.zz-fc .m{margin-top:3px;font-size:12.5px;color:#c3c9d0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.zz-fc .row{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-top:12px}
.zz-fc .cnt{font-size:12px;color:#c3c9d0;white-space:nowrap}.zz-fc .cnt b{color:#fff;font:700 14px var(--font-display)}
.zz-fc .btn2{display:inline-flex;align-items:center;height:28px;padding:0 14px;border-radius:6px;background:#717985;color:#fff;font:600 12px var(--font-display);white-space:nowrap}
.zz-fc:hover .btn2,.zz-fc.on .btn2{background:#eef0f2;color:#1f2328}`;
  document.head.append(st);
  const arts = ["c1-7e2d9e95", "c12-ca95901f", "c15-f49e3eaa", "c10-1b227c80", "c14-78c569a2"];
  const real = [...strip.querySelectorAll("[data-featured-event]")].map((box) => {
    const a = document.createElement("a"); a.className = "zz-fc"; a.href = box.querySelector("h3 a").href;
    const when = (box.querySelector("[data-feat-front] p")?.textContent || "").trim().split("·").map((s) => s.trim());
    const d = when[0].split(" ");
    a.innerHTML = '<div class="art"></div><span class="feat">Featured</span><span class="date"><b></b><span></span></span><div class="bd"><div class="n"></div><div class="m"></div><div class="row"><span class="cnt"></span><span class="btn2">View event</span></div></div>';
    a.querySelector(".art").style.backgroundImage = box.querySelector("[data-feat-art]").style.backgroundImage;
    const dated = /^\d+$/.test(d[0]);
    a.querySelector(".date b").textContent = dated ? d[0] : "TBA";
    a.querySelector(".date span").textContent = dated ? d.slice(1).join(" ") : "";
    a.querySelector(".n").textContent = box.querySelector("h3").textContent.trim();
    a.querySelector(".m").textContent = [when[1], (box.querySelector("[data-feat-back] p:nth-child(2)")?.textContent || "").trim()].filter(Boolean).join(" · ");
    const cnt = box.querySelector("[data-feat-count]"); a.querySelector(".cnt").innerHTML = cnt ? cnt.innerHTML : "";
    return a;
  });
  if (!real.length) return;
  const build = (n, label) => {
    const cards = Array.from({ length: n }, (_, k) => {
      const c = real[k % real.length].cloneNode(true);
      if (window.zzDemo || window.zzArt) c.querySelector(".art").style.backgroundImage = "url('/assets/landing/" + arts[k % arts.length] + ".jpg')";
      return c;
    });
    if (label) { const p = document.createElement("p"); p.className = "zz-cap"; p.textContent = label; strip.append(p); }
    const stage = document.createElement("div"); stage.className = "zz-stage";
    const track = document.createElement("div"); track.className = "zz-track";
    stage.append(track); strip.append(stage);
    if (n * 256 <= stage.clientWidth) {
      // They all fit: stand still, spaced out; every few seconds the next one faces the viewer, then turns back.
      stage.classList.add("still"); track.style.setProperty("--n", n); track.append(...cards);
      let i = -1;
      const step = () => {
        if (stage.matches(":hover")) return;
        i = (i + 1) % n; cards[i].classList.add("on");
        setTimeout(() => cards[i].classList.remove("on"), 2200);
      };
      step(); setInterval(step, 3400);
    } else {
      stage.classList.add("run");
      for (let k = 0; k < 2; k++) cards.forEach((c) => track.append(c.cloneNode(true)));
      track.style.setProperty("--dur", n * 9 + "s");
    }
  };
  if (window.zzDemo) window.zzDemo.forEach((n) => build(n, n + (n === 1 ? " featured event" : " featured events")));
  else build(real.length);
})();
