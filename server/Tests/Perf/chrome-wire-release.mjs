// Új vonal elengedése Chrome-ban (trace): Ctrl + húzás dobozból dobozba a teljes nézetben, a felengedéstől az első utána
// következő Commit végéig, és a képkocka részei (kezelő = EventDispatch, stílus, elrendezés, festés, újrarétegezés), a
// doboz-, vonal-, jelenet- és vonalszelet-rajzolások száma. Minden vonal után visszavonás (Ctrl+Z a felirat mezőjében);
// a `visszavonás` oszlop jelzi, ha a vonal megmaradt. A párok a látható szabad (`n…`) dobozokból, egymástól 200–600 képpontra.
// Egy pár csak egyszer köthető (a második „már van kábel”): ha egy futás vonalat hagy a lapon, a következő futás az
// `új` oszlopban 0-t mutat – ilyenkor `TN_SKIP=N` (az első N doboz kimarad) vagy a mérőlap visszaállítása (BUGS.md).
// Használat: node Tests/Perf/chrome-wire-release.mjs [LAP=p1000] [?query]   (TN_PAIRS=6 a párok száma)
import {launch, sleep, input, openEditor} from "./chrome.mjs";
const chrome = await launch(); const {js, send, listeners} = chrome;
const sheet = process.argv[2] ?? "p1000", query = process.argv[3] ?? "", count = Number(process.env.TN_PAIRS ?? 6);
try {
  const io = input(chrome);
  await openEditor(chrome, sheet, query, 3000);
  const boxes = (await js("__perf.nodes('box', 200)")).filter(b => /^n/.test(b.id) && b.visible !== false && b.hit !== false).slice(Number(process.env.TN_SKIP ?? 0));
  const pairs = [], used = new Set();
  for (const a of boxes) {
    if (used.has(a)) continue;
    const b = boxes.find(t => t !== a && !used.has(t) && Math.hypot(t.x - a.x, t.y - a.y) > 200 && Math.hypot(t.x - a.x, t.y - a.y) < 600);
    if (b) { pairs.push([a, b]); used.add(a); used.add(b); }
    if (pairs.length >= count) break;
  }
  let events = [], done;
  listeners.push(m => { if (m.method === "Tracing.dataCollected") events.push(...m.params.value); else if (m.method === "Tracing.tracingComplete") done?.(); });
  const rows = [];
  for (const [a, b] of pairs) {
    const before = (await js("__perf.counts()")).edges;
    await io.down("Control"); await sleep(300);
    await io.mouse("mouseMoved", a.x, a.y); await io.mouse("mousePressed", a.x, a.y, 1); await sleep(120);
    for (let i = 1; i <= 20; i++) { await io.mouse("mouseMoved", a.x + (b.x - a.x) * i / 20, a.y + (b.y - a.y) * i / 20, 1); await sleep(16); }
    await sleep(200);
    events = [];
    await send("Tracing.start", {traceConfig: {includedCategories: ["devtools.timeline", "disabled-by-default-devtools.timeline"]}, transferMode: "ReportEvents"});
    await sleep(50);
    await js("window.__rel = __perf.latencies(['pointerup']), __perf.start(), 1");
    await io.mouse("mouseReleased", b.x, b.y, 0); await sleep(600);
    const latency = (await js("window.__rel.stop()"))?.[0], count = (await js("__perf.stop()")).counters ?? {};
    const finished = new Promise(r => { done = r; }); await send("Tracing.end"); await finished;
    await io.up("Control"); await sleep(300);
    const row = {pár: a.id + "→" + b.id, új: (await js("__perf.counts()")).edges - before, latency};
    const up = events.find(e => e.name === "EventDispatch" && e.args?.data?.type === "pointerup");
    if (up) {
      const commit = events.filter(e => e.name === "Commit" && e.ts > up.ts && e.pid === up.pid).sort((x, z) => x.ts - z.ts)[0];
      const end = commit ? commit.ts + (commit.dur ?? 0) : up.ts + 200000;
      row.span = +((end - up.ts) / 1000).toFixed(1);
      for (const e of events) if (e.ph === "X" && e.tid === up.tid && e.ts >= up.ts && e.ts < end && /^(EventDispatch|FunctionCall|UpdateLayoutTree|Layout|PrePaint|Paint|Layerize|Commit)$/.test(e.name))
        row[e.name] = +(((row[e.name] ?? 0) + e.dur / 1000)).toFixed(1);
    }
    Object.assign(row, {node: count.node ?? 0, edge: count.edge ?? 0, scene: count.scene ?? 0, chunk: count.wireChunk ?? 0});
    await io.down("Control"); await io.key("z", ["ctrl"]); await sleep(700); await io.up("Control"); await sleep(400);
    if ((await js("__perf.counts()")).edges !== before) row.visszavonás = "a vonal megmaradt";
    rows.push(row);
  }
  console.table(rows);
  const med = k => { const v = rows.filter(r => r.új === 1).map(r => r[k]).filter(x => typeof x === "number").sort((x, z) => x - z); return v.length ? v[Math.floor(v.length / 2)] : null; };
  console.log("medián (létrejött vonalak):", JSON.stringify(Object.fromEntries(["latency", "span", "EventDispatch", "FunctionCall", "UpdateLayoutTree", "Layout", "PrePaint", "Paint", "Layerize", "Commit", "node", "edge", "scene", "chunk"].map(k => [k, med(k)]))));
} catch (e) { console.log("HIBA", e.stack); } finally { await chrome.close(); }
