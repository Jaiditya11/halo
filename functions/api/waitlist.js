// Cloudflare Pages Function: POST /api/waitlist  { email, platform }
// Stores each email once in the WAITLIST KV namespace (bind it in Pages → Settings → Functions).
// 201 = added, 409 = already on the list, 400 = bad email.

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const json = (status, body) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

export async function onRequestPost({ request, env }) {
  let data;
  try { data = await request.json(); } catch { return json(400, { error: "Send JSON." }); }

  if (data.company) return json(201, { ok: true });          // honeypot: bots fill hidden fields
  const email = String(data.email || "").trim().toLowerCase();
  if (email.length > 254 || !EMAIL.test(email)) return json(400, { error: "That email doesn't look right." });
  if (!env.WAITLIST) return json(500, { error: "Waitlist storage isn't set up yet." });

  const key = `email:${email}`;
  if (await env.WAITLIST.get(key)) return json(409, { ok: true, already: true });

  await env.WAITLIST.put(key, JSON.stringify({
    email,
    platform: String(data.platform || "windows").slice(0, 20),
    at: new Date().toISOString(),
    country: request.cf?.country || null,
  }));
  return json(201, { ok: true });
}
