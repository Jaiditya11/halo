// Runs before every request to the site.
export async function onRequest(context) {
  const { request, next, env } = context;
  const url = new URL(request.url);

  // The old project address forwards to the real domain.
  if (url.hostname === "halo-qsa.pages.dev") {
    url.hostname = "ask-halo.com";
    return Response.redirect(url.toString(), 301);
  }

  // Count DMG downloads on the server, so ad blockers can't hide them.
  // Only full GETs count: HEAD checks and resumed downloads (Range not starting at 0) don't.
  const range = request.headers.get("range");
  if (url.pathname === "/Halo.dmg" && request.method === "GET" && env.STATS &&
      (!range || /^bytes=0-/.test(range))) {
    context.waitUntil(countDownload(env.STATS));
  }

  return next();
}

async function countDownload(kv) {
  const day = new Date().toISOString().slice(0, 10);
  for (const key of ["dmg:total", `dmg:${day}`]) {
    const n = parseInt((await kv.get(key)) || "0", 10);
    await kv.put(key, String(n + 1));
  }
}
