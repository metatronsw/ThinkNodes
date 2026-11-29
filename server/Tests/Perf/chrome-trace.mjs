// Hol megy el az idő? Nyomkövetés valódi Chrome-ban (CDP Tracing) nyugalomban vagy pásztázás közben: az események
// összesített ideje név szerint, szálanként (főszál: stílus, elrendezés, festés, rétegezés; raszter- és kompozitor-szál).
// Használat: node Tests/Perf/chrome-trace.mjs [LAP] [?query] [másodperc] [idle|pan|zoom|select] [nagyítás]
// `select`: dobozok sorozatos kijelölése (kattintás 300 ms-onként); a kimenet végén a főszál fő lépéseinek darabszáma
// és átlagos ideje (fut-e kattintásonként újrarétegezés: `PaintArtifactCompositor::Update`). TN_STILL=1: álló animációkkal.
import {launch, sleep, input, openEditor, zoomAt, isMain} from "./chrome.mjs";

const STEPS = ["EventDispatch", "FunctionCall", "UpdateLayoutTree", "Layout", "PrePaint", "Paint", "PaintArtifactCompositor::Update", "Layerize", "Commit"];

export async function run(sheet = "p300", query = "", seconds = 4, action = "idle", zoom = null) {
  const chrome = await launch();
  const {send, js} = chrome;
  try {
    const io = input(chrome);
    await openEditor(chrome, sheet, query);
    // TN_STILL=1: „Animációk leállítása” (a futó animációk lépései nélkül látszik, mit kér maga a művelet).
    if (process.env.TN_STILL) { await js(`document.querySelector(".editor-workspace").setAttribute("data-still", ""), 1`); await sleep(600); }
    const area = await js("__perf.area()");
    if (zoom) { await zoomAt(chrome, io, area.cx, area.cy, Number(zoom)); await sleep(1500); }
    const events = [];
    let done, clicks = 0;
    chrome.listeners.push(m => { if (m.method === "Tracing.dataCollected") events.push(...m.params.value); else if (m.method === "Tracing.tracingComplete") done?.(); });
    await send("Tracing.start", {traceConfig: {includedCategories: ["devtools.timeline", "blink", "cc", "gpu", "viz", "disabled-by-default-devtools.timeline"]}, transferMode: "ReportEvents"});
    await js("__perf.start(), 1");
    const from = Date.now();
    if (action === "pan") {
      const p = (await js("__perf.emptyPoint()")) ?? {x: area.cx, y: area.cy};
      while (Date.now() - from < seconds * 1000) await io.drag([[p.x, p.y], [p.x + 300, p.y + 150], [p.x, p.y]], 30, {button: "right"});
    } else if (action === "zoom") {
      while (Date.now() - from < seconds * 1000) { for (const d of [-30, 30]) for (let i = 0; i < 20; i++) { await io.wheel(area.cx, area.cy, d); await sleep(16); } }
    } else if (action === "select") {
      const boxes = await js("__perf.nodes('box', 40)");
      for (let i = 0; Date.now() - from < seconds * 1000; i++) { const b = boxes[i % boxes.length]; await io.click(b.x, b.y); clicks++; await sleep(260); }
    } else await sleep(seconds * 1000);
    const frames = await js("__perf.stop()");
    const complete = new Promise(resolve => { done = resolve; });
    await send("Tracing.end"); await complete;
    const elapsed = (Date.now() - from) / 1000;
    // Szálnevek, majd eseménynevenként a saját (beágyazott események nélküli) idő.
    const threads = new Map();
    for (const e of events) if (e.ph === "M" && e.name === "thread_name") threads.set(e.pid + ":" + e.tid, e.args.name);
    const byThread = new Map();
    for (const e of events) {
      if (e.ph !== "X" || !e.dur) continue;
      const key = e.pid + ":" + e.tid;
      if (!byThread.has(key)) byThread.set(key, []);
      byThread.get(key).push(e);
    }
    const rows = [];
    for (const [key, list] of byThread) {
      list.sort((a, b) => a.ts - b.ts || b.dur - a.dur);
      const self = new Map(), stack = [];
      for (const e of list) {
        while (stack.length && stack.at(-1).ts + stack.at(-1).dur <= e.ts) stack.pop();
        if (stack.length) stack.at(-1).child += e.dur;
        e.child = 0;
        stack.push(e);
      }
      for (const e of list) self.set(e.name, (self.get(e.name) ?? 0) + e.dur - Math.min(e.dur, e.child));
      const total = [...self.values()].reduce((sum, v) => sum + v, 0) / 1000;
      if (total > elapsed * 20) rows.push({thread: threads.get(key) ?? key, total, top: [...self.entries()].sort((a, b) => b[1] - a[1]).slice(0, 9)});
    }
    // A főszál (a legtöbb időt vivő renderer-szál) fő lépései: darab, átlagos és leghosszabb teljes idő.
    const steps = {};
    const main = [...byThread].filter(([key]) => threads.get(key) === "CrRendererMain").sort((a, b) => b[1].length - a[1].length)[0]?.[1] ?? [];
    for (const e of main) if (STEPS.includes(e.name) && e.dur >= 500) { const s = steps[e.name] ??= {count: 0, total: 0, max: 0}; s.count++; s.total += e.dur / 1000; s.max = Math.max(s.max, e.dur / 1000); }
    const out = {fps: frames.fps, max: frames.max, over50: frames.over50, elapsed, clicks, steps, threads: rows.sort((a, b) => b.total - a.total).slice(0, 6)};
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, query = "", seconds = "4", action = "idle", zoom] = process.argv.slice(2);
  try {
    const r = await run(sheet, query, Number(seconds), action, zoom);
    console.log(`${sheet} ${query} · ${action} · ${r.elapsed.toFixed(1)} mp · fps ${r.fps} · max ${r.max} ms · >50 ms: ${r.over50}`);
    for (const t of r.threads) console.log("  " + String(t.thread).padEnd(28) + (t.total / r.elapsed / 10).toFixed(0).padStart(4) + "%  " + t.top.map(([name, us]) => name + " " + (us / 1000 / r.elapsed).toFixed(0)).join(" | ") + "   (ms / mp)");
    if (r.clicks) { console.log("  kattintások: " + r.clicks + " · a főszál lépései (0,5 ms fölött): darab × átlag ms (max)");
      for (const [name, s] of Object.entries(r.steps).sort((a, b) => b[1].total - a[1].total)) console.log("    " + name.padEnd(34) + String(s.count).padStart(4) + " × " + (s.total / s.count).toFixed(1).padStart(6) + " (" + s.max.toFixed(1) + ")"); }
  } catch (error) { console.log("HIBA:", error.message); }
}
