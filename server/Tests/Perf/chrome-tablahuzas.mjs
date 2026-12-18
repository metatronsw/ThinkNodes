// Táblázat méretezése húzással valódi Chrome-ban: az utolsó oszlop szélessége és az utolsó sor magassága kifelé és befelé
// (a doboz széle húzás közben is a rács szélén), a legkeskenyebb oszlop, a sor / oszlop fogó („◦”, tartalmas sort nem töröl),
// és a visszavonás (a fejléc gombja és Cmd + Z) a táblázat lépéseire.
// Tesztmódú szerver és a próbalap kell: python3 Tests/Perf/make-tablazat.py
// Futtatás: node Tests/Perf/chrome-tablahuzas.mjs KÉPEK_MAPPÁJA [doboz, alap: e-ures]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";

const shots = process.argv[2], id = process.argv[3] ?? "e-ures";
mkdirSync(shots, {recursive: true});
const probe = readFileSync(new URL("./table-probe.js", import.meta.url), "utf8");
const chrome = await launch({width: 1600, height: 1060}), io = input(chrome), {js, send} = chrome;
const faults = [];
const check = (ok, what) => { console.log((ok ? "✔ " : "✘ ") + what); if (!ok) faults.push(what); };
const near = (a, b, tolerance = 1) => Math.abs(a - b) <= tolerance;
const state = () => js(`__table.state(${JSON.stringify(id)})`);
const rect = selector => js(`(() => { const el = document.querySelector(${JSON.stringify(selector)}); if (!el) return null; const b = el.getBoundingClientRect(); return {l: b.left, t: b.top, r: b.right, b: b.bottom, w: b.width, h: b.height, text: el.textContent}; })()`);
const shot = async name => writeFileSync(`${shots}/${id}-${name}.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
// A doboz (HTML-rész) és a rács jobb / alsó széle: húzás közben és után is egybe kell esniük.
const edges = s => ({right: +(s.box.r - s.table.r).toFixed(2), bottom: +(s.box.b - s.table.b).toFixed(2), bars: s.bars.length, cols: s.table.w, rows: s.rows.length});
// Lenyomás, mozgatás lépésenként, mérés még lenyomott gombbal, elengedés, újramérés.
async function dragMeasure(from, to, steps = 8) {
  await io.mouse("mouseMoved", ...from); await io.mouse("mousePressed", ...from, 1, "left"); await sleep(120);
  const during = [];
  for (let i = 1; i <= steps; i++) {
    await io.mouse("mouseMoved", from[0] + (to[0] - from[0]) * i / steps, from[1] + (to[1] - from[1]) * i / steps, 1, "left"); await sleep(60);
    if (i % 2 === 0) during.push(edges(await state()));
  }
  await io.mouse("mouseReleased", ...to, 0, "left"); await sleep(500);
  return {during, after: edges(await state())};
}
const flush = (result, what) => {
  const bad = [...result.during, result.after].filter(e => !near(e.right, 0) || !near(e.bottom, 0) || e.bars);
  check(!bad.length, what + (bad.length ? " – " + JSON.stringify(bad[0]) : ` (${result.during.length} közbenső mérés)`));
};

try {
  await openEditor(chrome, "test/tablazat-nezet/szerkesztes", "", 2500);
  await js(probe + "; 1");
  await zoomAt(chrome, io, 760, 520, 1);
  for (let turn = 0; turn < 12; turn++) {
    const seen = await js(`__perf.node(${JSON.stringify(id)})`), part = v => Math.max(-380, Math.min(380, v)), dx = part(560 - seen.x), dy = part(520 - seen.y);
    if (Math.abs(dx) < 3 && Math.abs(dy) < 3) break;
    await io.drag([[760 - dx / 2, 520 - dy / 2], [760 + dx / 2, 520 + dy / 2]], 6, {button: "right"}); await sleep(250);
  }
  await io.move(20, 500); await sleep(600);
  const full = await js(`__perf.node(${JSON.stringify(id)})`), x = full.x - full.w / 2 + 100, y = full.top + 36;
  await io.click(x, y); await io.move(20, 500); await sleep(1200);
  await io.click(x, y, {count: 2}); await io.move(20, 500); await sleep(1000);
  await io.key("Escape"); await sleep(400);
  let s = await state();
  check(s.editing, "a szerkesztő megnyílt");
  // Tartalom a B2 cellába (a fogó ezt a sort / oszlopot nem törölheti).
  for (const letter of "12345") await io.key(letter);
  await io.key("Enter"); await sleep(400);
  s = await state();
  const start = edges(s);
  check(near(start.right, 0) && near(start.bottom, 0), "kiinduláskor a doboz a rács szélén " + JSON.stringify(start));

  // Az utolsó oszlop jobb széle kifelé, majd befelé.
  const lastCol = await rect(".tn-colstrip th:last-child");
  const colFrom = [lastCol.r - 2, lastCol.t + lastCol.h / 2];
  let r = await dragMeasure(colFrom, [colFrom[0] + 90, colFrom[1]]);
  flush(r, "utolsó oszlop kifelé (+90)");
  check(r.after.cols > start.cols + 80, `a rács szélesebb lett (${start.cols} → ${r.after.cols})`);
  const wide = r.after.cols;
  r = await dragMeasure([colFrom[0] + 90, colFrom[1]], [colFrom[0] + 20, colFrom[1]]);
  flush(r, "utolsó oszlop befelé (−70)");
  check(r.after.cols < wide - 60, `a rács keskenyebb lett (${wide} → ${r.after.cols})`);

  // Az utolsó sor alsó széle a sorszámoknál kifelé, majd befelé.
  const lastRow = await js(`(() => { const all = [...document.querySelectorAll(".tn-rowstrip tr:not(.tn-spacer) th")], b = all.at(-1).getBoundingClientRect(); return {l: b.left, r: b.right, t: b.top, b: b.bottom, w: b.width}; })()`);
  const cursor = await js(`(() => { const th = [...document.querySelectorAll(".tn-rowstrip tr:not(.tn-spacer) th")].at(-1); th.dispatchEvent(new PointerEvent("pointermove", {clientX: ${lastRow.l + lastRow.w / 2}, clientY: ${lastRow.b - 2}, bubbles: true})); return th.style.cursor; })()`);
  check(cursor === "row-resize", "a sorszám alsó szélén sorméretező kurzor (" + cursor + ")");
  const rowFrom = [lastRow.l + lastRow.w / 2, lastRow.b - 2];
  const high = (await state()).table.h;
  r = await dragMeasure(rowFrom, [rowFrom[0], rowFrom[1] + 40]);
  flush(r, "utolsó sor kifelé (+40)");
  const taller = (await state()).table.h;
  check(taller > high + 30, `a rács magasabb lett (${high} → ${taller})`);
  r = await dragMeasure([rowFrom[0], rowFrom[1] + 40], [rowFrom[0], rowFrom[1] - 30]);
  flush(r, "utolsó sor befelé (−70, a legkisebbig)");
  const lowest = await js(`[...document.querySelectorAll(".tn-table-scroll tbody tr:not(.tn-spacer)")].at(-1).getBoundingClientRect().height`);
  check(lowest >= 21, `a legalacsonyabb sor is elég a betűnek (${lowest.toFixed(1)} px)`);

  // A B oszlop (benne 12345) a legkeskenyebbre: egy betű / „…” elfér, nem tűnik üresnek.
  const colB = await rect(".tn-colstrip th:nth-child(2)");
  r = await dragMeasure([colB.r - 2, colB.t + colB.h / 2], [colB.r - 200, colB.t + colB.h / 2]);
  const cellB = await js(`(() => { const td = [...document.querySelectorAll(".tn-table-scroll tbody td")].find(td => td.textContent === "12345"); if (!td) return {w: 0, text: "(nincs)", over: false}; const b = td.getBoundingClientRect(); return {w: b.width, text: td.textContent, over: td.scrollWidth > td.clientWidth, x: b.left, y: b.top, h: b.height}; })()`);
  check(cellB.w >= 27 && cellB.w <= 30 && cellB.over, `a legkeskenyebb oszlop ${cellB.w.toFixed(1)} px („${cellB.text}”, rövidítve: ${cellB.over})`);
  if (cellB.w) writeFileSync(`${shots}/${id}-cella.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png", clip: {x: cellB.x - 30, y: cellB.y - 10, width: cellB.w + 60, height: cellB.h + 20, scale: 4}})).result.data, "base64"));
  flush(r, "B oszlop a legkeskenyebbre");
  await shot("keskeny");

  // A fogók jele „◦”.
  const marks = await js(`[...document.querySelectorAll(".tn-grow")].map(el => el.textContent)`);
  check(marks.length === 2 && marks.every(m => m === "◦"), "a fogók jele ◦ (" + marks.join(", ") + ")");
  // A sorfogó felfelé: a 2. sor (12345) megmarad.
  const rowsBefore = (await state()).rows.length;
  const grow = await rect(".tn-grow-row");
  r = await dragMeasure([grow.l + grow.w / 2, grow.t + grow.h / 2], [grow.l + grow.w / 2, grow.t - 400], 10);
  const rowsAfter = (await state()).rows.length;
  check(rowsAfter === 2, `a sorfogó csak az üres sorokat törölte (${rowsBefore} → ${rowsAfter})`);
  flush(r, "sorfogó felfelé");
  // Az oszlopfogó balra: a B oszlop (12345) megmarad.
  const growCol = await rect(".tn-grow-col");
  await dragMeasure([growCol.l + growCol.w / 2, growCol.t + growCol.h / 2], [growCol.l - 600, growCol.t + growCol.h / 2], 10);
  const colsAfter = await js(`document.querySelectorAll(".tn-colstrip th").length`);
  check(colsAfter === 2, `az oszlopfogó csak az üres oszlopokat törölte (5 → ${colsAfter})`);
  await shot("fogok-utan");

  // Visszavonás: a fejléc gombja, majd Cmd + Z (a táblázat saját lépései).
  await io.move(20, 500);
  const undoButton = await rect('.worksheet-history button[aria-label="Visszavonás"]');
  check(!!undoButton, "a fejlécben van Visszavonás gomb");
  if (undoButton) { await io.click(undoButton.l + undoButton.w / 2, undoButton.t + undoButton.h / 2); await sleep(500); }
  const colsUndo = await js(`document.querySelectorAll(".tn-colstrip th").length`);
  check(colsUndo === 5, `a gomb visszavonta az oszlopok törlését (${colsAfter} → ${colsUndo})`);
  await io.key("z", ["meta"]); await sleep(500);
  const rowsUndo = (await state()).rows.length;
  check(rowsUndo === rowsBefore, `Cmd + Z visszavonta a sorok törlését (${rowsAfter} → ${rowsUndo})`);
  const redoButton = await rect('.worksheet-history button[aria-label="Újra"]');
  if (redoButton) { await io.click(redoButton.l + redoButton.w / 2, redoButton.t + redoButton.h / 2); await sleep(500); }
  check((await state()).rows.length === 2, "az Újra gomb újra törölte a sorokat");
  s = await state();
  const end = edges(s);
  check(near(end.right, 0) && near(end.bottom, 0), "a végén is a doboz a rács szélén " + JSON.stringify(end));
  await io.key("Escape"); await sleep(600);
} finally { await chrome.close(); }
console.log(faults.length ? `\n${faults.length} hiba` : "\nMinden rendben.");
process.exit(faults.length ? 1 : 0);
