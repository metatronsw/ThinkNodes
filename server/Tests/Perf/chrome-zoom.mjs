// Nagyítás valódi Chrome-ban (CDP, valódi görgőesemények) egy üres vászonpont körül: görgős (kattanásonként egy esemény),
// lassú és gyors nagyítás – be, majd vissza –, és a nagyítás vége (az utolsó görgőesemény utáni rögzítés képkockái).
// Használat: node Tests/Perf/chrome-zoom.mjs [LAP] [?query]
import {launch, sleep, input, openEditor, recorded, metrics, isMain} from "./chrome.mjs";

export async function run(sheet = "p300", query = "") {
  const chrome = await launch();
  try {
    const io = input(chrome);
    await openEditor(chrome, sheet, query);
    const area = await chrome.js("__perf.area()"), p = (await chrome.js("__perf.emptyPoint()")) ?? {x: area.cx, y: area.cy};
    await io.move(p.x, p.y);
    // `cycles` kör: `steps` esemény befelé, rövid szünet (a nézet közben nem rögzül), `steps` kifelé; a végén jelölő és nyugalom.
    const zoom = (delta, steps, gap, cycles = 1) => recorded(chrome, async () => {
      for (let c = 0; c < cycles; c++) {
        for (let i = 0; i < steps; i++) { await io.wheel(p.x, p.y, -delta); await sleep(gap); }
        await sleep(gap < 100 ? 200 : gap);
        for (let i = 0; i < steps; i++) { await io.wheel(p.x, p.y, delta); await sleep(gap); }
        if (c < cycles - 1) await sleep(200);
      }
      await chrome.js("__perf.mark('end')");
    }, {settle: 1200});
    const out = {"zoom.start": +(await chrome.js("__perf.view()")).k.toFixed(3)};
    Object.assign(out, metrics("zoom.wheel", await zoom(100, 8, 200), {tail: "end"}));
    await sleep(800);
    Object.assign(out, metrics("zoom.slow", await zoom(30, 40, 16), {tail: "end"}));
    await sleep(800);
    Object.assign(out, metrics("zoom.fast", await zoom(250, 6, 16, 3), {tail: "end"}));
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, query] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, query))) console.log(k.padEnd(22), v); } catch (error) { console.log("HIBA:", error.message); }
}
