(() => {
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
  const seg = (t, a, b) => clamp((t - a) / (b - a));
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  let paused = false;

  /* ---------------- Pip the little angel ---------------- */
  const SKIN = "#F6CFA8", SKIN_D = "#EBB48C", HAIR = "#EDB653", HAIR_D = "#CC8B32", ROBE = "#FFFDF8", ROBE_D = "#EDE3D3", GOLD = "#F5C04E", INK = "#3A2418", MOUTH = "#9A3F2C", BROW = "#B07434";
  const armP = (d, hx, hy) => `<path d="${d}" stroke="${SKIN}" stroke-width="11" stroke-linecap="round" fill="none"/><circle cx="${hx}" cy="${hy}" r="7" fill="${SKIN}"/>`;
  const eye = (x, y, rx = 5.5, ry = 7) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}" fill="${INK}"/><circle cx="${x + 1.8}" cy="${y - 2.6}" r="2.1" fill="#fff"/>`;
  const brow = (d) => `<path d="${d}" stroke="${BROW}" stroke-width="3.2" stroke-linecap="round" fill="none"/>`;
  const L_DOWN = armP("M76 152 Q62 172 66 190", 66, 192), R_DOWN = armP("M124 152 Q138 172 134 190", 134, 192);
  const WING = `<g class="wing"><path d="M84 156 C60 126 28 116 12 126 C20 131 22 137 14 143 C24 146 27 153 18 159 C30 163 34 171 27 177 C48 182 70 174 86 166Z" fill="${ROBE}"/><path d="M80 158 C64 142 42 134 26 136 M80 163 C64 156 46 155 32 159 M80 167 C66 168 52 171 40 175" stroke="${ROBE_D}" stroke-width="3" fill="none" stroke-linecap="round"/></g>`;
  const curls = (arr, fill) => arr.map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}"/>`).join("");
  const PIP_SVG = `
<svg viewBox="0 0 200 262" aria-hidden="true">
  <defs><filter id="pipglow" x="-50%" y="-80%" width="200%" height="260%"><feGaussianBlur stdDeviation="5"/></filter></defs>
  <ellipse class="sh" cx="100" cy="252" rx="44" ry="6" fill="rgba(0,0,0,.14)"/>
  <g class="bob">
    <g class="ring">
      <ellipse class="g" cx="100" cy="24" rx="36" ry="10" stroke="${GOLD}" stroke-width="12" fill="none" filter="url(#pipglow)"/>
      <ellipse cx="100" cy="24" rx="34" ry="9" stroke="${GOLD}" stroke-width="6.5" fill="none"/>
      <ellipse cx="100" cy="22.5" rx="34" ry="9" stroke="#FFF1C9" stroke-width="1.6" fill="none" opacity=".85"/>
    </g>
    ${WING}<g transform="translate(200 0) scale(-1 1)">${WING}</g>
    <rect x="86" y="208" width="10" height="26" rx="5" fill="${SKIN}"/><rect x="104" y="208" width="10" height="26" rx="5" fill="${SKIN}"/>
    <ellipse cx="90" cy="236" rx="9" ry="4.5" fill="#B9773A"/><ellipse cx="110" cy="236" rx="9" ry="4.5" fill="#B9773A"/>
    <path d="M76 142 Q100 134 124 142 L142 210 Q134 219 125 212 Q117 221 108.5 212 Q100 221 91.5 212 Q83 221 75 212 Q66 219 58 210 Z" fill="${ROBE}"/>
    <path d="M114 139 Q120 140 124 142 L142 210 Q134 219 125 212 Q121 216 117 214 Z" fill="${ROBE_D}" opacity=".8"/>
    <path d="M66 184 Q100 194 134 184" stroke="${GOLD}" stroke-width="5" stroke-linecap="round" fill="none"/>
    <circle cx="100" cy="190" r="4.5" fill="${GOLD}"/>
    <g class="v a-down">${L_DOWN}${R_DOWN}</g>
    <g class="v a-wave">${L_DOWN}<g class="hand">${armP("M124 150 Q148 138 148 112", 148, 108)}</g></g>
    <g class="v a-up"><g class="hand">${armP("M76 150 Q52 138 52 112", 52, 108)}</g><g class="hand">${armP("M124 150 Q148 138 148 112", 148, 108)}</g></g>
    <g class="v a-think">${L_DOWN}</g>
    <g class="v a-point">${L_DOWN}${armP("M124 152 Q152 148 172 136", 175, 134)}</g>
    <circle cx="77" cy="150" r="11" fill="${ROBE}"/><circle cx="123" cy="150" r="11" fill="${ROBE_D}"/>
    <path d="M87 141 Q100 151 113 141" stroke="${GOLD}" stroke-width="3" stroke-linecap="round" fill="none"/>
    <rect x="94" y="126" width="12" height="14" rx="5" fill="${SKIN_D}"/>
    ${curls([[58, 94, 16], [63, 72, 20], [81, 56, 22], [104, 50, 24], [126, 57, 22], [140, 75, 20], [144, 96, 15]], HAIR_D)}
    <circle cx="56" cy="106" r="9" fill="${SKIN}"/><circle cx="56" cy="106" r="4" fill="${SKIN_D}"/>
    <circle cx="144" cy="106" r="9" fill="${SKIN}"/><circle cx="144" cy="106" r="4" fill="${SKIN_D}"/>
    <circle cx="100" cy="100" r="44" fill="${SKIN}"/>
    ${curls([[70, 70, 14], [86, 60, 16], [105, 57, 16], [122, 63, 14], [135, 76, 11], [62, 84, 9]], HAIR)}
    <path d="M80 52 Q92 46 104 48 M118 56 Q126 58 130 64" stroke="#F8D98F" stroke-width="3" stroke-linecap="round" fill="none"/>
    <ellipse cx="74" cy="117" rx="9" ry="6" fill="#F4A28C" opacity=".6"/><ellipse cx="126" cy="117" rx="9" ry="6" fill="#F4A28C" opacity=".6"/>
    <ellipse cx="100" cy="112" rx="4" ry="3" fill="${SKIN_D}"/>
    <g class="v a-think">${armP("M124 152 Q134 146 118 130", 116, 128)}</g>
    <g class="v f-happy"><g class="eyesblink">${eye(84, 102)}${eye(116, 102)}</g>${brow("M77 89 Q84 85 91 89 M109 89 Q116 85 123 89")}<path d="M92 121 Q100 128 108 121" stroke="${MOUTH}" stroke-width="3.4" stroke-linecap="round" fill="none"/></g>
    <g class="v f-joy"><path d="M78 104 Q84 95 90 104 M110 104 Q116 95 122 104" stroke="${INK}" stroke-width="3.6" stroke-linecap="round" fill="none"/>${brow("M77 86 Q84 81 91 86 M109 86 Q116 81 123 86")}<path d="M90 119 Q100 135 110 119Z" fill="${MOUTH}"/><path d="M94 126 Q100 132 106 126 Q100 123 94 126Z" fill="#E9846F"/></g>
    <g class="v f-confused">${eye(84, 102)}${eye(116, 103, 4.8, 5.8)}${brow("M77 91 Q84 89 91 91 M109 85 Q116 80 124 86")}<path d="M92 123 Q96 119 100 123 Q104 127 108 123" stroke="${MOUTH}" stroke-width="3.2" stroke-linecap="round" fill="none"/></g>
    <g class="v f-sad">${eye(84, 103, 5.2, 6)}${eye(116, 103, 5.2, 6)}${brow("M77 91 Q85 89 91 84 M109 84 Q115 89 123 91")}<path d="M92 125 Q100 119 108 125" stroke="${MOUTH}" stroke-width="3.2" stroke-linecap="round" fill="none"/></g>
    <g class="v f-wow">${eye(84, 101, 6.6, 8.6)}${eye(116, 101, 6.6, 8.6)}${brow("M77 85 Q84 79 91 85 M109 85 Q116 79 123 85")}<ellipse cx="100" cy="124" rx="5" ry="6" fill="${MOUTH}"/></g>
  </g>
  <g class="qm" font-family="Outfit, sans-serif" font-weight="600" fill="#E59A3A"><text x="150" y="44" font-size="28">?</text><text x="172" y="70" font-size="20">?</text><text x="136" y="24" font-size="16">?</text></g>
  <g class="sparks" fill="${GOLD}"><path d="M26 60 l5 13 13 5 -13 5 -5 13 -5 -13 -13 -5 13 -5z"/><path d="M176 40 l4 10 10 4 -10 4 -4 10 -4 -10 -10 -4 10 -4z"/><path d="M178 110 l3 8 8 3 -8 3 -3 8 -3 -8 -8 -3 8 -3z"/></g>
</svg>`;
  $$("[data-pip]").forEach((el) => (el.innerHTML = PIP_SVG));
  const setPip = (el, face, arms, halo) => {
    if (!el) return;
    if (face) el.dataset.face = face;
    if (arms) el.dataset.arms = arms;
    if (halo !== undefined) el.dataset.halo = halo ? "on" : "off";
  };

  /* ---------------- stars ---------------- */
  const sprinkle = (box, n) => {
    if (!box) return;
    let h = "";
    for (let i = 0; i < n; i++) {
      const s = Math.random() < 0.15 ? 3 : 2;
      h += `<i style="left:${Math.random() * 100}%;top:${Math.random() * 70}%;width:${s}px;height:${s}px;animation-delay:${(-Math.random() * 3).toFixed(2)}s;animation-duration:${(2 + Math.random() * 3).toFixed(2)}s"></i>`;
    }
    box.innerHTML = h;
  };
  sprinkle($("#stars"), 120);
  sprinkle($("#storyStars"), 80);
  sprinkle($("#howStars"), 90);

  /* ---------------- split headlines + reveals ---------------- */
  $$(".split").forEach((el) => {
    const walk = (node) => {
      [...node.childNodes].forEach((c) => {
        if (c.nodeType === 3) {
          const frag = document.createDocumentFragment();
          c.textContent.split(/(\s+)/).forEach((part) => {
            if (!part) return;
            if (/^\s+$/.test(part)) frag.appendChild(document.createTextNode(" "));
            else { const s = document.createElement("span"); s.className = "w"; s.textContent = part; frag.appendChild(s); }
          });
          c.replaceWith(frag);
        } else if (c.nodeType === 1 && c.tagName !== "BR") walk(c);
      });
    };
    walk(el);
    $$(".w", el).forEach((w, i) => (w.style.transitionDelay = `${i * 0.06}s`));
  });
  const io = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); } }), { threshold: 0.18, rootMargin: "0px 0px -6% 0px" });
  $$(".rv, .split, .row, .pair").forEach((el) => io.observe(el));

  /* ---------------- timing helpers ---------------- */
  const sleep = (ms) => new Promise((res) => {
    let left = ms, last = performance.now();
    const tick = (now) => { if (!paused) left -= now - last; last = now; left <= 0 ? res() : requestAnimationFrame(tick); };
    requestAnimationFrame(tick);
  });
  const visible = new WeakMap();
  const vio = new IntersectionObserver((es) => es.forEach((e) => visible.set(e.target, e.isIntersecting)), { threshold: 0.05 });
  const waitVisible = async (el) => { while (!visible.get(el) || paused) await sleep(250); };

  /* visible-text truncation that keeps tags intact */
  const textLen = (html) => html.replace(/<[^>]+>/g, "").replace(/&[a-z#0-9]+;/gi, "x").length;
  const partial = (html, n) => {
    let out = "", c = 0;
    for (let i = 0; i < html.length && c < n; i++) {
      const ch = html[i];
      if (ch === "<") { const j = html.indexOf(">", i); out += html.slice(i, j + 1); i = j; }
      else if (ch === "&") { const j = html.indexOf(";", i); out += html.slice(i, j + 1); i = j; c++; }
      else { out += ch; c++; }
    }
    return out;
  };
  const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;");

  /* ---------------- HERO loop ---------------- */
  const hero = $(".hero");
  vio.observe(hero);
  const heroLoop = async () => {
    const keys = $$("#heroKbd b"), halo = $("#heroHalo"), body = $("#heroBody"), inp = $("#heroIn"), send = $("#heroSend"), url = $("#heroUrl"), bloom = $("#heroBloom"), badge = $("#heroBadge");
    const pip = $(".pip-hero");
    const ANS = "<b>3 key points</b><ul><li>Output held steady or rose at <b>most</b> companies.</li><li>Burnout dropped; sick days fell by about <b>a third</b>.</li><li>It works best with fewer meetings and clear goals.</li></ul>";
    const flash = (txt, x, y) => { badge.textContent = txt; badge.style.left = x + "px"; badge.style.top = y + "px"; badge.classList.remove("go"); void badge.offsetWidth; badge.classList.add("go"); };
    for (;;) {
      await waitVisible(hero);
      halo.classList.add("hide"); body.innerHTML = ""; inp.innerHTML = '<span class="ph">Ask anything…</span>'; send.classList.remove("hot");
      setPip(pip, "confused", "think");
      await sleep(900);
      url.classList.add("sel"); flash("⌘C", 200, -30); await sleep(900); url.classList.remove("sel");
      for (const k of keys) { k.classList.add("on"); await sleep(170); }
      setPip(pip, "wow", "up");
      bloom.classList.remove("go"); void bloom.offsetWidth; bloom.classList.add("go");
      halo.classList.remove("hide");
      await sleep(350); keys.forEach((k) => k.classList.remove("on"));
      await sleep(600);
      flash("⌘V", 430, 300);
      inp.innerHTML = '<span class="chip pop">🔗 readmore.news/four-day-week-data</span>';
      await sleep(700);
      const q = "tl;dr?";
      const qs = document.createElement("span"); inp.appendChild(qs);
      for (let i = 1; i <= q.length; i++) { qs.textContent = q.slice(0, i); await sleep(90); }
      send.classList.add("hot"); await sleep(500);
      inp.innerHTML = '<span class="ph">Ask anything…</span>'; send.classList.remove("hot");
      body.innerHTML = '<div class="bubble"><span class="chip">🔗 readmore.news/four-day-week-data</span><span>tl;dr?</span></div><div class="act" id="heroAct">Reading readmore.news <span class="dots"><i></i><i></i><i></i></span></div>';
      setPip(pip, "happy", "down");
      await sleep(1500);
      const n = textLen(ANS);
      const ans = document.createElement("div"); ans.className = "ans"; $("#heroAct").replaceWith(ans);
      for (let c = 0; c <= n; c += 2) { ans.innerHTML = partial(ANS, c) + '<span class="caret"></span>'; await sleep(22); }
      ans.innerHTML = ANS;
      setPip(pip, "joy", "wave");
      await sleep(4200);
    }
  };

  /* ---------------- HOW pinned scene ---------------- */
  const how = $("#how");
  const H = {
    1: {
      k: "01 · Explain", h: "Explain", p: "Highlight the confusing part of anything, a lease, a contract, a terms page, and ask what it means for you.",
      chip: '<span class="chip t">❝ Tenant shall not assign this Agreement nor sublet…</span>', q: "what does this mean for me?",
      act: "Thinking", ans: "<b>In short:</b> you can't sublet or hand over the lease without your landlord's written OK.<ul><li>Airbnb or a roommate taking over counts as subletting.</li><li>Do it anyway and they can end your lease with <b>30 days' notice</b>.</li><li>Get any permission <b>in writing</b>.</li></ul>",
      say: ["What does clause 11 mean?", "Oh. That's clear!"],
    },
    2: {
      k: "02 · Rewrite", h: "Rewrite", p: "Wrote something too blunt? Paste it in, ask for a kinder tone, and paste the better version straight back.",
      chip: '<span class="chip t">❝ this is wrong again. fix it before the demo.</span>', q: "make this kinder",
      act: "Thinking", ans: "Here's a friendlier version:<br/><br/>\"Hey Maya, thanks for catching that! Looks like the rounding is still off by a cent. Could we fix it before the demo? Happy to pair on it.\"",
      say: ["Is this too blunt?", "Much better."],
    },
    3: {
      k: "03 · Summarize", h: "Summarize", p: "Paste a link to a long read and get the three things that matter, before you decide whether it's worth 18 minutes.",
      chip: '<span class="chip">🔗 readmore.news/four-day-week-data</span>', q: "tl;dr?",
      act: "Reading readmore.news", ans: "<b>3 key points</b><ul><li>Output held steady or rose at <b>most</b> companies.</li><li>Burnout dropped; sick days fell by about <b>a third</b>.</li><li>It works best with fewer meetings and clear goals.</li></ul>",
      say: ["18 minutes? tl;dr please.", "Got it in ten seconds."],
    },
  };
  const BLUNT = "this is wrong again. fix it before the demo.";
  const POLITE = "Hey Maya, thanks for catching that! Looks like the rounding is still off by a cent. Could we fix it before the demo? Happy to pair on it.";
  let howStep = -1, howTxtTimer;
  const cache = new Map();
  const put = (el, html) => { if (cache.get(el) !== html) { cache.set(el, html); el.innerHTML = html; } };
  const renderHow = () => {
    const r = how.getBoundingClientRect();
    const total = how.offsetHeight - innerHeight;
    const p = clamp(-r.top / total);
    const step = p < 0.1 ? 0 : p < 0.4 ? 1 : p < 0.7 ? 2 : 3;
    const t = step === 0 ? 0 : step === 1 ? seg(p, 0.1, 0.37) : step === 2 ? seg(p, 0.4, 0.67) : seg(p, 0.7, 0.97);
    if (step !== howStep) {
      howStep = step;
      how.dataset.step = step;
      $$(".tabbar div", how).forEach((d) => d.classList.toggle("on", +d.dataset.tab === step));
      $$(".dstage .ctx", how).forEach((c) => c.classList.toggle("off", +c.dataset.ctx !== step - 1));
      if (step > 0) {
        const txt = $("#howTxt"); txt.classList.add("out"); clearTimeout(howTxtTimer);
        howTxtTimer = setTimeout(() => { $("#howK").textContent = H[step].k; $("#howH").textContent = H[step].h; $("#howP").textContent = H[step].p; txt.classList.remove("out"); }, 260);
      }
    }
    if (step === 0) return;
    const S = H[step];
    // per-step timeline
    const tSel = step === 2 ? seg(t, 0, 0.2) : seg(t, 0, 0.14);
    const tChip = step === 2 ? 0.24 : 0.16;
    const tTyped = seg(t, tChip + 0.04, tChip + 0.2);
    const tSend = tChip + 0.24;
    const tAns = seg(t, tSend + 0.12, step === 2 ? 0.8 : 0.95);
    // context visuals
    if (step === 1) $("#clause").style.backgroundSize = `${tSel * 100}% 100%`;
    if (step === 2) {
      const draft = $("#draft");
      if (t < 0.86) { put(draft, esc(BLUNT.slice(0, Math.round(tSel * BLUNT.length))) + (tSel < 1 ? '<span class="caret" style="background:#33302B"></span>' : "")); draft.classList.remove("glow"); }
      else { put(draft, esc(POLITE)); draft.classList.add("glow"); }
      const sent = t > 0.95;
      put($("#msgs"), `<div class="msg"><div class="av" style="background:#2E7D6B">D</div><div><div class="nm">Dev</div>Pushed the new checkout flow to staging 🚀</div></div><div class="msg"><div class="av" style="background:#C2410C">M</div><div><div class="nm">Maya</div>Totals are off by one cent again on the order summary 😬</div></div>` +
        (sent ? `<div class="msg new"><div class="av" style="background:#B8862E">L</div><div><div class="nm">Lumi</div>${esc(POLITE)}</div></div>` : ""));
      if (sent) put(draft, "");
    }
    if (step === 3) $("#demoUrl").classList.toggle("sel", tSel > 0.2 && t < 0.24);
    // composer
    const inp = $("#demoIn"), send = $("#demoSend");
    if (t < tChip) { put(inp, '<span class="ph">Ask anything…</span>'); send.classList.remove("hot"); }
    else if (t < tSend) { put(inp, S.chip + `<span>${esc(S.q.slice(0, Math.round(tTyped * S.q.length)))}</span>`); send.classList.toggle("hot", tTyped >= 1); }
    else { put(inp, '<span class="ph">Ask anything…</span>'); send.classList.remove("hot"); }
    // body
    const body = $("#demoBody");
    if (t < tSend) put(body, "");
    else {
      const bub = `<div class="bubble">${S.chip}<span>${esc(S.q)}</span></div>`;
      if (tAns <= 0) put(body, bub + `<div class="act">${S.act} <span class="dots"><i></i><i></i><i></i></span></div>`);
      else { const n = textLen(S.ans); put(body, bub + `<div class="ans">${partial(S.ans, Math.round(tAns * n))}${tAns < 1 ? '<span class="caret"></span>' : ""}</div>`); }
    }
    // Lumi
    const done = tAns >= 1;
    setPip($("#howPip"), done ? "joy" : t >= tSend ? "wow" : "confused", done ? "up" : t >= tSend ? "down" : "think", done);
    $("#howSay").textContent = done ? S.say[1] : S.say[0];
  };

  /* ---------------- STORY strip: four frames, played once when it comes into view ---------------- */
  const frames = $(".frames");
  new IntersectionObserver((es, obs) => es.forEach((e) => {
    if (!e.isIntersecting) return;
    obs.disconnect();
    frames.classList.add("in");
    setTimeout(() => { $(".frame:last-child", frames).classList.add("lit"); setPip($("#stripLast"), "joy", "up", true); }, 2300);
  }), { threshold: 0.35 }).observe(frames);

  /* ---------------- scroll driver ---------------- */
  let ticking = false;
  const onScroll = () => {
    if (ticking) return; ticking = true;
    requestAnimationFrame(() => {
      ticking = false;
      renderHow();
      const y = scrollY + innerHeight * 0.4;
      $$("nav [data-nav]").forEach((a) => { const s = $("#" + a.dataset.nav); a.classList.toggle("on", s.offsetTop <= y && s.offsetTop + s.offsetHeight > y); });
      const w = $(".word"); if (scrollY < innerHeight) w.style.transform = `translateX(-50%) translateY(${scrollY * 0.25}px)`;
    });
  };
  addEventListener("scroll", onScroll, { passive: true });
  addEventListener("resize", onScroll);
  onScroll();

  /* ---------------- press slab ---------------- */
  const slab = $(".slab"); vio.observe(slab);
  const slabLoop = async () => {
    const keys = $$("#slabKeys b"), out = $("#slabOut"), say = $("#slabSay"), lbl = $("#slabLbl");
    const lines = [["In Safari", "Halo opens over your article."], ["In Mail", "Halo opens over your draft."], ["In Preview", "Halo opens over your PDF."], ["In Figma", "Halo opens over your design."]];
    for (let i = 0; ; i = (i + 1) % lines.length) {
      await waitVisible(slab);
      lbl.textContent = lines[i][0] + ", press"; out.textContent = ""; say.textContent = "Ready when you are.";
      await sleep(900);
      for (const k of keys) { k.classList.add("on"); await sleep(200); }
      await sleep(250); keys.forEach((k) => k.classList.remove("on"));
      say.textContent = "⌘⇧Space. I'm here!";
      const s = lines[i][1];
      for (let c = 1; c <= s.length; c++) { out.textContent = s.slice(0, c); await sleep(28); }
      await sleep(2400);
    }
  };

  /* ---------------- sign-in vignette ---------------- */
  const signin = $(".signin"); vio.observe(signin);
  const signLoop = async () => {
    const card = $("#signCard"), st = $("#signSt"), meta = $("#signMeta"), btn = $("#signBtn"), pip = $("#signPip");
    const bars = (a, b) => { $("#u1").textContent = a ? a + "%" : "–"; $("#u2").textContent = b ? b + "%" : "–"; $("#u1b").style.width = a + "%"; $("#u2b").style.width = b + "%"; };
    for (;;) {
      await waitVisible(signin);
      card.className = "card"; st.textContent = "Not signed in"; meta.textContent = "Halo runs on your own Claude plan."; btn.textContent = "Log in with Claude…"; bars(0, 0);
      setPip(pip, "happy", "wave", false);
      await sleep(1800);
      btn.style.transform = "scale(.92)"; await sleep(160); btn.style.transform = "";
      card.className = "card wait"; st.textContent = "Waiting for your browser…"; meta.textContent = "Approve Halo in the Claude sign-in page that just opened."; btn.textContent = "Cancel";
      setPip(pip, "confused", "think", false);
      await sleep(2200);
      card.className = "card ok"; st.textContent = "Signed in"; meta.innerHTML = '<span class="pill">Pro plan</span>you@example.com'; btn.textContent = "Sign out";
      setPip(pip, "joy", "up", true);
      await sleep(300); bars(34, 12);
      await sleep(5200);
    }
  };

  /* ---------------- video modal ---------------- */
  const modal = $("#modal"), vid = $("#vid");
  const open = () => { modal.classList.add("open"); vid.currentTime = 0; vid.play().catch(() => {}); };
  const close = () => { modal.classList.remove("open"); vid.pause(); };
  ["#playVid", "#playVid2", "#thumb"].forEach((s) => $(s).addEventListener("click", open));
  $("#closeVid").addEventListener("click", close);
  modal.addEventListener("click", (e) => { if (e.target === modal) close(); });
  addEventListener("keydown", (e) => { if (e.key === "Escape") close(); });

  /* ---------------- pause toggle ---------------- */
  const pb = $("#pause");
  const PAUSE = '<svg viewBox="0 0 14 14"><rect x="2" y="1" width="3.5" height="12" rx="1"/><rect x="8.5" y="1" width="3.5" height="12" rx="1"/></svg>', PLAY = '<svg viewBox="0 0 14 14"><path d="M3 1.5v11l9.5-5.5z"/></svg>';
  pb.innerHTML = PAUSE;
  const setPaused = (v) => { paused = v; document.documentElement.classList.toggle("paused", v); pb.innerHTML = v ? PLAY : PAUSE; pb.title = v ? "Play the animations" : "Pause the animations"; };
  pb.addEventListener("click", () => setPaused(!paused));
  if (reduce) setPaused(true);

  /* ---------------- copy buttons + download nudge ---------------- */
  $$(".cmd").forEach((b) => b.addEventListener("click", async () => {
    try { await navigator.clipboard.writeText(b.dataset.copy); } catch { return; }
    const cp = $(".cp", b); b.classList.add("ok"); cp.textContent = "Copied";
    setTimeout(() => { b.classList.remove("ok"); cp.textContent = "Copy"; }, 1600);
  }));
  $("#dlBtn").addEventListener("click", () => setTimeout(() => $("#install").scrollIntoView({ behavior: "smooth" }), 600));

  /* ---------------- in-page links: jump, don't scroll through every scene ---------------- */
  const veil = document.createElement("div"); veil.className = "veil"; document.body.appendChild(veil);
  $$('a[href^="#"]').forEach((a) => a.addEventListener("click", (e) => {
    const target = a.getAttribute("href") === "#top" ? document.body : $(a.getAttribute("href"));
    if (!target) return;
    e.preventDefault();
    const y = target === document.body ? 0 : target.getBoundingClientRect().top + scrollY;
    if (Math.abs(y - scrollY) < innerHeight * 1.5) { scrollTo({ top: y, behavior: "smooth" }); return; }
    veil.classList.add("on");
    setTimeout(() => {
      document.documentElement.style.scrollBehavior = "auto";
      scrollTo(0, y);
      document.documentElement.style.scrollBehavior = "";
      requestAnimationFrame(() => veil.classList.remove("on"));
    }, 180);
  }));

  /* ---------------- Windows waitlist (POST /api/waitlist, a Cloudflare Pages Function) ---------------- */
  const wl = $("#waitlist");
  if (wl) {
    const input = $("#wl-email", wl), btn = $("button", wl), status = $(".wl-status", wl);
    const say = (kind, text) => { status.dataset.kind = kind; status.textContent = text; };
    wl.addEventListener("submit", async (e) => {
      e.preventDefault();
      if (btn.getAttribute("aria-disabled") === "true") return;
      const email = input.value.trim();
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) { input.setAttribute("aria-invalid", "true"); say("error", "That email doesn't look right."); input.focus(); return; }
      input.removeAttribute("aria-invalid");
      btn.setAttribute("aria-disabled", "true"); say("", "Adding you…");
      try {
        const res = await fetch("/api/waitlist", { method: "POST", headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ email, platform: "windows", company: $(".hp", wl).value }) });
        if (res.status === 409) { wl.classList.add("done"); say("done", "You're already on the list. We'll write once, when it's ready."); return; }
        if (!res.ok) { const b = await res.json().catch(() => ({})); throw new Error(b.error || "Something went wrong. Try again in a moment."); }
        wl.classList.add("done"); say("done", "You're on the list. We'll write once, when Halo for Windows is ready.");
        track("waitlist-signup", { platform: "windows" });
      } catch (err) {
        say("error", err.message && !/fetch|network/i.test(err.message) ? err.message : "Couldn't reach the server. Try again in a moment.");
      } finally { btn.removeAttribute("aria-disabled"); }
    });
  }

  /* ---------------- Analytics: how far people get (Umami; no-op if blocked or offline) ---------------- */
  function track(name, data) { try { window.umami && window.umami.track(name, data); } catch {} }
  const seen = new Set();
  const reachIO = new IntersectionObserver((es) => es.forEach((e) => {
    if (!e.isIntersecting || seen.has(e.target.id)) return;
    seen.add(e.target.id); reachIO.unobserve(e.target);
    track("reached-section", { section: e.target.id });
  }), { rootMargin: "0px 0px -40% 0px" });   // counts once the section's top passes 60% of the screen (works for tall pinned sections)
  ["how", "press", "workflows", "plan", "story", "download", "install"].forEach((id) => { const el = document.getElementById(id); if (el) reachIO.observe(el); });
  let maxDepth = 0;
  addEventListener("scroll", () => {
    const d = Math.floor(((scrollY + innerHeight) / document.documentElement.scrollHeight) * 4) * 25;
    if (d > maxDepth && d >= 25) { maxDepth = d; track("scroll-depth", { percent: d }); }
  }, { passive: true });

  /* Phones: zoom the 540px-wide demo stage to fit the screen width */
  const fitStage = () => {
    const r = document.documentElement.style;
    r.setProperty("--dz", Math.min(1, (innerWidth * 0.88) / 540).toFixed(3));
    r.setProperty("--hz", Math.min(1, (innerWidth * 0.86) / 520).toFixed(3));
  };
  fitStage(); addEventListener("resize", fitStage);

  heroLoop(); slabLoop(); signLoop();
})();
