// „Disable Wrap” kipróbálása valódi Chrome-ban: kapcsoló a helyi menüben, vízszintes görgő, sáv húzása, a kurzor és a kijelölés követése
// oldalra, gépelés hosszú sorban, „Doboz igazítása”. Tesztmódú szerver és a próbalapok kellenek (make-dobozszoveg.py); a „fajlok” lapot módosítja.
// Futtatás: node Tests/Perf/chrome-nowrap.mjs [képek mappája]
import {launch, openEditor, input, sleep, focusNode} from "./chrome.mjs";
import {writeFileSync, mkdirSync} from "node:fs";

const shots = process.argv[2] || "", id = "txt-long", chrome = await launch(), io = input(chrome), {js, send} = chrome;
if (shots) mkdirSync(shots, {recursive: true});
let failed = 0;
const check = (name, good, detail) => { if (!good) failed++; console.log((good ? "✔ " : "✘ ") + name + (detail === undefined ? "" : "  " + JSON.stringify(detail))); };
const shot = async name => { if (shots) writeFileSync(`${shots}/${name}.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64")); };
const note = () => js(`(() => { const n = document.querySelector('[data-node-part="${id}"] .node-note'); if (!n) return null; const b = n.getBoundingClientRect();
  const bar = k => { const r = n.parentElement.querySelector(".note-bars ." + k)?.getBoundingClientRect(); return r && {x: r.x + r.width / 2, y: r.y + r.height / 2, w: r.width, h: r.height}; };
  return {cls: n.className, left: n.scrollLeft, top: n.scrollTop, wide: n.scrollWidth - n.clientWidth, tall: n.scrollHeight - n.clientHeight, box: {l: b.left, t: b.top, r: b.right, b: b.bottom}, x: bar("x"), y: bar("y")}; })()`);
const stored = () => js(`fetch("/api/worksheet/test/dobozszoveg/fajlok").then(r => r.json()).then(s => { const n = s.nodes.find(n => n.id === "${id}"); return {noWrap: n.noWrap ?? null, scroll: n.scroll ?? null, w: n.w, h: n.h}; })`);
const toggle = async at => {
  await io.mouse("mouseMoved", ...at); await io.mouse("mousePressed", ...at, 2, "right"); await sleep(40); await io.mouse("mouseReleased", ...at, 0, "right"); await sleep(900);
  return js(`(() => { const b = [...document.querySelectorAll(".quick-tools-above button")].find(b => /^Disable Wrap/.test(b.getAttribute("aria-label") ?? b.title)); if (!b) return null; const r = b.getBoundingClientRect();
    const row = [...b.closest(".quick-tools-row").querySelectorAll("button")].map(b => b.getAttribute("aria-label") ?? b.title); return {x: r.x + r.width / 2, y: r.y + r.height / 2, label: b.getAttribute("aria-label") ?? b.title, row}; })()`);
};
try {
  await openEditor(chrome, "test/dobozszoveg/fajlok", "", 3000);
  const spot = await focusNode(chrome, io, id, 1), at = [spot.x, spot.y]; await sleep(700);
  await io.click(...at); await sleep(900);
  check("alapból tördel, csak függőleges sáv", (await note()).wide <= 0 && !(await note()).x, (await note()).cls);
  const b = await toggle(at); check("gomb a 2. sorban", !!b && /OFF/.test(b.label), b?.row); await shot("menu");
  await io.click(b.x, b.y); await sleep(900);
  let n = await note(); check("bekapcsolva mindkét sáv", n.wide > 50 && n.x && n.y, {wide: n.wide, x: n.x, y: n.y});
  await io.key("Escape"); await sleep(300); await io.click(...at); await sleep(500);
  await io.mouse("mouseWheel", ...at, 0, "none", {deltaX: 90, deltaY: 0}); await sleep(700);
  n = await note(); check("vízszintes görgő", Math.abs(n.left - 90) <= 1, n.left);
  await io.drag([[n.x.x, n.x.y], [n.box.r, n.x.y]], 10); await sleep(700);
  n = await note(); check("a vízszintes sáv a végéig húzható", Math.abs(n.left - n.wide) <= 1, [n.left, n.wide]); await shot("jobb-szel");
  await sleep(900); check("a kapcsoló és a görgetés mentve", (await stored()).noWrap === true && Math.abs((await stored()).scroll.x - n.left) <= 1, await stored());
  // Szerkesztés: End / Home, nyilak, gépelés.
  await io.click(...at, {count: 2}); await sleep(900);
  const caret = () => js(`(() => { const s = getSelection(), n = document.querySelector('[data-node-part="${id}"] .node-note').getBoundingClientRect(); if (!s.rangeCount) return null; const r = s.getRangeAt(0).cloneRange(), a = r.startContainer;
    if (a.nodeType === 3) { r.setStart(a, Math.max(0, r.startOffset - 1)); r.setEnd(a, Math.min(a.length, r.startOffset + 1)); } const c = r.getBoundingClientRect(); return {in: c.right >= n.left && c.left <= n.right - 11, x: Math.round(c.right - n.left)}; })()`);
  for (let i = 0; i < 90; i++) await io.key("ArrowLeft"); await sleep(300);
  n = await note(); check("a kurzor balra lépve is látszik", (await caret()).in, [n.left, await caret()]);
  for (let i = 0; i < 60; i++) await io.key("ArrowRight"); await sleep(300);
  check("jobbra is követi", (await caret()).in, [(await note()).left, await caret()]);
  const before = (await note()).wide; for (const letter of "hosszabbra nyujtott sor ".repeat(5)) await io.key(letter); await sleep(600);
  n = await note(); check("gépelés a hosszú sorban: szélesedik, a kurzor látszik", n.wide > before + 100 && (await caret()).in, [before, n.wide, n.left, await caret()]); await shot("gepeles");
  // Kijelölés a doboz bal szélén túl húzva.
  const from = (await note()).left; await io.mouse("mouseMoved", ...at); await io.mouse("mousePressed", ...at, 1); await sleep(60);
  await io.mouse("mouseMoved", n.box.l - 40, at[1], 1); await sleep(900); const held = (await note()).left; await io.mouse("mouseReleased", n.box.l - 40, at[1]); await sleep(300);
  check("kijelölés húzása a szélen túl görget", held < from - 100 || held === 0, [from, held]);
  await io.key("Escape"); await sleep(500); await io.key("Escape"); await sleep(400);
  // Doboz igazítása a tartalomhoz: utána nincs sáv.
  await io.click(...at); await sleep(700); await toggle(at);
  const fit = await js(`(() => { const b = [...document.querySelectorAll(".quick-tools-above button")].find(b => /^Doboz igazítása/.test(b.getAttribute("aria-label") ?? b.title)); const r = b.getBoundingClientRect(); return {x: r.x + r.width / 2, y: r.y + r.height / 2}; })()`);
  await io.click(fit.x, fit.y); await sleep(1200); n = await note();
  check("a tartalomhoz igazítva nincs sáv", n && !n.x && !n.y && n.wide <= 0 && n.tall <= 0, {cls: n?.cls, box: n?.box}); await shot("igazitva");
  const off = await toggle([Math.min(1300, at[0]), at[1]]); if (off) { check("a gomb bekapcsolva", /ON/.test(off.label), off.label); await io.click(off.x, off.y); await sleep(1200); check("kikapcsolva a mező törlődik", (await stored()).noWrap === null, await stored()); }
} finally { await chrome.close(); }
console.log(failed ? `\n${failed} hiba` : "\nRendben.");
process.exit(failed ? 1 : 0);
