// Mi fut egy kijelölő kattintás eseménykezelőiben? Valódi Chrome, néhány doboz egymás utáni kijelölése; a hosszú
// eseménykezelők (EventDispatch) ablakában a JS-profil függvényei (teljes és saját idő), valamint a kezelőn belüli
// böngészőlépések (stílus, elrendezés, találatkeresés), és az esemény utáni 400 ms böngészőmunkája (stílus, festés,
// újrarétegezés). Használat: node Tests/Perf/chrome-click.mjs [LAP] [?query] [darab] [click|drag]
// `drag`: kattintás helyett egy doboz húzása és elengedése (visszavonva) – mi fut az elengedés (pointerup) kezelőjében.
import {launch, sleep, input, openEditor} from "./chrome.mjs";

const [sheet = "p1000", query = "", clicks = "4", action = "click"] = process.argv.slice(2);
const chrome = await launch();
const {send, js, listeners} = chrome;
try {
  const io = input(chrome);
  await openEditor(chrome, sheet, query);
  const boxes = await js("__perf.nodes('box', 12)");
  await io.click(boxes[0].x, boxes[0].y); await sleep(1500);   // az első (hideg) kattintás nem számít
  await send("Profiler.enable");
  await send("Profiler.setSamplingInterval", {interval: 100});
  const events = [];
  let done;
  listeners.push(m => { if (m.method === "Tracing.dataCollected") events.push(...m.params.value); else if (m.method === "Tracing.tracingComplete") done?.(); });
  await send("Tracing.start", {traceConfig: {includedCategories: ["devtools.timeline", "blink", "disabled-by-default-devtools.timeline"]}, transferMode: "ReportEvents"});
  await send("Profiler.start");
  for (const b of boxes.slice(1, 1 + Number(clicks))) {
    if (action === "drag") { await io.drag([[b.x, b.y], [b.x + 120, b.y + 80]], 12); await sleep(700); await io.key("z", ["ctrl"]); await sleep(700); }
    else { await io.click(b.x, b.y); await sleep(500); }
  }
  const profile = (await send("Profiler.stop")).result.profile;
  const complete = new Promise(r => { done = r; }); await send("Tracing.end"); await complete;
  const byId = new Map(profile.nodes.map(n => [n.id, n])), parent = new Map();
  for (const n of profile.nodes) for (const c of n.children ?? []) parent.set(c, n.id);
  const name = n => (n.callFrame.functionName || "(névtelen)") + " " + n.callFrame.url.replace(/^.*\//, "").replace(/\?.*/, "") + ":" + (n.callFrame.lineNumber + 1);
  const times = []; let at = profile.startTime;
  profile.samples.forEach((id, i) => { at += profile.timeDeltas[i] ?? 0; times.push(at); });
  const main = events.filter(e => e.ph === "X");
  const dispatches = main.filter(e => e.name === "EventDispatch" && e.dur > 8000).sort((a, b) => a.ts - b.ts);
  const sum = {};
  for (const d of dispatches) {
    const self = new Map(), total = new Map();
    profile.samples.forEach((id, i) => {
      if (times[i] < d.ts || times[i] > d.ts + d.dur) return;
      const dt = (profile.timeDeltas[i + 1] ?? 100) / 1000, seen = new Set();
      self.set(name(byId.get(id)), (self.get(name(byId.get(id))) ?? 0) + dt);
      for (let k = id; k; k = parent.get(k)) { const key = name(byId.get(k)); if (!seen.has(key)) { seen.add(key); total.set(key, (total.get(key) ?? 0) + dt); } }
    });
    const inner = {};
    for (const e of main) if (e.tid === d.tid && e.pid === d.pid && e !== d && e.ts >= d.ts && e.ts + e.dur <= d.ts + d.dur && /^(UpdateLayoutTree|Layout|HitTest|FunctionCall|Document::recalcStyle|PrePaint|Paint)$/.test(e.name)) inner[e.name] = (inner[e.name] ?? 0) + e.dur / 1000;
    // Az esemény utáni 400 ms böngészőmunkája a főszálon (a kezelőn kívül): a legkülső lépések ideje.
    const after = {};
    for (const e of main) if (e.tid === d.tid && e.pid === d.pid && e.ts >= d.ts + d.dur && e.ts < d.ts + 400000 && /^(UpdateLayoutTree|Layout|PrePaint|Paint|Layerize|Commit|FunctionCall|FireAnimationFrame|TimerFire|EventDispatch)$/.test(e.name) && e.dur > 300) { after[e.name] = (after[e.name] ?? 0) + e.dur / 1000; if (e.name === "UpdateLayoutTree") after["stílus: elemek"] = (after["stílus: elemek"] ?? 0) + (e.args?.elementCount ?? 0); }
    console.log("EventDispatch " + (d.args?.data?.type ?? "?") + " " + (d.dur / 1000).toFixed(0) + " ms | " + Object.entries(inner).map(([k, v]) => k + " " + v.toFixed(0)).join(", ") + " | utána 400 ms-ig: " + Object.entries(after).map(([k, v]) => k + " " + v.toFixed(0)).join(", "));
    const key = d.args?.data?.type ?? "?", s = sum[key] ??= {n: 0, self: new Map(), total: new Map()};
    s.n++; for (const [k, v] of self) s.self.set(k, (s.self.get(k) ?? 0) + v); for (const [k, v] of total) s.total.set(k, (s.total.get(k) ?? 0) + v);
  }
  for (const [type, s] of Object.entries(sum)) {
    const top = (map, n) => [...map.entries()].filter(([k]) => !/^\((root|program|idle)\)/.test(k)).sort((a, b) => b[1] - a[1]).slice(0, n).map(([k, v]) => "    " + (v / s.n).toFixed(1).padStart(6) + " ms  " + k).join("\n");
    console.log("— " + type + " (" + s.n + " db), átlag / esemény · teljes idő:\n" + top(s.total, 22) + "\n  saját idő:\n" + top(s.self, 14));
  }
} catch (error) { console.log("HIBA:", error.stack); }
finally { await chrome.close(); }
