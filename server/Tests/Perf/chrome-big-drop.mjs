// 12 MiB fölötti fájlok ráhúzása a szerkesztő vásznára, valódi Chrome-ban (CDP `Input.dispatchDragEvent`, valódi fájlokkal).
// A nagy kép és hang médiadoboz lesz, a többi dokumentumdoboz; a fájl a lap mappájába kerül (streamelt /api/folder-upload).
// Tesztmódú szerver kell (`--test`). A próbalap: `test/nagy-fajl` (a feltöltött fájlok a mappájában maradnak).
// Használat: node Tests/Perf/chrome-big-drop.mjs FÁJL… (pl. 13 MiB-os .png, .wav, .bin)
import {statSync} from "node:fs";
import {basename, resolve} from "node:path";
import {launch, sleep, openEditor, isMain, BASE} from "./chrome.mjs";

export async function run(files, sheet = "test/nagy-fajl") {
  const chrome = await launch(), out = {}, errors = [];
  await chrome.send("Runtime.enable");
  chrome.listeners.push(m => {
    if (m.method === "Runtime.exceptionThrown") errors.push(m.params.exceptionDetails?.exception?.description?.split("\n")[0]);
    if (m.method === "Runtime.consoleAPICalled" && m.params.type === "error") errors.push(m.params.args.map(a => a.value ?? a.description).join(" ").slice(0, 200));
  });
  try {
    await openEditor(chrome, sheet, "", 3000);
    const count = () => chrome.js("document.querySelectorAll('[data-node]').length");
    const ids = () => chrome.js("[...document.querySelectorAll('[data-node]')].map(g => g.dataset.node)");
    for (const [i, file] of files.entries()) {
      const path = resolve(file), size = statSync(path).size;
      const before = await count(), known = await ids();
      const area = await chrome.js("__perf.area()");
      const x = area.left + 200 + i * 280, y = area.top + 220;
      const data = {items: [], files: [path], dragOperationsMask: 1};
      const t0 = Date.now();
      for (const type of ["dragEnter", "dragOver", "drop"]) { await chrome.send("Input.dispatchDragEvent", {type, x, y, data}); await sleep(80); }
      let after = before;
      for (let k = 0; k < 120 && after === before; k++) { await sleep(250); after = await count(); }
      const fresh = (await ids()).find(id => !known.includes(id));
      const box = await chrome.js(`(() => {
        const g = document.querySelector('[data-node="${fresh}"]');
        if (!g) return null;
        return {type: g.dataset.type, label: g.getAttribute('aria-label'), media: !!g.querySelector('img, audio, video, image'),
          problem: document.querySelector('.problem, [role=alert]')?.textContent?.trim().slice(0, 160) ?? null};
      })()`);
      out[basename(path)] = {MiB: +(size / 1048576).toFixed(1), seconds: +((Date.now() - t0) / 1000).toFixed(1), added: after - before, ...box};
    }
    // A mentés: a lap a szerveren (a dobozok és a fájlhivatkozásuk).
    await sleep(2500);
    const saved = await (await fetch(BASE + "/api/worksheet/" + sheet)).json();
    out.saved = saved.nodes.map(n => [n.type, n.file?.asset, n.file?.source ?? null].join(" · "));
    out.errors = errors;
    return out;
  } finally {
    await chrome.close();
  }
}

if (isMain(import.meta)) {
  const files = process.argv.slice(2);
  if (!files.length) { console.log("Használat: node Tests/Perf/chrome-big-drop.mjs FÁJL…"); process.exit(1); }
  console.log(JSON.stringify(await run(files), null, 2));
}
