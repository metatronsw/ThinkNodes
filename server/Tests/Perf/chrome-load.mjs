// Betöltés valódi Chrome-ban (CDP), friss profillal (hideg), majd újratöltve (meleg): első kép, a dobozok megjelenése,
// első kattintható állapot (az utolsó hosszú feladat vége), átvitt adat és kérések száma; betöltve a memória
// (JS-halom, a lap és a grafikus folyamat rezidens mérete) és a DOM elemszáma.
// Használat: node Tests/Perf/chrome-load.mjs [LAP] [?query]
import {launch, sleep, BASE, memory, isMain} from "./chrome.mjs";
import {readFileSync} from "node:fs";

// A dokumentum elején fut: a dobozok megjelenésének ideje és a hosszú (> 50 ms) főszál-feladatok.
const PROBE = `window.__load = {long: []};
  new PerformanceObserver(list => { for (const e of list.getEntries()) window.__load.long.push([Math.round(e.startTime), Math.round(e.duration)]); }).observe({type: "longtask", buffered: true});
  (function wait() { if (document.querySelector("[data-node]")) window.__load.nodes = Math.round(performance.now()); else requestAnimationFrame(wait); })();`;

export async function run(sheet = "p300", query = "") {
  const chrome = await launch();
  const {send, js} = chrome;
  try {
    const recorder = readFileSync(new URL("./recorder.js", import.meta.url), "utf8");
    let bytes = 0, requests = 0;
    chrome.listeners.push(m => {
      if (m.method === "Network.loadingFinished") bytes += m.params.encodedDataLength;
      else if (m.method === "Network.requestWillBeSent") requests++;
    });
    await send("Network.enable");
    await send("Performance.enable");
    await send("Page.addScriptToEvaluateOnNewDocument", {source: PROBE});
    const url = BASE + "/edit/" + sheet.split("/").map(encodeURIComponent).join("/") + query;
    const out = {};
    for (const round of ["cold", "warm"]) {
      bytes = 0; requests = 0;
      if (round === "cold") await chrome.open(url); else { await send("Page.reload"); await sleep(600); for (let i = 0; i < 60; i++) { try { if (await js("window.__load?.nodes")) break; } catch {} await sleep(500); } }
      await sleep(5000);
      const t = await js(`(() => {
        const paint = Object.fromEntries(performance.getEntriesByType("paint").map(e => [e.name, Math.round(e.startTime)]));
        const nav = performance.getEntriesByType("navigation")[0];
        const long = window.__load.long, nodes = window.__load.nodes ?? null;
        // Kattintható: a dobozok megjelenése után az utolsó olyan hosszú feladat vége, amely a megjelenést követő 2 mp-en belül indult.
        const busy = long.filter(([start]) => nodes != null && start < nodes + 2000).map(([start, duration]) => start + duration);
        return {firstPaint: paint["first-paint"] ?? null, contentPaint: paint["first-contentful-paint"] ?? null, domReady: Math.round(nav.domContentLoadedEventEnd), loaded: Math.round(nav.loadEventEnd),
          nodes, interactive: nodes == null ? null : Math.max(nodes, ...busy), longTasks: long.length, longTotal: long.reduce((sum, [, d]) => sum + d, 0)};
      })()`);
      for (const [key, value] of Object.entries(t)) out[`load.${round}.${key}`] = value;
      out[`load.${round}.transferKB`] = Math.round(bytes / 1024);
      out[`load.${round}.requests`] = requests;
    }
    // Betöltve, nyugalomban: memória és elemszám.
    const heap = Object.fromEntries((await send("Performance.getMetrics")).result.metrics.map(m => [m.name, m.value]));
    out["memory.heapMB"] = +(heap.JSHeapUsedSize / 1048576).toFixed(1);
    const rss = memory(chrome);
    out["memory.rendererMB"] = rss.renderer ?? null;
    out["memory.gpuMB"] = rss["gpu-process"] ?? null;
    out["memory.totalMB"] = Object.values(rss).reduce((sum, v) => sum + v, 0);
    await js(recorder + "; 1");
    const counts = await js("__perf.counts()");
    out["dom.elements"] = counts.elements; out["dom.canvas"] = counts.canvas; out["dom.nodes"] = counts.nodes; out["dom.edges"] = counts.edges;
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, query] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, query))) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
