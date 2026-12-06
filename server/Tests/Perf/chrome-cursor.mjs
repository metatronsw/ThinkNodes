// Másik résztvevő kurzora valódi Chrome-ban, két böngészővel (CDP): a figyelő a lapot nézi (nem nyúl hozzá), a küldő
// egere közben folyamatosan köröz a vászon közepén (mouse.js: a mutató a vászon fölötti canvasra rajzolódik, a vászonhoz
// nem ér). Mérés a figyelőn: képkockaidők és a folyamatfa CPU-ja előbb nyugalomban (a küldő egere áll), majd a mozgás
// alatt; a kettő különbsége a kurzor ára. A lapot egyik böngésző sem módosítja.
// Használat: node Tests/Perf/chrome-cursor.mjs [LAP=p300] [másodperc=6]
import {launch, sleep, input, openEditor, recorded, metrics, measure, isMain} from "./chrome.mjs";

export async function run(sheet = "p300", seconds = 6) {
  const watcher = await launch(), sender = await launch({width: 1200, height: 800});
  try {
    await openEditor(watcher, sheet);
    await openEditor(sender, sheet);
    const io = input(sender);
    const area = await sender.js("__perf.area()");
    const out = {};
    // Nyugalom: a küldő egere a vászon közepén áll.
    await io.move(area.cx, area.cy);
    await sleep(1500);
    const still = await recorded(watcher, () => sleep(seconds * 1000));
    Object.assign(out, metrics("cursor.still", still));
    out["cursor.still.cpu"] = +(await measure(watcher, Math.min(4, seconds))).total.toFixed(1);
    // Mozgás: körözés (16 ms-onként egy egéresemény, ~200 px sugár); a küldő a saját ütemében (100 ms) továbbítja.
    let moving = true, angle = 0;
    const circling = (async () => {
      while (moving) {
        angle += 0.08;
        await io.move(area.cx + 200 * Math.cos(angle), area.cy + 140 * Math.sin(angle));
        await sleep(16);
      }
    })();
    await sleep(1000);
    const moved = await recorded(watcher, () => sleep(seconds * 1000));
    Object.assign(out, metrics("cursor.moving", moved));
    out["cursor.moving.cpu"] = +(await measure(watcher, Math.min(4, seconds))).total.toFixed(1);
    moving = false;
    await circling;
    // A figyelő a küldőt résztvevőként látja-e (a jelenlét listája; ha nem, a mérés nem mond semmit a kurzorról).
    out["cursor.peers"] = await watcher.js("document.querySelectorAll('.peer-avatar, [data-peer]').length");
    return out;
  } finally {
    await sender.close();
    await watcher.close();
  }
}

if (isMain(import.meta)) {
  const [sheet, seconds = "6"] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, Number(seconds)))) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
