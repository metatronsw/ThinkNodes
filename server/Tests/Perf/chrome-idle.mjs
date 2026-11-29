// Üresjárati CPU valódi Chrome-ban, változatonként (Public/bench-idle.js; ?bench=…&hold=1), vagy tetszőleges címekre.
// Használat: node Tests/Perf/chrome-idle.mjs LAP [másodperc] [változat,...] [&query]   |   node … --url URL [URL ...]
import {launch, measure, sleep, isMain, BASE} from "./chrome.mjs";

const DEFAULT = "alap,smil_szunet,mind_szunet,mind_aurora,aurora_torol,css_csere,racs_torol,vaszon_none";

// Eredmény: lapos mutatók (`idle.<változat>.cpu`: a folyamatfa összes CPU-százaléka; `.renderer`, `.gpu` külön).
// `query`: további címparaméterek `&`-vel kezdve (pl. `&tnPerf=…`); `log`: soronkénti szöveges összefoglaló.
export async function run(sheet = "LiquidGlass", seconds = 8, list = DEFAULT, query = "", {log = () => {}} = {}) {
  const chrome = await launch();
  const out = {};
  try {
    log("Chrome", "| lap:", sheet, "|", seconds, "mp / változat");
    for (const name of list.split(",")) {
      await chrome.open(BASE + "/edit/" + encodeURIComponent(sheet) + "?bench=" + name + "&list=" + name + "&hold=1" + query);
      // A localStorage-kapcsolós változatok (animaciok_ki, hatter_ki) a dobozok megjelenése után egyszer újratöltik a lapot:
      // a mérés csak a második betöltés lecsengése után indulhat.
      await sleep(/_ki$/.test(name) ? 9000 : 4000);
      const kept = await chrome.js("window.__kept ?? null");
      const r = await measure(chrome, Number(seconds));
      Object.assign(out, {["idle." + name + ".cpu"]: +r.total.toFixed(1), ["idle." + name + ".renderer"]: +(r.per.renderer ?? 0).toFixed(1), ["idle." + name + ".gpu"]: +(r.per["gpu-process"] ?? 0).toFixed(1)});
      row(log, name, r, kept == null ? "" : "[" + kept + " animáció]");
    }
    return out;
  } finally { await chrome.close(); }
}

const row = (log, name, r, note = "") => log(name.padEnd(18), r.total.toFixed(0).padStart(4) + "%  ",
  Object.entries(r.per).filter(([, v]) => v >= 1).sort((a, b) => b[1] - a[1]).map(([k, v]) => k + " " + v.toFixed(0) + "%").join(" | "), note);

if (isMain(import.meta)) {
  const args = process.argv.slice(2);
  try {
    if (args[0] === "--url") {
      const chrome = await launch();
      try {
        for (const url of args.slice(1)) {
          await chrome.open(url, "document.readyState === 'complete'");
          await sleep(4000);
          row(console.log, url.slice(-18), await measure(chrome, Number(process.env.TN_SECONDS ?? 8)));
        }
      } finally { await chrome.close(); }
    } else {
      const [sheet, seconds = "8", list = DEFAULT, query = ""] = args;
      await run(sheet, Number(seconds), list, query, {log: console.log});
    }
  } catch (error) { console.log("HIBA:", error.message); }
}
