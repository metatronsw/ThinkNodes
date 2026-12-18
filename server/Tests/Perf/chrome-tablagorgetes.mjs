// Táblázat görgetése valódi Chrome-ban (t-gorgo): a saját görgetősávok mérete (legalább 50 px) kijelölve és szerkesztés
// közben ugyanaz; szerkesztés közben a függőleges és a vízszintes hüvelyk megfogható és húzható, a görgő görget, a
// fejlécsávok együtt mozognak a ráccsal; kilépés után a görgetés megmarad.
// Tesztmódú szerver és a próbalap kell: python3 Tests/Perf/make-tablazat.py
// Futtatás: node Tests/Perf/chrome-tablagorgetes.mjs KÉPEK_MAPPÁJA [doboz, alap: t-gorgo]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";

const shots = process.argv[2], id = process.argv[3] ?? "t-gorgo";
mkdirSync(shots, {recursive: true});
const probe = readFileSync(new URL("./table-probe.js", import.meta.url), "utf8");
const chrome = await launch({width: 1600, height: 1060}), io = input(chrome), {js, send} = chrome;
const faults = [];
const check = (ok, what) => { console.log((ok ? "✔ " : "✘ ") + what); if (!ok) faults.push(what); };
const shot = async name => writeFileSync(`${shots}/${id}-${name}.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
const state = () => js(`__table.state(${JSON.stringify(id)})`);
const bar = (s, axis) => s.bars.find(b => new RegExp("\\b" + axis + "\\b").test(b.cls));
const length = (b, axis) => b ? (axis === "y" ? b.h : b.w) : 0;
try {
  await openEditor(chrome, "test/tablazat-nezet/tablak", "", 2500);
  await js(probe + "; 1");
  await zoomAt(chrome, io, 760, 520, 1);
  for (let turn = 0; turn < 12; turn++) {
    const seen = await js(`__perf.node(${JSON.stringify(id)})`), part = v => Math.max(-380, Math.min(380, v)), dx = part(700 - seen.x), dy = part(520 - seen.y);
    if (Math.abs(dx) < 3 && Math.abs(dy) < 3) break;
    await io.drag([[760 - dx / 2, 520 - dy / 2], [760 + dx / 2, 520 + dy / 2]], 6, {button: "right"}); await sleep(250);
  }
  await io.move(20, 500); await sleep(600);
  const full = await js(`__perf.node(${JSON.stringify(id)})`), x = full.x - full.w / 2 + 100, y = full.top + 36;
  await io.click(x, y); await io.move(20, 500); await sleep(1000);
  // Kijelölve (a nyugalmi kép sávjai SVG-ben vannak, a mérő ott nem látja őket; a képegyezést chrome-tablazat.mjs nézi).
  let s = await state();
  const rest = {x: bar(s, "x"), y: bar(s, "y")};
  check(length(rest.y, "y") >= 50 && length(rest.x, "x") >= 50, `kijelölve két sáv, legalább 50 px (${length(rest.y, "y").toFixed(1)}, ${length(rest.x, "x").toFixed(1)})`);
  await io.click(x, y, {count: 2}); await io.move(20, 500); await sleep(1000);
  await io.key("Escape"); await sleep(400);
  s = await state();
  check(s.editing, "a szerkesztő megnyílt");
  const edit = {x: bar(s, "x"), y: bar(s, "y")};
  check(["x", "y"].every(a => edit[a] && Math.abs(length(edit[a], a) - length(rest[a], a)) <= 1), `szerkesztéskor ugyanakkora sávok (${length(edit.y, "y").toFixed(1)}, ${length(edit.x, "x").toFixed(1)})`);
  // Függőleges hüvelyk lefelé.
  const top0 = s.scroller.top, yb = edit.y;
  await io.drag([[yb.l + yb.w / 2, yb.t + 10], [yb.l + yb.w / 2, yb.t + 70]], 8);
  await sleep(400);
  s = await state();
  check(s.scroller.top > top0 + 40 && +s.rowShift <= 1, `a függőleges sáv húzható (görgetés ${top0} → ${s.scroller.top}, sorfejléc-eltérés ${s.rowShift})`);
  // Vízszintes hüvelyk jobbra.
  const left0 = s.scroller.left, xb = bar(s, "x");
  await io.drag([[xb.l + 10, xb.t + xb.h / 2], [xb.l + 70, xb.t + xb.h / 2]], 8);
  await sleep(400);
  s = await state();
  check(s.scroller.left > left0 + 40 && +s.colShift <= 1, `a vízszintes sáv húzható (görgetés ${left0} → ${s.scroller.left}, oszlopfejléc-eltérés ${s.colShift})`);
  check(s.editing, "a sávhúzás után is szerkesztésben");
  // Görgő a rács fölött.
  const top1 = s.scroller.top, view = s.scroller;
  for (let i = 0; i < 3; i++) { await io.wheel(view.l + view.w / 2, view.t + view.h / 2, 120); await sleep(80); }
  await sleep(500);
  s = await state();
  check(s.scroller.top > top1 + 30 && +s.rowShift <= 1, `a görgő görget (görgetés ${top1} → ${s.scroller.top})`);
  await shot("szerkesztve");
  const kept = {top: s.scroller.top, left: s.scroller.left};
  await io.key("Escape"); await sleep(800);
  await io.click(full.x - full.w / 2 - 100, full.top - 80); await io.move(20, 500); await sleep(2500);
  // A mentett lapon a doboz görgetése (a nyugalmi kép ebből rajzol).
  const saved = JSON.parse(readFileSync(new URL("../../../projects/test/tablazat-nezet/tablak.thnode", import.meta.url), "utf8")).nodes.find(n => n.id === id);
  const at = saved?.scroll ?? {x: 0, y: 0};
  check(Math.abs(at.y - kept.top) <= 1 && Math.abs(at.x - kept.left) <= 1, `kilépés után a görgetés megmaradt (mentve ${at.y}, ${at.x} ← ${kept.top}, ${kept.left})`);
  await shot("utana");
} finally { await chrome.close(); }
console.log(faults.length ? `\n${faults.length} hiba` : "\nMinden rendben.");
process.exit(faults.length ? 1 : 0);
