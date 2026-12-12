/* How the results are drawn, and the panel for changing it.
   This file now runs for every visitor: it redraws the poll results and the "Who has signed up" charts in the design
   April chose (DEF below; since 2026-12-12 each question is one stacked bar, one question a row; the who charts as one stacked bar with
   the number of people). The colours themselves are in index.html (--c1 to --c9).
   With ?restune in the address it also shows a corner panel for trying other looks: which questions show and in what
   order, how many sit in a row, how each is drawn, the colours (site, ramps, popular Coolors palettes, or pasted), and
   the who charts. Panel changes stay in that browser until Reset; "Copy settings" gives the text to paste to Claude so
   it can be made the real design (by editing DEF). Visitors never see the panel and nothing they do is stored. */
(function(){
"use strict";
if(window.__ofpResTune)return;window.__ofpResTune=1;
var PANEL=/[?&]restune\b/.test(location.search),DEF={style:"stacked",cols:1,bar:27,who:{style:"stacked",nums:"count",majors:5}};
var KEY="ofp-restune-v1",grid=document.getElementById("resGrid"),QS=[];if(!grid)return;
/* the questions are read from the cards the page drew: q1 is the first question on the page, and so on */
function readQs(){QS=Array.prototype.map.call(grid.children,function(c,i){var t=(c.querySelector("h3")||{}).textContent||"";return {id:"q"+(i+1),s:"Q"+(i+1),q:t};});}
/* show the section while tuning, even with its switch off */
if(PANEL)["resSection","resPart","whoPart"].forEach(function(id){var e=document.getElementById(id);if(e)e.hidden=false;});

var V={};if(PANEL){try{V=JSON.parse(localStorage.getItem(KEY)||"{}")||{};}catch(x){V={};}}
/* what the panel set, else the chosen design, else the given fallback */
function get(k,d){return k in V?V[k]:k in DEF?(typeof DEF[k]==="object"?JSON.parse(JSON.stringify(DEF[k])):DEF[k]):d;}
function save(){if(!PANEL)return;try{localStorage.setItem(KEY,JSON.stringify(V));}catch(x){}}
var STYLES=[["stacked","Stacked bar"],["bars","Bar per answer"],["donut","Ring"],["top","Top answer, big"]];

/* ---------- colours ---------- */
function rgb(h){return [1,3,5].map(function(i){return parseInt(h.slice(i,i+2),16);});}
function hex(c){return "#"+c.map(function(v){return Math.round(Math.max(0,Math.min(255,v))).toString(16).padStart(2,"0");}).join("").toUpperCase();}
function mix(a,b,t){var x=rgb(a),y=rgb(b);return hex(x.map(function(v,i){return v+(y[i]-v)*t;}));}
function lum(h){var c=rgb(h).map(function(v){v/=255;return v<=.03928?v/12.92:Math.pow((v+.055)/1.055,2.4);});return .2126*c[0]+.7152*c[1]+.0722*c[2];}
function contrast(a,b){var x=lum(a),y=lum(b);return (Math.max(x,y)+.05)/(Math.min(x,y)+.05);}
function hexes(s){return (String(s).match(/[0-9a-f]{6}/gi)||[]).map(function(x){return "#"+x.toUpperCase();});}
function cssHex(name){var v=getComputedStyle(document.documentElement).getPropertyValue(name).trim();return /^#[0-9a-f]{6}$/i.test(v)?v.toUpperCase():null;}
var BG=cssHex("--bg")||"#0C0C0E",INK=cssHex("--ink")||"#ECEAE0";
function ramp(base){return [base,mix(base,INK,.38),mix(base,BG,.45),mix(base,BG,.7)];}
var RAMPS=[["Site colours",""],["Burgundy ramp",ramp("#9E1A1A").join("-")],["Gold ramp",ramp("#D3993C").join("-")],["Cream ramp",ramp("#ECE3CF").join("-")],
  ["Burgundy to gold",["#9E1A1A","#C2603A","#D3993C","#E8C48A"].join("-")],["Warm to cool",["#9E1A1A","#D9776B","#8A8478","#4F6D7A"].join("-")]];
/* nine colours from whatever was chosen: its own first, then softened repeats; text on the first four picked for contrast */
function chartVars(list){var cs=list.filter(function(c){return contrast(c,BG)>=1.35;});if(cs.length<2)cs=list.slice();
  if(get("sort",false))cs.sort(function(a,b){return lum(b)-lum(a);});
  if(get("rev",false))cs.reverse();
  var out=cs.slice(0,9),k=0;while(out.length<9){out.push(mix(cs[k%cs.length],k%2?INK:BG,.45));k++;}
  var t={};out.forEach(function(c,i){t["--c"+(i+1)]=c;if(i<4)t["--con"+(i+1)]=contrast("#FFFFFF",c)>=contrast("#141416",c)?"#FFFFFF":"#141416";});
  return t;}
var ALLV=[1,2,3,4,5,6,7,8,9].map(function(n){return "--c"+n;}).concat([1,2,3,4].map(function(n){return "--con"+n;}));
function paint(){var root=document.documentElement,list=hexes(get("pal",""));
  ALLV.forEach(function(k){root.style.removeProperty(k);});
  if(list.length>=2){var t=chartVars(list);Object.keys(t).forEach(function(k){root.style.setProperty(k,t[k]);});}}

/* ---------- layout and the other ways of drawing a question ---------- */
var css=document.createElement("style");document.head.appendChild(css);
var cards=Array.prototype.slice.call(grid.children);
function order(){var o=get("order",null),ids=QS.map(function(q){return q.id;});
  if(!o||o.length!==ids.length||o.some(function(i){return ids.indexOf(i)<0;}))o=ids;return o;}
var NS="http://www.w3.org/2000/svg";
function el(tag,cls,text){var e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e;}
function rowsOf(card){return Array.prototype.map.call(card.querySelectorAll(":scope > .legend li"),function(li){
  var sw=li.querySelector("i"),b=li.querySelector("b");return {name:(li.querySelector(".nm")||{}).textContent||"",pct:parseInt(b?b.textContent:"0",10)||0,col:sw?sw.style.background:"var(--c1)",mine:li.classList.contains("mine")};});}
function drawAlt(card,style){var old=card.querySelector(":scope > .rt-alt");if(old)old.remove();card.classList.toggle("rt-on",style!=="stacked");
  if(style==="stacked")return;var rows=rowsOf(card),box=el("div","rt-alt rt-"+style),any=rows.some(function(r){return r.pct>0;});
  if(!any){box.appendChild(el("p","rt-none","No answers yet."));card.appendChild(box);return;}
  if(style==="bars"){rows.forEach(function(r){var w=el("div","rt-row"),top=el("div","rt-lab");top.appendChild(el("span",null,r.name+(r.mine?" (you)":"")));top.appendChild(el("b",null,r.pct+"%"));
    var tr=el("div","rt-track"),f=el("i");f.style.width=r.pct+"%";f.style.background=r.col;tr.appendChild(f);w.appendChild(top);w.appendChild(tr);box.appendChild(w);});}
  if(style==="donut"){var svg=document.createElementNS(NS,"svg"),RAD=.8,C=2*Math.PI*RAD,at=0,tot=rows.reduce(function(a,r){return a+r.pct;},0)||1,lg=el("ul","rt-key");
    svg.setAttribute("viewBox","-1 -1 2 2");svg.setAttribute("class","rt-ring");
    rows.forEach(function(r){var f=r.pct/tot;if(r.pct>0){var c=document.createElementNS(NS,"circle");c.setAttribute("r",RAD);c.style.stroke=r.col;
        c.setAttribute("stroke-dasharray",Math.max(.001,f*C).toFixed(4)+" "+C.toFixed(4));c.setAttribute("stroke-dashoffset",(-at*C).toFixed(4));svg.appendChild(c);at+=f;}
      var li=el("li"),sw=el("i");sw.style.background=r.col;li.appendChild(sw);li.appendChild(el("span",null,r.name+(r.mine?" (you)":"")));li.appendChild(el("b",null,r.pct+"%"));lg.appendChild(li);});
    box.appendChild(svg);box.appendChild(lg);}
  if(style==="top"){var best=rows.slice().sort(function(a,b){return b.pct-a.pct;})[0],big=el("div","rt-big"),n=el("b",null,best.pct+"%");n.style.color=best.col;
    big.appendChild(n);big.appendChild(el("span",null,best.name));box.appendChild(big);
    var rest=el("ul","rt-key");rows.forEach(function(r){if(r===best)return;var li=el("li"),sw=el("i");sw.style.background=r.col;li.appendChild(sw);li.appendChild(el("span",null,r.name));li.appendChild(el("b",null,r.pct+"%"));rest.appendChild(li);});
    box.appendChild(rest);}
  card.appendChild(box);}
var watching=null;
function layout(){if(watching)watching.disconnect();
  var hide=get("hide",{}),ord=order(),cols=get("cols",3),bar=get("bar",22),style=get("style","stacked"),per=get("per",{});
  QS.forEach(function(q,i){var c=cards[i];if(!c)return;c.style.order=ord.indexOf(q.id);c.style.display=hide[q.id]?"none":"";drawAlt(c,per[q.id]||style);});
  css.textContent="@media (min-width:921px){#resGrid .rcard{grid-column:span "+(6/cols)+"}}"+
    "#resGrid .sbar{height:"+bar+"px}#resGrid .sbar div{line-height:"+bar+"px}"+
    "#resGrid .rcard.rt-on>.sbar,#resGrid .rcard.rt-on>.legend{display:none}"+
    ".piebox.rt-whoalt{display:block}.piebox.rt-whoalt>.ring,.piebox.rt-whoalt>.legend{display:none}.rt-who{margin-top:4px}.rt-stack{display:flex;gap:2px;height:"+bar+"px;margin-bottom:12px;border-radius:3px;overflow:hidden}.rt-stack i{flex-basis:0;min-width:3px}.legend.col b{white-space:nowrap}"+
    ".rt-alt{margin-top:14px}.rt-none{margin:0;color:var(--mute);font-size:.875rem}"+
    ".rt-row{margin-bottom:10px}.rt-lab{display:flex;justify-content:space-between;gap:12px;font-size:.8125rem;margin-bottom:4px}.rt-lab b{font-family:var(--sans);font-weight:600;font-variant-numeric:lining-nums tabular-nums}"+
    ".rt-track{height:"+Math.max(4,Math.round(bar*.45))+"px;background:var(--inset);border-radius:3px;overflow:hidden}.rt-track i{display:block;height:100%;border-radius:3px;transition:width .4s}"+
    ".rt-donut{display:grid;grid-template-columns:120px minmax(0,1fr);gap:18px;align-items:center}.rt-ring{width:120px;height:120px;transform:rotate(-90deg)}.rt-ring circle{fill:none;stroke-width:.36}"+
    ".rt-key{list-style:none;margin:0;padding:0;display:grid;gap:6px}.rt-key li{display:flex;align-items:baseline;gap:6px;font-size:.75rem}.rt-key i{flex:none;width:7px;height:7px;align-self:center}.rt-key b{margin-left:auto;padding-left:8px;font-family:var(--sans);font-weight:600;font-size:.8125rem;font-variant-numeric:lining-nums tabular-nums}"+
    ".rt-big{display:flex;align-items:baseline;gap:12px;margin-bottom:12px}.rt-big b{font-family:var(--head);font-weight:var(--hw);font-size:3.2rem;line-height:1;font-variant-numeric:lining-nums}.rt-big span{font-size:1rem}";
  /* the page refreshes the numbers by itself: redraw the alternative views when it does */
  watching=new MutationObserver(function(){clearTimeout(layout.t);layout.t=setTimeout(layout,60);});
  QS.forEach(function(q,i){var lg=cards[i]&&cards[i].querySelector(":scope > .legend");if(lg)watching.observe(lg,{subtree:true,childList:true,characterData:true,attributes:true,attributeFilter:["class"]});});}
/* "Who has signed up": which of its three charts show, whether the leftover shares ("Not given", "Other or not given")
   are drawn, and how many majors are named. The page reads window.OFF_RESTUNE when it draws them. */
function who(){var w=get("who",{});window.OFF_RESTUNE={noYearRest:!!w.noYearRest,noMajorRest:!!w.noMajorRest,majors:w.majors||5};
  var part=document.getElementById("whoPart");if(part&&PANEL)part.hidden=!!w.off; /* visitors: the page's own switch decides */
  [["dRole","noRole"],["dYear","noYear"],["dMajor","noMajor"]].forEach(function(a){var e=document.getElementById(a[0]);if(e&&e.parentNode)e.parentNode.style.display=w[a[1]]?"none":"";});
  if(window.redrawWho)window.redrawWho();dressWho();}
/* the three "who" charts: numbers beside each share (percent, count of people, or both), and other ways to draw them
   (the page's ring, a bar per group, or one stacked bar). Counts are read from each row's tooltip, which the page writes. */
var WHOSTYLES=[["ring","Ring"],["bars","Bar per group"],["stacked","Stacked bar"]],whoWatch=null;
function dressWho(){var w=get("who",{}),nums=w.nums||"pct",style=w.style||"ring",host=document.querySelector("#whoPart .where");if(!host)return;
  if(whoWatch)whoWatch.disconnect();
  ["dRole","dYear","dMajor"].forEach(function(id){var box=document.getElementById(id);if(!box)return;
    var old=box.querySelector(".rt-who");if(old)old.remove();
    var lis=box.querySelectorAll(":scope > .legend li"),rows=Array.prototype.map.call(lis,function(li){var b=li.querySelector("b"),m=/\(([\d,]+) /.exec(li.title||""),sw=li.querySelector("i");
      if(b&&!b.hasAttribute("data-pct"))b.setAttribute("data-pct",b.textContent);
      var pct=parseInt(b?b.getAttribute("data-pct"):"0",10)||0,n=m?m[1]:"";
      var lab=nums==="count"&&n?n:nums==="both"&&n?n+" \u00b7 "+pct+"%":pct+"%";if(b)b.textContent=lab;
      return {name:(li.querySelector(".nm")||{}).textContent||"",pct:pct,lab:lab,col:sw?sw.style.background:"var(--c1)"};});
    box.classList.toggle("rt-whoalt",style!=="ring"&&rows.length>0);if(style==="ring"||!rows.length)return;
    var alt=el("div","rt-who rt-alt");
    if(style==="bars")rows.forEach(function(r){var x=el("div","rt-row"),top=el("div","rt-lab");top.appendChild(el("span",null,r.name));top.appendChild(el("b",null,r.lab));
      var tr=el("div","rt-track"),f=el("i");f.style.width=r.pct+"%";f.style.background=r.col;tr.appendChild(f);x.appendChild(top);x.appendChild(tr);alt.appendChild(x);});
    if(style==="stacked"){var bar=el("div","rt-stack"),key=el("ul","rt-key");rows.forEach(function(r){var sg=el("i");sg.style.flexGrow=r.pct;sg.style.background=r.col;sg.title=r.name+" "+r.lab;if(r.pct>0)bar.appendChild(sg);
        var li=el("li"),sw=el("i");sw.style.background=r.col;li.appendChild(sw);li.appendChild(el("span",null,r.name));li.appendChild(el("b",null,r.lab));key.appendChild(li);});
      alt.appendChild(bar);alt.appendChild(key);}
    box.appendChild(alt);});
  /* the page redraws these when new sign-ups arrive: dress them again when it does */
  whoWatch=new MutationObserver(function(){clearTimeout(dressWho.t);dressWho.t=setTimeout(dressWho,60);});
  whoWatch.observe(host,{subtree:true,childList:true});}
function apply(){save();paint();layout();who();}

/* ---------- the panel ---------- */
var p=document.createElement("div");p.id="rtune";
var st=document.createElement("style");st.textContent=
  "#rtune{position:fixed;right:14px;bottom:14px;z-index:60;width:350px;max-height:86vh;overflow:auto;background:#17171A;color:#ECEAE0;border:1px solid #3A3A40;border-radius:10px;box-shadow:0 12px 40px rgba(0,0,0,.6);font:13px/1.4 system-ui,sans-serif;padding:12px 14px 14px}"+
  "#rtune.min{width:auto;padding:8px 12px}#rtune.min>:not(.hd){display:none}"+
  "#rtune .hd{display:flex;justify-content:space-between;align-items:center;gap:10px;font-weight:600}#rtune .hd span{cursor:pointer;color:#D3993C;font-weight:400;margin-left:8px}"+
  "#rtune h4{margin:14px 0 6px;font:600 11px/1 system-ui;letter-spacing:.1em;text-transform:uppercase;color:#9A968C}"+
  "#rtune label{display:flex;align-items:center;gap:8px;margin:5px 0}#rtune select,#rtune input[type=text]{flex:1;min-width:0;background:#0C0C0E;color:inherit;border:1px solid #3A3A40;border-radius:5px;padding:5px 6px;font:inherit}"+
  "#rtune input[type=range]{flex:1}#rtune .q{display:grid;grid-template-columns:auto minmax(0,1fr) 84px auto auto;gap:6px;align-items:center;margin:4px 0}#rtune .q span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}#rtune .q select{padding:3px 4px;font-size:12px}"+
  "#rtune button{background:#232327;color:inherit;border:1px solid #3A3A40;border-radius:5px;padding:4px 8px;font:inherit;cursor:pointer}#rtune button:hover{border-color:#D3993C}"+
  "#rtune .pals{max-height:190px;overflow:auto;border:1px solid #2A2A2E;border-radius:6px;margin-top:6px}#rtune .pal{display:grid;grid-template-columns:96px minmax(0,1fr);gap:8px;align-items:center;padding:5px 7px;cursor:pointer;font-size:12px}"+
  "#rtune .pal:hover{background:#232327}#rtune .pal.on{background:#2B2218}#rtune .sw{display:flex;height:14px;border-radius:3px;overflow:hidden}#rtune .sw i{flex:1}#rtune .pal span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}"+
  "#rtune .row{display:flex;gap:8px;margin-top:12px}#rtune .msg{margin:8px 0 0;color:#9A968C;font-size:12px;word-break:break-word}#rtune small{color:#9A968C}";
document.head.appendChild(st);
function h(tag,html){var e=document.createElement(tag);if(html!=null)e.innerHTML=html;return e;}
function opts(list,cur){return list.map(function(o){return "<option value='"+o[0]+"'"+(o[0]===cur?" selected":"")+">"+o[1]+"</option>";}).join("");}
function build(){p.innerHTML="";
  var hd=h("div","Results design<span><span data-a='jump'>Show</span><span data-a='min'>Hide</span></span>");hd.className="hd";p.appendChild(hd);
  /* how it's drawn */
  p.appendChild(h("h4","How results are shown"));
  var l=h("label","Style <select data-k='style'>"+opts(STYLES,get("style","stacked"))+"</select>");p.appendChild(l);
  l=h("label","Per row <select data-k='cols'>"+opts([[1,"1 across"],[2,"2 across"],[3,"3 across"]],get("cols",3))+"</select>");p.appendChild(l);
  l=h("label","Bar height <input type='range' data-k='bar' min='8' max='48' step='1' value='"+get("bar",22)+"'><small>"+get("bar",22)+"px</small>");p.appendChild(l);
  /* which questions */
  p.appendChild(h("h4","Questions (tick to show, arrows to reorder)"));
  var ord=order(),hide=get("hide",{}),per=get("per",{});
  ord.forEach(function(id,ix){var q=QS.filter(function(q){return q.id===id;})[0],r=h("div");r.className="q";
    r.innerHTML="<input type='checkbox' data-q='"+id+"'"+(hide[id]?"":" checked")+"><span title=\""+q.q.replace(/"/g,"&quot;")+"\">"+q.s+": "+q.q+"</span>"+
      "<select data-per='"+id+"'>"+opts([["","(style above)"]].concat(STYLES),per[id]||"")+"</select>"+
      "<button type='button' data-up='"+ix+"'"+(ix?"":" disabled")+">&uarr;</button><button type='button' data-dn='"+ix+"'"+(ix<ord.length-1?"":" disabled")+">&darr;</button>";p.appendChild(r);});
  /* who has signed up */
  p.appendChild(h("h4","Who has signed up"));var w=get("who",{});
  function wc(k,text,inv){return "<label><input type='checkbox' data-w='"+k+"'"+((inv?!w[k]:w[k])?" checked":"")+(inv?" data-inv='1'":"")+"> "+text+"</label>";}
  var wb=h("div",wc("off","Show this section",1)+wc("noRole","Role chart",1)+wc("noYear","Undergraduate year chart",1)+wc("noMajor","Majors chart",1)+
    wc("noYearRest","Show \u201CNot given\u201D in years",1)+wc("noMajorRest","Show \u201COther or not given\u201D in majors",1)+
    "<label>Drawn as <select data-ws='style'>"+opts(WHOSTYLES,w.style||"ring")+"</select></label>"+
    "<label>Numbers <select data-ws='nums'>"+opts([["pct","Percent"],["count","People"],["both","People and percent"]],w.nums||"pct")+"</select></label>"+
    "<label>Majors named <input type='range' data-w='majors' min='3' max='8' step='1' value='"+(w.majors||5)+"'><small>"+(w.majors||5)+"</small></label>");p.appendChild(wb);
  /* colours */
  p.appendChild(h("h4","Colours"));
  l=h("label","<input type='checkbox' data-k='sort'"+(get("sort",false)?" checked":"")+"> Light to dark <input type='checkbox' data-k='rev'"+(get("rev",false)?" checked":"")+"> Reverse");p.appendChild(l);
  l=h("label","<input type='text' data-k='paste' placeholder='Paste a coolors.co link or hex codes'>");p.appendChild(l);
  var box=h("div");box.className="pals";var cur=get("pal",""),all=RAMPS.concat((window.OFF_COOLORS||[]));
  all.forEach(function(a){var d=h("div"),hs=hexes(a[1]);d.className="pal"+(a[1]===cur?" on":"");d.setAttribute("data-pal",a[1]);
    d.innerHTML="<div class='sw'>"+(hs.length?hs:["#9E1A1A","#D3993C","#ECE3CF","#D9776B"]).map(function(c){return "<i style='background:"+c+"'></i>";}).join("")+"</div><span>"+a[0]+"</span>";box.appendChild(d);});
  p.appendChild(box);
  var row=h("div","<button type='button' data-a='copy'>Copy settings</button><button type='button' data-a='reset'>Reset</button>");row.className="row";p.appendChild(row);
  var m=h("p");m.className="msg";p.appendChild(m);}
function summary(){var ord=order(),hide=get("hide",{}),per=get("per",{}),list=hexes(get("pal","")),t=list.length>=2?chartVars(list):null;
  return "Results design\n- style: "+get("style","stacked")+"\n- per row: "+get("cols",3)+"\n- bar height: "+get("bar",22)+"px\n- questions, in order: "+
    ord.filter(function(i){return !hide[i];}).map(function(i){var q=QS.filter(function(q){return q.id===i;})[0];return "\n    "+i+" \u201C"+q.q+"\u201D"+(per[i]?" ("+per[i]+")":"");}).join("")+
    (ord.some(function(i){return hide[i];})?"\n- hidden: "+ord.filter(function(i){return hide[i];}).join(", "):"")+
    "\n- who has signed up: "+JSON.stringify(get("who",{}))+"\n- colours: "+(t?Object.keys(t).map(function(k){return k+":"+t[k];}).join(";"):"site colours (unchanged)");}
p.addEventListener("change",function(e){var t=e.target,k=t.getAttribute("data-k");
  if(t.hasAttribute("data-ws")){V.who=get("who",{});V.who[t.getAttribute("data-ws")]=t.value;apply();return;}
  if(t.hasAttribute("data-w")&&t.type==="checkbox"){V.who=get("who",{});var on=t.hasAttribute("data-inv")?!t.checked:t.checked;if(on)V.who[t.getAttribute("data-w")]=1;else delete V.who[t.getAttribute("data-w")];apply();return;}
  if(k==="style")V.style=t.value;if(k==="cols")V.cols=+t.value;if(k==="sort"||k==="rev")V[k]=t.checked;
  if(k==="paste"){var hs=hexes(t.value);if(hs.length>=2){V.pal=hs.join("-");apply();build();}else p.querySelector(".msg").textContent="That needs at least two hex colours.";return;}
  if(t.hasAttribute("data-q")){V.hide=get("hide",{});if(t.checked)delete V.hide[t.getAttribute("data-q")];else V.hide[t.getAttribute("data-q")]=1;}
  if(t.hasAttribute("data-per")){V.per=get("per",{});if(t.value)V.per[t.getAttribute("data-per")]=t.value;else delete V.per[t.getAttribute("data-per")];}
  apply();});
p.addEventListener("input",function(e){var t=e.target;if(t.getAttribute("data-w")==="majors"){V.who=get("who",{});V.who.majors=+t.value;t.nextElementSibling.textContent=t.value;apply();return;}if(t.getAttribute("data-k")==="bar"){V.bar=+t.value;t.nextElementSibling.textContent=t.value+"px";apply();}});
p.addEventListener("click",function(e){var t=e.target,a=t.getAttribute&&t.getAttribute("data-a"),pal=t.closest&&t.closest("[data-pal]");
  if(pal){V.pal=pal.getAttribute("data-pal");apply();Array.prototype.forEach.call(p.querySelectorAll(".pal"),function(d){d.classList.toggle("on",d===pal);});return;}
  if(t.hasAttribute&&(t.hasAttribute("data-up")||t.hasAttribute("data-dn"))){var o=order().slice(),i=+(t.getAttribute("data-up")||t.getAttribute("data-dn")),j=t.hasAttribute("data-up")?i-1:i+1,x=o[i];o[i]=o[j];o[j]=x;V.order=o;apply();build();return;}
  if(a==="min")p.classList.toggle("min");
  if(a==="jump")document.getElementById("resSection").scrollIntoView({block:"start",behavior:"smooth"});
  if(a==="reset"){V={};try{localStorage.removeItem(KEY);}catch(x){}location.reload();}
  if(a==="copy"){var txt=summary(),m=p.querySelector(".msg"),done=function(){m.textContent="Copied. Paste it to Claude to make it the real design.";};
    try{navigator.clipboard.writeText(txt).then(done,function(){m.textContent=txt;});}catch(x){m.textContent=txt;}}});
function start(){if(PANEL){build();document.body.appendChild(p);}paint();layout();who();}
/* the page fills the cards a moment after it loads */
if(grid.children.length){cards=Array.prototype.slice.call(grid.children);readQs();start();}
else{var wait=setInterval(function(){if(grid.children.length){clearInterval(wait);cards=Array.prototype.slice.call(grid.children);readQs();start();}},200);}
})();
