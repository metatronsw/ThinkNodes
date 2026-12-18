// „Tartalom a dobozhoz” táblázat (t-illesztett) valódi Chrome-ban (docs/tablazat-illesztes-plan.md): a doboz sarka nagyít;
// szerkesztés közben a nagyítás rögzül, és oszlop- / sorhúzásnál, a „◦” fogóknál és gépeléskor a doboz élőben követi a
// rácsot (0 hézag, a fogott él a mutató alatt), a fejlécsávok a rács soraihoz / oszlopaihoz igazodnak, kilépéskor nincs ugrás.
// Tesztmódú szerver és a próbalap kell: python3 Tests/Perf/make-tablazat.py
// Futtatás: node Tests/Perf/chrome-tablaillesztes.mjs KÉPEK_MAPPÁJA [doboz, alap: t-illesztett]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";

const shots = process.argv[2], id = process.argv[3] ?? "t-illesztett";
mkdirSync(shots, {recursive: true});
const probe = readFileSync(new URL("./table-probe.js", import.meta.url), "utf8");
const chrome = await launch({width: 1600, height: 1060}), io = input(chrome), {js, send} = chrome;
const faults = [];
const check = (ok, what) => { console.log((ok ? "✔ " : "✘ ") + what); if (!ok) faults.push(what); };
const shot = async name => writeFileSync(`${shots}/${name}.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
const look = async () => js(`(() => { const s = __table.state(${JSON.stringify(id)}); const fit = document.querySelector('[data-node-part="${id}"] .table-fit');
  const tr = fit && getComputedStyle(fit).transform; const t = s.table, b = s.box;
  return {box: b && [b.l, b.t, b.w, b.h].map(v => +v.toFixed(1)), gapR: b && t ? +(b.r - t.r).toFixed(1) : null, gapB: b && t ? +(b.b - t.b).toFixed(1) : null,
    scale: tr && tr !== "none" ? +new DOMMatrix(tr).a.toFixed(3) : 1, editing: s.editing, rows: s.rows?.length, rowShift: +(s.rowShift ?? 0), colShift: +(s.colShift ?? 0)}; })()`);
const gapless = m => Math.abs(m.gapR) <= 1 && Math.abs(m.gapB) <= 1;
// Húzás lépésenként; a közbenső és a végső mérés hézag nélküli, a nagyítás állandó (szerkesztés közben).
async function drag(from, to, what, {steps = 8, scale = null} = {}) {
  await io.mouse("mouseMoved", ...from); await io.mouse("mousePressed", ...from, 1, "left"); await sleep(120);
  const seen = [];
  for (let i = 1; i <= steps; i++) {
    await io.mouse("mouseMoved", from[0] + (to[0] - from[0]) * i / steps, from[1] + (to[1] - from[1]) * i / steps, 1, "left"); await sleep(60);
    if (i % 2 === 0) seen.push(await look());
  }
  await io.mouse("mouseReleased", ...to, 0, "left"); await sleep(600);
  const after = await look();
  seen.push(after);
  const bad = seen.find(m => !gapless(m) || (scale != null && Math.abs(m.scale - scale) > .002) || m.rowShift > 1 || m.colShift > 1);
  check(!bad, what + (bad ? " – " + JSON.stringify(bad) : ` (hézag 0, ${seen.length} mérés, nagyítás ${after.scale})`));
  return after;
}
const rect = sel => js(`(() => { const el = document.querySelector(${JSON.stringify(sel)}); if (!el) return null; const b = el.getBoundingClientRect(); return {l: b.left, t: b.top, r: b.right, b: b.bottom, w: b.width, h: b.height}; })()`);
const lastRowRect = () => js(`(() => { const b = [...document.querySelectorAll(".tn-rowstrip tr:not(.tn-spacer) th")].at(-1).getBoundingClientRect(); return {l: b.left, w: b.width, t: b.top, b: b.bottom}; })()`);
try {
  await openEditor(chrome, "test/tablazat-nezet/tablak", "", 2500);
  await js(probe + "; 1");
  await zoomAt(chrome, io, 760, 520, 1);
  for (let turn = 0; turn < 12; turn++) {
    const seen = await js(`__perf.node(${JSON.stringify(id)})`), part = v => Math.max(-380, Math.min(380, v)), dx = part(560 - seen.x), dy = part(480 - seen.y);
    if (Math.abs(dx) < 3 && Math.abs(dy) < 3) break;
    await io.drag([[760 - dx / 2, 520 - dy / 2], [760 + dx / 2, 520 + dy / 2]], 6, {button: "right"}); await sleep(250);
  }
  await io.move(20, 500); await sleep(600);
  const full = await js(`__perf.node(${JSON.stringify(id)})`), x = full.x - full.w / 2 + 100, y = full.top + 36;
  await io.click(x, y); await io.move(20, 500); await sleep(1000);
  let m = await look();
  check(gapless(m), "kijelölve hézag nélkül " + JSON.stringify(m));
  // A doboz sarka: nagyítás (kijelölve).
  let box = m.box;
  m = await drag([box[0] + box[2] - 1, box[1] + box[3] - 1], [box[0] + box[2] + 120, box[1] + box[3] + 20], "sarok kifelé: nagyít");
  check(m.scale > 0.9, "a nagyítás nőtt (" + m.scale + ")");
  box = m.box;
  m = await drag([box[0] + box[2] - 1, box[1] + box[3] - 1], [box[0] + box[2] - 60, box[1] + box[3] - 40], "sarok befelé: kicsinyít");
  await io.click(x, y, {count: 2}); await io.move(20, 500); await sleep(1000);
  await io.key("Escape"); await sleep(400);
  m = await look();
  const scale = m.scale;
  check(m.editing && gapless(m) && m.rowShift <= 1 && m.colShift <= 1, "szerkesztő: hézag nélkül, a sávok a rácshoz igazodnak " + JSON.stringify(m));
  await shot("1-szerkeszto");
  // Utolsó oszlop jobb széle kifelé: az él a mutató alatt marad.
  const lastCol = await rect(".tn-colstrip th:last-child");
  await drag([lastCol.r - 2, lastCol.t + lastCol.h / 2], [lastCol.r + 78, lastCol.t + lastCol.h / 2], "utolsó oszlop +80", {scale});
  const colAfter = await rect(".tn-colstrip th:last-child");
  check(Math.abs(colAfter.r - (lastCol.r + 80)) <= 1.5, `az oszlop széle a mutató alatt (${(colAfter.r - (lastCol.r + 80)).toFixed(1)} px)`);
  await drag([colAfter.r - 2, colAfter.t + colAfter.h / 2], [colAfter.r - 42, colAfter.t + colAfter.h / 2], "utolsó oszlop −40", {scale});
  // Utolsó sor alsó széle: a sorszámsávban fogva sormagasság (nem új sor).
  const rowsBefore = (await look()).rows, row = await lastRowRect();
  await drag([row.l + row.w / 2, row.b - 2], [row.l + row.w / 2, row.b + 28], "utolsó sor +30", {scale});
  const rowAfter = await lastRowRect();
  check((await look()).rows === rowsBefore, `a sorok száma nem változott (${rowsBefore})`);
  check(Math.abs(rowAfter.b - (row.b + 30)) <= 1.5, `a sor alja a mutató alatt (${(rowAfter.b - (row.b + 30)).toFixed(1)} px)`);
  // Fogók: +2 oszlop, +3 sor.
  const gc = await rect(".tn-grow-col");
  await drag([gc.l + gc.w / 2, gc.t + gc.h / 2], [gc.l + gc.w / 2 + 170 * scale, gc.t + gc.h / 2], "oszlopfogó +2 oszlop", {steps: 10, scale});
  const gr = await rect(".tn-grow-row"), rowsGrow = (await look()).rows;
  const grown = await drag([gr.l + gr.w / 2, gr.t + gr.h / 2], [gr.l + gr.w / 2, gr.t + gr.h / 2 + 80 * scale], "sorfogó +3 sor", {steps: 10, scale});
  check(grown.rows === rowsGrow + 3, `a sorfogó 3 sort adott hozzá (${rowsGrow} → ${grown.rows})`);
  await shot("2-fogok");
  // Gépelés egy cellába: semmi nem mozdul.
  const cell = await rect(".tn-table-scroll tbody tr:not(.tn-spacer) td");
  await io.click(cell.l + 5, cell.t + 5); await sleep(200);
  for (const letter of "Hosszu szoveg ami nem fer el") await io.key(letter);
  await io.key("Enter"); await sleep(500);
  m = await look();
  check(gapless(m) && Math.abs(m.scale - scale) <= .002, "gépelés után hézag nélkül, a nagyítás marad " + JSON.stringify(m));
  // Visszavonás (Cmd + Z): a doboz a táblával együtt lép vissza.
  await io.key("z", ["meta"]); await sleep(500);
  m = await look();
  check(gapless(m), "visszavonás után hézag nélkül " + JSON.stringify(m));
  const editingBox = m.box;
  await io.key("Escape"); await sleep(800);
  m = await look();
  check(!m.editing && gapless(m) && m.box.every((v, i) => Math.abs(v - editingBox[i]) <= .5), "kilépéskor a doboz nem ugrik " + JSON.stringify(m.box) + " ← " + JSON.stringify(editingBox));
  await io.click(full.x - full.w / 2 - 120, full.top - 100); await io.move(20, 500); await sleep(1500);
  m = await look();
  check(gapless(m) && m.box.every((v, i) => Math.abs(v - editingBox[i]) <= .5), "nyugalmi kép: ugyanaz a doboz " + JSON.stringify(m));
  await shot("3-passziv");
} finally { await chrome.close(); }
console.log(faults.length ? `\n${faults.length} hiba` : "\nMinden rendben.");
process.exit(faults.length ? 1 : 0);
