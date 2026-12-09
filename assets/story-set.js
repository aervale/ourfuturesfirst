/* The Instagram stories the site offers (April, 2026-12-06): five two-slide stories chosen from David's previews
   (tools/story-stardust.html, tools/story-gen.html): Map (light), Map (dark), Dawn dust, Night quad, Misty quad.
   Eclipse, Campuses and a dark Dawn dust are drawn here too, by id, for tools/stories.html only.
   Slide 1 is the story; slide 2 is "Why I joined" with the signer's own words beside an accent bar (the box in the
   story window, kept in the browser as off_story_quote; our wording when empty). Loaded after assets/story.js, whose
   three older stories stay reachable as storyImageOld / storySlidesOld (previews only).
     storySlides(quote, base, k, board) resolves to [slide 1, slide 2] as JPEG Blobs. k is a number (the place in
       STORY_BACKGROUNDS) or an id ("eclipse", "campuses", "dawn-dust-dark" are not offered on the site).
       board is { unis: [{x, y, n}], land, edge } for the map (the site's live board and its map outline).
     storyImage(n, k, base, opt) resolves to slide 1 only.
   The small labels "OUR FUTURES FIRST" and "WHY I JOINED" are one gold everywhere: STORY_LABEL.dark on dark slides,
   STORY_LABEL.light (the same gold, deeper so it reads on cream) on light ones.
   Browsers keep this file for 4 hours: after changing it, bump ?v= on its <script> tag in index.html. */
