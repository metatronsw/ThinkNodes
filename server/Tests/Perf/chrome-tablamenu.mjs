// A táblázat cellás helyi menüje valódi Chrome-ban (e-ures): jobb kattintás a kijelölésen → a menü nyílik, a kijelölés
// marad; félkövér, cellaszín, külső keret, vastagság (a meglévő keret is átáll), számformátum; Esc csak a menüt zárja;
// sor beszúrása a sorfejlécről; másolás és beillesztés a menüből; a cellában szerkesztett szövegen nincs cellás menü.
// Tesztmódú szerver és a próbalap kell: python3 Tests/Perf/make-tablazat.py
// Futtatás: node Tests/Perf/chrome-tablamenu.mjs KÉPEK_MAPPÁJA [doboz, alap: e-ures]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";

const shots = process.argv[2], id = process.argv[3] ?? "e-ures";
mkdirSync(shots, {recursive: true});
const probe = readFileSync(new URL("./table-probe.js", import.meta.url), "utf8");
const chrome = await launch({width: 1600, height: 1060}), io = input(chrome), {js, send} = chrome;
const faults = [];
const check = (ok, what) => { console.log((ok ? "✔ " : "✘ ") + what); if (!ok) faults.push(what); };
const state = () => js(`__table.state(${JSON.stringify(id)})`);
const td = (r, c) => `[...document.querySelectorAll(".tn-table-scroll tbody tr:not(.tn-spacer)")][${r}]?.querySelectorAll("td")[${c}]`;
const cell = (r, c) => js(`(() => { const td = ${td(r, c)};
  if (!td) return null; const b = td.getBoundingClientRect(), s = getComputedStyle(td);
  return {x: b.left + b.width / 2, y: b.top + b.height / 2, text: td.textContent, weight: s.fontWeight, fill: s.backgroundColor, top: s.borderTopWidth, left: s.borderLeftWidth, selected: td.classList.contains("selected")}; })()`);
const head = r => js(`(() => { const th = [...document.querySelectorAll(".tn-rowhead")].find(th => th.textContent === "${r}"); const b = th.getBoundingClientRect(); return {x: b.left + b.width / 2, y: b.top + b.height / 2}; })()`);
const menuOpen = () => js(`!!document.querySelector('.quick-tools[aria-label="Cellák"]')`);
const rowsOf = () => js(`[...document.querySelectorAll('.quick-tools[aria-label="Cellák"] .quick-tools-row')].map(row => row.children.length)`);
// Gomb a menüben vagy a nyitott lenyíló listában, a felirata (aria-label) eleje szerint.
const spot = label => js(`(() => { const el = [...document.querySelectorAll('.quick-tools [aria-label], .quick-flyout-list [aria-label], .field-popup [aria-label]')]
  .find(el => el.getAttribute("aria-label").startsWith(${JSON.stringify(label)})); if (!el) return null; const b = el.getBoundingClientRect(); return {x: b.left + b.width / 2, y: b.top + b.height / 2}; })()`);
async function press(label) {
  const at = await spot(label);
  if (!at) { check(false, "nincs ilyen gomb: " + label); return false; }
  await io.click(at.x, at.y); await sleep(300);
  return true;
}
const type = async text => { for (const ch of text) await io.key(ch); await sleep(150); };
async function enter(r, c, text) { const at = await cell(r, c); await io.click(at.x, at.y); await sleep(200); await type(text); await io.key("Enter"); await sleep(300); }
async function pick(from, to) {
  const a = await cell(...from), b = await cell(...to);
  await io.mouse("mouseMoved", a.x, a.y); await io.mouse("mousePressed", a.x, a.y, 1, "left"); await sleep(100);
  for (let i = 1; i <= 4; i++) { await io.mouse("mouseMoved", a.x + (b.x - a.x) * i / 4, a.y + (b.y - a.y) * i / 4, 1, "left"); await sleep(60); }
  await io.mouse("mouseReleased", b.x, b.y, 0, "left"); await sleep(200);
}
async function rightClick({x, y}) {
  await io.mouse("mouseMoved", x, y);
  await io.mouse("mousePressed", x, y, 2, "right"); await sleep(60);
  await io.mouse("mouseReleased", x, y, 0, "right"); await sleep(400);
}

