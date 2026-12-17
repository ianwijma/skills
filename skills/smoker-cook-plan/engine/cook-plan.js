/* Cook plan engine. Reads all content from window.COOK (see example.cook.js). Do not put cook content in here. */
(function () {
  var C = window.COOK || {};
  var $ = function (id) { return document.getElementById(id); };
  var pad2 = function (n) { return String(n).padStart(2, "0"); };
  var kg = function (w) { return (Math.round(w * 10) / 10).toString(); };
  var r5 = function (m) { return Math.round(m / 5) * 5; };

  // ---------- Page shell: the whole body is built from COOK ----------
  document.title = C.pageTitle || C.title || "Cook plan";
  var meta = document.querySelector('meta[name="claude:search"]');
  if (meta && C.search) meta.setAttribute("content", C.search);

  // fx fills the tokens ({kg}, {dur:id}, ...) in every text. render() sets it for the current weight; the text blocks are rebuilt on each render.
  var fx = function (s) { return s; };
  var lis = function (lines) { return (lines || []).map(function (l) { return "<li>" + fx(l) + "</li>"; }).join(""); };
  var cards = function (list) {
    return (list || []).map(function (c) {
      return '<div class="card"><h3>' + fx(c.title) + "</h3><ul>" + lis(c.lines) + "</ul>" + (c.why ? '<p class="why"><b>Why:</b> ' + fx(c.why) + "</p>" : "") + "</div>";
    }).join("");
  };
  var section = function (sec, cls) {
    if (!sec) return "";
    return "<section" + (cls ? ' class="' + cls + '"' : "") + '><div><span class="eyebrow">' + fx(sec.eyebrow || "") + "</span><h2>" + fx(sec.title) + '</h2></div><div class="grid">' + cards(sec.cards) + "</div></section>";
  };
  var Wc = C.weight || { label: "Weight", min: 1, max: 20, step: 0.1 };
  var D = C.defaults || {};
  var DEF = { planFrom: D.planFrom || "eat", grillOnTime: D.grillOnTime || "06:00", eatTime: D.eatTime || "16:30", weightKg: String(C.weightKg || D.weightKg || D.roastWeightKg || 5) };
  var PT = C.probeTargets;
  // The probe section always renders. Without COOK.probes: 1 MEATER in the centre of a slab.
  var PR = C.probes || { eyebrow: "Before you start", shape: "slab", onSpit: false,
    hint: "Push the probe into the thickest part, clear of bone, handle out.", points: [{ type: "meater", label: "Centre (decides)", at: 0.5, angle: 0 }] };
  var slot = function (id) { return '<div class="slot" id="slot_' + id + '"></div>'; };

  $("root").innerHTML =
    '<div class="wrap">' +
    '<div class="hero">' +
      (C.hero ? '<div class="hero-img" id="heroImg" role="img" aria-label="' + (C.heroAlt || "") + '"></div>' : "") +
      '<canvas class="smoke" id="smoke" aria-hidden="true"></canvas>' +
      '<i class="fr fr-top" aria-hidden="true"></i><i class="fr fr-trim" aria-hidden="true"></i><i class="fr fr-slab" aria-hidden="true"></i>' +
      '<header><span class="eyebrow">' + (C.eyebrow || "") + "</span><h1>" + C.title + '</h1><p id="intro"></p></header>' +
    "</div>" +
    '<div class="settings" id="settings"><div class="row">' +
      '<div class="field full"><span class="lbl">Plan by</span><div class="seg" role="group" aria-label="Plan by">' +
        '<button type="button" id="modeStart" data-mode="start" aria-pressed="false">Grill start</button>' +
        '<button type="button" id="modeEat" data-mode="eat" aria-pressed="true">Serve time</button></div></div>' +
      '<div class="field"><span class="lbl" id="clockLabel">Turn on grill at</span><div class="timepick" role="group" aria-labelledby="clockLabel">' +
        '<select id="clockHour" aria-label="Hour, 24-hour clock"></select><span class="colon" aria-hidden="true">:</span><select id="clockMin" aria-label="Minute"></select></div></div>' +
      '<div class="field"><label for="weight">' + Wc.label + '</label><div class="unit"><input type="number" id="weight" min="' + Wc.min + '" max="' + Wc.max + '" step="' + Wc.step + '" value="' + DEF.weightKg + '" inputmode="decimal"><span>kg</span></div></div>' +
    '</div><p class="hint" id="hint"></p>' +
    '<div class="sharebar"><button type="button" class="share" id="share">🔗 Copy share link</button><span class="sharemsg" id="shareMsg" role="status"></span>' +
      '<input type="text" class="sharebox" id="shareBox" readonly hidden aria-label="Share link"></div></div>' +
    '<div class="summary" id="summary"></div>' +
    slot("check") + slot("prep") + slot("probes") +
    '<section><div><span class="eyebrow">Time since grill start</span><h2>The Cook</h2></div>' +
      '<div class="legend"><span><i class="c"></i>Do this</span><span><i class="w"></i>Check this</span></div>' +
      (C.timelineHint ? '<p class="hint" id="tlHint"></p>' : "") + '<ol class="timeline" id="timeline"></ol></section>' +
    '<section><div><span class="eyebrow">Other start times</span><h2>Example schedules</h2></div><div class="examples" id="examples"></div>' +
      (C.examplesNote ? '<p class="hint" id="exNote"></p>' : "") + "</section>" +
    slot("targets") + slot("setup") + slot("tips") + slot("rule") +
    "</div>";
  if (C.hero) $("heroImg").style.backgroundImage = 'url("' + C.hero + '")';

  // ---------- 24-hour time control ----------
  var state = { mode: "eat", grillOnTime: DEF.grillOnTime, eatTime: DEF.eatTime };
  var hourSel = $("clockHour"), minSel = $("clockMin");
  for (var hh0 = 0; hh0 < 24; hh0++) hourSel.add(new Option(pad2(hh0), pad2(hh0)));
  for (var mm0 = 0; mm0 < 60; mm0 += 5) minSel.add(new Option(pad2(mm0), pad2(mm0)));
  var validTime = function (v) { return /^([01]\d|2[0-3]):[0-5]\d$/.test(v || ""); };
  function setTime(v) {
    if (!validTime(v)) return;
    hourSel.value = v.slice(0, 2);
    if (![].some.call(minSel.options, function (o) { return o.value === v.slice(3); })) {
      var opt = new Option(v.slice(3), v.slice(3)), placed = false;
      for (var i = 0; i < minSel.options.length; i++) if (+minSel.options[i].value > +v.slice(3)) { minSel.add(opt, i); placed = true; break; }
      if (!placed) minSel.add(opt);
    }
    minSel.value = v.slice(3);
  }
  var getTime = function () { return hourSel.value + ":" + minSel.value; };

  // ---------- Settings: URL first, then pa.data, then the defaults. Query names are spelled out in full. ----------
  // The page runs in a sandbox where localStorage throws, so the saved copy lives in pa.data (key settings:last).
  var DATA_KEY = "settings:last", hasData = !!(window.pa && window.pa.data), dataReady = !hasData, saved = null, params = new URLSearchParams(location.search);
  // old = the old name of a setting (roastWeightKg), still read from links and saved data made before the rename.
  var pick = function (name, ok, old) {
    var q = params.get(name); if (q === null && old) q = params.get(old);
    if (q !== null && ok(q)) return q;
    var v = saved && (saved[name] != null ? saved[name] : old && saved[old]); if (v != null && ok(String(v))) return String(v);
    return DEF[name];
  };
  function applySettings() {
    state.mode = pick("planFrom", function (v) { return v === "grillOn" || v === "eat"; }) === "eat" ? "eat" : "start";
    state.grillOnTime = pick("grillOnTime", validTime);
    state.eatTime = pick("eatTime", validTime);
    $("weight").value = pick("weightKg", function (v) { return isFinite(parseFloat(v)) && parseFloat(v) >= Wc.min && parseFloat(v) <= Wc.max; }, "roastWeightKg");
    setTime(state.mode === "eat" ? state.eatTime : state.grillOnTime);
  }
  applySettings();

  // Share link: the page sits in a frame, so the link is built from the normal page address (COOK.shareBase); query params reach the page there.
  function currentVals() {
    return { planFrom: state.mode === "eat" ? "eat" : "grillOn", grillOnTime: state.grillOnTime, eatTime: state.eatTime, weightKg: String($("weight").value || DEF.weightKg) };
  }
  var qsOf = function (vals) { var qs = new URLSearchParams(); Object.keys(vals).forEach(function (k) { qs.set(k, vals[k]); }); return qs.toString().replace(/%3A/g, ":"); };
  function shareUrl() { return (C.shareBase || location.origin + location.pathname) + "?" + qsOf(currentVals()); }
  function save() {
    if (state.mode === "eat") state.eatTime = getTime(); else state.grillOnTime = getTime();
    var vals = currentVals();
    if (hasData && dataReady) { try { Promise.resolve(window.pa.data.set(DATA_KEY, vals)).catch(function () {}); } catch (e) {} }
    try { history.replaceState(null, "", location.pathname + "?" + qsOf(vals) + location.hash); } catch (e) {}
  }
  if (hasData) {
    var done = function () { dataReady = true; };
    try {
      Promise.resolve(window.pa.data.get(DATA_KEY)).then(function (v) {
        if (v && typeof v === "object") { saved = v; applySettings(); render(); }
        done();
      }).catch(done);
    } catch (e) { done(); }
  }

  // ---------- Time model: minutes from grill-on ----------
  // Each stage is at: N (fixed), or after: <stage id> plus add (min) + perKg (min per kg), the added part capped by max.
  var stages = C.stages || [];
  function plan(W) {
    var at = {}, dur = {};
    stages.forEach(function (s) {
      if (s.at != null) { at[s.id] = s.at; dur[s.id] = 0; return; }
      var d = (s.add || 0) + (s.perKg || 0) * W;
      if (s.max != null) d = Math.min(s.max, d);
      dur[s.id] = d; at[s.id] = (at[s.after] || 0) + d;
    });
    var serve = stages.filter(function (s) { return s.serve; })[0] || stages[stages.length - 1];
    return { at: at, dur: dur, eat: at[serve.id] };
  }

  function fmtClock(mins) {
    var day = Math.floor(mins / 1440);
    var m = ((Math.round(mins) % 1440) + 1440) % 1440;
    return { t: pad2(Math.floor(m / 60)) + ":" + pad2(m % 60), day: day };
  }
  // Durations read "2 h 15 min". Clock times stay HH:MM.
  function fmtDur(m) { m = Math.round(m); var h = Math.floor(m / 60), mm = m % 60; return h ? (mm ? h + " h " + mm + " min" : h + " h") : mm + " min"; }
  function dayLabel(d) { return d === 0 ? "" : d === -1 ? "Day before" : d === 1 ? "Next day" : (d > 0 ? "+" : "") + d + " days"; }
  function parseClock(v, fallback) { var p = (v || fallback).split(":").map(Number); return p[0] * 60 + p[1]; }
  // Tokens in every COOK text: {kg} = weight, {perkg:N unit} = N x weight (e.g. {perkg:10 g} -> 75 g),
  // {dur:id} = that stage's own length, {until:id} = time from grill-on to that stage, {warnLow} / {warnHigh} = the weight warning limits.
  function fill(str, P, W) {
    return String(str).replace(/\{(dur|until|kg|perkg|warnLow|warnHigh)(?::([^}]+))?\}/g, function (all, k, arg) {
      if (k === "kg") return kg(W);
      if (k === "warnLow" || k === "warnHigh") return String(Wc[k] != null ? Wc[k] : "");
      if (k === "perkg") { var m = /^\s*([\d.]+)\s*(.*)$/.exec(arg || ""); return m ? (function (v) { return v < 10 ? Math.round(v * 10) / 10 : Math.round(v); })(parseFloat(m[1]) * W) + (m[2] ? " " + m[2] : "") : all; }
      if (!(arg in P.at)) return all;
      return k === "dur" ? fmtDur(P.dur[arg]) : fmtDur(r5(P.at[arg]));
    });
  }

  // ---------- Probe placement diagram: inline SVG + legend from COOK.probes ----------
  // { shape: "roll" | "slab" | "bird" | "pieces", onSpit: true (roll, bird), pieces: 2..4 (pieces, default 3),
  //   points: [{ type: "meater" | "searwood", label, at: 0..1 along the length (pieces: picks the piece), angle: degrees around the meat, 0 = from the top }] }
  var PROBE_NAMES = { meater: "MEATER Pro XL", searwood: "Searwood probe" };
  var probeType = function (p) { return p.type === "searwood" ? "searwood" : "meater"; };
  var esc = function (s) { return String(s).replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;"); };
  (function () {   // null points are skipped; limits: 4 MEATER, 2 Searwood, 6 in all. Draw at most 6, warn in the console.
    var pts = (PR.points || []).filter(Boolean), nm = pts.filter(function (p) { return probeType(p) === "meater"; }).length, ns = pts.length - nm;
    if (!pts.length || pts.length > 6 || nm > 4 || ns > 2) console.warn("COOK.probes: use 1-6 probes, at most 4 meater and 2 searwood (got " + nm + " meater, " + ns + " searwood).");
    PR = Object.assign({}, PR, { points: pts.slice(0, 6) });
  })();
  function probeDiagramSvg(cfg, names) {
    var shape = cfg.shape || "roll", slab = shape === "slab", pcs = shape === "pieces", flat = slab || pcs, spit = cfg.onSpit !== false && !flat, P = cfg.points || [];
    var nPc = Math.max(2, Math.min(4, cfg.pieces || 3));
    var X0 = flat ? 28 : 52, X1 = flat ? 332 : 308, CY = 84, R = flat ? 22 : 34, rad = Math.PI / 180, o = [];
    var n1 = function (n) { return Math.round(n * 10) / 10; };
    var st = function (c) { return ' style="' + c + '"'; };
    var badge = function (x, y, n) { return '<circle cx="' + n1(x) + '" cy="' + n1(y) + '" r="9"' + st("fill:var(--ring)") + '/><text x="' + n1(x) + '" y="' + n1(y + 4.5) + '" text-anchor="middle"' + st("fill:var(--paper);font:700 13px var(--body)") + ">" + n + "</text>"; };
    var bottom = spit ? 276 : flat ? 128 : 170;
    o.push('<svg class="pdiag" viewBox="0 -16 360 ' + (bottom + 16) + '" role="img" aria-label="Probe placement: ' + names.map(function (t, i) { return (i + 1) + " " + PROBE_NAMES[probeType(P[i])] + ", " + esc(t.replace(/<[^>]*>/g, "")); }).join("; ") + '">');
    o.push('<defs><linearGradient id="pdw" x1="0" y1="0" x2="0" y2="1"><stop offset="0"' + st("stop-color:var(--w-hi)") + '/><stop offset=".55"' + st("stop-color:var(--w-mid)") + '/><stop offset="1"' + st("stop-color:var(--w-lo)") + "/></linearGradient></defs>");
    if (flat) o.push('<line x1="10" y1="' + (CY + R + 8) + '" x2="350" y2="' + (CY + R + 8) + '"' + st("stroke:var(--muted);stroke-width:3") + "/>");
    var bodyStyle = st("fill:url(#pdw);stroke:var(--w-dk);stroke-width:2");
    var pcX = function (i) { return X0 + (X1 - X0) * (i + 0.5) / nPc; };
    if (pcs) for (var pi = 0; pi < nPc; pi++) o.push('<ellipse cx="' + n1(pcX(pi)) + '" cy="' + CY + '" rx="' + n1((X1 - X0) / nPc / 2 - 7) + '" ry="' + R + '"' + bodyStyle + "/>");
    else if (shape === "bird") o.push('<ellipse cx="' + (X0 + X1) / 2 + '" cy="' + CY + '" rx="' + (X1 - X0) / 2 + '" ry="' + R + '"' + bodyStyle + "/>");
    else o.push('<rect x="' + X0 + '" y="' + (CY - R) + '" width="' + (X1 - X0) + '" height="' + 2 * R + '" rx="' + (slab ? 8 : 14) + '"' + bodyStyle + "/>");
    if (shape === "roll") for (var tx = X0 + 14; tx < X1 - 8; tx += 18) o.push('<line x1="' + tx + '" y1="' + (CY - R + 1) + '" x2="' + tx + '" y2="' + (CY + R - 1) + '"' + st("stroke:var(--w-dk);stroke-width:2;opacity:.75") + "/>");
    if (spit) {
      o.push('<line x1="8" y1="' + CY + '" x2="352" y2="' + CY + '"' + st("stroke:var(--muted);stroke-width:5;stroke-linecap:round;opacity:.6") + "/>");
      [[X0, -1], [X1, 1]].forEach(function (f) {
        var x = f[0], d = f[1];
        o.push('<rect x="' + (d < 0 ? x - 9 : x + 2) + '" y="' + (CY - 18) + '" width="7" height="36" rx="2"' + st("fill:var(--muted)") + "/>");
        [-12, 12].forEach(function (dy) { o.push('<line x1="' + (d < 0 ? x - 2 : x + 2) + '" y1="' + (CY + dy) + '" x2="' + (d < 0 ? x + 12 : x - 12) + '" y2="' + (CY + dy) + '"' + st("stroke:var(--muted);stroke-width:2.5;stroke-linecap:round") + "/>"); });
      });
    }
    // Probes. angle: where it goes in around the roll (0 = from the top). The tip sits beside the rod, in the thickest middle.
    var L = 30;
    P.forEach(function (p, i) {
      var sw = probeType(p) === "searwood";
      var ph = (flat ? Math.max(-60, Math.min(60, p.angle || 0)) : (p.angle || 0)) * rad, c = Math.cos(ph), s = Math.sin(ph);
      var at = p.at == null ? 0.5 : p.at;
      var x = pcs ? pcX(Math.round(at * (nPc - 1))) : X0 + (X1 - X0) * at, tipR = flat ? 0 : R * 0.4;
      var ty = CY - tipR * c, ex = x + s * (R + L) * 0.55, ey = CY - (R + L) * c;
      var len = Math.sqrt((ex - x) * (ex - x) + (ey - ty) * (ey - ty)), dx = (ex - x) / len, dy = (ey - ty) / len;
      var t = (R - tipR) / (R + L - tipR), sx = x + (ex - x) * t, sy = ty + (ey - ty) * t;
      var hx = x + (ex - x) * 0.72, hy = ty + (ey - ty) * 0.72;
      if (sw) {
        // Searwood: thin probe, a plug, and a cable that curves away off the edge of the drawing (toward the grill port).
        var side = x > 180 ? 1 : -1; if (side * s > 0.2) side = -side;   // away from the middle, unless the badge sits there
        var cable = ey < CY
          ? "M" + n1(ex) + " " + n1(ey) + " C" + n1(ex + side * 16) + " " + n1(ey + 1) + " " + n1(ex + side * 30) + " " + n1(ey - 12) + " " + n1(ex + side * 32) + " -22"
          : "M" + n1(ex) + " " + n1(ey) + " C" + n1(ex + 20) + " " + n1(ey + 2) + " " + n1(ex + 50) + " " + n1(ey + 8) + " 370 " + n1(ey + 12);
        o.push('<path d="' + cable + '" fill="none"' + st("stroke:var(--muted);stroke-width:2;stroke-linecap:round") + "/>");
        o.push('<line x1="' + n1(x) + '" y1="' + n1(ty) + '" x2="' + n1(ex) + '" y2="' + n1(ey) + '"' + st("stroke:var(--ink);stroke-width:2;stroke-linecap:round") + "/>");
        o.push('<circle cx="' + n1(ex) + '" cy="' + n1(ey) + '" r="3.5"' + st("fill:var(--muted);stroke:var(--ink);stroke-width:1") + "/>");
        o.push('<circle cx="' + n1(x) + '" cy="' + n1(ty) + '" r="3.5"' + st("fill:var(--ink);stroke:var(--paper);stroke-width:1.5") + "/>");
      } else {
        // MEATER: wireless. Tip in the meat, thick ambient end sticking out, no cable.
        o.push('<line x1="' + n1(x) + '" y1="' + n1(ty) + '" x2="' + n1(hx) + '" y2="' + n1(hy) + '"' + st("stroke:var(--ink);stroke-width:3;stroke-linecap:round") + "/>");
        o.push('<line x1="' + n1(hx) + '" y1="' + n1(hy) + '" x2="' + n1(ex) + '" y2="' + n1(ey) + '"' + st("stroke:var(--ring);stroke-width:6;stroke-linecap:round") + "/>");
        o.push('<line x1="' + n1(sx + dy * 6) + '" y1="' + n1(sy - dx * 6) + '" x2="' + n1(sx - dy * 6) + '" y2="' + n1(sy + dx * 6) + '"' + st("stroke:var(--paper);stroke-width:3") + "/>");
        o.push('<circle cx="' + n1(x) + '" cy="' + n1(ty) + '" r="4"' + st("fill:var(--ring);stroke:var(--paper);stroke-width:1.5") + "/>");
      }
      o.push(badge(ex + dx * 13, ey + dy * 13, i + 1));
    });
    // End view: the probe tips beside the rod, spread around the roll.
    if (spit) {
      var ICX = 180, ICY = 206, IR = 31, k = IR / R;
      o.push('<circle cx="' + ICX + '" cy="' + ICY + '" r="' + IR + '"' + bodyStyle + "/>");
      o.push('<circle cx="' + ICX + '" cy="' + ICY + '" r="4"' + st("fill:var(--muted)") + "/>");
      P.forEach(function (p, i) {
        var ph = (p.angle || 0) * rad, c = Math.cos(ph), s = Math.sin(ph), tr = R * 0.4 * k, er = IR + 16;
        var thin = probeType(p) === "searwood";
        o.push('<line x1="' + n1(ICX + tr * s) + '" y1="' + n1(ICY - tr * c) + '" x2="' + n1(ICX + er * s) + '" y2="' + n1(ICY - er * c) + '"' + st(thin ? "stroke:var(--ink);stroke-width:2;stroke-linecap:round" : "stroke:var(--ring);stroke-width:3;stroke-linecap:round") + "/>");
        o.push('<circle cx="' + n1(ICX + tr * s) + '" cy="' + n1(ICY - tr * c) + '" r="3.5"' + st("fill:var(--ink)") + "/>");
        o.push(badge(ICX + (er + 11) * s, ICY - (er + 11) * c, i + 1));
      });
      o.push('<text x="8" y="' + (ICY + 4) + '" text-anchor="start"' + st("fill:var(--muted);font:600 11px var(--body)") + ">End view</text>");
    }
    o.push("</svg>");
    return o.join("");
  }
  // Probe block: diagram, then one legend line per probe (number, probe type, label), then the hint.
  function probesHtml() {
    var P = PR.points || [], dflt = ["Centre (decides)", "Centre check", "End", "End", "End", "End"];
    var names = P.map(function (p, i) { return fx(p.label || dflt[Math.min(i, 5)]); });
    return '<section id="probeSec"><div><span class="eyebrow">' + fx(PR.eyebrow || "") + '</span><h2>Where the probes go</h2></div><div class="card pdcard">' +
      probeDiagramSvg(PR, names) +
      '<ol class="plegend">' + names.map(function (nm, i) { return '<li><span class="pn">' + (i + 1) + '</span><b>' + PROBE_NAMES[probeType(P[i])] + "</b><span>" + nm + "</span></li>"; }).join("") + "</ol></div>" +
      (PR.hint ? '<p class="hint">' + fx(PR.hint) + "</p>" : "") + "</section>";
  }

  // ---------- Render ----------
  function render() {
    $("modeStart").setAttribute("aria-pressed", state.mode === "start");
    $("modeEat").setAttribute("aria-pressed", state.mode === "eat");
    $("clockLabel").textContent = state.mode === "start" ? "Turn on grill at" : "Serve at";

    var wRaw = parseFloat($("weight").value);
    var W = isFinite(wRaw) ? Math.min(Wc.max, Math.max(Wc.min, wRaw)) : parseFloat(DEF.weightKg);
    var P = plan(W);
    var clockMin = parseClock(getTime(), state.mode === "eat" ? DEF.eatTime : DEF.grillOnTime);
    var startMin = state.mode === "start" ? clockMin : clockMin - r5(P.eat);
    fx = function (s) { return fill(s, P, W); };

    // Every text block is rebuilt for the current weight.
    $("intro").innerHTML = fx(C.intro || "");
    $("slot_check").innerHTML = C.check ? '<div class="check"><span class="eyebrow">' + fx(C.check.eyebrow || "") + "</span><h2>" + fx(C.check.title) + "</h2><ul>" + lis(C.check.lines) + "</ul></div>" : "";
    $("slot_prep").innerHTML = section(C.prep);
    $("slot_probes").innerHTML = probesHtml();
    $("slot_targets").innerHTML = PT ? '<section><div><span class="eyebrow">' + fx(PT.eyebrow || "") + "</span><h2>" + fx(PT.title || "Centre temperatures") + '</h2></div><div class="temps">' +
      PT.items.map(function (t) { return '<div class="tgt"><b class="t">' + fx(t.t) + '</b><span class="n">' + fx(t.n) + "</span></div>"; }).join("") + "</div></section>" : "";
    $("slot_setup").innerHTML = section(C.setup);
    $("slot_tips").innerHTML = section(C.tips, "trouble");
    $("slot_rule").innerHTML = C.rule ? '<div class="rule"><span class="eyebrow">' + fx(C.rule.eyebrow || "The rule") + "</span>" + C.rule.lines.map(function (l) { return "<p>" + fx(l) + "</p>"; }).join("") + "</div>" : "";
    if ($("tlHint")) $("tlHint").innerHTML = fx(C.timelineHint);
    if ($("exNote")) $("exNote").innerHTML = fx(C.examplesNote);

    var H = C.hints || {}, hint = $("hint");
    hint.className = "hint";
    if (Wc.warnHigh && W > Wc.warnHigh) { hint.innerHTML = fx(H.high || ""); hint.className = "hint warn"; }
    else if (Wc.warnLow && W < Wc.warnLow) { hint.innerHTML = fx(H.low || ""); }
    else { hint.innerHTML = fx(H.ok || ""); }

    var ev = stages.map(function (s) {
      return { h: P.at[s.id], s: s };
    }).sort(function (a, b) { return a.h - b.h; });
    $("timeline").innerHTML = ev.map(function (e) {
      var s = e.s, hh = r5(e.h), c = fmtClock(startMin + hh), chips = [];
      if (s.grill) chips.push('<span class="chip grill"><span class="ic">Grill</span><b>' + fx(s.grill) + "</b></span>");
      if (s.probe) chips.push('<span class="chip probe"><span class="ic">Centre</span><b>' + fx(s.probe) + "</b></span>");
      if (s.same) chips.push('<span class="chip nochange"><span class="ic">Grill</span><b>Same setting</b></span>');
      return '<li class="ev ' + (s.watch ? "watch" : "change") + '">' +
        '<div class="rail"><span class="dot" aria-hidden="true">' + (s.emoji || "•") + "</span></div>" +
        '<div class="body"><div class="when"><span class="clock">' + c.t + '</span><span class="elapsed">' + (hh === 0 ? "at start" : "+" + fmtDur(hh)) + "</span>" + (c.day ? '<span class="day">' + dayLabel(c.day) + "</span>" : "") + "</div>" +
        '<div class="title"><h3>' + fx(s.name) + "</h3></div>" +
        (chips.length ? '<div class="chips">' + chips.join("") + "</div>" : "") +
        (s.actions ? "<ul>" + s.actions.map(function (l) { return "<li>" + fill(l, P, W) + "</li>"; }).join("") + "</ul>" : "") +
        (s.why ? '<p class="why"><b>Why:</b> ' + fill(s.why, P, W) + "</p>" : "") +
        "</div></li>";
    }).join("");

    $("summary").innerHTML = stages.filter(function (s) { return s.tile; }).map(function (s) {
      var hh = r5(P.at[s.id]), c = fmtClock(startMin + hh);
      return '<div class="' + (s.serve ? "eat" : "") + '"><span class="k">' + s.emoji + " " + fx(s.tile) + '</span><span class="v">' + c.t + '</span><span class="d">' + (c.day ? dayLabel(c.day) : (hh === 0 ? "at start" : "+" + fmtDur(hh))) + "</span></div>";
    }).join("");

    // Examples: from the same time model. startAt = grill-on time, eatAt = serve time. weightKg fixes the weight, else the current one.
    $("examples").innerHTML = (C.examples || []).map(function (x) {
      var w = x.weightKg || W, Px = plan(w), s0, big;
      if (x.startAt) { s0 = parseClock(x.startAt); big = "Start the grill at <em>" + x.startAt + "</em>"; }
      else { s0 = parseClock(x.eatAt) - r5(Px.eat); big = "Serve at " + x.eatAt + ". Start the grill at <em>" + fmtClock(s0).t + "</em>"; }
      var rows = x.eatAt ? [["Weight", kg(w) + " kg"]] : [];
      (x.show || []).forEach(function (id) {
        var st = stages.filter(function (q) { return q.id === id; })[0], c = fmtClock(s0 + r5(Px.at[id]));
        rows.push([fill(st.row || st.name, Px, w),c.t + (c.day ? " (" + dayLabel(c.day).toLowerCase() + ")" : "")]);
      });
      return '<div class="ex"><h3>' + fill(x.title, Px, w) + '</h3><div class="big">' + big + "</div><dl>" +
        rows.map(function (r) { return "<dt>" + r[0] + "</dt><dd>" + r[1] + "</dd>"; }).join("") + "</dl>" + (x.note ? "<p>" + fill(x.note, Px, w) + "</p>" : "") + "</div>";
    }).join("");

    save();
  }

  document.querySelectorAll("[data-mode]").forEach(function (b) {
    b.addEventListener("click", function () {
      if (state.mode === b.dataset.mode) return;
      if (state.mode === "eat") state.eatTime = getTime(); else state.grillOnTime = getTime();
      state.mode = b.dataset.mode;
      setTime(state.mode === "eat" ? state.eatTime : state.grillOnTime);
      render();
    });
  });
  $("share").addEventListener("click", function () {
    var url = shareUrl(), box = $("shareBox"), msg = $("shareMsg");
    var fallback = function () { box.hidden = false; box.value = url; box.focus(); box.select(); msg.textContent = "Copy the link below."; };
    try {
      navigator.clipboard.writeText(url).then(function () { box.hidden = true; msg.textContent = "Link copied."; }, fallback);
    } catch (e) { fallback(); }
  });
  ["clockHour", "clockMin", "weight"].forEach(function (id) { $(id).addEventListener("input", render); });
  render();

  // ---------- Smoke from the lid handle. Faint particles, 30 fps, paused when off screen or the tab is hidden, off for reduced motion. ----------
  (function () {
    var cv = $("smoke");
    if (!cv || matchMedia("(prefers-reduced-motion: reduce)").matches) { if (cv) cv.style.display = "none"; return; }
    var ctx = cv.getContext("2d"), W = 0, H = 150, HANDLE_Y = 128, X0 = 0.16, X1 = 0.68;
    var sprite = document.createElement("canvas"); sprite.width = sprite.height = 64;
    var sg = sprite.getContext("2d"), g = sg.createRadialGradient(32, 32, 0, 32, 32, 32);
    g.addColorStop(0, "rgba(238,235,231,1)"); g.addColorStop(.45, "rgba(238,235,231,.35)"); g.addColorStop(1, "rgba(238,235,231,0)");
    sg.fillStyle = g; sg.fillRect(0, 0, 64, 64);
    function size() { W = cv.clientWidth || 340; cv.width = W; cv.height = H; }
    size(); addEventListener("resize", size);
    var ps = [], last = 0, acc = 0, running = false, visible = true, R = Math.random;
    function spawn() {
      var bias = R() * R();   // more wisps toward the left end of the handle
      ps.push({ x0: W * (X0 + (X1 - X0) * (R() < .7 ? bias : R())), age: 0, life: 9 + R() * 5, vy: 10 + R() * 6,
        r0: 5 + R() * 5, grow: 2 + R() * 2, amp: 5 + R() * 14, w: .5 + R() * .7, ph: R() * 6.28, wind: 2 + R() * 4, a: .39 + R() * .21 });
    }
    function frame(t) {
      if (!running) return;
      requestAnimationFrame(frame);
      if (t - last < 33) return;
      var dt = Math.min(.1, (t - last) / 1000); last = t;
      acc += dt * 4.6; while (acc >= 1) { acc -= 1; spawn(); }
      ctx.clearRect(0, 0, W, H);
      for (var i = ps.length - 1; i >= 0; i--) {
        var p = ps[i]; p.age += dt;
        if (p.age > p.life) { ps.splice(i, 1); continue; }
        var u = p.age / p.life;
        var y = HANDLE_Y - p.vy * p.age * (1 + u * .3);
        var x = p.x0 + p.wind * p.age + p.amp * u * Math.sin(p.age * p.w + p.ph) + 6 * u * Math.sin(p.age * .31 + p.ph * 2);
        var r = p.r0 + p.age * p.grow;
        var top = Math.max(0, Math.min(1, (y + r * .3) / 40));       // fade out toward the top edge
        var alpha = p.a * (.12 + .88 * u) * top * Math.min(1, p.age / 1.2);
        if (alpha < .002) continue;
        ctx.globalAlpha = alpha;
        ctx.drawImage(sprite, x - r, y - r * 1.25, r * 2, r * 2.5);   // slightly tall: reads as a curl, not a ball
      }
      ctx.globalAlpha = 1;
    }
    function start() { if (!running && visible && !document.hidden) { running = true; last = performance.now(); requestAnimationFrame(frame); } }
    function stop() { running = false; }
    // pre-warm so the smoke is already drifting at load
    for (var s = 0; s < 120; s++) { var wdt = .1; acc += wdt * 4.6; while (acc >= 1) { acc -= 1; spawn(); } for (var j = 0; j < ps.length; j++) ps[j].age += wdt; ps = ps.filter(function (q) { return q.age < q.life; }); }
    document.addEventListener("visibilitychange", function () { document.hidden ? stop() : start(); });
    if ("IntersectionObserver" in window) new IntersectionObserver(function (e) { visible = e[0].isIntersecting; visible ? start() : stop(); }).observe(cv);
    start();
  })();
})();
