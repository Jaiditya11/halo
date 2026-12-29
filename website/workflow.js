// Workflow pages: headline and scroll reveals, the pause button and copy buttons (same behaviour as app.js).
(() => {
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];

  $$(".split").forEach((el) => {
    const words = el.textContent.trim().split(/\s+/);
    el.replaceChildren(...words.flatMap((word, i) => {
      const w = document.createElement("span");
      w.className = "w"; w.textContent = word; w.style.transitionDelay = `${i * 0.06}s`;
      return i ? [" ", w] : [w];
    }));
  });
  const io = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); } }), { threshold: 0.18, rootMargin: "0px 0px -6% 0px" });
  $$(".rv, .split").forEach((el) => io.observe(el));

  const button = document.getElementById("pause");
  const PAUSE = '<svg viewBox="0 0 14 14"><rect x="2" y="1" width="3.5" height="12" rx="1"/><rect x="8.5" y="1" width="3.5" height="12" rx="1"/></svg>', PLAY = '<svg viewBox="0 0 14 14"><path d="M3 1.5v11l9.5-5.5z"/></svg>';
  let paused;
  const setPaused = (v) => {
    paused = v;
    document.documentElement.classList.toggle("paused", v);
    button.innerHTML = v ? PLAY : PAUSE;
    button.title = button.ariaLabel = v ? "Play the animations" : "Pause the animations";
  };
  button.addEventListener("click", () => setPaused(!paused));
  setPaused(matchMedia("(prefers-reduced-motion: reduce)").matches);

  $$(".cmd").forEach((b) => b.addEventListener("click", async () => {
    try { await navigator.clipboard.writeText(b.dataset.copy); } catch { return; }
    const label = b.querySelector(".cp");
    b.classList.add("ok"); label.textContent = "Copied";
    setTimeout(() => { b.classList.remove("ok"); label.textContent = "Copy"; }, 1600);
  }));
})();
