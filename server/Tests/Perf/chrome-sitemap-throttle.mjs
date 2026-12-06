// Az oldaltérkép élő frissítésének ritkítása folyamatos szerkesztés alatt, két valódi Chrome-mal (CDP): a szerkesztő
// `másodperc` ideig 1,5 mp-enként oda-vissza mozgat egy dobozt (minden mozdulat mentés), a figyelő közben a projekt
// oldaltérképét nézi. Mérés a figyelőn: mikor kéri le újra az oldalt (page-updates.js: 3 mp csend, legfeljebb 10 mp –
// sitemap.js). Elvárás: szerkesztés közben kb. 10 mp-enként egy frissítés, a végén egy a csend után.
// A doboz a végén a helyére kerül.
// Használat: node Tests/Perf/chrome-sitemap-throttle.mjs [LAP=test/perf/doboz-300] [másodperc=75]
import {launch, sleep, input, openEditor, BASE, isMain} from "./chrome.mjs";

export async function run(sheet = "test/perf/doboz-300", seconds = 75) {
  const editor = await launch(), watcher = await launch({width: 1200, height: 900});
  try {
    await openEditor(editor, sheet);
    const project = sheet.split("/")[0];
    await watcher.open(BASE + "/" + project + "/?map", "document.querySelector('meta[name=thinknodes-updates]') ? 1 : 0");
    await sleep(2500);
    // A figyelő: az oldal saját címére menő lekérések ideje (a frissítés a teljes oldalt kéri le, fetchPage).
    await watcher.js(`window.__fetches = []; performance.setResourceTimingBufferSize(5000);
      new PerformanceObserver(list => { for (const e of list.getEntries()) if (e.initiatorType === "fetch" && e.name.split("#")[0] === location.href.split("#")[0]) __fetches.push(Math.round(performance.timeOrigin + e.startTime)); }).observe({type: "resource", buffered: false}); 1`);
    // A szerkesztő mentései (a munkalap írása) és a figyelő változásjelzései – összevetéshez.
    await editor.js(`window.__saves = []; performance.setResourceTimingBufferSize(5000);
      new PerformanceObserver(list => { for (const e of list.getEntries()) if (/\\/api\\/(worksheet|collab|live)/.test(e.name) && e.initiatorType === "fetch") __saves.push([Math.round(performance.timeOrigin + e.startTime), e.name.replace(location.origin, "").slice(0, 40)]); }).observe({type: "resource", buffered: false}); 1`);
    await watcher.js(`window.__changes = [];
      new PerformanceObserver(list => { for (const e of list.getEntries()) if (e.name.includes("/api/page-changes/")) __changes.push(Math.round(performance.timeOrigin + e.responseEnd)); }).observe({type: "resource", buffered: false}); 1`);
    const io = input(editor);
    const boxes = await editor.js("__perf.nodes('box', 20)");
    const box = boxes?.[Math.floor(boxes.length / 2)];
    if (!box) return {"skipped": "nincs látható doboz"};
    const start = Date.now(), until = start + seconds * 1000;
    let moves = 0;
    while (Date.now() < until) {
      const dx = moves % 2 ? -64 : 64;
      const from = moves % 2 ? [box.x + 64, box.y] : [box.x, box.y];
      await io.drag([from, [from[0] + dx, from[1]]], 6, {hold: 60});
      moves++;
      await sleep(1500);
    }
    if (moves % 2) await io.drag([[box.x + 64, box.y], [box.x, box.y]], 6, {hold: 60});
    const stopped = Date.now();
    await sleep(6000);
    const fetches = (await watcher.js("__fetches")).map(t => t - start);
    const during = fetches.filter(t => t <= stopped - start);
    const gaps = during.slice(1).map((t, i) => t - during[i]);
    const saves = (await editor.js("__saves")).map(([t, name]) => ((t - start) / 1000).toFixed(1) + ":" + name);
    const changes = (await watcher.js("__changes")).map(t => ((t - start) / 1000).toFixed(1));
    return {
      "throttle.saves": saves.length + ": " + saves.map(s => s.split(":")[0]).join(" "),
      "throttle.changes": changes.join(" "),
      "throttle.moves": moves,
      "throttle.seconds": Math.round((stopped - start) / 1000),
      "throttle.fetches": fetches.map(t => (t / 1000).toFixed(1)).join(" "),
      "throttle.gapMin": gaps.length ? Math.min(...gaps) : null,
      "throttle.gapMax": gaps.length ? Math.max(...gaps) : null,
      "throttle.afterStop": fetches.filter(t => t > stopped - start).map(t => ((t - (stopped - start)) / 1000).toFixed(1)).join(" "),
    };
  } finally {
    await watcher.close();
    await editor.close();
  }
}

if (isMain(import.meta)) {
  const [sheet, seconds = "75"] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, Number(seconds)))) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
