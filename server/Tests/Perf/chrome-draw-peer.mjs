// Rajzoló résztvevő valódi Chrome-ban (CDP): a lapot megnyitja, kiválasztja a rajzeszközt (lézer vagy filc, laser.js),
// és `másodperc` ideig köröket rajzol a vászon közepén (valódi bal gombos húzás). A végén Esc: a saját rajza mindenkinél
// törlődik. A rajzolás kezdetén és végén egy-egy sort ír (`rajzol`, `kész`) – a Safari-mérés (safari-draw.py) ehhez igazodik.
// Használat: node Tests/Perf/chrome-draw-peer.mjs [LAP=test/perf/doboz-300] [másodperc=8] [laser|marker]
import {launch, sleep, input, openEditor, isMain} from "./chrome.mjs";

export async function run(sheet = "test/perf/doboz-300", seconds = 8, kind = "laser") {
  const chrome = await launch({width: 1600, height: 1000});
  try {
    await openEditor(chrome, sheet);
    const io = input(chrome);
    // Eszköz: a gomb választója (jobb kattintás), benne a kért eszköz.
    const label = kind === "marker" ? "Filctoll" : "Lézer pointer";
    const ok = await chrome.js(`(() => {
      const b = document.querySelector(".laser-tool"); if (!b) return false;
      b.dispatchEvent(new MouseEvent("contextmenu", {bubbles: true, cancelable: true}));
      const o = document.querySelector('.draw-tools [aria-label=${JSON.stringify(label)}]'); if (!o) return false;
      o.click(); return true;
    })()`);
    if (!ok) { console.log("HIBA: nincs rajzeszköz"); return; }
    const area = await chrome.js("__perf.area()");
    console.log("rajzol");
    const until = Date.now() + seconds * 1000;
    let angle = 0;
    while (Date.now() < until) {
      // Egy kör kb. 1,5 mp alatt, 160 px sugárral; filcnél vonásonként egy kör.
      const points = [];
      for (let i = 0; i <= 24; i++) { angle += Math.PI * 2 / 24; points.push([area.cx + 160 * Math.cos(angle), area.cy + 110 * Math.sin(angle)]); }
      await io.drag(points, 3, {hold: 20, release: 20});
      await sleep(80);
    }
    await io.key("Escape"); await sleep(500);
    console.log("kész");
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, seconds = "8", kind = "laser"] = process.argv.slice(2);
  try { await run(sheet, Number(seconds), kind); } catch (error) { console.log("HIBA:", error.message); }
}
