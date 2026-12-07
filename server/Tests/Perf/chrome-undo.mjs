// Használat: node Tests/Perf/chrome-undo.mjs [LAP=p1000]
// Elengedés utáni 1,2 mp és visszavonás: a billentyű → 2. képkocka késése, és a leghosszabb képkocka utána (a mentés
// válaszának feldolgozásával együtt).
import {launch, sleep, input, openEditor} from "./chrome.mjs";
const chrome = await launch(); const {js} = chrome;
const rows = [];
try {
  const io = input(chrome);
  await openEditor(chrome, process.argv[2] ?? "p1000", "", 3000);
  const boxes = (await js("__perf.nodes('box', 12)")).slice(4, 10);
  await io.click(boxes[0].x, boxes[0].y); await sleep(1000);
  for (const b of boxes.slice(1)) {
    await io.drag([[b.x, b.y], [b.x + 120, b.y + 80]], 12);
    await js("__perf.start(), 1"); await sleep(1200); const after = await js("__perf.stop()");
    await io.down("Control"); await sleep(400);
    await js("window.__l = __perf.latencies(['keydown']), __perf.start(), 1");
    await io.key("z", ["ctrl"]); await sleep(1200);
    await io.up("Control");
    const undo = await js("__perf.stop()"), lat = await js("window.__l.stop()");
    rows.push({releaseMax: after.max, releaseSlow: after.slow.length, undoLatency: lat[0], undoMax: undo.max, undoSlow: undo.slow.length});
  }
} catch (e) { console.log("HIBA", e.stack); } finally { await chrome.close(); }
const med = k => { const v = rows.map(r => r[k]).filter(x => typeof x === "number").sort((a, b) => a - b); return v[Math.floor((v.length - 1) / 2)]; };
console.table(rows);
console.log("medián:", JSON.stringify(Object.fromEntries(Object.keys(rows[0] ?? {}).map(k => [k, med(k)]))));
