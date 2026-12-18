// Táblázat szerkesztése gépeléssel valódi Chrome-ban (a safari-tablaszerk.py párja): a szerkesztes lap táblázataiba szöveget,
// számot és képletet ír, minden beírás után méri a dobozt és a rácsot (table-probe.js), a végén a szerkesztőt bezárja, és az
// újra nyugalmi képhez veti a szerkesztés utáni és az újra megnyitott szerkesztő képét (table-judge.mjs).
// Tesztmódú szerver és a próbalap kell: python3 Tests/Perf/make-tablazat.py
// Futtatás: node Tests/Perf/chrome-tablaszerk.mjs KÉPEK_MAPPÁJA [doboz-szűrő, pl. ^e-ures]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";
import {judgeTable} from "./table-judge.mjs";

// Beírások a kattintott cellától lefelé: szöveg, egész és tört szám, ékezetes és túl hosszú szöveg, képletek.
export const ENTRIES = ["Szoveg", "12345", "-3,5", "Hosszu szoveg, ami nem fer el a cellaban", "=B2*2", "=SUM(B2:B3)", "árvíztűrő", "1e6"];

const shots = process.argv[2], only = new RegExp(process.argv[3] ?? ".");
mkdirSync(shots, {recursive: true});
const probe = readFileSync(new URL("./table-probe.js", import.meta.url), "utf8");
const chrome = await launch({width: 1600, height: 1060}), io = input(chrome), {js, send} = chrome;
const results = [];
let failed = 0;
try {
  await openEditor(chrome, "test/tablazat-nezet/szerkesztes", "", 2500);
  await js(probe + "; 1");
  const ids = (await js(`[...new Set([...document.querySelectorAll(".editor-canvas [data-node]")].map(e => e.dataset.node))]`)).filter(id => only.test(id));
  for (const id of ids) {
    await zoomAt(chrome, io, 760, 520, 1);
    for (let turn = 0; turn < 12; turn++) {
      const seen = await js(`__perf.node(${JSON.stringify(id)})`), part = v => Math.max(-380, Math.min(380, v)), dx = part(760 - seen.x), dy = part(520 - seen.y);
      if (Math.abs(dx) < 3 && Math.abs(dy) < 3) break;
      await io.drag([[760 - dx / 2, 520 - dy / 2], [760 + dx / 2, 520 + dy / 2]], 6, {button: "right"}); await sleep(250);
    }
    await io.move(20, 500); await sleep(600);
    const states = {}, inner = await js("innerWidth");
    const shot = async (name, image = true) => {
      if (image) writeFileSync(`${shots}/${id}-${name}.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
      states[name] = await js(`__table.state(${JSON.stringify(id)})`);
    };
    await shot("1-passziv");
    const full = await js(`__perf.node(${JSON.stringify(id)})`), x = full.x - full.w / 2 + 100, y = full.top + 36;
    const away = [full.x - full.w / 2 - 80, Math.max(110, full.top - 80)];
    await io.click(x, y); await io.move(20, 500); await sleep(1200);
    await io.click(x, y, {count: 2}); await io.move(20, 500); await sleep(1000);
    await io.key("Escape"); await sleep(400);
    await shot("2-szerkeszto", false);
    if (!states["2-szerkeszto"].editing) console.log(id, "nem nyílt meg a szerkesztő");
    // Csak a meglévő sorokba (a kattintott 2. sortól lefelé): az utolsó sor alatti lefelé nyíl új sort nyit.
    const entries = ENTRIES.slice(0, Math.max(1, (states["2-szerkeszto"].rows?.length ?? 2) - 1));
    for (const [n, text] of entries.entries()) {
      for (const letter of text) await io.key(letter);
      await io.key("Enter"); await sleep(300);
      await shot("g" + (n + 1), false);
      if (n + 1 < entries.length) { await io.key("ArrowDown"); await sleep(120); }
    }
    await shot("3-gepelt");
    await io.key("Escape"); await sleep(800);
    await shot("3c-szerkesztes-utan");
    await io.click(...away); await io.move(20, 500); await sleep(2000);
    await shot("4-ujra-passziv");
    // Újra megnyitva: a szerkesztő a mentett tartalommal ugyanúgy néz ki.
    await io.click(x, y); await io.move(20, 500); await sleep(1200);
    await io.click(x, y, {count: 2}); await io.move(20, 500); await sleep(1000);
    await io.key("Escape"); await sleep(400);
    await shot("5-ujra-szerkeszto");
    await io.key("Escape"); await sleep(500);
    await io.click(...away); await sleep(800);
    const record = {id, inner, states, prefer: ["4-ujra-passziv"]};
    results.push(record);
    failed += judgeTable(shots, record) ? 1 : 0;
  }
} finally { await chrome.close(); }
writeFileSync(`${shots}/meres.json`, JSON.stringify(results, null, 1));
console.log(failed ? `\n${failed} doboz hibás` : "\nMinden táblázat rendben.");
process.exit(failed ? 1 : 0);
