/* Two jobs, on every request:

   1. Only the site's own files are served. Everything else in the repository (shared-context.md, CLAUDE.md,
      supabase/, discord/, tools/, ...) answers 404, gated or not. A new file the pages use must be added to SITE.

   2. Testing gate: until launch, the whole site asks for one shared password.
      Set GATED to false to make the site public. Do not delete this file: that would also serve the repository.

   The password itself is not in this repository. PASS is the SHA-256 of the password,
   and KEY is the SHA-256 of the cookie a visitor gets after typing it, where that cookie is
   SHA-256("cookie:" + password). Neither can be turned back into the password or the cookie. */
const PASS = "3de13649d544fb267b75c1369f0b6a7fc0336c35f1c985831ca35612b6c0c80e";
const KEY = "7b988bbe7094e0c8be30d232db0a3008780bf1a0f0ad3f6214289bfd28c1c26e";
const COOKIE = "off_gate";
const DAYS = 30;
const GATED = false;

// The paths the site serves. "/admin" and "/index" are how Cloudflare Pages names the .html pages.
const SITE = new Set(["/", "/index", "/index.html", "/admin", "/admin.html", "/config.js", "/og.png", "/robots.txt", "/sitemap.xml"]);
const siteFile = (path) => SITE.has(path) || /^\/assets\/[A-Za-z0-9_.\/-]+$/.test(path);

// Shown without the password, so a link sent in a message (iMessage, WhatsApp, Slack, Discord) still gets its
// picture and title. Keep these in step with the <meta> tags at the top of index.html.
const OPEN = new Set(["/robots.txt", "/sitemap.xml", "/og.png", "/assets/star.svg", "/assets/favicon.svg"]);
const PREVIEW = `<meta property="og:type" content="website">
<meta property="og:site_name" content="Our Futures First">
<meta property="og:title" content="Students at 130+ universities are calling for AI that puts our futures first. Add your name.">
<meta property="og:description" content="Students nationwide are signing a statement for safer AI.">
<meta property="og:image" content="https://ourfuturesfirst.org/og.png?v=10">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="A map of the United States with a gold star on each university, beside the words: Sign the student statement on AI.">
<meta property="og:url" content="https://ourfuturesfirst.org/">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="Students at 130+ universities are calling for AI that puts our futures first. Add your name.">
<meta name="twitter:description" content="Students nationwide are signing a statement for safer AI.">
<meta name="twitter:image" content="https://ourfuturesfirst.org/og.png?v=10">
<link rel="icon" type="image/svg+xml" href="/assets/favicon.svg?v=gold">`;

function notFound() {
  return new Response("Not found", {
    status: 404,
    headers: { "Content-Type": "text/plain; charset=utf-8", "X-Robots-Tag": "noindex" },
  });
}