(function () {
  var W = 1080, H = 1920, X0 = 108, X1 = 972,
      HEAD = '"EB Garamond", Garamond, Georgia, serif', SANS = '"Nunito Sans", system-ui, -apple-system, sans-serif',
      PRATA = '"Prata", Georgia, serif', CREAM = "#F5F0E4", INK = "#171512", MUTE = "#5F5A51", RUST = "#C2552F", LIGHT = "#F2ECDF",
      LABEL = "#D3993C", LABEL_LIGHT = "#A8731C";
  window.STORY_LABEL = { dark: LABEL, light: LABEL_LIGHT };
  var QUOTE = window.STORY_QUOTE = window.STORY_QUOTE || "I joined because I believe students deserve a say in the future. If you’re concerned too, read the letter and add your name!";
  window.STORY_QUOTE_MAX = window.STORY_QUOTE_MAX || 240;
  var WHAT = "Our Futures First is a student-led open letter calling for a safe pace for AI development.";

  var SET = [
    { id: "map-light", name: "Map, light", color: "#F5F0E4", slides: 2, alt: "Students everywhere are adding their voice. One letter for a safe pace for AI." },
    { id: "map-dark", name: "Map, dark", color: "#0D0E12", slides: 2, alt: "Students everywhere are adding their voice. One letter for a safe pace for AI." },
    { id: "dawn-dust", name: "Dawn dust", file: "story-bg-dawn-1.jpg", slides: 2, alt: "We deserve a say in our future. AI companies are racing to build superintelligence and gambling with our lives." },
    { id: "night-quad", name: "Night quad", file: "story-night-7.jpg", slides: 2, alt: "Our Futures First. AI companies are racing to build superintelligence. As the generation that will live with the consequences the longest, we call for our government to put our futures first." },
    { id: "misty-quad", name: "Misty quad", file: "story-night-9.jpg", slides: 2, alt: "Our Futures First. AI companies are racing to build superintelligence. As the generation that will live with the consequences the longest, we call for our government to put our futures first." },
    /* April, 2026-12-09: three more on painted backgrounds */
    { id: "teal-dust", name: "Teal dust", file: "story-bg-teal.jpg", slides: 2, alt: "We deserve a say in our futures. AI companies are racing to build superintelligence and gambling with our lives." },
    { id: "campus-star", name: "Campus star", file: "story-campus-star.jpg", slides: 2, alt: "Our Futures First. We call for our government to put our futures first." },
    { id: "map-blue", name: "Map, blue", file: "story-map-blue.jpg", slides: 2, alt: "Students everywhere are adding their voice. A star for every university that has signed." }
  ];

  /* slide 1's title and subtitle (David, 2026-12-06: people can rewrite both; these are what the boxes start with).
     A line break in a title is where the design breaks it; the signer's own text wraps and shrinks to fit. */
  var TEXT = {
    "map-light": { title: "Students everywhere\nare adding\ntheir voice.", sub: "One letter for a safe pace for AI." },
    "map-dark": { title: "Students everywhere\nare adding\ntheir voice.", sub: "One letter for a safe pace for AI." },
    "dawn-dust": { title: "We deserve\na say in\nour future.", sub: "AI companies are racing to build superintelligence and gambling with our lives." },
    "dawn-dust-dark": { title: "We deserve\na say in\nour future.", sub: "AI companies are racing to build superintelligence and gambling with our lives." },
    "night-quad": { title: "Our Futures\nFirst", sub: "AI companies are racing to build superintelligence. As the generation that will live with the consequences the longest, we call for our government to put our futures first." },
    "misty-quad": { title: "Our Futures\nFirst", sub: "AI companies are racing to build superintelligence. As the generation that will live with the consequences the longest, we call for our government to put our futures first." },
    "teal-dust": { title: "We deserve a say\nin our futures.", sub: "AI companies are racing to build superintelligence and gambling with our lives. As the generation that will live with the consequences the longest, we call for our government to put our futures first." },
    "campus-star": { title: "Our Futures\nFirst", sub: "We call for our government to\u00a0put\u00a0our\u00a0futures\u00a0first." },
    "map-blue": { title: "Students everywhere\nare adding their voice.", sub: "One letter for a safe pace for AI." },
    "campuses": { title: "Students across\nthe country\nwant a say.", sub: "One open letter for a safe pace on AI." }
  };
  /* 200, not 140 (April, 2026-12-07): the quads' own sentence is 172 characters and was being cut mid-word at 140 */
  window.STORY_TITLE_MAX = 80; window.STORY_SUB_MAX = 200;
  function idOf(k) { return typeof k === "string" ? k : SET[(((k || 0) % SET.length) + SET.length) % SET.length].id; }
  /* the boxes' starting text for story k, as one line each (the design's line breaks become spaces) */
  window.storyText = function (k) { var t = TEXT[idOf(k)] || TEXT["map-light"]; return { title: t.title.replace(/\n/g, " "), sub: t.sub.replace(/\u00a0/g, " ") }; };
  function textFor(id, given) { var t = TEXT[id] || TEXT["map-light"], g = given || {}, d = window.storyText(id);
    function clean(v, max) { return String(v == null ? "" : v).replace(/\s+/g, " ").trim().slice(0, max); }
    var title = clean(g.title, window.STORY_TITLE_MAX), sub = clean(g.sub, window.STORY_SUB_MAX);
    return { title: !title || title === d.title ? t.title : title, sub: !sub || sub === d.sub ? t.sub : sub }; }

  /* ---- small helpers (as in David's preview pages) ---- */
  function rng(seed) { return function () { seed |= 0; seed = seed + 0x6D2B79F5 | 0; var t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
  function gauss(r) { return (r() + r() + r() + r() - 2) / 2; }
  function picture(src) { return new Promise(function (ok) { var i = new Image(); i.onload = function () { ok(i); }; i.onerror = function () { ok(null); }; i.src = src; }); }
  function wrap(c, t, w) { var o = [], l = ""; t.split(" ").forEach(function (x) { var s = l ? l + " " + x : x; if (c.measureText(s).width > w && l) { o.push(l); l = x; } else l = s; }); if (l) o.push(l); return o; }
  function sp(c, px) { try { c.letterSpacing = px + "px"; } catch (e) {} }
  function lines(c, L, x, y, lh) { L.forEach(function (l) { c.fillText(l, x, y); y += lh; }); return y; }
  function centre(c, L, y, lh) { c.textAlign = "center"; L.forEach(function (l) { c.fillText(l, W / 2, y); y += lh; }); c.textAlign = "left"; return y; }
  function caps(c, t, x, y, col, size, align) { c.fillStyle = col; c.font = "700 " + (size || 26) + "px " + SANS; sp(c, 5); c.textAlign = align || "left"; c.fillText(t, x, y); sp(c, 0); c.textAlign = "left"; }
  /* a title: kept to its own line breaks, each part wrapped, shrunk from big until every line fits w and the block fits maxH */
  function head(c, t, font, w, maxH, lh, big, small) { var s = big, L;
    do { c.font = font.replace("#", s); L = []; t.split("\n").forEach(function (part) { L = L.concat(wrap(c, part, w)); });
      if (L.length * s * lh <= maxH && L.every(function (l) { return c.measureText(l).width <= w; })) break; s -= 2; } while (s > small);
    return { s: s, lines: L }; }
  function fit(c, t, font, w, maxH, lh, big, small) { var s = big, L; do { c.font = font.replace("#", s); L = wrap(c, t, w); if (L.length * s * lh <= maxH && L.every(function (l) { return c.measureText(l).width <= w; })) break; s -= 2; } while (s > small); return { s: s, lines: L }; }
  function canvas(fill, img) { var cv = document.createElement("canvas"); cv.width = W; cv.height = H; var c = cv.getContext("2d"); if (fill) { c.fillStyle = fill; c.fillRect(0, 0, W, H); } if (img) c.drawImage(img, 0, 0, W, H); c.textBaseline = "alphabetic"; return [cv, c]; }
  function grain(c, a) { var g = c.getImageData(0, 0, W, H), d = g.data, r = rng(7); for (var i = 0; i < d.length; i += 4) { var n = (r() - .5) * a; d[i] += n; d[i + 1] += n; d[i + 2] += n; } c.putImageData(g, 0, 0); }
  /* one grain of dust: most tiny and faint, a few larger with a soft glow; drawn additively */
  var DUST = ["#FFE7B0", "#F3C979", "#D9A04A", "#FFF4DA", "#E8B25E"];
  function grainOf(c, r, x, y, scale, alpha) { var z = Math.pow(r(), 3.2), s = (.5 + z * 3.2) * (scale || 1), a = (.25 + r() * .75) * (alpha == null ? 1 : alpha);
    c.globalAlpha = a; c.fillStyle = DUST[(r() * DUST.length) | 0];
    if (s > 2.2) { var g = c.createRadialGradient(x, y, 0, x, y, s * 4); g.addColorStop(0, "rgba(255,226,160,.55)"); g.addColorStop(1, "rgba(255,226,160,0)"); c.fillStyle = g; c.fillRect(x - s * 4, y - s * 4, s * 8, s * 8); c.fillStyle = "#FFF1CF"; }
    c.beginPath(); c.arc(x, y, s, 0, 6.283); c.fill(); }
  function begin(c) { c.save(); c.globalCompositeOperation = "lighter"; }
  function end(c) { c.restore(); c.globalAlpha = 1; }
  function field(c, r, n, x0, y0, x1, y1, scale, alpha) { begin(c); for (var i = 0; i < n; i++) grainOf(c, r, x0 + r() * (x1 - x0), y0 + r() * (y1 - y0), scale, alpha); end(c); }
  /* "NEXT" and an arrow at the right of every first slide */
  function nextTag(c, col, y) { y = y || 1592; c.save(); c.shadowBlur = 0; c.shadowColor = "transparent"; c.globalAlpha = 1; c.fillStyle = col; c.font = "600 28px " + SANS; sp(c, 4); c.textAlign = "right"; c.fillText("NEXT", X1 - 64, y); sp(c, 0);
    c.strokeStyle = col; c.lineWidth = 3.5; c.lineCap = "round"; c.lineJoin = "round"; c.beginPath(); c.moveTo(X1 - 30, y - 10); c.lineTo(X1, y - 10); c.moveTo(X1 - 11, y - 21); c.lineTo(X1, y - 10); c.lineTo(X1 - 11, y + 1); c.stroke(); c.restore(); }
  /* slide 1 out of focus under a veil: the ground for slide 2 of the one-picture stories */
  function blurred(src, light) { var B = canvas(light ? "#F5F0E4" : "#0A0B10"), e = B[1]; e.filter = "blur(46px)"; e.drawImage(src, -120, -120, W + 240, H + 240); e.filter = "none";
    e.fillStyle = light ? "rgba(248,243,233,.6)" : "rgba(8,10,20,.55)"; e.fillRect(0, 0, W, H); return B; }
  /* slide 2's words: the label, the signer's reason beside an accent bar, then what the letter is. The bottom stays clear for Instagram's link sticker. */
  function why(e, quote, o) {
    caps(e, "WHY I JOINED", X0, 300, o.label, 30);
    var f = fit(e, quote, "500 #px " + HEAD, X1 - X0 - 44, 700, 1.2, 86, 44), lh = Math.round(f.s * 1.2); e.fillStyle = o.ink;
    var y = lines(e, f.lines, X0 + 44, 470, lh);
    e.fillStyle = o.bar; e.fillRect(X0, 470 - f.s * .82, 9, (f.lines.length - 1) * lh + f.s * 1.08);
    e.fillStyle = o.ink; e.globalAlpha = .85; e.font = "500 44px " + SANS; lines(e, wrap(e, WHAT, X1 - X0), X0, y + 70, 64); e.globalAlpha = 1;
  }

  /* ---- Dawn dust: cream paper over a watercolour dawn, gold dust rising from it. dark: the same at night. ---- */
  function dawnDust(quote, base, dark, T) {
    return Promise.all([picture(base + "story-bg-dawn-1.jpg"), picture(base + "story-bg-dawn-2.jpg")]).then(function (b) {
      var ink = dark ? LIGHT : INK, soft = dark ? "rgba(242,236,223,.9)" : "#26231F", mute = dark ? "rgba(242,236,223,.62)" : MUTE,
          label = dark ? LABEL : LABEL_LIGHT, bar = dark ? LABEL : RUST, rule = dark ? "rgba(242,236,223,.2)" : "rgba(23,21,18,.16)";
      function ground(img, seed, n, reach) {
        var A = canvas(dark ? "#0D0E12" : CREAM), c = A[1], r = rng(seed), i, x, y;
        if (img && !dark) c.drawImage(img, 0, 0, W, H);
        if (img && dark) { /* the dawn kept low on the horizon: the picture dimmed, and night laid over its upper part */
          c.filter = "brightness(.62) saturate(1.25)"; c.drawImage(img, 0, 0, W, H); c.filter = "none";
          var g = c.createLinearGradient(0, 0, 0, H); g.addColorStop(0, "rgba(11,12,17,1)"); g.addColorStop(.52, "rgba(11,12,17,.97)"); g.addColorStop(.74, "rgba(13,13,17,.62)"); g.addColorStop(1, "rgba(16,12,10,.3)"); c.fillStyle = g; c.fillRect(0, 0, W, H);
          field(c, r, 420, 0, 0, W, 1100, .5, .28); }
        begin(c); for (i = 0; i < n; i++) { x = r() * W; y = H - Math.pow(r(), 2.2) * reach; grainOf(c, r, x, y, dark ? .8 : .7, dark ? .95 : .8); } end(c);
        if (!dark) { c.save(); c.globalCompositeOperation = "multiply"; for (i = 0; i < 900; i++) { x = r() * W; y = 1350 - Math.pow(r(), 2.5) * 260; c.globalAlpha = .15 + r() * .3; c.fillStyle = "#C98A3A"; c.beginPath(); c.arc(x, y, .5 + Math.pow(r(), 4) * 1.6, 0, 6.283); c.fill(); } c.restore(); c.globalAlpha = 1; }
        return A;
      }
      function header(c, num) { caps(c, "OUR FUTURES FIRST", X0, 300, label); caps(c, "0" + num + " / 02", X1 + 5, 300, mute, 26, "right"); c.fillStyle = rule; c.fillRect(X0, 327, X1 - X0, 2); }
      var A = ground(b[0], 53, dark ? 6500 : 5000, dark ? 660 : 760), c = A[1]; header(c, 1);
      var hd = head(c, T.title, "700 #px " + HEAD, X1 - X0 + 12, 3 * 164 * .9, .89, 164, 80), hl = Math.round(hd.s * .89);
      c.fillStyle = ink; var last = lines(c, hd.lines, X0 - 6, 560, hl) - hl;
      c.fillStyle = bar; c.fillRect(X0, last + 60, 110, 10); c.fillStyle = ink;
      var sb = fit(c, T.sub, "500 #px " + SANS, X1 - X0, 1480 - (last + 188) + 56, 1.46, 56, 36); lines(c, sb.lines, X0, last + 188, Math.round(sb.s * 1.46));
      nextTag(c, dark ? LIGHT : "#3E3A33");
      var B = ground(b[1], 54, dark ? 5000 : 3500, dark ? 620 : 520), d = B[1]; header(d, 2);
      d.fillStyle = ink; d.font = "700 56px " + SANS; d.fillText("Our Futures First", X0, 480); var w0 = d.measureText("Our Futures First ").width; d.font = "500 56px " + SANS;
      var L = wrap(d, "is a student-led open letter calling for a safe pace for AI development.", X1 - X0 - w0); d.fillText(L[0], X0 + w0, 480);
      var y = lines(d, wrap(d, L.slice(1).join(" "), X1 - X0), X0, 562, 82);
      var f = fit(d, quote, "500 #px " + SANS, X1 - X0 - 40, 1360 - y - 80, 1.45, 60, 34); d.fillStyle = soft; var top = y + 80 + f.s, lh = Math.round(f.s * 1.45);
      lines(d, f.lines, X0 + 40, top, lh); d.fillStyle = bar; d.fillRect(X0, top - f.s * .9, 8, (f.lines.length - 1) * lh + f.s * 1.2);
      return [A[0], B[0]];
    });
  }

  /* ---- a night picture with the words in its quiet upper half (Misty quad, Campuses) ---- */
  function photo(d, quote, base, T) {
    return Promise.all([picture(base + "story-night-" + d.f + ".jpg"), picture(base + "story-night-" + d.f + "b.jpg")]).then(function (b) {
      var A = canvas("#0B0D16", b[0]), c = A[1], g = c.createLinearGradient(0, 0, 0, 1150);
      g.addColorStop(0, d.veil.replace("A", ".55")); g.addColorStop(.6, d.veil.replace("A", ".35")); g.addColorStop(1, d.veil.replace("A", "0")); c.fillStyle = g; c.fillRect(0, 0, W, 1150);
      caps(c, "OUR FUTURES FIRST", X0, 300, LABEL);
      c.shadowColor = "rgba(0,0,0,.35)"; c.shadowBlur = 24; c.fillStyle = d.gold ? GOLD_TITLE : "#F4EEDF";
      var ratio = d.prata ? 1.12 : .95, hd = head(c, T.title, (d.prata ? "400 #px " + PRATA : "700 #px " + HEAD), X1 - X0, 3 * d.size * ratio, ratio, d.size, 64);
      var y = lines(c, hd.lines, X0, d.top, Math.round(hd.s * ratio));
      c.fillStyle = "#F4EEDF"; var sb = fit(c, T.sub, "600 #px " + SANS, X1 - X0, d.subH || 3 * 70, 1.4, d.subSize || 50, 34); lines(c, sb.lines, X0, y + 60, Math.round(sb.s * 1.4)); c.shadowColor = "transparent"; c.shadowBlur = 0;
      nextTag(c, "#F4EEDF");
      var B = canvas("#0B0D16", b[1] || b[0]), e = B[1]; e.fillStyle = d.veil.replace("A", ".62"); e.fillRect(0, 0, W, H);
      why(e, quote, { label: LABEL, bar: LABEL, ink: "#F4EEDF" });
      return [A[0], B[0]];
    });
  }
  var GOLD_TITLE = "#D3993C"; /* the gold of the old Hourglass and Ribbons title (David, 2026-12-06) */
  var NIGHT = { f: 7, prata: 1, gold: 1, subH: 6 * 64, subSize: 46, veil: "rgba(8,12,30,A)", head: ["We\u2019ve spent", "years planning", "our futures."], size: 108, top: 540, sub: "Students are asking for a safe pace on\u00a0AI." },
      MISTY = { f: 9, gold: 1, subH: 6 * 64, subSize: 46, veil: "rgba(30,40,70,A)", head: ["There’s still", "time to set", "a safe pace."], size: 140, top: 540, sub: "A student-led open letter on AI." },
      CAMPUSES = { f: 10, veil: "rgba(8,12,30,A)", head: ["Students across", "the country", "want a say."], size: 130, top: 540, sub: "One open letter for a safe pace on AI." };

  /* ---- the site's own map on paper, a star per university sized by sign-ups ---- */
  function usMap(c, top, board, light) {
    if (!board || !board.land) return;
    var sc = 1.08, ox = (W - 945 * sc) / 2 - 16 * sc, oy = top - 8 * sc, ink = light ? "23,21,18" : "236,234,224";
    c.save(); c.setTransform(sc, 0, 0, sc, ox, oy); c.lineJoin = "round";
    var land = new Path2D(board.land); c.fillStyle = "rgba(" + ink + (light ? ",.045)" : ",.05)"); c.fill(land); c.strokeStyle = "rgba(" + ink + (light ? ",.38)" : ",.24)"); c.lineWidth = 1.1 / sc; c.stroke(land);
    if (board.edge) { c.strokeStyle = "rgba(" + ink + (light ? ",.13)" : ",.09)"); c.stroke(new Path2D(board.edge)); }
    var unis = (board.unis || []).filter(function (u) { return u.x != null; }).sort(function (a, b) { return b.n - a.n; }), most = unis.length ? unis[0].n : 1;
    var STAR = new Path2D("M0 -30L3.81 -7.82L11.5 -11.5L7.82 -3.81L30 0L7.82 3.81L11.5 11.5L3.81 7.82L0 30L-3.81 7.82L-11.5 11.5L-7.82 3.81L-30 0L-7.82 -3.81L-11.5 -11.5L-3.81 -7.82Z"),
      FACET = new Path2D("M0 0L0 -30L3.81 -7.82ZM0 0L11.5 -11.5L7.82 -3.81ZM0 0L30 0L7.82 3.81ZM0 0L11.5 11.5L3.81 7.82ZM0 0L0 30L-3.81 7.82ZM0 0L-11.5 11.5L-7.82 3.81ZM0 0L-30 0L-7.82 -3.81ZM0 0L-11.5 -11.5L-3.81 -7.82Z"),
      LIT = new Path2D("M0 0L-3.81 -7.82L0 -30ZM0 0L3.81 -7.82L11.5 -11.5ZM0 0L7.82 -3.81L30 0ZM0 0L7.82 3.81L11.5 11.5ZM0 0L3.81 7.82L0 30ZM0 0L-3.81 7.82L-11.5 11.5ZM0 0L-7.82 3.81L-30 0ZM0 0L-7.82 -3.81L-11.5 -11.5Z");
    unis.forEach(function (u) { var rad = 5 + 17 * Math.sqrt(u.n / most), R = rad * 1.5, k = R / 30;
      c.save(); c.translate(u.x, u.y); c.scale(k, k);
      var g = c.createLinearGradient(-30, -30, 30, 30); g.addColorStop(0, "#FFF8E1"); g.addColorStop(.25, "#F6D27A"); g.addColorStop(.5, "#DDA23F"); g.addColorStop(.78, "#A8681E"); g.addColorStop(1, "#5E3A0E");
      c.shadowColor = light ? "rgba(168,104,30,.35)" : "rgba(246,210,122,.5)"; c.shadowBlur = 2.4 * sc * 2; c.fillStyle = g; c.fill(STAR); c.shadowColor = "transparent";
      c.strokeStyle = "rgba(42,23,3,.55)"; c.lineWidth = .6 / k / sc * 2; c.stroke(STAR);
      c.globalAlpha = .5; c.fillStyle = "#3B2205"; c.fill(FACET); c.globalAlpha = .22; c.fillStyle = "#FFF6DC"; c.fill(LIT); c.globalAlpha = 1; c.restore(); });
    c.restore();
  }
  function map(quote, base, board, light, T) {
    var A = canvas(light ? CREAM : "#0D0E12"), c = A[1], g = c.createLinearGradient(0, 0, 0, H), ink = light ? INK : LIGHT;
    if (light) { g.addColorStop(0, "#F7F2E7"); g.addColorStop(1, "#F1E9DA"); c.fillStyle = g; c.fillRect(0, 0, W, H); grain(c, 9); }
    else { /* night sky: near-black, a faint warm haze low down, a little dust */
      g.addColorStop(0, "#0B0D13"); g.addColorStop(.6, "#0E0E12"); g.addColorStop(1, "#16110D"); c.fillStyle = g; c.fillRect(0, 0, W, H);
      var hz = c.createRadialGradient(W / 2, 1400, 0, W / 2, 1400, 900); hz.addColorStop(0, "rgba(201,120,52,.22)"); hz.addColorStop(1, "rgba(201,120,52,0)"); c.fillStyle = hz; c.fillRect(0, 0, W, H);
      field(c, rng(23), 500, 0, 0, W, H, .5, .25); }
    caps(c, "OUR FUTURES FIRST", W / 2, 300, light ? LABEL_LIGHT : LABEL, 26, "center");
    var hd = head(c, T.title, "700 #px " + HEAD, 880, 3 * 124 * 1.02, 1.02, 124, 64);
    c.fillStyle = ink; centre(c, hd.lines, 480, Math.round(hd.s * 1.02));
    usMap(c, 810, board, light);
    c.fillStyle = light ? "#2B2823" : LIGHT; var sb = fit(c, T.sub, "500 #px " + SANS, 880, 2 * 78, 1.39, 56, 36);
    centre(c, sb.lines, 1530 - (sb.lines.length - 1) * Math.round(sb.s * 1.39), Math.round(sb.s * 1.39));
    caps(c, "ADD YOUR NAME · OURFUTURESFIRST.ORG", W / 2, 1600, light ? "#3E3A33" : "rgba(242,236,223,.8)", 26, "center"); nextTag(c, light ? "#3E3A33" : LIGHT, 1700);
    /* slide 2 on the same plain ground as slide 1, not slide 1 blurred: the blurred headline and map showed through as
       ghosts behind the reason (David, 2026-12-07: "superimposed") */
    var B = canvas(light ? CREAM : "#0D0E12"), e = B[1], g2 = e.createLinearGradient(0, 0, 0, H);
    if (light) { g2.addColorStop(0, "#F7F2E7"); g2.addColorStop(1, "#F1E9DA"); e.fillStyle = g2; e.fillRect(0, 0, W, H); grain(e, 9); }
    else { g2.addColorStop(0, "#0B0D13"); g2.addColorStop(.6, "#0E0E12"); g2.addColorStop(1, "#16110D"); e.fillStyle = g2; e.fillRect(0, 0, W, H);
      var hz2 = e.createRadialGradient(W / 2, 1400, 0, W / 2, 1400, 900); hz2.addColorStop(0, "rgba(201,120,52,.22)"); hz2.addColorStop(1, "rgba(201,120,52,0)"); e.fillStyle = hz2; e.fillRect(0, 0, W, H);
      field(e, rng(29), 500, 0, 0, W, H, .5, .25); }
    why(e, quote, light ? { label: LABEL_LIGHT, bar: "#24345A", ink: "#1E1A16" } : { label: LABEL, bar: LABEL, ink: "#F4EEDF" });
    return Promise.resolve([A[0], B[0]]);
  }

  /* ---- Eclipse, laid out after April's Canva poster: the eclipse high up with a bead of light, the name large under
     it, three facts with small icons, one line at the bottom left. The corona and the low clouds are dust. ---- */
  function eclipse(quote) {
    var A = canvas("#07070A"), c = A[1], r = rng(37), i, a, d, g;
    g = c.createLinearGradient(0, 0, 0, H); g.addColorStop(0, "#07070A"); g.addColorStop(.55, "#0C0A0A"); g.addColorStop(1, "#140C07"); c.fillStyle = g; c.fillRect(0, 0, W, H);
    field(c, r, 520, 0, 0, W, 1000, .5, .22);
    var cx = W / 2, cy = 610, R = 285, fa = -.14, fx = cx + Math.cos(fa) * R, fy = cy + Math.sin(fa) * R;
    begin(c);
    g = c.createRadialGradient(cx, cy, R * .92, cx, cy, R * 2.2); g.addColorStop(0, "rgba(255,170,80,.5)"); g.addColorStop(.16, "rgba(240,130,50,.26)"); g.addColorStop(.5, "rgba(200,90,30,.09)"); g.addColorStop(1, "rgba(200,90,30,0)"); c.fillStyle = g; c.fillRect(0, 0, W, 1300);
    for (i = 0; i < 90000; i++) { a = r() * 6.283; var side = .55 + .45 * Math.cos(a - fa), flare = 1 + .7 * Math.pow(Math.abs(Math.sin(a * 3 + 1.3)), 6) + .45 * Math.pow(Math.abs(Math.sin(a * 7 + .4)), 12);
      d = R + Math.abs(gauss(r)) * 78 * flare * (.45 + side) * (r() < .08 ? 3.2 : 1);
      grainOf(c, r, cx + Math.cos(a) * d, cy + Math.sin(a) * d, .52, Math.max(0, 1 - (d - R) / (250 * flare)) * (.3 + .7 * side)); }
    c.globalAlpha = .9; c.strokeStyle = "rgba(255,216,156,.9)"; c.lineWidth = 3; c.beginPath(); c.arc(cx, cy, R + 1, 0, 6.283); c.stroke();
    c.globalAlpha = .35; c.lineWidth = 12; c.strokeStyle = "rgba(255,170,90,.6)"; c.beginPath(); c.arc(cx, cy, R + 5, 0, 6.283); c.stroke(); c.globalAlpha = 1;
    for (i = 0; i < 18; i++) { a = fa + i / 18 * 6.283 + (r() - .5) * .25; var len = 110 + r() * 260, ex = fx + Math.cos(a) * len, ey = fy + Math.sin(a) * len;
      g = c.createLinearGradient(fx, fy, ex, ey); g.addColorStop(0, "rgba(255,236,196,.75)"); g.addColorStop(1, "rgba(255,200,130,0)"); c.strokeStyle = g; c.lineWidth = 1.5 + r() * 4; c.lineCap = "round"; c.beginPath(); c.moveTo(fx, fy); c.lineTo(ex, ey); c.stroke(); }
    g = c.createRadialGradient(fx, fy, 0, fx, fy, 190); g.addColorStop(0, "rgba(255,250,236,1)"); g.addColorStop(.1, "rgba(255,228,170,.9)"); g.addColorStop(.38, "rgba(255,170,80,.32)"); g.addColorStop(1, "rgba(255,150,60,0)"); c.fillStyle = g; c.fillRect(fx - 190, fy - 190, 380, 380);
    end(c);
    c.fillStyle = "#050506"; c.beginPath(); c.arc(cx, cy, R - 2, 0, 6.283); c.fill();
    begin(c); g = c.createRadialGradient(fx + 16, fy, 0, fx + 16, fy, 40); g.addColorStop(0, "rgba(255,252,240,1)"); g.addColorStop(.4, "rgba(255,226,170,.6)"); g.addColorStop(1, "rgba(255,190,110,0)"); c.fillStyle = g; c.fillRect(fx - 26, fy - 42, 84, 84);
    g = c.createRadialGradient(W / 2, 1560, 0, W / 2, 1560, 980); g.addColorStop(0, "rgba(214,116,42,.34)"); g.addColorStop(1, "rgba(214,116,42,0)"); c.fillStyle = g; c.fillRect(0, 0, W, H);
    for (i = 0; i < 30; i++) { var x0 = r() * W, y0 = 1040 + Math.pow(r(), .8) * 740, cw = 130 + r() * 230, ch = 44 + r() * 90, n = 1600 + r() * 1800 | 0;
      for (var k = 0; k < n; k++) { var gx = gauss(r), gy = gauss(r); grainOf(c, r, x0 + gx * cw, y0 + gy * ch - Math.abs(gx) * ch * .5 + Math.abs(gy) * ch * .6, .5, .3); } }
    end(c);
    g = c.createLinearGradient(0, 980, 0, H); g.addColorStop(0, "rgba(5,5,6,0)"); g.addColorStop(.35, "rgba(5,5,6,.5)"); g.addColorStop(1, "rgba(5,5,6,.78)"); c.fillStyle = g; c.fillRect(0, 980, W, H - 980);
    caps(c, "OUR FUTURES FIRST", W / 2, 236, LABEL, 32, "center");
    c.shadowColor = "rgba(0,0,0,.6)"; c.shadowBlur = 30; c.fillStyle = "#FFFFFF"; var s = 240;
    do { s -= 2; c.font = "700 " + s + "px " + HEAD; } while (c.measureText("Our Futures").width > 900);
    centre(c, ["Our Futures", "First"], 1110, Math.round(s * .92)); c.shadowBlur = 0; c.shadowColor = "transparent";
    var COLS = [[216, "9 DECEMBER", "2026", "cal"], [540, "LETTER OUT", "3 PM ET", "clock"], [864, "CAMPUSES", "NATIONWIDE", "pin"]], y = 1368;
    c.fillStyle = "rgba(211,153,60,.8)"; c.fillRect(377, y - 8, 2, 176); c.fillRect(701, y - 8, 2, 176);
    COLS.forEach(function (o) { var x = o[0]; c.strokeStyle = "#FFFFFF"; c.fillStyle = "#FFFFFF"; c.lineWidth = 4.5; c.lineJoin = "round"; c.lineCap = "round"; c.beginPath();
      if (o[3] === "cal") { c.roundRect(x - 26, y + 6, 52, 46, 7); c.moveTo(x - 26, y + 21); c.lineTo(x + 26, y + 21); c.moveTo(x - 13, y - 2); c.lineTo(x - 13, y + 10); c.moveTo(x + 13, y - 2); c.lineTo(x + 13, y + 10); c.stroke();
        [-13, 0, 13].forEach(function (dx) { [31, 42].forEach(function (dy) { c.fillRect(x + dx - 3, y + dy - 3, 6, 6); }); }); }
      else if (o[3] === "clock") { c.arc(x, y + 27, 27, 0, 6.283); c.moveTo(x, y + 11); c.lineTo(x, y + 28); c.lineTo(x + 12, y + 28); c.stroke(); }
      else { c.moveTo(x, y + 58); c.bezierCurveTo(x - 30, y + 28, x - 22, y - 2, x, y - 2); c.bezierCurveTo(x + 22, y - 2, x + 30, y + 28, x, y + 58); c.stroke(); c.beginPath(); c.arc(x, y + 20, 8, 0, 6.283); c.stroke(); }
      c.textAlign = "center"; c.font = "700 31px " + SANS; sp(c, 1); c.fillText(o[1], x, y + 112); c.font = "500 31px " + SANS; c.fillText(o[2], x, y + 154); sp(c, 0); c.textAlign = "left"; });
    c.fillStyle = "#FFFFFF"; c.font = "500 46px " + SANS; sp(c, 1); lines(c, ["A STUDENT OPEN LETTER FOR A SAFE", "PACE ON AI"], X0, 1626, 62); sp(c, 0);
    nextTag(c, "#FFFFFF", 1690);
    var B = blurred(A[0], false); why(B[1], quote, { label: LABEL, bar: LABEL, ink: "#F4EEDF" });
    return Promise.resolve([A[0], B[0]]);
  }

  /* ---- April, 2026-12-09: three stories on painted backgrounds ---- */
  function glowText(c, on) { c.shadowColor = on ? "rgba(0,0,0,.4)" : "transparent"; c.shadowBlur = on ? 24 : 0; }
  /* Teal dust: a quiet two-line title in the dark sky, the long sentence under it, NEXT in ink on the pale glow */
  function teal(quote, base, T) {
    return picture(base + "story-bg-teal.jpg").then(function (img) {
      var A = canvas("#06161B", img), c = A[1];
      caps(c, "OUR FUTURES FIRST", X0, 300, LABEL); caps(c, "01 / 02", X1 + 5, 300, "rgba(244,238,223,.6)", 26, "right"); c.fillStyle = "rgba(244,238,223,.2)"; c.fillRect(X0, 327, X1 - X0, 2);
      glowText(c, 1); c.fillStyle = "#F4EEDF"; var hd = head(c, T.title, "500 #px " + HEAD, X1 - X0 + 12, 3 * 108, 1, 108, 64), hl = hd.s;
      var last = lines(c, hd.lines, X0 - 6, 520, hl) - hl; glowText(c, 0);
      c.fillStyle = LABEL; c.fillRect(X0, last + 60, 110, 10);
      glowText(c, 1); c.fillStyle = "#F4EEDF"; var sb = fit(c, T.sub, "500 #px " + SANS, X1 - X0, 1400 - (last + 180), 1.44, 46, 34); lines(c, sb.lines, X0, last + 180, Math.round(sb.s * 1.44)); glowText(c, 0);
      c.save(); c.shadowColor = "rgba(255,244,214,.55)"; c.shadowBlur = 14; nextTag(c, "#14120F"); c.restore(); nextTag(c, "#14120F");
      var B = canvas("#06161B", img), e = B[1]; e.fillStyle = "rgba(3,16,20,.42)"; e.fillRect(0, 0, W, H);
      why(e, quote, { label: LABEL, bar: LABEL, ink: "#F4EEDF" });
      return [A[0], B[0]];
    });
  }
  /* Campus star: the words centred above the star, night falling over the foot of the picture so the cream footer reads */
  function campusStar(quote, base, T) {
    return picture(base + "story-campus-star.jpg").then(function (img) {
      var A = canvas("#06141A", img), c = A[1], g = c.createLinearGradient(0, 0, 0, 1000);
      g.addColorStop(0, "rgba(2,10,16,.72)"); g.addColorStop(1, "rgba(2,10,16,0)"); c.fillStyle = g; c.fillRect(0, 0, W, 1000);
      g = c.createLinearGradient(0, 1370, 0, H); g.addColorStop(0, "rgba(5,10,18,0)"); g.addColorStop(.45, "rgba(5,10,18,.62)"); g.addColorStop(1, "rgba(5,10,18,.74)"); c.fillStyle = g; c.fillRect(0, 1370, W, H - 1370);
      c.save(); c.shadowColor = "rgba(0,0,0,.45)"; c.shadowBlur = 12; caps(c, "A STUDENT OPEN LETTER", W / 2, 250, "#FFFFFF", 26, "center"); c.restore();
      glowText(c, 1); c.fillStyle = "#E2B45C"; var hd = head(c, T.title, "400 #px " + PRATA, 900, 2 * 124 * 1.16, 1.16, 124, 60), hl = Math.round(hd.s * 1.16);
      var y = centre(c, hd.lines, 400, hl);
      c.fillStyle = "#F4EEDF"; var sb = fit(c, T.sub, "600 #px " + SANS, 820, 760 - (y - hl + 92) + 44, 1.41, 44, 30); centre(c, sb.lines, y - hl + 92, Math.round(sb.s * 1.41)); glowText(c, 0);
      c.save(); c.shadowColor = "rgba(0,0,0,.9)"; c.shadowBlur = 14;
      for (var i = 0; i < 2; i++) { caps(c, "ADD YOUR NAME · OURFUTURESFIRST.ORG", W / 2, 1700, "#FFF8E6", 34, "center"); }
      c.restore(); c.save(); c.shadowColor = "rgba(0,0,0,.9)"; c.shadowBlur = 14; nextTag(c, "#FFF8E6", 1784); c.restore(); nextTag(c, "#FFF8E6", 1784);
      var B = blurred(A[0], false); why(B[1], quote, { label: LABEL, bar: LABEL, ink: "#F4EEDF" });
      return [A[0], B[0]];
    });
  }
  /* Map, blue: the painted map with a gold star for every university on the live board, sized by its sign-ups.
     The site's map coordinates (d3.geoAlbersUsa, scale 1300) land on the painting at canvas = site * (.945, .925) + (83, 706):
     checked by laying MAP_LAND over the picture. */
  function mapBlue(quote, base, board, T) {
    return picture(base + "story-map-blue.jpg").then(function (img) {
      var A = canvas("#0A1A3C", img), c = A[1], unis = ((board && board.unis) || []).filter(function (u) { return u.x != null; }).sort(function (a, b) { return a.n - b.n; }),
          most = unis.length ? unis[unis.length - 1].n : 1, total = 0,
          STAR = new Path2D("M0 -30L3.81 -7.82L11.5 -11.5L7.82 -3.81L30 0L7.82 3.81L11.5 11.5L3.81 7.82L0 30L-3.81 7.82L-11.5 11.5L-7.82 3.81L-30 0L-7.82 -3.81L-11.5 -11.5L-3.81 -7.82Z");
      unis.forEach(function (u) { total += u.n; var k = (7 + 20 * Math.sqrt(u.n / most)) / 30;
        c.save(); c.translate(83 + u.x * .945, 706 + u.y * .925); c.scale(k, k); c.shadowColor = "rgba(255,214,130,.85)"; c.shadowBlur = 18;
        var gr = c.createLinearGradient(-30, -30, 30, 30); gr.addColorStop(0, "#FFF8E1"); gr.addColorStop(.3, "#F6D27A"); gr.addColorStop(.6, "#E2AA48"); gr.addColorStop(1, "#A8681E"); c.fillStyle = gr; c.fill(STAR);
        c.shadowColor = "transparent"; c.strokeStyle = "rgba(42,23,3,.5)"; c.lineWidth = .8 / k; c.stroke(STAR); c.restore(); });
      caps(c, "OUR FUTURES FIRST", W / 2, 300, LABEL, 26, "center");
      glowText(c, 1); c.fillStyle = "#F4EEDF"; var hd = head(c, T.title, "500 #px " + HEAD, 940, 2 * 112, 1, 112, 60); centre(c, hd.lines, 450, hd.s);
      if (unis.length) { c.font = "600 46px " + SANS; centre(c, [total.toLocaleString("en-US") + (total === 1 ? " student at " : " students at ") + unis.length + (unis.length === 1 ? " university" : " universities")], 1420, 60); }
      c.globalAlpha = .88; var sb = fit(c, T.sub, "500 #px " + SANS, 880, 2 * 58, 1.4, 40, 30); centre(c, sb.lines, 1500, Math.round(sb.s * 1.4)); c.globalAlpha = 1; glowText(c, 0);
      caps(c, "ADD YOUR NAME · OURFUTURESFIRST.ORG", W / 2, 1640, "rgba(244,238,223,.92)", 28, "center"); nextTag(c, "#F4EEDF", 1724);
      var B = canvas("#0A1A3C", null), e = B[1]; if (img) { e.filter = "blur(46px)"; e.drawImage(img, -120, -120, W + 240, H + 240); e.filter = "none"; } e.fillStyle = "rgba(4,10,28,.5)"; e.fillRect(0, 0, W, H);
      why(e, quote, { label: LABEL, bar: LABEL, ink: "#F4EEDF" });
      return [A[0], B[0]];
    });
  }

  var DRAW = {
    "teal-dust": function (q, base, board, T) { return teal(q, base, T); },
    "campus-star": function (q, base, board, T) { return campusStar(q, base, T); },
    "map-blue": mapBlue,
    "dawn-dust": function (q, base, board, T) { return dawnDust(q, base, false, T); },
    "dawn-dust-dark": function (q, base, board, T) { return dawnDust(q, base, true, T); },
    "misty-quad": function (q, base, board, T) { return photo(MISTY, q, base, T); },
    "map-light": function (q, base, board, T) { return map(q, base, board, true, T); },
    "map-dark": function (q, base, board, T) { return map(q, base, board, false, T); },
    "night-quad": function (q, base, board, T) { return photo(NIGHT, q, base, T); },
    "eclipse": eclipse,
    "campuses": function (q, base, board, T) { return photo(CAMPUSES, q, base, T); }
  };
  function fonts() { return document.fonts ? Promise.all(['700 120px "EB Garamond"', '500 80px "EB Garamond"', '500 44px "Nunito Sans"', '600 44px "Nunito Sans"', '700 26px "Nunito Sans"', '400 100px Prata']
    .map(function (f) { return document.fonts.load(f); })).catch(function () {}) : Promise.resolve(); }

  window.storyImageOld = window.storyImage; window.storySlidesOld = window.storySlides;
  window.STORY_BACKGROUNDS = SET;
  /* text: { title, sub } for slide 1, from the boxes in the story window; empty or unchanged means the design's own */
  window.storySlides = function (quote, base, k, board, text) {
    quote = String(quote == null ? "" : quote).replace(/\s+/g, " ").trim().slice(0, window.STORY_QUOTE_MAX) || QUOTE;
    var id = idOf(k), T = textFor(id, text);
    return fonts().then(function () { return (DRAW[id] || DRAW["map-light"])(quote, base || "assets/", board, T); }).then(function (two) {
      /* JPEG, not PNG: a photograph takes seconds to pack as PNG (and comes out at 4 MB), which made the slides lag behind the typing */
      return Promise.all(two.map(function (cv) { return new Promise(function (done) { cv.toBlob(done, "image/jpeg", .93); }); })); });
  };
  window.storyImage = function (n, k, base, opt) { return window.storySlides(null, base, k, opt && opt.board, opt && opt.text).then(function (two) { return two[0]; }); };
})();
