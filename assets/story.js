/* The Instagram story image (1080x1920) a signer can post: "I call for our government to put our futures first."
   with the last three words large in gold, and "Add your voice / ourfuturesfirst.org", over one of three backgrounds.
   Drawn on a canvas in the site's own fonts (EB Garamond, Nunito Sans) and colours, so it needs no server.
   storyImage(n, k, base) resolves to a PNG Blob: n is no longer drawn (kept so callers need not change), k picks the
   background (STORY_BACKGROUNDS[k], wrapping round), base is the path to assets/ ("assets/" by default).
   Each background says where its dark, quiet area is, and the main text sits there; the address always sits
   along the bottom, above the gold line. Preview: tools/story.html?n=412&k=0.
   Browsers keep this file for 4 hours: after changing it, bump ?v= on its <script> tag in index.html. */
(function () {
  var W = 1080, H = 1920, PAD = 110,
      BG = "#0C0C0E", INK = "#ECEAE0", GOLD = "#D3993C",
      HEAD = '"EB Garamond", Garamond, Georgia, serif', SANS = '"Nunito Sans", system-ui, -apple-system, sans-serif';

  /* top: where the text starts; width: the text's line length;
     hush: [x, y, radius] of a soft dark pool behind the text where the picture is bright; shade: darken from this height down, so text over a busy part stays readable */
  var BACKS = window.STORY_BACKGROUNDS = [
    { file: "story-bg-hourglass.jpg", top: 800, gap: 118, width: 590, hush: [330, 1000, 620], shade: 1320 },
    { file: "story-bg-ribbons.jpg", top: 900, shade: 700 },
    { file: "story-bg-paper.jpg", top: 960, shade: 640 }
  ];

  function picture(src) {
    return new Promise(function (done) {
      var i = new Image(); i.onload = function () { done(i); }; i.onerror = function () { done(null); }; i.src = src;
    });
  }
  /* wrap words to a width; returns the lines */
  function wrap(c, text, width) {
    var words = text.split(" "), lines = [], line = "";
    words.forEach(function (w) {
      var t = line ? line + " " + w : w;
      if (c.measureText(t).width > width && line) { lines.push(line); line = w; } else line = t;
    });
    if (line) lines.push(line);
    return lines;
  }

  /* opt.design: "editorial" (the default), "center" (centred over the picture, "too quickly" ringed), "poster" (all gold, very
     large "our futures first"), "editorial" (corner labels, a large centred title) or "left" (the earlier one, beside the picture's subject). For "left" only: lines 1 puts "our futures first." on one line, 3 gives each word
     its own line; heavy is the weight of each word's first letter (the rest is 400). */
  window.storyImage = function (n, k, base, opt) {
    opt = opt || {}; var LINES = opt.lines === 3 ? 3 : 1, HEAVY = opt.heavy || 500; /* April, 2026-12-05: one line, no heavier first letters */
    var back = BACKS[((k || 0) % BACKS.length + BACKS.length) % BACKS.length];
    var fonts = document.fonts ? Promise.all([
      document.fonts.load('500 200px "EB Garamond"'), document.fonts.load('400 60px "EB Garamond"'),
      document.fonts.load('800 200px "EB Garamond"'), document.fonts.load('700 200px "EB Garamond"'), document.fonts.load('600 200px "EB Garamond"'),
      document.fonts.load('italic 500 200px "EB Garamond"'), document.fonts.load('500 40px "Nunito Sans"'),
      document.fonts.load('600 40px "Nunito Sans"'), document.fonts.load('700 40px "Nunito Sans"')
    ]).catch(function () {}) : Promise.resolve();
    return Promise.all([fonts, picture((base || "assets/") + back.file), picture((base || "assets/") + "star.svg")]).then(function (got) {
      var bg = got[1], cv = document.createElement("canvas"); cv.width = W; cv.height = H;
      var c = cv.getContext("2d"); c.textBaseline = "alphabetic";
      c.fillStyle = BG; c.fillRect(0, 0, W, H);
      if (bg) c.drawImage(bg, 0, 0, W, H);
      if (back.shade != null) {
        var g = c.createLinearGradient(0, back.shade, 0, back.shade + 420);
        g.addColorStop(0, "rgba(8,8,10,0)"); g.addColorStop(1, "rgba(8,8,10,.62)");
        c.fillStyle = g; c.fillRect(0, back.shade, W, H - back.shade);
      }
      var DESIGN = opt.design || "editorial";
      if (DESIGN === "left" && back.hush) {
        var h = back.hush, r = c.createRadialGradient(h[0], h[1], 0, h[0], h[1], h[2]);
        r.addColorStop(0, "rgba(8,8,10,.82)"); r.addColorStop(.6, "rgba(8,8,10,.6)"); r.addColorStop(1, "rgba(8,8,10,0)");
        c.fillStyle = r; c.fillRect(0, 0, W, H);
      }
      if (DESIGN !== "left") {
        /* the text now sits over the picture instead of beside it, so the middle is darkened a little to keep it readable */
        var mid = c.createRadialGradient(W / 2, 960, 0, W / 2, 960, 900);
        mid.addColorStop(0, "rgba(8,8,10,.66)"); mid.addColorStop(.55, "rgba(8,8,10,.46)"); mid.addColorStop(1, "rgba(8,8,10,0)");
        c.fillStyle = mid; c.fillRect(0, 0, W, H);
      }
      c.shadowColor = "rgba(0,0,0,.65)"; c.shadowBlur = 28;
      var y, size;

      if (DESIGN === "center") {
        /* Centred over the picture (April, 2026-12-05): "AI is being developed / too quickly." with a hand-drawn
           ring round "too quickly", then "I call for our government to put" and "our futures first." large in gold. */
        c.textAlign = "center"; var cx = W / 2; y = 690;
        c.fillStyle = INK; c.font = "500 80px " + HEAD; c.fillText("AI is being developed", cx, y);
        y += 122; c.font = "italic 500 96px " + HEAD; c.fillText("too quickly.", cx, y);
        var tw = c.measureText("too quickly.").width;
        /* the ring: a tilted ellipse drawn a little more than once round, so its ends cross like a pen stroke */
        c.save(); c.shadowBlur = 10; c.strokeStyle = INK; c.lineWidth = 5; c.lineCap = "round";
        c.beginPath(); c.ellipse(cx + 4, y - 28, tw / 2 + 74, 82, -.035, -1.12 * Math.PI, 1.02 * Math.PI); c.stroke();
        c.beginPath(); c.lineWidth = 4; c.ellipse(cx - 2, y - 30, tw / 2 + 86, 74, -.06, .86 * Math.PI, 1.34 * Math.PI); c.stroke();
        c.restore();
        y += 190; c.fillStyle = INK; c.font = "500 74px " + HEAD;
        ["I call for our", "government to put"].forEach(function (line) { c.fillText(line, cx, y); y += 92; });
        size = 200; do { size -= 4; c.font = "500 " + size + "px " + HEAD; } while (size > 90 && c.measureText("our futures first.").width > W - 150);
        y += size * .66; c.fillStyle = GOLD; c.fillText("our futures first.", cx, y);
        y = H - 300;
        c.font = "600 44px " + SANS; c.fillStyle = INK; c.fillText("Add your voice", cx, y);
        c.font = "700 56px " + SANS; c.fillStyle = GOLD; c.fillText("ourfuturesfirst.org", cx, y + 76);
        c.textAlign = "left";
      } else if (DESIGN === "editorial") {
        /* Editorial, the design in use (April, 2026-12-05): small capitals close to the four corners, "Our Futures /
           First" large and centred in cream in the upper part, and the message in small type under it. */
        c.fillStyle = INK; c.font = "500 30px " + SANS; var EX = 56, EY = 130;
        function caps(text, x, yy, right) { c.textAlign = right ? "right" : "left"; try { c.letterSpacing = "2px"; } catch (e) {} c.fillText(text.toUpperCase(), x, yy); }
        caps("Our Futures First", EX, EY); caps("Student open letter", W - EX, EY, true);
        caps("Add your voice", EX, H - EY + 22); caps("ourfuturesfirst.org", W - EX, H - EY + 22, true);
        try { c.letterSpacing = "0px"; } catch (e) {}
        c.textAlign = "center"; size = 300;
        do { size -= 6; c.font = "500 " + size + "px " + HEAD; } while (size > 120 && Math.max(c.measureText("Our Futures").width, c.measureText("First").width) > W - 170);
        y = 740; c.fillStyle = GOLD; c.fillText("Our Futures", W / 2, y); /* the title in gold */
        y += size * .9; c.fillText("First", W / 2, y);
        y += 160; c.fillStyle = INK; c.font = "400 46px " + SANS;
        wrap(c, "As the generation that will live with the consequences of superintelligence the longest, we call for the government to put our futures first.", 800)
          .forEach(function (line) { c.fillText(line, W / 2, y); y += 64; });
        c.textAlign = "left";
      } else if (DESIGN === "poster") {
        /* A poster (April, 2026-12-05): everything in gold. A name tag top left and the star top right; the message in
           small type, then "our futures first" very large with "our" and "first" in italics; an arrow bottom left and
           the address in a tag bottom right. */
        function tag(text, x, yy, right) {
          c.font = "600 34px " + SANS; var w = c.measureText(text).width + 64, x0 = right ? x - w : x;
          c.save(); c.shadowBlur = 0; c.strokeStyle = GOLD; c.lineWidth = 3; c.beginPath(); c.roundRect(x0, yy - 46, w, 68, 34); c.stroke(); c.restore();
          c.fillStyle = GOLD; c.fillText(text, x0 + 32, yy);
        }
        tag("Our Futures First", PAD, 250);
        if (got[2]) c.drawImage(got[2], W - PAD - 110, 170, 110, 110);
        y = 880; c.fillStyle = GOLD; c.font = "500 52px " + SANS;
        ["AI is being developed too quickly.", "I call for our government to put"].forEach(function (line) { c.fillText(line, PAD, y); y += 70; });
        size = 300; var l1, l2;
        do { size -= 6; c.font = "italic 500 " + size + "px " + HEAD; l1 = c.measureText("our ").width; l2 = c.measureText("first.").width;
          c.font = "500 " + size + "px " + HEAD; l1 += c.measureText("futures").width; } while (size > 120 && Math.max(l1, l2) > W - PAD * 2 + 30);
        y += size * .78;
        c.font = "italic 500 " + size + "px " + HEAD; c.fillText("our ", PAD - 8, y); var ox = c.measureText("our ").width;
        c.font = "500 " + size + "px " + HEAD; c.fillText("futures", PAD - 8 + ox, y);
        y += size * .92; c.font = "italic 500 " + size + "px " + HEAD; c.fillText("first.", PAD - 8, y);
        /* arrow and address along the bottom */
        var ay = H - 250; c.save(); c.shadowBlur = 0; c.strokeStyle = GOLD; c.lineWidth = 7; c.lineCap = "round"; c.lineJoin = "round";
        c.beginPath(); c.moveTo(PAD, ay); c.lineTo(PAD + 96, ay); c.moveTo(PAD + 62, ay - 32); c.lineTo(PAD + 96, ay); c.lineTo(PAD + 62, ay + 32); c.stroke(); c.restore();
        tag("ourfuturesfirst.org", W - PAD, ay + 12, true);
      } else {
        /* a soft shadow under every letter keeps it clear of the gold lines behind */
        c.shadowColor = "rgba(0,0,0,.65)"; c.shadowBlur = 28;

        /* The whole message (April, 2026-12-05): "AI is being developed too quickly. I call for our government to put" in cream, then
           "our futures first." large in gold. No "I signed" and no number: the letter is not out yet, so nobody has
           signed anything. The gold lines are as large as fits the picture's quiet area (back.width). */
        var wide = back.width || W - PAD * 2; y = back.top - (LINES === 3 ? 330 : 190);
        c.fillStyle = INK; c.font = "500 74px " + HEAD;
        wrap(c, "AI is being developed too\u00a0quickly.", wide).forEach(function (line) { c.fillText(line, PAD, y); y += 92; });
        y += 34;
        ["I call for our", "government to put"].forEach(function (line) { c.fillText(line, PAD, y); y += 92; }); /* always these two lines, so "put" is never left alone */
        /* "our futures first." on one line, all one weight (500). opt can still ask for one word per line or a heavier
           first letter on each word, for trying designs; never split two and one. */
        var bigLines = LINES === 1 ? ["our futures first."] : ["our", "futures", "first."]; size = 266;
        function bigWidth(line, draw, x, yy) {
          var w = 0;
          line.split(" ").forEach(function (word, wi) {
            if (wi) { c.font = "500 " + size + "px " + HEAD; w += c.measureText(" ").width; }
            c.font = HEAVY + " " + size + "px " + HEAD; if (draw) c.fillText(word[0], x + w, yy); w += c.measureText(word[0]).width;
            c.font = "500 " + size + "px " + HEAD; if (draw) c.fillText(word.slice(1), x + w, yy); w += c.measureText(word.slice(1)).width;
          });
          return w;
        }
        do { size -= 6; } while (size > 90 && Math.max.apply(null, bigLines.map(function (l) { return bigWidth(l); })) > wide + (LINES === 1 ? 0 : 60));
        /* three lines must also end clear of "Add your voice" at the bottom */
        if (LINES === 3) size = Math.min(size, Math.floor((H - 400 - y) / 2.42));
        y += size * .62;
        c.fillStyle = GOLD;
        bigLines.forEach(function (line) { bigWidth(line, true, PAD - 6, y); y += size * .9; });

        /* where to sign, along the bottom above the gold line */
        y = H - 300;
        c.font = "600 44px " + SANS; c.fillStyle = INK; c.fillText("Add your voice", PAD, y);
        c.font = "700 56px " + SANS; c.fillStyle = GOLD; c.fillText("ourfuturesfirst.org", PAD, y + 76);

      }

      return new Promise(function (done) { cv.toBlob(done, "image/png"); });
    });
  };
})();