async function sha(text) {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function cookieOf(request) {
  const m = (request.headers.get("Cookie") || "").match(new RegExp("(?:^|;\\s*)" + COOKIE + "=([0-9a-f]{64})"));
  return m ? m[1] : "";
}

function page(wrong) {
  const html = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex"><title>Our Futures First</title>
${PREVIEW}
<link href="https://fonts.googleapis.com/css2?family=EB+Garamond:wght@500&family=Nunito+Sans:wght@400;600&display=swap" rel="stylesheet">
<style>
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#0C0C0E;color:#ECEAE0;font-family:"Nunito Sans",system-ui,sans-serif;-webkit-font-smoothing:antialiased}
main{width:min(360px,100% - 32px)}
.eye{font-size:12px;font-weight:600;letter-spacing:.12em;text-transform:uppercase;color:#C8463F}
h1{font-family:"EB Garamond",Georgia,serif;font-weight:500;font-size:30px;line-height:1.15;margin:10px 0 8px}
p{margin:0 0 20px;color:rgba(236,234,224,.62);line-height:1.5}
input{box-sizing:border-box;width:100%;padding:12px 14px;border-radius:6px;border:1px solid rgba(236,234,224,.16);background:#151517;color:inherit;font:inherit;font-size:16px}
input:focus{outline:0;border-color:#A22C29}
button{margin-top:12px;width:100%;padding:12px;border:0;border-radius:6px;background:#A22C29;color:#ECEAE0;font:inherit;font-weight:600;letter-spacing:.08em;text-transform:uppercase;font-size:13px;cursor:pointer}
.err{color:#E0645C;font-size:14px;margin:10px 0 0}
</style></head><body><main>
<div class="eye">Our Futures First</div>
<h1>This site is being tested</h1>
<p>Enter the password you were given.</p>
<form method="post"><input type="password" name="password" autocomplete="current-password" autofocus aria-label="Password">
<button type="submit">Enter</button>${wrong ? '<p class="err">That password is not right.</p>' : ""}</form>
</main></body></html>`;
  return new Response(html, {
    status: 200, // 200, not 401: link previews are skipped for error pages
    headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store", "X-Robots-Tag": "noindex" },
  });
}

// Roughly where a visitor is, as Cloudflare works it out from their IP address: country, state, city and a point
// rounded to one decimal place (about 10 km). The page passes it on with its visit (log_visit), for the admin map.
function geo(request) {
  const cf = request.cf || {};
  const round = (x) => (x == null || x === "" || isNaN(+x) ? null : Math.round(+x * 10) / 10);
  return new Response(JSON.stringify({
    country: cf.country || "", region: cf.region || "", city: cf.city || "", lat: round(cf.latitude), lon: round(cf.longitude),
  }), { headers: { "Content-Type": "application/json", "Cache-Control": "no-store", "X-Robots-Tag": "noindex" } });
}

// The link preview title ("Students at 130+ universities ...") follows the site's own university count, rounded
// down to the ten below ("143" -> "140+"). The count is board().unis, the "U.S. universities" number on the page,
// asked of Supabase at most once every 10 minutes per Cloudflare location. If that fails or is slow, the page keeps
// the number written in index.html. The picture follows it too: og:image points at assets/og/<N>.png, one picture
// per ten (made by tools/og-card/build.cjs, 140 to 300 now; above the last one the last one is used). After
// making the pictures again (a fresher map), bump OG_V so apps fetch them anew.
const SB_URL = "https://pexnchjiphwyftvhykih.supabase.co";
const SB_KEY = "sb_publishable_i-3pCBiKdA94E52wiPQ9iA_WxLqp6y1"; // publishable, the same key config.js ships
const COUNT_KEY = "https://ourfuturesfirst.org/__uni-count";
const COUNT_TTL = 600;
const HOME = new Set(["/", "/index", "/index.html"]);
const OG_MIN = 140, OG_MAX = 300, OG_V = "1";

async function uniCount(ctx) {
  const cache = caches.default;
  try {
    const hit = await cache.match(COUNT_KEY);
    if (hit) return +(await hit.text()) || 0;
  } catch (e) {}
  try {
    const r = await fetch(SB_URL + "/rest/v1/rpc/board", {
      method: "POST",
      headers: { apikey: SB_KEY, "Content-Type": "application/json" },
      body: "{}",
      signal: AbortSignal.timeout(2000),
    });
    if (!r.ok) return 0;
    const n = ((await r.json()).unis || []).length;
    if (n > 0) ctx.waitUntil(cache.put(COUNT_KEY, new Response(String(n), { headers: { "Cache-Control": "max-age=" + COUNT_TTL } })));
    return n;
  } catch (e) {
    return 0;
  }
}

const roundDown = (n) => (n >= 20 ? Math.floor(n / 10) * 10 : n);

async function withCount(ctx, res) {
  if (!(res.headers.get("Content-Type") || "").includes("text/html")) return res;
  const n = await uniCount(ctx);
  if (n < 10) return res;
  const fix = { element(el) { const c = el.getAttribute("content"); if (c) el.setAttribute("content", c.replace(/\b\d+\+ universities/, roundDown(n) + "+ universities")); } };
  const r = new HTMLRewriter().on('meta[property="og:title"]', fix).on('meta[name="twitter:title"]', fix);
  if (n < OG_MIN) return r.transform(res);
  const pic = { element(el) { el.setAttribute("content", `https://ourfuturesfirst.org/assets/og/${Math.min(roundDown(n), OG_MAX)}.png?v=${OG_V}`); } };
  return r.on('meta[property="og:image"]', pic).on('meta[name="twitter:image"]', pic).transform(res);
}

export async function onRequest(ctx) {
  const { request } = ctx;
  if (new URL(request.url).pathname === "/geo") return geo(request);
  if (!siteFile(new URL(request.url).pathname)) return notFound();
  if (!GATED && request.method === "GET" && HOME.has(new URL(request.url).pathname)) return withCount(ctx, await ctx.next());
  if (!GATED || OPEN.has(new URL(request.url).pathname)) return ctx.next();
  const c = cookieOf(request);
  if (c && (await sha(c)) === KEY) return ctx.next();

  if (request.method === "POST") {
    let pw = "";
    try { pw = String((await request.formData()).get("password") || ""); } catch (e) {}
    if (pw && (await sha(pw)) === PASS) {
      const value = await sha("cookie:" + pw);
      // back to the same address, query string included, so email links still work after the password
      return new Response(null, {
        status: 303,
        headers: {
          Location: new URL(request.url).pathname + new URL(request.url).search,
          "Set-Cookie": `${COOKIE}=${value}; Path=/; Max-Age=${DAYS * 86400}; HttpOnly; Secure; SameSite=Lax`,
          "Cache-Control": "no-store",
        },
      });
    }
    return page(true);
  }
  return page(false);
}
