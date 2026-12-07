// Nyugalmi kép (`contentRest: "img"`) ↔ élő HTML váltás valódi Chrome-ban, 2026-12-07. Működési ellenőrzés, nem mérés.
// A `test/gorgetes/tipusok` lap görgetett dobozain (mentett `scroll`):
//   1. a nyugalmi kép a mentett görgetési helyet mutatja: a doboz belseje képként és kijelölés után élőként (a mentett
//      helyre görgetve) képpontra közel azonos;
//   TN_SHOTS=MAPPA: a két kép dobozonként (…-kep.png, …-elo.png)
//   2. kijelöléskor nincs villanás: minden képkockában látszik vagy a kép (betöltve), vagy a görgetett élő tartalom,
//      és az élő tartalom első látható képkockája már a mentett helyen áll (nem ugrik 0-ról).
// Használat: node Tests/Perf/chrome-rest-switch.mjs [LAP]   (szerver a 8888-on)
import {launch, sleep, input, openEditor, focusNode, isMain} from "./chrome.mjs";
import {writeFileSync, mkdirSync} from "node:fs";

const IDS = ["t-md", "t-txt", "f-swift", "t-budget", "t-csv"];

// Képkockánkénti mintavétel a dobozról: kép (betöltve) / élő (görgetési hely) / üres.
const SAMPLER = id => `(() => {
  const frames = [];
  const scroller = box => [box, ...box.querySelectorAll("*")].filter(el => el.scrollHeight > el.clientHeight + 2 || el.scrollWidth > el.clientWidth + 2)
    .sort((a, b) => b.clientWidth * b.clientHeight - a.clientWidth * a.clientHeight)[0] ?? null;
  const step = () => {
    // A tartalom a doboz HTML-rétegében (editor.js NodeHtml), a régi rajzon a csoportjában.
    const box = document.querySelector('.node-html[data-node-part="${id}"]') ?? document.querySelector('[data-node="${id}"]');
    // A nyugalmi kép, vagy váltáskor az élő tartalom fölött tartott képe (editor.js restHandover).
    const image = box?.querySelector("img.node-rest, img.node-rest-handover");
    if (image) frames.push(image.complete && image.naturalWidth > 0 ? "img" : "img-loading");
    else {
      // Élő tartalom: van szövege és mérete (a görgethető elem a görgetési helyével; elrendezés előtt még nem görgethető).
      const content = box?.querySelector(".node-file-frame");
      const shown = content && content.getBoundingClientRect().height > 0 && content.textContent.trim().length > 0;
      const el = box && scroller(box);
      frames.push(!shown ? "empty" : "live:" + (el ? Math.round(el.scrollTop) : "-"));
    }
    if (frames.length < 90) requestAnimationFrame(step); else window.__restFrames = frames;
  };
  window.__restFrames = null;
  requestAnimationFrame(step);
  return 1;
})()`;

async function shot(chrome, rect) {
  const inset = 8;
  const clip = {x: rect.x - rect.w / 2 + inset, y: rect.y - rect.h / 2 + inset, width: rect.w - 2 * inset, height: rect.h - 2 * inset, scale: 1};
  return (await chrome.send("Page.captureScreenshot", {format: "png", clip})).result.data;
}

// Az eltérő képpontok aránya (csatornánként 24 fölött), a két kép ±2 képpontos eltolásai közül a legkisebb: az élő
// HTML és a szerver képe között a szöveg alapvonala képpontnyit eltérhet, ez nem görgetési hiba.
async function difference(chrome, a, b) {
  return chrome.js(`(async () => { const load = data => new Promise((resolve, reject) => { const image = new Image(); image.onload = () => resolve(image); image.onerror = reject; image.src = "data:image/png;base64," + data; });
    const [p, q] = await Promise.all([load(${JSON.stringify(a)}), load(${JSON.stringify(b)})]);
    const pixels = image => { const c = document.createElement("canvas"); c.width = p.width; c.height = p.height; const x = c.getContext("2d"); x.drawImage(image, 0, 0); return x.getImageData(0, 0, c.width, c.height).data; };
    const u = pixels(p), v = pixels(q), w = p.width, h = p.height; let best = Infinity;
    for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) {
      let differing = 0, count = 0;
      for (let y = 2; y < h - 2; y++) for (let x = 2; x < w - 2; x++) {
        const i = (y * w + x) * 4, j = ((y + dy) * w + x + dx) * 4; count++;
        if (Math.max(Math.abs(u[i] - v[j]), Math.abs(u[i + 1] - v[j + 1]), Math.abs(u[i + 2] - v[j + 2])) > 24) differing++;
      }
      best = Math.min(best, 100 * differing / count);
    }
    return +best.toFixed(2); })()`);
}

export async function run(sheet = "test/gorgetes/tipusok", {log = console.log} = {}) {
  const chrome = await launch({width: 1400, height: 900});
  const io = input(chrome), results = {};
  let failed = 0;
  try {
    for (const id of IDS) {
      await openEditor(chrome, sheet, "", 3500);
      const at = await focusNode(chrome, io, id, 1);
      if (!at) { log("  ✘ " + id + ": nincs ilyen doboz"); failed++; continue; }
      await sleep(1200);
      const resting = await chrome.js(`!!document.querySelector('[data-node="${id}"] img.node-rest, [data-node-part="${id}"] img.node-rest')`);
      const picture = await shot(chrome, at);
      await chrome.js(SAMPLER(id));
      // A doboz bal szélére kattintva: a tartalomban link vagy gomb is lehet.
      await io.click(at.x - at.w / 2 + 3, at.y);
      await sleep(2200);
      const frames = await chrome.js("window.__restFrames") ?? [];
      // Az élő tartalom a kijelölés után: a kép a doboz belsejéről (a kijelölés kerete kívül esik).
      const live = await shot(chrome, at);
      const diff = await difference(chrome, picture, live);
      if (process.env.TN_SHOTS) { mkdirSync(process.env.TN_SHOTS, {recursive: true}); writeFileSync(process.env.TN_SHOTS + "/" + id + "-kep.png", Buffer.from(picture, "base64")); writeFileSync(process.env.TN_SHOTS + "/" + id + "-elo.png", Buffer.from(live, "base64")); }
      const empty = frames.filter(f => f === "empty").length;
      // Az élő tartalom látható képkockái: a görgetési hely nem változhat (a 0-ról a mentett helyre ugrás villanás).
      const places = frames.filter(f => f.startsWith("live:")).map(f => f.slice(5));
      const firstLive = places[0], lastLive = places.at(-1);
      const jump = places.length > 0 && new Set(places).size > 1;
      // A képpont-eltérés tájékoztató (a szerver képe és az élő HTML betűrajzolása, görgetősávja eltér); a hiba a görgetési
      // hely: az élő tartalom a mentett helyen áll (nem 0), és látható állapotban nem mozdul.
      const ok = resting && diff < 12 && empty === 0 && !jump && Number(lastLive) > 0;
      if (!ok) failed++;
      results[id] = {resting, diff, empty, firstLive, lastLive, loading: frames.filter(f => f === "img-loading").length, frames: [...new Set(frames)].join(" ")};
      log((ok ? "  ✔ " : "  ✘ ") + id + ": " + JSON.stringify(results[id]));
    }
  } finally { await chrome.close(); }
  log("\nEredmény: " + (failed ? "NEM FELELT MEG (" + failed + ")" : "MEGFELELT"));
  return {results, failed};
}

if (isMain(import.meta)) {
  const {failed} = await run(process.argv[2]);
  process.exit(failed ? 1 : 0);
}
