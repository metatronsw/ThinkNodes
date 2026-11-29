// Képi összevetés valódi Chrome-ban: ugyanaz a lap a régi ("svg") és az új ("dom") rajzolóval, azonos nézetben, álló
// animációkkal; a két képernyőkép vászonterületének eltérése képpontonként (docs/render-plan.md 2/7).
// Használat: node Tests/Perf/chrome-visual.mjs [LAP ...]      (alapból: a tema-* lapok, p300, tabla)
//   TN_SHOTS=MAPPA   a képernyőképek (LAP-svg.png, LAP-dom.png) ide mentve
//   TN_A, TN_B       a két összevetett változat tnPerf-beállítása JSON-ként (alap: {"renderer":"svg"} és {"renderer":"dom"}),
//                    pl. TN_A='{"contentRest":"html"}' TN_B='{"contentRest":"img"}' – élő HTML ↔ a szerver nyugalmi képe
// Eredmény laponként: az eltérő képpontok aránya (csatornánként 24-nél nagyobb különbség) és a legnagyobb különbség.
import {launch, sleep, BASE, isMain} from "./chrome.mjs";
import {readdirSync, writeFileSync, mkdirSync} from "node:fs";

export async function run(sheets, {shots = process.env.TN_SHOTS, log = () => {}} = {}) {
  const out = {};
  const chrome = await launch();
  try {
    if (shots) mkdirSync(shots, {recursive: true});
    for (const sheet of sheets) {
      const images = {};
      let clip;
      for (const [renderer, options] of [["svg", process.env.TN_A ?? '{"renderer":"svg"}'], ["dom", process.env.TN_B ?? '{"renderer":"dom"}']]) {
        await chrome.open(BASE + "/edit/" + encodeURIComponent(sheet) + "?tnPerf=" + options);
        // Álló animációk és rejtett egyedi elemek (jelenlévők neve): a két kép csak a rajzolásban térhet el.
        await chrome.js(`(() => { const s = document.createElement("style"); s.textContent = "*,*::before,*::after{animation:none!important;transition:none!important;caret-color:transparent!important}.canvas-people,.canvas-aurora{visibility:hidden!important}"; document.head.append(s); })()`);
        await sleep(2500);
        clip ??= await chrome.js(`(() => { const r = document.querySelector(".canvas-area").getBoundingClientRect(); return {x: r.left, y: r.top, width: r.width, height: r.height - 64, scale: 1}; })()`);
        images[renderer] = (await chrome.send("Page.captureScreenshot", {format: "png", clip})).result.data;
        if (shots) writeFileSync(shots + "/" + sheet + "-" + renderer + ".png", Buffer.from(images[renderer], "base64"));
      }
      // Összevetés a lapon (canvas): az eltérő képpontok aránya és a legnagyobb csatornakülönbség.
      await chrome.open("about:blank", "true");
      const diff = await chrome.js(`(async () => { const load = data => new Promise((resolve, reject) => { const image = new Image(); image.onload = () => resolve(image); image.onerror = reject; image.src = "data:image/png;base64," + data; });
        const [a, b] = await Promise.all([load(${JSON.stringify(images.svg)}), load(${JSON.stringify(images.dom)})]);
        const pixels = image => { const c = document.createElement("canvas"); c.width = a.width; c.height = a.height; const x = c.getContext("2d"); x.drawImage(image, 0, 0); return x.getImageData(0, 0, c.width, c.height).data; };
        const p = pixels(a), q = pixels(b); let differing = 0, worst = 0, total = 0;
        // Hol tér el: a kép 16 × 9 cellára osztva, cellánként az eltérő képpontok száma (a legrosszabb cellák a kimenetben).
        const cells = new Map(), cw = a.width / 16, ch = a.height / 9;
        for (let i = 0; i < p.length; i += 4) { const d = Math.max(Math.abs(p[i] - q[i]), Math.abs(p[i + 1] - q[i + 1]), Math.abs(p[i + 2] - q[i + 2])); total += d; if (d > worst) worst = d;
          if (d > 24) { differing++; const n = i / 4, key = Math.floor((n % a.width) / cw) + "," + Math.floor(Math.floor(n / a.width) / ch); cells.set(key, (cells.get(key) ?? 0) + 1); } }
        return {width: a.width, height: a.height, differing: +(100 * differing / (p.length / 4)).toFixed(3), worst, mean: +(total / (p.length / 4)).toFixed(3),
          cells: [...cells.entries()].sort((x, y) => y[1] - x[1]).slice(0, 5).map(([key, count]) => key + ":" + Math.round(100 * count / (cw * ch)) + "%").join(" ")}; })()`);
      out[sheet] = diff;
      log(sheet.padEnd(14), "eltérő képpontok:", String(diff.differing).padStart(7) + "%", "| legnagyobb különbség:", String(diff.worst).padStart(3), "| átlag:", diff.mean, "| legrosszabb cellák (oszlop,sor a 16 × 9-ből):", diff.cells);
    }
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  let sheets = process.argv.slice(2);
  if (!sheets.length) {
    const data = new URL("../../.build/perf-data/", import.meta.url);
    sheets = [...readdirSync(data).filter(name => name.startsWith("tema-")).sort(), "p300", "tabla"];
  }
  try { await run(sheets, {log: console.log}); } catch (error) { console.log("HIBA:", error.message); }
}
