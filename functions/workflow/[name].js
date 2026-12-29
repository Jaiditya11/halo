// /workflow/<name> is website/workflow/<name>.html. This only tidies addresses: any capitals or a
// trailing slash go to the plain link, and unknown names go to the list on the home page.
export async function onRequestGet({ request, params, env }) {
  const url = new URL(request.url);
  const name = params.name.toLowerCase();
  if (/^[a-z0-9-]+$/.test(name)) {
    const path = `/workflow/${name}`;
    const page = await env.ASSETS.fetch(new URL(path, url));
    // A missing file comes back as the home page or a 404, so look for the page's own address.
    if (page.ok && (await page.clone().text()).includes(`rel="canonical" href="https://ask-halo.com${path}"`)) {
      return url.pathname === path ? page : Response.redirect(`${url.origin}${path}${url.search}`, 301);
    }
  }
  return Response.redirect(`${url.origin}/#workflows`, 302);
}
