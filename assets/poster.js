/* Posters a signer can print for their campus (April, 2026-12-06). The designs are April's own posters,
   used as pictures (assets/poster-megaphone.webp, poster-earth.webp, poster-stars.webp, US Letter; poster-letter.webp is David's, drawn in code), so fonts and artwork are
   exactly hers. Only the QR code is drawn here: the one in the picture is painted over and the university's own is
   drawn in its place.
   posterImage(design, url, opt) resolves to a PNG Blob. url is what the QR code opens: the signer's personal link tagged
   as a poster (?r=<ref>&s=p; David, 2026-12-06), so every signer gets a different QR code. opt.width is the image width in pixels (twice the picture's width by default; smaller for
   previews); opt.base is the path to assets/ ("assets/" by default).
   Needs assets/qrcode.js (qrcode-generator 1.4.4, MIT licence). Preview: tools/poster.html?design=bold&r=abcd1234.
   To change a poster: export it from Canva at the same size, replace the picture, and adjust `cover` and `qr` below
   if the QR code moved. Browsers keep this file for 4 hours: after changing it, bump ?v= on its <script> tag. */
(function () {
  /* w, h: the picture's size, which the numbers below are measured in. cover: the area painted over (the old QR code),
     in the colour found at `from` (a point just beside it) or `fill`. qr: where the new code goes [x, y, size].
     tint: recolour the picture's accent (the colour at `at`; the Canva file is yellow) to `to`, the site's gold #D3993B
     (April, 2026-12-06). Each pixel moves by how much of the accent it holds, so soft edges stay soft. */
  var DESIGNS = {
    /* April, 2026-12-09: the yellow Canva poster ("bold", poster-bold.webp) is replaced by these two (1530 x 1980).
       ink: the colour the new QR code is drawn in (black when not given). */
    /* "bold" is no longer offered on the site; tools/poster-story.html and tools/poster-post.html still draw it */
    bold:  { file: "poster-bold.webp",  w: 1500, h: 2000, cover: [872, 1648, 324, 322], from: [850, 1700], qr: [884, 1660, 300], tint: { at: [500, 30], to: [211, 153, 59] },
             /* April, 2026-12-06: the time is 3PM, not the picture's 4PM. The "4" is painted over and a "3" drawn to the same box. */
             swap: [{ cover: [596, 582, 51, 116], box: [602, 590, 40, 100], text: "3", color: "#FFFFFF" }] },
    megaphone: { file: "poster-megaphone.webp", w: 1530, h: 1980, cover: [940, 1420, 475, 475], from: [900, 1500], qr: [948, 1428, 459] },
    earth: { file: "poster-earth.webp", w: 1530, h: 1980, cover: [1086, 1539, 353, 353], from: [1095, 1548], qr: [1124, 1576, 277], ink: "#0E1D4F" },
    /* David, 2026-12-09: the whole letter on the site's dark page with a plain gold star. Not from Canva: drawn from
       tools/poster-letter.html (see its first comment for how to export it again). The picture is twice the size of
       the numbers here and its QR box is empty. */
    letter: { file: "poster-letter.webp", w: 1530, h: 1980, cover: [132, 1314, 410, 410], fill: "#ECEAE0", qr: [162, 1344, 350], ink: "#0C0C0E" },
    stars: { file: "poster-stars.webp", w: 1545, h: 2000, cover: [389, 561, 767, 767], fill: "#FFFFFF", qr: [458, 630, 629] }
  };
  window.POSTER_DESIGNS = [{ id: "megaphone", name: "Megaphone" }, { id: "earth", name: "Earthrise" }, { id: "stars", name: "Stars" }, { id: "letter", name: "The letter" }];

  var pictures = {};
  function picture(src) {
    return pictures[src] || (pictures[src] = new Promise(function (done, fail) {
      var i = new Image(); i.onload = function () { done(i); }; i.onerror = function () { delete pictures[src]; fail(new Error("picture")); }; i.src = src;
    }));
  }

  /* the condensed face used for swapped characters; loaded once, from Google Fonts */
  var gf = null;
  function glyphFont() {
    if (gf) return gf;
    if (!document.getElementById("posterFonts")) { var l = document.createElement("link"); l.id = "posterFonts"; l.rel = "stylesheet";
      l.href = "https://fonts.googleapis.com/css2?family=League+Gothic&display=swap"; document.head.appendChild(l); }
    var tries = 0;
    return gf = (function go() { return (document.fonts ? document.fonts.load('400 200px "League Gothic"') : Promise.resolve([1])).then(function (g) {
      if ((g && g.length) || ++tries > 25) return; return new Promise(function (r) { setTimeout(r, 150); }).then(go); }, function () {}); })();
  }

  window.posterImage = function (design, url, opt) {
    opt = opt || {}; var d = DESIGNS[design] || DESIGNS.megaphone;
    return Promise.all([picture((opt.base || "assets/") + d.file), d.swap ? glyphFont() : null]).then(function (both) { var img = both[0];
      var w = opt.width || d.w * 2, cv = document.createElement("canvas"); cv.width = w; cv.height = Math.round(w * d.h / d.w);
      var c = cv.getContext("2d"), k = w / d.w;
      c.imageSmoothingQuality = "high"; c.drawImage(img, 0, 0, cv.width, cv.height);
      if (d.tint) {
        var px = c.getImageData(0, 0, cv.width, cv.height), a = px.data,
            y0 = (Math.round(d.tint.at[1] * k) * cv.width + Math.round(d.tint.at[0] * k)) * 4,
            Y = [a[y0], a[y0 + 1], a[y0 + 2]], T = d.tint.to, span = Y[0] - Y[2], dr = T[0] - Y[0], dg = T[1] - Y[1], db = T[2] - Y[2];
        if (span > 40) for (var i = 0; i < a.length; i += 4) {
          var m = (a[i] - a[i + 2]) / span; if (m <= .02) continue; if (m > 1) m = 1;
          a[i] += m * dr; a[i + 1] += m * dg; a[i + 2] += m * db;
        }
        c.putImageData(px, 0, 0);
      }
      var fill = d.fill;
      if (!fill) { var p = c.getImageData(Math.round(d.from[0] * k), Math.round(d.from[1] * k), 1, 1).data; fill = "rgb(" + p[0] + "," + p[1] + "," + p[2] + ")"; }
      c.scale(k, cv.height / d.h);
      c.fillStyle = fill; c.fillRect(d.cover[0], d.cover[1], d.cover[2], d.cover[3]);
      (d.swap || []).forEach(function (w) {
        var bg = c.getImageData(Math.round((w.cover[0] - 3) * k), Math.round((w.cover[1] + w.cover[3] / 2) * k), 1, 1).data;
        c.fillStyle = "rgb(" + bg[0] + "," + bg[1] + "," + bg[2] + ")"; c.fillRect(w.cover[0], w.cover[1], w.cover[2], w.cover[3]);
        /* draw the character so that its own outline exactly fills the box, whatever the font's proportions */
        c.save(); c.font = '400 200px "League Gothic", "Arial Narrow", Impact, sans-serif'; c.textBaseline = "alphabetic"; c.textAlign = "left";
        var m = c.measureText(w.text), gw = m.actualBoundingBoxLeft + m.actualBoundingBoxRight, gh = m.actualBoundingBoxAscent + m.actualBoundingBoxDescent;
        c.translate(w.box[0], w.box[1]); c.scale(w.box[2] / gw, w.box[3] / gh); c.fillStyle = w.color;
        c.fillText(w.text, m.actualBoundingBoxLeft, m.actualBoundingBoxAscent); c.restore();
      });
      var q = window.qrcode(0, "M"); q.addData(url); q.make();
      var n = q.getModuleCount(), cell = d.qr[2] / n; c.fillStyle = d.ink || "#000";
      for (var r = 0; r < n; r++) for (var x = 0; x < n; x++) if (q.isDark(r, x))
        c.fillRect(d.qr[0] + x * cell, d.qr[1] + r * cell, cell + .3, cell + .3); /* a hair over, so no seams show between squares */
      return new Promise(function (done) { cv.toBlob(done, "image/png"); });
    });
  };
})();
