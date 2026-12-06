/* Instagram stories with the site's map (David, 2026-12-06): the same outline, state lines and compass stars as the
   home page map, one star per university we've reached, sized by sign-ups. Drawn fresh from the live board every time
   a story is made, so new universities show up. window.storyMap(light, unis, land, edge, quote) -> Promise<[slide 1, slide 2]>.
   Slide 2 is the optional "Why I joined" page: the map blurred behind the person's reason (empty quote = our wording).
   unis: [{x, y, n}] in the map's 975x610 grid (board().unis); land/edge: index.html's MAP_LAND / MAP_EDGE paths. */
(function () {
  var W = 1080, H = 1920, HEAD = '"EB Garamond", Garamond, Georgia, serif', SANS = '"Nunito Sans", system-ui, -apple-system, sans-serif';
  function rng(seed) { return function () { seed |= 0; seed = seed + 0x6D2B79F5 | 0; var t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
  function sp(c, px) { try { c.letterSpacing = px + "px"; } catch (e) {} }
  function caps(c, t, y, col) { c.fillStyle = col; c.font = "700 26px " + SANS; sp(c, 5); c.textAlign = "center"; c.fillText(t, W / 2, y); sp(c, 0); c.textAlign = "left"; }
  var DUST = ["#FFE7B0", "#F3C979", "#D9A04A", "#FFF4DA", "#E8B25E"];
  function dust(c, r, n) { c.save(); c.globalCompositeOperation = "lighter";
    for (var i = 0; i < n; i++) { var x = r() * W, y = r() * H, z = Math.pow(r(), 3.2), s = (.5 + z * 3.2) * .5; c.globalAlpha = (.25 + r() * .75) * .25; c.fillStyle = DUST[(r() * DUST.length) | 0]; c.beginPath(); c.arc(x, y, s, 0, 6.283); c.fill(); }
    c.restore(); c.globalAlpha = 1; }
  function grain(c, a) { var g = c.getImageData(0, 0, W, H), d = g.data, r = rng(7); for (var i = 0; i < d.length; i += 4) { var n = (r() - .5) * a; d[i] += n; d[i + 1] += n; d[i + 2] += n; } c.putImageData(g, 0, 0); }
  /* "Students everywhere are adding their voice", upright, the last three words in the accent colour, one size for all lines */
  function head(c, ink, acc) {
    var L = [[["Students everywhere", ink]], [["are ", ink], ["adding", acc]], [["their voice.", acc]]], s = 124;
    function wid(l) { return l.reduce(function (t, g) { return t + c.measureText(g[0]).width; }, 0); }
    do { c.font = "700 " + s + "px " + HEAD; s -= 2; } while (Math.max.apply(null, L.map(wid)) > 880 && s > 70);
    var size = s + 2, y = 480;
    L.forEach(function (l) { var x = W / 2 - wid(l) / 2; l.forEach(function (g) { c.fillStyle = g[1]; c.fillText(g[0], x, y); x += c.measureText(g[0]).width; }); y += size * 1.02; });
  }
  var STAR = "M0 -30L3.81 -7.82L11.5 -11.5L7.82 -3.81L30 0L7.82 3.81L11.5 11.5L3.81 7.82L0 30L-3.81 7.82L-11.5 11.5L-7.82 3.81L-30 0L-7.82 -3.81L-11.5 -11.5L-3.81 -7.82Z",
    FACET = "M0 0L0 -30L3.81 -7.82ZM0 0L11.5 -11.5L7.82 -3.81ZM0 0L30 0L7.82 3.81ZM0 0L11.5 11.5L3.81 7.82ZM0 0L0 30L-3.81 7.82ZM0 0L-11.5 11.5L-7.82 3.81ZM0 0L-30 0L-7.82 -3.81ZM0 0L-11.5 -11.5L-3.81 -7.82Z",
    LIT = "M0 0L-3.81 -7.82L0 -30ZM0 0L3.81 -7.82L11.5 -11.5ZM0 0L7.82 -3.81L30 0ZM0 0L7.82 3.81L11.5 11.5ZM0 0L3.81 7.82L0 30ZM0 0L-3.81 7.82L-11.5 11.5ZM0 0L-7.82 3.81L-30 0ZM0 0L-7.82 -3.81L-11.5 -11.5Z";
  function map(c, top, light, unis, land, edge) {
    var sc = 1.08, ox = (W - 945 * sc) / 2 - 16 * sc, oy = top - 8 * sc, ink = light ? "23,21,18" : "236,234,224";
    c.save(); c.setTransform(sc, 0, 0, sc, ox, oy); c.lineJoin = "round";
    var L = new Path2D(land); c.fillStyle = "rgba(" + ink + (light ? ",.045)" : ",.05)"); c.fill(L); c.strokeStyle = "rgba(" + ink + (light ? ",.38)" : ",.24)"); c.lineWidth = 1.1 / sc; c.stroke(L);
    c.strokeStyle = "rgba(" + ink + (light ? ",.13)" : ",.09)"); c.stroke(new Path2D(edge));
    var list = (unis || []).filter(function (u) { return u.x != null && u.y != null && u.n > 0; }).sort(function (a, b) { return a.n - b.n; }),
      most = list.reduce(function (m, u) { return Math.max(m, u.n); }, 1), star = new Path2D(STAR), facet = new Path2D(FACET), lit = new Path2D(LIT);
    list.forEach(function (u) { var R = (5 + 17 * Math.sqrt(u.n / most)) * 1.5, k = R / 30; /* the home page's size rule */
      c.save(); c.translate(u.x, u.y); c.scale(k, k);
      var g = c.createLinearGradient(-30, -30, 30, 30); g.addColorStop(0, "#FFF8E1"); g.addColorStop(.25, "#F6D27A"); g.addColorStop(.5, "#DDA23F"); g.addColorStop(.78, "#A8681E"); g.addColorStop(1, "#5E3A0E");
      c.shadowColor = light ? "rgba(168,104,30,.35)" : "rgba(246,210,122,.5)"; c.shadowBlur = 2.4 * sc * 2; c.fillStyle = g; c.fill(star); c.shadowColor = "transparent";
      c.strokeStyle = "rgba(42,23,3,.55)"; c.lineWidth = .6 / k / sc * 2; c.stroke(star);
      c.globalAlpha = .5; c.fillStyle = "#3B2205"; c.fill(facet); c.globalAlpha = .22; c.fillStyle = "#FFF6DC"; c.fill(lit); c.globalAlpha = 1; c.restore(); });
    c.restore(); }
  function wrap(c, t, w) { var o = [], l = ""; t.split(" ").forEach(function (x) { var s = l ? l + " " + x : x; if (c.measureText(s).width > w && l) { o.push(l); l = x; } else l = s; }); if (l) o.push(l); return o; }
  /* slide 2: slide 1's map band blurred and washed, "Why I joined", their reason, one line on the letter; the bottom stays clear for a link sticker */
  function why(src, light, quote, o) { o = o || {};
    var X0 = 108, X1 = 972, cv = document.createElement("canvas"); cv.width = W; cv.height = H; var e = cv.getContext("2d"); e.textBaseline = "alphabetic";
    e.fillStyle = light ? "#F4EEE1" : "#0C0D12"; e.fillRect(0, 0, W, H);
    var sh = src.height || H, sw = src.width || W, y0 = o.y0 == null ? 800 / H * sh : o.y0 * sh, y1 = o.y1 == null ? 1480 / H * sh : o.y1 * sh;
    e.filter = "blur(" + (o.blur || 30) + "px)"; e.drawImage(src, 0, y0, sw, y1 - y0, -120, -120, W + 240, H + 240); e.filter = "none";
    e.fillStyle = light ? "rgba(248,243,233,.6)" : "rgba(8,10,20,.55)"; e.fillRect(0, 0, W, H);
    var acc = o.acc || (light ? "#24345A" : "#E2B565"), ink = light ? "#1E1A16" : "#F4EEDF";
    e.fillStyle = acc; e.font = "700 30px " + SANS; sp(e, 5); e.fillText("WHY I JOINED", X0, 300); sp(e, 0);
    e.font = "700 220px " + HEAD; e.fillText("\u201c", X0 - 14, 520);
    var text = quote || window.STORY_QUOTE || "", s = 86, L; do { e.font = "500 " + s + "px " + HEAD; L = wrap(e, text, X1 - X0); if (L.length * s * 1.2 <= 640) break; s -= 2; } while (s > 50);
    e.fillStyle = ink; var y = 560; L.forEach(function (l) { e.fillText(l, X0, y); y += Math.round(s * 1.2); });
    e.fillStyle = acc; e.fillRect(X0, y + 30, 120, 6);
    e.fillStyle = ink; e.globalAlpha = .85; e.font = "500 44px " + SANS; var yy = y + 120;
    wrap(e, "Our Futures First is a student-led open letter calling for an international agreement on a safe pace for AI development.", X1 - X0).forEach(function (l) { e.fillText(l, X0, yy); yy += 64; }); e.globalAlpha = 1;
    return cv; }
  function blob(cv) { return new Promise(function (done) { cv.toBlob(done, "image/png"); }); }
  /* the same slide 2 for the one-slide stories (hourglass, ribbons): their background picture blurred behind the reason */
  window.storyWhy = function (file, quote) {
    var fonts = document.fonts ? Promise.all(['500 86px "EB Garamond"', '700 220px "EB Garamond"', '500 44px "Nunito Sans"', '700 30px "Nunito Sans"'].map(function (f) { return document.fonts.load(f); })).catch(function () {}) : Promise.resolve();
    var pic = new Promise(function (ok) { var i = new Image(); i.onload = function () { ok(i); }; i.onerror = function () { ok(null); }; i.src = file; });
    return Promise.all([fonts, pic]).then(function (g) { var im = g[1] || document.createElement("canvas"); return blob(why(im, false, quote, { y0: 0, y1: 1, blur: 16, acc: "#D3993C" })); });
  };
  window.storyMap = function (light, unis, land, edge, quote) {
    var fonts = document.fonts ? Promise.all(['700 124px "EB Garamond"', '500 56px "Nunito Sans"', '700 26px "Nunito Sans"'].map(function (f) { return document.fonts.load(f); }).concat([document.fonts.load('500 86px "EB Garamond"'), document.fonts.load('500 44px "Nunito Sans"')])).catch(function () {}) : Promise.resolve();
    return fonts.then(function () {
      var cv = document.createElement("canvas"); cv.width = W; cv.height = H; var c = cv.getContext("2d"); c.textBaseline = "alphabetic";
      if (light) { var p = c.createLinearGradient(0, 0, 0, H); p.addColorStop(0, "#F7F2E7"); p.addColorStop(1, "#F1E9DA"); c.fillStyle = p; c.fillRect(0, 0, W, H); grain(c, 9); }
      else { var g = c.createLinearGradient(0, 0, 0, H); g.addColorStop(0, "#0B0D13"); g.addColorStop(.6, "#0E0E12"); g.addColorStop(1, "#16110D"); c.fillStyle = g; c.fillRect(0, 0, W, H);
        var h = c.createRadialGradient(W / 2, 1400, 0, W / 2, 1400, 900); h.addColorStop(0, "rgba(201,120,52,.22)"); h.addColorStop(1, "rgba(201,120,52,0)"); c.fillStyle = h; c.fillRect(0, 0, W, H); dust(c, rng(23), 500); }
      caps(c, "OUR FUTURES FIRST", 300, light ? "#5F5A51" : "rgba(242,236,223,.7)");
      head(c, light ? "#171512" : "#F2ECDF", light ? "#24345A" : "#D9A04A");
      map(c, 810, light, unis, land, edge);
      c.fillStyle = light ? "#2B2823" : "#F2ECDF"; c.font = "500 56px " + SANS; c.textAlign = "center"; c.fillText("One letter for a safe pace for AI.", W / 2, 1530); c.textAlign = "left";
      caps(c, "ADD YOUR NAME · OURFUTURESFIRST.ORG", 1600, light ? "#3E3A33" : "rgba(242,236,223,.8)");
      return Promise.all([blob(cv), blob(why(cv, light, quote))]);
    });
  };
})();
