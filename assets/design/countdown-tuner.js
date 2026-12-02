/* Countdown tuner: a small corner panel for trying styles on the release countdown. Loaded only with ?cdtune in the
   address, so visitors never see it. It sets the --cd-* variables on .countdown (index.html); changes stay in this
   browser until Reset, and "Copy CSS" gives the line to paste into index.html's .countdown rule. */
(function(){
"use strict";
if(window.__ofpCdTune)return;window.__ofpCdTune=1;
var KEY="ofp-cdtune-v1",box=document.getElementById("countdown");if(!box)return;
box.hidden=false; /* show it while tuning, even with the switch off */

var FONTS=["(site heading)","Prata","Tenor Sans","EB Garamond","Playfair Display","Bodoni Moda","Italiana","Cormorant Garamond",
  "Bebas Neue","Oswald","Big Shoulders Display","Anton","League Spartan","Jost","Montserrat","Space Grotesk","IBM Plex Mono","DM Mono"];
/* [key, label, kind, default, min, max, step, unit] */
var C=[
  ["head","Also in the top bar","check",true],
  ["lineHex","Border colour","color","#D3993C"],["lineA","Border strength","range",55,0,100,1,"%"],["bw","Border width","range",1,0,6,1,"px"],
  ["tint","Gold wash","range",12,0,50,1,"%"],["glow","Glow","range",42,0,100,1,"%"],["speed","Glow speed","range",4,1,12,.5,"s"],
  ["font","Figure font","font","(site heading)"],["fig","Figure size","range",3.2,2,8,.1,"rem"],
  ["top","Figure top","color","#ECEAE0"],["bot","Figure bottom","color","#DFC08E"],["colon","Colons","color","#B98637"],
  ["label","Date and label","color","#D3993C"],["gap","Gap","range",16,0,60,1,"px"],["padx","Side padding","range",34,8,120,1,"px"],["pady","Top/bottom padding","range",22,8,90,1,"px"]];
var V={};try{V=JSON.parse(localStorage.getItem(KEY)||"{}")||{};}catch(x){V={};}
function val(k){var c=C.filter(function(c){return c[0]===k;})[0];return k in V?V[k]:c[3];}
function fontLink(f){if(!f||f==="(site heading)"||document.querySelector('link[data-cdf="'+f+'"]'))return;var l=document.createElement("link");l.rel="stylesheet";
  l.href="https://fonts.googleapis.com/css2?family="+encodeURIComponent(f).replace(/%20/g,"+")+":wght@400;500;600;700&display=swap";l.setAttribute("data-cdf",f);document.head.appendChild(l);}
/* only what was changed is written, so untouched values keep following the site's palette */
function vars(){var o={};
  if("lineHex" in V||"lineA" in V)o["--cd-line"]="color-mix(in srgb,"+val("lineHex")+" "+val("lineA")+"%,transparent)";
  var m={bw:"--cd-bw",tint:"--cd-tint",glow:"--cd-glow",speed:"--cd-speed",fig:"--cd-fig",top:"--cd-top",bot:"--cd-bot",colon:"--cd-colon",label:"--cd-label",gap:"--cd-gap",padx:"--cd-padx",pady:"--cd-pady"};
  Object.keys(m).forEach(function(k){if(!(k in V))return;var c=C.filter(function(c){return c[0]===k;})[0];o[m[k]]=V[k]+(c[7]||"");});
  if("font" in V&&V.font!=="(site heading)")o["--cd-font"]='"'+V.font+'",var(--head)';
  return o;}
function headOn(){return !!val("head");}
function apply(){["--cd-line","--cd-bw","--cd-tint","--cd-glow","--cd-speed","--cd-fig","--cd-top","--cd-bot","--cd-colon","--cd-label","--cd-gap","--cd-padx","--cd-pady","--cd-font"].forEach(function(p){box.style.removeProperty(p);});
  var o=vars();Object.keys(o).forEach(function(p){box.style.setProperty(p,o[p]);});fontLink(V.font);
  document.body.classList.toggle("cdhead",headOn());var top=document.getElementById("cdTop");if(top&&headOn())top.hidden=false;
  try{localStorage.setItem(KEY,JSON.stringify(V));}catch(x){}}

/* ---------- the panel ---------- */
var css=document.createElement("style");css.textContent=
  "#cdTune{position:fixed;right:16px;bottom:16px;z-index:60;width:280px;max-height:calc(100vh - 32px);overflow:auto;padding:14px 14px 12px;background:#141418;color:#ECEAE0;"+
  "border:1px solid rgba(255,255,255,.14);border-radius:10px;box-shadow:0 12px 40px rgba(0,0,0,.5);font:12px/1.35 system-ui,-apple-system,sans-serif}"+
  "#cdTune h4{margin:0 0 10px;font-size:11px;letter-spacing:.14em;text-transform:uppercase;color:#D3993C;display:flex;justify-content:space-between;align-items:center}"+
  "#cdTune h4 button{font:inherit;letter-spacing:0;text-transform:none;background:none;border:0;color:#999;cursor:pointer}"+
  "#cdTune label{display:grid;grid-template-columns:1fr auto;align-items:center;gap:4px 8px;margin:0 0 8px}"+
  "#cdTune label span{color:#BBB}#cdTune output{color:#888;font-variant-numeric:tabular-nums}"+
  "#cdTune input[type=range],#cdTune select{grid-column:1/-1;width:100%}#cdTune select{background:#1E1E24;color:#ECEAE0;border:1px solid #333;border-radius:4px;padding:4px}"+
  "#cdTune input[type=color]{width:34px;height:22px;padding:0;border:1px solid #333;border-radius:4px;background:none}"+
  "#cdTune .row{display:flex;gap:6px;margin-top:10px}#cdTune .row button{flex:1;font:inherit;padding:7px;border-radius:6px;border:1px solid #333;background:#1E1E24;color:#ECEAE0;cursor:pointer}"+
  "#cdTune .row button:first-child{background:#9E1A1A;border-color:#9E1A1A}#cdTune .msg{margin:8px 0 0;color:#8C8;min-height:1em}"+
  "#cdTune.min>*:not(h4){display:none}";
document.head.appendChild(css);
var p=document.createElement("div");p.id="cdTune";
var h=document.createElement("h4");h.innerHTML="Countdown tuner <span><button type='button' data-a='jump'>Show</button> <button type='button' data-a='min'>&minus;</button></span>";p.appendChild(h);
C.forEach(function(c){var l=document.createElement("label"),t=document.createElement("span");t.textContent=c[1];l.appendChild(t);var inp;
  if(c[2]==="color"){inp=document.createElement("input");inp.type="color";inp.value=val(c[0]);l.appendChild(inp);}
  else if(c[2]==="check"){inp=document.createElement("input");inp.type="checkbox";inp.checked=!!val(c[0]);l.appendChild(inp);}
  else if(c[2]==="font"){var o=document.createElement("output");l.appendChild(o);inp=document.createElement("select");
    FONTS.forEach(function(f){var op=document.createElement("option");op.value=op.textContent=f;inp.appendChild(op);});inp.value=val(c[0]);l.appendChild(inp);}
  else{var out=document.createElement("output");out.textContent=val(c[0])+c[7];l.appendChild(out);inp=document.createElement("input");inp.type="range";
    inp.min=c[4];inp.max=c[5];inp.step=c[6];inp.value=val(c[0]);l.appendChild(inp);}
  inp.addEventListener("input",function(){V[c[0]]=c[2]==="range"?+inp.value:c[2]==="check"?inp.checked:inp.value;if(out)out.textContent=inp.value+c[7];apply();});
  p.appendChild(l);});
var row=document.createElement("div");row.className="row";row.innerHTML="<button type='button' data-a='copy'>Copy CSS</button><button type='button' data-a='reset'>Reset</button>";p.appendChild(row);
var msg=document.createElement("p");msg.className="msg";p.appendChild(msg);
p.addEventListener("click",function(e){var a=e.target.getAttribute&&e.target.getAttribute("data-a");if(!a)return;
  if(a==="min")p.classList.toggle("min");
  if(a==="jump")box.scrollIntoView({block:"center",behavior:"smooth"});
  if(a==="reset"){V={};try{localStorage.removeItem(KEY);}catch(x){}apply();location.reload();}
  if(a==="copy"){var o=vars(),txt=(Object.keys(o).length?".countdown{"+Object.keys(o).map(function(k){return k+":"+o[k];}).join(";")+"}":"/* countdown styles unchanged */")+(headOn()?"":"\n/* hide the top-bar countdown (remove body.cdhead) */");
    var done=function(){msg.textContent="Copied. Paste it to Claude or into index.html.";};
    try{navigator.clipboard.writeText(txt).then(done,function(){msg.textContent=txt;});}catch(x){msg.textContent=txt;}}});
document.body.appendChild(p);apply();
})();
