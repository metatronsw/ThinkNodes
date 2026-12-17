// Dobozok szövege és görgetősávja valódi Chrome-ban: a nyugalmi (kijelöletlen), a kijelölt és a szerkesztett állapot
// képe ugyanaz-e, kijelöléskor villan-e a tartalom, és egyszerre hány görgetősáv látszik.
// Tesztmódú szerver és a próbalapok kellenek: python3 Tests/Perf/make-dobozszoveg.py
// Futtatás: node Tests/Perf/chrome-doboz-szoveg.mjs [képek mappája] [doboz-szűrő, pl. ^md]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {decode} from "./png-compare.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";
import {judge, measure} from "./box-judge.mjs";

const shots = process.argv[2] || "", only = new RegExp(process.argv[3] ?? "."), zoom = Number(process.env.TN_ZOOM ?? 1);
if (shots) mkdirSync(shots, {recursive: true});
const probe = readFileSync(new URL("./box-probe.js", import.meta.url), "utf8");
const chrome = await launch(), io = input(chrome), {js, send} = chrome;
let failed = 0;
try {
  for (const sheet of (process.env.TN_SHEETS ?? "fajlok").split(",")) {
    await openEditor(chrome, "test/dobozszoveg/" + sheet, "", 2500);
    await js(probe + "; 1");
    await js(`(() => { const s = document.createElement("style"); s.textContent = "*{caret-color:transparent!important}"; document.head.append(s); return 1; })()`).catch(() => {});
    const ids = (await js(`[...new Set([...document.querySelectorAll(".editor-canvas [data-node]")].map(e => e.dataset.node))]`)).filter(id => only.test(id));
    for (const id of ids) {
      // A kért nagyítás (TN_ZOOM, alap 1), és a doboz a szabad terület közepére húzva (jobb gombos pásztázás), hogy a panelek ne takarják.
      await zoomAt(chrome, io, 800, 500, zoom);
      for (let turn = 0; turn < 12; turn++) {
        const seen = await js(`__perf.node(${JSON.stringify(id)})`), part = v => Math.max(-380, Math.min(380, v)), dx = part(800 - seen.x), dy = part(500 - seen.y);
        if (Math.abs(dx) < 3 && Math.abs(dy) < 3) break;
        await io.drag([[800 - dx / 2, 500 - dy / 2], [800 + dx / 2, 500 + dy / 2]], 6, {button: "right"}); await sleep(250);
      }
      await io.move(20, 500); await sleep(500);
      const r = await js(`__box.rect(${JSON.stringify(id)})`), clip = {x: r.x, y: r.y, width: r.width, height: r.height, scale: 1};
      const shot = async name => { const data = Buffer.from((await send("Page.captureScreenshot", {format: "png", clip})).result.data, "base64"); if (shots) writeFileSync(`${shots}/${id}-${name}.png`, data); return decode(data); };
      const state = () => js(`__box.state(${JSON.stringify(id)})`);
      if (process.env.TN_FULL) writeFileSync(`${shots}/${id}-0-lap.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
      const passive = await shot("1-passziv");
      await js(`__box.watch(${JSON.stringify(id)})`);
      await io.click(r.full.x, r.full.y); await io.move(20, 500); await sleep(1200);
      const frames = await js("__box.stop()"), selected = await shot("2-kijelolt"), chosen = await state();
      await io.click(r.full.x, r.full.y, {count: 2}); await io.move(20, 500); await sleep(900);
      const edited = await shot("3-szerkesztett"), editing = await state();
      await io.key("Escape"); await sleep(500); await io.key("Escape"); await sleep(200);
      await js(`__box.watch(${JSON.stringify(id)})`);
      await io.click(r.full.l - 60, Math.max(110, r.full.t - 60)); await io.move(20, 500); await sleep(900);
      const leaving = await js("__box.stop()");
      const after = await shot("4-ujra-passziv");
      failed += judge(id, {frames, leaving, chosen, editing, selected: measure(passive, selected), edited: measure(selected, edited), after: measure(passive, after)});
    }
  }
} finally { await chrome.close(); }
console.log(failed ? `\n${failed} eltérés` : "\nMinden doboz egyezik.");
process.exit(failed ? 1 : 0);
