// Táblázatdobozok nézetei valódi Chrome-ban (a safari-tablazat.py párja): nyugalmi kép, kijelölt, szerkesztett (cella
// nyitva és zárva), szerkesztés után kijelölt és újra nyugalmi állapot képe és mérése (table-probe.js); az értékelést a
// table-judge.mjs végzi. Tesztmódú szerver és a próbalap kell: python3 Tests/Perf/make-tablazat.py
// Futtatás: node Tests/Perf/chrome-tablazat.mjs KÉPEK_MAPPÁJA [doboz-szűrő, pl. ^t-alap]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";
import {judgeTable} from "./table-judge.mjs";

const shots = process.argv[2], only = new RegExp(process.argv[3] ?? "."), zoom = Number(process.env.TN_ZOOM ?? 1);
mkdirSync(shots, {recursive: true});
const probe = readFileSync(new URL("./table-probe.js", import.meta.url), "utf8");
const chrome = await launch({width: 1600, height: 1060}), io = input(chrome), {js, send} = chrome;
const results = [];
let failed = 0;
try {
  for (const sheet of (process.env.TN_SHEETS ?? "tablak").split(",")) {
    await openEditor(chrome, "test/tablazat-nezet/" + sheet, "", 2500);
    await js(probe + "; 1");
    await js(`(() => { const s = document.createElement("style"); s.textContent = "*{caret-color:transparent!important}"; document.head.append(s); return 1; })()`).catch(() => {});
    const ids = (await js(`[...new Set([...document.querySelectorAll(".editor-canvas [data-node]")].map(e => e.dataset.node))]`)).filter(id => only.test(id));
    for (const id of ids) {
      await zoomAt(chrome, io, 760, 520, zoom);
      for (let turn = 0; turn < 12; turn++) {
        const seen = await js(`__perf.node(${JSON.stringify(id)})`), part = v => Math.max(-380, Math.min(380, v)), dx = part(760 - seen.x), dy = part(520 - seen.y);
        if (Math.abs(dx) < 3 && Math.abs(dy) < 3) break;
        await io.drag([[760 - dx / 2, 520 - dy / 2], [760 + dx / 2, 520 + dy / 2]], 6, {button: "right"}); await sleep(250);
      }
      await io.move(20, 500); await sleep(600);
      const states = {}, inner = await js("innerWidth");
      const shot = async name => {
        writeFileSync(`${shots}/${id}-${name}.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
        states[name] = await js(`__table.state(${JSON.stringify(id)})`);
      };
      await shot("1-passziv");
      const full = await js(`__perf.node(${JSON.stringify(id)})`), x = full.x - full.w / 2 + 100, y = Math.max(full.top, 160) + 36;   // a képernyőnél magasabb dobozban a látható részen
      await io.click(x, y); await io.move(20, 500); await sleep(1200);
      await shot("2-kijelolt");
      await io.click(x, y, {count: 2}); await io.move(20, 500); await sleep(1000);
      await shot("3-szerkesztett");
      await io.key("Escape"); await sleep(500);
      await shot("3b-cella-zarva");
      await io.key("Escape"); await sleep(800);
      await shot("3c-szerkesztes-utan");
      await io.click(full.x - full.w / 2 - 80, Math.max(110, full.top - 80)); await io.move(20, 500); await sleep(1400);
      await shot("4-ujra-passziv");
      const record = {id, inner, states};
      results.push(record);
      failed += judgeTable(shots, record) ? 1 : 0;
    }
  }
} finally { await chrome.close(); }
writeFileSync(`${shots}/meres.json`, JSON.stringify(results, null, 1));
console.log(failed ? `\n${failed} doboz hibás` : "\nMinden táblázat rendben.");
process.exit(failed ? 1 : 0);