try {
  await openEditor(chrome, "test/tablazat-nezet/szerkesztes", "", 2500);
  await send("Browser.grantPermissions", {origin: "http://localhost:8888", permissions: ["clipboardReadWrite", "clipboardSanitizedWrite"]});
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
  check((await state()).editing, "a szerkesztő megnyílt");
  await enter(0, 0, "1"); await enter(1, 0, "2"); await enter(0, 1, "3"); await enter(1, 1, "4");

  // Jobb kattintás a kijelölésen belül: a kijelölés (A1:B2) marad, a menü megnyílik, soronként legfeljebb 6 gomb.
  await pick([0, 0], [1, 1]);
  await rightClick(await cell(1, 1));
  const rows = await rowsOf();
  check(await menuOpen() && rows.length >= 5 && rows.every(n => n <= 6), `a menü megnyílt, sorok: ${JSON.stringify(rows)}`);
  check((await cell(0, 0)).selected && (await cell(1, 1)).selected, "a kijelölés megmaradt (A1:B2)");
  writeFileSync(`${shots}/${id}-menu.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));

  // Félkövér: a menü nyitva marad.
  await press("Félkövér");
  check(Number((await cell(0, 0)).weight) >= 600 && await menuOpen(), `félkövér: ${(await cell(0, 0)).weight}, a menü nyitva`);
  // Cellaszín a #hex mezőből.
  await press("Cellaszín színválasztó");
  const hex = await spot("Szín #hex kódja");
  await io.click(hex.x, hex.y, {count: 3}); await type("#ffcc00"); await io.key("Enter"); await sleep(400);
  check((await cell(1, 0)).fill === "rgb(255, 204, 0)", `cellaszín: ${(await cell(1, 0)).fill}`);
  await io.key("Escape"); await sleep(200);
  // Külső keret, majd vastag vonal: a meglévő keret is átáll.
  if (!await menuOpen()) await rightClick(await cell(1, 1));
  await press("Keret: "); await press("Külső keret");
  const thin = await cell(0, 0);
  await press("Keret vastagsága"); await press("Vastag");
  const thick = await cell(0, 0);
  check(parseFloat(thin.top) >= 1 && parseFloat(thick.top) > parseFloat(thin.top), `külső keret: ${thin.top} → vastag: ${thick.top}`);
  // Számformátum: százalék.
  await press("Számformátum");
  await js(`(() => { const s = document.querySelector('.field-popup select'); s.value = "percent"; s.dispatchEvent(new Event("change", {bubbles: true})); })()`); await sleep(400);
  check((await cell(0, 0)).text === "100%", `számformátum: ${(await cell(0, 0)).text}`);
  writeFileSync(`${shots}/${id}-formazas.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
  // Esc: csak a menü zárul be.
  await io.key("Escape"); await sleep(300);
  if (!await menuOpen()) await rightClick(await cell(1, 1));
  await io.key("Escape"); await sleep(400);
  check(!await menuOpen() && (await state()).editing, "Esc: a menü bezárult, a szerkesztés folytatódik");

  // Sor beszúrása fölé a sorfejlécről (a 2. sor kijelölődik).
  const h2 = await head(2);
  await rightClick(h2);
  writeFileSync(`${shots}/${id}-sorfejlec.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
  await press("Sor beszúrása fölé");
  check(!await menuOpen() && (await cell(1, 0)).text === "" && (await cell(2, 0)).text === "200%", `sor beszúrása: A2 „${(await cell(1, 0)).text}”, A3 „${(await cell(2, 0)).text}”`);

  // Másolás és beillesztés a menüből: A1:B1 → D5.
  await pick([0, 0], [0, 1]);
  await rightClick(await cell(0, 1));
  await press("Másolás");
  await io.click((await cell(4, 3)).x, (await cell(4, 3)).y); await sleep(200);
  await rightClick(await cell(4, 3));
  await press("Beillesztés"); await sleep(600);
  const pasted = [await cell(4, 3), await cell(4, 4)];
  check(pasted[0].text === "100%" && pasted[1].text === "300%" && Number(pasted[0].weight) >= 600, `beillesztés: ${pasted.map(c => c.text).join(" ")} (félkövér: ${pasted[0].weight})`);

  // MakeSnapshoot: a képlet helyére az értéke kerül, a cella „rögzített” jelet kap.
  await enter(5, 0, "=SUM(A1:B1)*2");
  const formula = await cell(5, 0);
  await rightClick(formula);
  await press("MakeSnapshoot"); await sleep(300);
  await io.click(formula.x, formula.y); await sleep(250);
  const baked = {bar: await js(`document.querySelector(".tn-formula").value`), fixed: await js(`${td(5, 0)}.classList.contains("fixed")`), text: (await cell(5, 0)).text};
  check(baked.bar === "8" && baked.fixed && !await menuOpen(), `MakeSnapshoot: ${JSON.stringify(baked)}`);

  // Cellában szerkesztett szövegen nincs saját menü.
  const free = await cell(6, 0);
  await io.click(free.x, free.y); await sleep(150); await type("ab");
  // (Szintetikus esemény: a valódi jobb kattintás a böngésző natív menüjét nyitná, ami a próbát megakasztja.)
  const native = await js(`(() => { const el = document.querySelector(".tn-cell-input"), b = el.getBoundingClientRect();
    const e = new MouseEvent("contextmenu", {bubbles: true, cancelable: true, button: 2, clientX: b.left + 5, clientY: b.top + 5}); el.dispatchEvent(e); return !e.defaultPrevented; })()`);
  await sleep(300);
  check(native !== undefined && !await menuOpen(), "szerkesztett szövegen nincs cellás menü");
  await io.key("Escape"); await sleep(300);
  await io.key("Escape"); await sleep(600);
} finally { await chrome.close(); }
console.log(faults.length ? `\n${faults.length} hiba` : "\nMinden rendben.");
process.exit(faults.length ? 1 : 0);
