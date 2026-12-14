// GET /api/downloads → { total, days: { "2026-12-13": 4, ... } }
export async function onRequestGet({ env }) {
  if (!env.STATS) return Response.json({ error: "STATS not bound" }, { status: 500 });
  const { keys } = await env.STATS.list({ prefix: "dmg:" });
  const out = { total: 0, days: {} };
  for (const { name } of keys) {
    const n = parseInt((await env.STATS.get(name)) || "0", 10);
    if (name === "dmg:total") out.total = n; else out.days[name.slice(4)] = n;
  }
  return Response.json(out, { headers: { "cache-control": "no-store" } });
}
