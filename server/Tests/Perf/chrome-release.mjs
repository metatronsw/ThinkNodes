// A doboz elengedésének első képkockája Chrome-ban (trace): a felengedéstől az első utána következő Commit végéig, és a
// képkocka részei (kezelő = EventDispatch, stílus, elrendezés, festés, újrarétegezés). Szabad (`n…`) dobozokat húz a
// látható részen, mindegyiket utána visszavonja (a lap visszaáll; a revízió nő). Alapból `p1000` (mérő-adatmappa).
// `TN_BOXES=^c\d+m`: ezeket a dobozokat húzza (alap: `^n`, szabad dobozok; a `c…m…` konténerben álló dobozokat
// a húzás kiviszi a konténerből: a szülő változik). A táblázatban a doboz- és vonalrajzolások, a jelenet és a vonalszeletek
// újrarajzolása is látszik.
// Használat: node Tests/Perf/chrome-release.mjs [LAP] [?query]
import {launch, sleep, input, openEditor} from "./chrome.mjs";
const chrome = await launch(); const {js, send, listeners} = chrome;
const sheet = process.argv[2] ?? "p1000", query = process.argv[3] ?? "";
try {
  const io = input(chrome);
  await openEditor(chrome, sheet, query, 3000);
  const boxes = (await js("__perf.nodes('box', 200)")).filter(b => new RegExp(process.env.TN_BOXES ?? "^n").test(b.id) && b.visible !== false && b.hit !== false).slice(0, 7);
  await io.click(boxes[0].x, boxes[0].y); await sleep(1000);
  let events = [], done;
  listeners.push(m => { if (m.method === "Tracing.dataCollected") events.push(...m.params.value); else if (m.method === "Tracing.tracingComplete") done?.(); });
  const rows = [];
  for (const b of boxes.slice(1)) {
    await io.mouse("mouseMoved", b.x, b.y); await io.mouse("mousePressed", b.x, b.y, 1); await sleep(120);
    for (let i = 1; i <= 12; i++) { await io.mouse("mouseMoved", b.x + 10 * i, b.y + 6.6 * i, 1); await sleep(16); }
    await sleep(200);
    events = [];
    await send("Tracing.start", {traceConfig: {includedCategories: ["devtools.timeline", "disabled-by-default-devtools.timeline"]}, transferMode: "ReportEvents"});
    await sleep(50);
    await js("window.__rel = __perf.latencies(['pointerup']), __perf.start(), 1");
    await io.mouse("mouseReleased", b.x + 120, b.y + 80, 0); await sleep(400);
    const lat = await js("window.__rel.stop()"); const count = (await js("__perf.stop()")).counters ?? {};
    const c = new Promise(r => { done = r; }); await send("Tracing.end"); await c;
    // A pointerup eseménytől az első utána következő Commit végéig
    const up = events.find(e => e.name === "EventDispatch" && e.args?.data?.type === "pointerup");
    if (!up) { rows.push({id: b.id, hiba: "nincs pointerup"}); await io.down("Control"); await io.key("z", ["ctrl"]); await sleep(600); await io.up("Control"); continue; }
    const t0 = up.ts, pid = up.pid, tid = up.tid;
    const commitEnd = events.filter(e => e.name === "Commit" && e.ts > t0 && e.pid === pid).sort((a, z) => a.ts - z.ts)[0];
    const t1 = commitEnd ? commitEnd.ts + (commitEnd.dur ?? 0) : t0 + 200000;
    const sum = {};
    for (const e of events) if (e.ph === "X" && e.tid === tid && e.ts >= t0 && e.ts < t1 && /^(EventDispatch|UpdateLayoutTree|Layout|Paint|Layerize|PrePaint|Commit|FunctionCall|RunMicrotasks|FireAnimationFrame|PaintImage|IntersectionObserverController::computeIntersections)$/.test(e.name))
      sum[e.name] = +(((sum[e.name] ?? 0) + e.dur / 1000)).toFixed(1);
    rows.push({id: b.id, latency: lat?.[0], span: +((t1 - t0) / 1000).toFixed(1), ...sum,
      node: count.node ?? 0, edge: count.edge ?? 0, scene: count.scene ?? 0, chunk: count.wireChunk ?? 0});
    await sleep(800);
    await io.down("Control"); await io.key("z", ["ctrl"]); await sleep(600); await io.up("Control"); await sleep(600);
  }
  console.table(rows);
  const med = k => { const v = rows.map(r => r[k]).filter(x => typeof x === "number").sort((a, z) => a - z); return v.length ? v[Math.floor(v.length / 2)] : null; };
  console.log("medián:", JSON.stringify(Object.fromEntries(["latency", "span", "EventDispatch", "FunctionCall", "UpdateLayoutTree", "Layout", "PrePaint", "Paint", "Layerize", "Commit", "node", "edge", "scene", "chunk"].map(k => [k, med(k)]))));
} catch (e) { console.log("HIBA", e.stack); } finally { await chrome.close(); }
