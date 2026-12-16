/* Makes the link preview pictures, one per university count: assets/og/140.png, 150.png, ... (1200x630).
   functions/_middleware.js serves the one for the live count at /og.png?u=140 (see shared-context.md, 2026-12-16).

   The picture is the 12-11 design (David): "OUR FUTURES FIRST", "Sign the student / statement on AI.", Sign now,
   the starred map on the right, and a strip of names ending "and N+ more universities" along the bottom.
   For the file 140.png the strip says "and 130+ more" (140 to 149 universities, minus the 7 named, is 133 or more).

   Run:  npm i @fontsource/source-serif-4@5 @fontsource/public-sans@5   (in this folder or any parent)
         node tools/og-card/build.cjs unis.json 140 400
   unis.json is board()->'unis' from the live database: [{"n":260,"x":884,"y":198,...}, ...] (SQL:
   select board()->'unis'). The map, land outline and star shape are read from index.html, so they match the site.
   Needs Playwright (require('playwright')). */
const fs = require("fs"), path = require("path");
const { chromium } = require("playwright");
const root = path.resolve(__dirname, "../..");
const [unisFile, lo = "140", hi = "400"] = process.argv.slice(2);
const unis = JSON.parse(fs.readFileSync(unisFile, "utf8")).filter((u) => u.x != null);
const page = fs.readFileSync(path.join(root, "index.html"), "utf8");
const grab = (re) => { const m = page.match(re); if (!m) throw new Error("not found in index.html: " + re); return m[1]; };
const LAND = grab(/MAP_LAND="([^"]+)"/), EDGE = grab(/MAP_EDGE="([^"]+)"/);
const STAR = grab(/p\.setAttribute\("d",\(true\)\?"([^"]+)"/);
const font = (pkg, file) => "file://" + require.resolve(`@fontsource/${pkg}/files/${file}`, { paths: [process.cwd(), __dirname] });

/* the stars as the page draws them: biggest first, radius 5 + 17*sqrt(n/top), the star 1.5x that, 1.3x on the card */
const top = Math.max(...unis.map((u) => u.n));
const stars = unis.map((u) => { const R = (5 + 17 * Math.sqrt(u.n / top)) * 1.5;
  return `<g transform="translate(${u.x} ${u.y}) scale(${(R / 30).toFixed(3)})"><g class="mk"><path class="area" d="${STAR}"/></g></g>`; }).join("");

function html(n) {
  const sep = '<span style="color:#C68A26"> · </span>';
  const names = ["MIT", "Yale", "Purdue", "Harvard", "Georgia Tech", "Penn", "UC San Diego"].join(sep) + sep + `<i>and ${n - 10}+ more universities</i>`;
  return `<!doctype html><html><head><meta charset="utf-8"><style>
@font-face{font-family:SS;font-weight:400;src:url(${font("source-serif-4", "source-serif-4-latin-400-normal.woff2")}) format("woff2")}
@font-face{font-family:SS;font-weight:400;font-style:italic;src:url(${font("source-serif-4", "source-serif-4-latin-400-italic.woff2")}) format("woff2")}
@font-face{font-family:PS;font-weight:600;src:url(${font("public-sans", "public-sans-latin-600-normal.woff2")}) format("woff2")}
html,body{margin:0} body{width:1200px;height:630px;position:relative;overflow:hidden;font-family:SS,Georgia,serif;background:#F6F1E7;color:#141416}
.usmap{position:absolute;overflow:visible}
.land{fill:#ECE7DC;stroke:rgba(20,20,22,.24);stroke-width:1;stroke-linejoin:round;vector-effect:non-scaling-stroke} .edge{fill:none;stroke:rgba(20,20,22,.09);stroke-width:1;vector-effect:non-scaling-stroke}
.area{fill:#C68A26} .mk{transform:scale(1.3);transform-box:fill-box;transform-origin:center}
.k{font-family:PS,Helvetica,sans-serif;font-weight:600;letter-spacing:.2em;text-transform:uppercase;font-size:30px;color:#C68A26}
.btn{display:inline-block;font-family:PS,Helvetica,sans-serif;font-weight:600;letter-spacing:.16em;text-transform:uppercase;font-size:24px;background:#4A72C8;color:#fff;padding:20px 38px;border-radius:5px}
h1{font-weight:400;margin:0;letter-spacing:-.01em} .abs{position:absolute}
</style></head><body>
<div class="abs" style="left:64px;top:106px;width:500px"><div class="k">Our Futures First</div><h1 style="font-size:62px;line-height:1.08;margin-top:26px;white-space:nowrap">Sign the student<br>statement on AI.</h1><div class="btn" style="margin-top:36px">Sign now</div></div>
<svg class="usmap" style="left:580px;top:60px;width:600px;height:383px" viewBox="16 8 945 604"><g><path class="land" d="${LAND}"/><path class="edge" d="${EDGE}"/></g><g>${stars}</g></svg>
<div class="abs" style="left:0;right:0;bottom:0;height:84px;border-top:2px solid #C68A26;background:#EFE7D6;font-size:26px;line-height:84px;text-align:center;white-space:nowrap;color:rgba(20,20,22,.78)">${names}</div>
</body></html>`;
}

(async () => {
  const out = path.join(root, "assets/og");
  fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1 });
  for (let n = +lo; n <= +hi; n += 10) {
    const f = path.join(out, `_card.html`);
    fs.writeFileSync(f, html(n));
    await p.goto("file://" + f);
    await p.evaluate(() => document.fonts.ready);
    await p.screenshot({ path: path.join(out, `${n}.png`) });
    console.log(n);
  }
  fs.unlinkSync(path.join(out, "_card.html"));
  await b.close();
})();
