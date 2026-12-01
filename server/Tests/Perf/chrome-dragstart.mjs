// Mi történik a doboz megfogása és a húzás indulása között? Valódi Chrome, néhány doboz húzása (visszaállítva); a
// lenyomástól számított első `ablak` ms főszál-lépései időrendben (eseménykezelő, képkocka-visszahívás, stílus,
// elrendezés, festés, újrarétegezés), a lépéseken belül a JS-profil vezető függvényei, és a stílusváltozás kiváltói.
// A kimenet végén lépésenkénti átlag. Használat:
//   node Tests/Perf/chrome-dragstart.mjs [LAP] [?query] [darab] [ablak ms] [tartás ms]
// `tartás`: várakozás a lenyomás és az első mozdulat között (alapból 0: a felhasználó azonnal húz).
import {launch, sleep, input, openEditor} from "./chrome.mjs";

const [sheet = "p1000", query = "", count = "4", span = "350", hold = "0"] = process.argv.slice(2);
const chrome = await launch();
const {send, js, listeners} = chrome;
try {
  const io = input(chrome);
  await openEditor(chrome, sheet, query);
  // A lista végéről: az eleje (a rétegsorrend alja) konténerek tartalma lehet, a rögzített konténeré nem mozdítható.
  const boxes = (await js("__perf.nodes('box', 90)")).slice(-(Number(count) + 7));
  const movedFlags = [];
  await io.click(boxes[0].x, boxes[0].y); await sleep(1500);   // az első (hideg) kattintás nem számít
  const empty = await js("__perf.emptyPoint()"); await io.click(empty.x, empty.y); await sleep(800);
  await send("Profiler.enable");
  await send("Profiler.setSamplingInterval", {interval: 100});
  const events = [];
  let done;
  listeners.push(m => { if (m.method === "Tracing.dataCollected") events.push(...m.params.value); else if (m.method === "Tracing.tracingComplete") done?.(); });
  await send("Tracing.start", {traceConfig: {includedCategories: ["devtools.timeline", "blink", "cc", "disabled-by-default-devtools.timeline", "disabled-by-default-devtools.timeline.invalidationTracking"]}, transferMode: "ReportEvents"});
  await send("Profiler.start");
  for (const b of boxes.slice(1)) {
    if (movedFlags.filter(Boolean).length >= Number(count)) break;
    await io.mouse("mouseMoved", b.x, b.y); await sleep(300);
    await io.mouse("mousePressed", b.x, b.y, 1); if (Number(hold)) await sleep(Number(hold));
    for (let i = 1; i <= 14; i++) { await io.mouse("mouseMoved", b.x + 8 * i, b.y + 5 * i, 1); await sleep(16); }
    await sleep(700);
    const there = await js(`__perf.node(${JSON.stringify(b.id)})`);
    // A rögzített konténer tartalma (és a más által fogott doboz) nem mozdul: az ilyen húzás kimarad az elemzésből.
    movedFlags.push(Math.abs(there.x - b.x) >= 20);
    for (let i = 13; i >= 0; i--) { await io.mouse("mouseMoved", b.x + 8 * i, b.y + 5 * i, 1); await sleep(16); }
    await sleep(200); await io.mouse("mouseReleased", b.x, b.y, 0); await sleep(900);
    const clear = await js("__perf.emptyPoint()"); await io.click(clear.x, clear.y); await sleep(700);
  }
  const profile = (await send("Profiler.stop")).result.profile;
  const complete = new Promise(r => { done = r; }); await send("Tracing.end"); await complete;

  const byId = new Map(profile.nodes.map(n => [n.id, n])), parent = new Map();
  for (const n of profile.nodes) for (const c of n.children ?? []) parent.set(c, n.id);
  const name = n => (n.callFrame.functionName || "(névtelen)") + " " + n.callFrame.url.replace(/^.*\//, "").replace(/\?.*/, "") + ":" + (n.callFrame.lineNumber + 1);
  const times = []; let at = profile.startTime;
  profile.samples.forEach((id, i) => { at += profile.timeDeltas[i] ?? 0; times.push(at); });
  // A [from, to] ablakban futó JS vezető függvényei (teljes idő; a Vue belső függvényei nélkül).
  const top = (from, to, limit = Number(process.env.TN_TOP ?? 6)) => {
    const total = new Map();
    profile.samples.forEach((id, i) => {
      if (times[i] < from || times[i] > to) return;
      const dt = (profile.timeDeltas[i + 1] ?? 100) / 1000, seen = new Set();
      for (let k = id; k; k = parent.get(k)) { const key = name(byId.get(k)); if (!seen.has(key)) { seen.add(key); total.set(key, (total.get(key) ?? 0) + dt); } }
    });
    return [...total].filter(([k]) => !/^\((root|program|idle)\)|vue\.js|^time :|^timed /.test(k)).sort((a, b) => b[1] - a[1]).slice(0, limit).map(([k, v]) => k.replace(/ editor\.js:/, ":") + " " + v.toFixed(0)).join(", ");
  };
  const steps = /^(EventDispatch|FireAnimationFrame|TimerFire|FunctionCall|UpdateLayoutTree|Layout|PrePaint|Paint|Layerize|PaintArtifactCompositor::Update|Commit|RunMicrotasks|HitTest)$/;
  const main = events.filter(e => e.ph === "X" && steps.test(e.name));
  const presses = main.filter(e => e.name === "EventDispatch" && e.args?.data?.type === "pointerdown").sort((a, b) => a.ts - b.ts);
  // Csak a dobozhúzások lenyomásai (utánuk 100 ms-on belül pointermove jön lenyomott gombbal: a kattintások kimaradnak).
  const moves = main.filter(e => e.name === "EventDispatch" && e.args?.data?.type === "pointermove");
  const starts = presses.filter(p => moves.filter(m => m.pid === p.pid && m.tid === p.tid && m.ts > p.ts && m.ts < p.ts + 250000 + Number(hold) * 1000).length >= 3)
    .filter((_, index) => movedFlags[index]);
  const window = Number(span) * 1000, sums = {}, counts = {};
  for (const press of starts) {
    console.log("\n— lenyomás (t = 0)");
    // Legkülső lépések az ablakban (beágyazott lépések a szülőjük sorában, zárójelben).
    const inside = main.filter(e => e.pid === press.pid && e.tid === press.tid && e.ts >= press.ts && e.ts < press.ts + window).sort((a, b) => a.ts - b.ts || b.dur - a.dur);
    const outer = [];
    for (const e of inside) { const host = outer.findLast(o => e.ts >= o.ts && e.ts + e.dur <= o.ts + o.dur); if (host) (host.children ??= []).push(e); else outer.push(e); }
    for (const e of outer) {
      const label = e.name === "EventDispatch" ? "esemény:" + e.args?.data?.type : e.name;
      sums[label] = (sums[label] ?? 0) + e.dur / 1000; counts[label] = (counts[label] ?? 0) + 1;
      if (e.dur < Number(process.env.TN_MIN ?? 1500)) continue;
      const nested = {};
      for (const c of e.children ?? []) if (c.name !== e.name) nested[c.name] = (nested[c.name] ?? 0) + c.dur / 1000;
      const detail = e.name === "UpdateLayoutTree" ? " elemek: " + (e.args?.elementCount ?? "?") : "";
      const inner = Object.entries(nested).filter(([, v]) => v >= 1).map(([k, v]) => k + " " + v.toFixed(0)).join(", ");
      const script = /EventDispatch|FireAnimationFrame|TimerFire|FunctionCall|RunMicrotasks/.test(e.name) ? top(e.ts, e.ts + e.dur) : "";
      console.log(`  +${((e.ts - press.ts) / 1000).toFixed(0).padStart(3)} ms  ${label.padEnd(26)} ${(e.dur / 1000).toFixed(1).padStart(6)} ms${detail}${inner ? "  (" + inner + ")" : ""}${script ? "\n            JS: " + script : ""}`);
    }
    // A stílusérvénytelenítések kiváltói az ablakban (melyik elem, miért).
    const reasons = new Map();
    for (const e of events) {
      if (e.name !== "StyleRecalcInvalidationTracking" && e.name !== "ScheduleStyleInvalidationTracking") continue;
      if (e.ts < press.ts || e.ts > press.ts + window) continue;
      const d = e.args?.data ?? {}, key = e.name.replace("InvalidationTracking", "") + " " + (d.nodeName ?? "?") + " · " + (d.reason ?? d.invalidationSet ?? "") + (d.changedClass ? " class=" + d.changedClass : "") + (d.changedAttribute ? " attr=" + d.changedAttribute : "") + (d.extraData ? " " + d.extraData : "");
      reasons.set(key, (reasons.get(key) ?? 0) + 1);
    }
    const listed = [...reasons].sort((a, b) => b[1] - a[1]).slice(0, 8);
    if (listed.length) console.log("  stílus kiváltói: " + listed.map(([k, v]) => v + "× " + k.slice(0, 110)).join("\n                   "));
  }
  console.log(`\n== Átlag húzásonként (${starts.length} húzás, a lenyomás utáni ${span} ms; ms)`);
  for (const [label, total] of Object.entries(sums).sort((a, b) => b[1] - a[1])) console.log("  " + label.padEnd(30) + (total / starts.length).toFixed(1).padStart(7) + "   (" + (counts[label] / starts.length).toFixed(1) + " db)");
} catch (error) { console.log("HIBA:", error.stack); }
finally { await chrome.close(); }
