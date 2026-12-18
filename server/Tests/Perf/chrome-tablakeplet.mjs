// Képletírás egérrel valódi Chrome-ban (e-ures): „=”, kijelölés, Enter → =SUM(A1:B2); „=average”, kijelölés → a nyitó és a
// záró zárójel magától; „=SUM(”, kijelölés, Enter → a záró zárójel magától; ugyanez nyilakkal (Shift + nyíl: tartomány).
// Az eredmény a cellában és a képletsorban.
// Tesztmódú szerver és a próbalap kell: python3 Tests/Perf/make-tablazat.py
// Futtatás: node Tests/Perf/chrome-tablakeplet.mjs KÉPEK_MAPPÁJA [doboz, alap: e-ures]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";

const shots = process.argv[2], id = process.argv[3] ?? "e-ures";
mkdirSync(shots, {recursive: true});
const probe = readFileSync(new URL("./table-probe.js", import.meta.url), "utf8");
const chrome = await launch({width: 1600, height: 1060}), io = input(chrome), {js, send} = chrome;
const faults = [];
const check = (ok, what) => { console.log((ok ? "✔ " : "✘ ") + what); if (!ok) faults.push(what); };
const state = () => js(`__table.state(${JSON.stringify(id)})`);
const cell = (r, c) => js(`(() => { const row = [...document.querySelectorAll(".tn-table-scroll tbody tr:not(.tn-spacer)")][${r}], td = row?.querySelectorAll("td")[${c}];
  if (!td) return null; const b = td.getBoundingClientRect(); return {x: b.left + b.width / 2, y: b.top + b.height / 2, text: td.textContent}; })()`);
const bar = () => js(`document.querySelector(".tn-formula")?.value ?? ""`);
const type = async text => { for (const ch of text) await io.key(ch); await sleep(150); };
async function enter(r, c, text) { const at = await cell(r, c); await io.click(at.x, at.y); await sleep(200); await type(text); await io.key("Enter"); await sleep(300); }
async function pick(from, to) {
  const a = await cell(...from), b = await cell(...to);
  await io.mouse("mouseMoved", a.x, a.y); await io.mouse("mousePressed", a.x, a.y, 1, "left"); await sleep(100);
  for (let i = 1; i <= 4; i++) { await io.mouse("mouseMoved", a.x + (b.x - a.x) * i / 4, a.y + (b.y - a.y) * i / 4, 1, "left"); await sleep(60); }
  await io.mouse("mouseReleased", b.x, b.y, 0, "left"); await sleep(200);
}
async function formula(at, start, from, to) {
  const target = await cell(...at);
  await io.click(target.x, target.y); await sleep(200);
  await type(start);
  await pick(from, to);
  const typed = await bar();
  await io.key("Enter"); await sleep(500);
  return {typed, bar: await bar(), text: (await cell(...at)).text};
}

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
  check((await state()).editing, "a szerkesztő megnyílt");
  await enter(0, 0, "1"); await enter(1, 0, "2"); await enter(0, 1, "3"); await enter(1, 1, "4");

  let r = await formula([3, 0], "=", [0, 0], [1, 1]);
  check(r.typed === "=A1:B2" && r.bar === "=SUM(A1:B2)" && r.text === "10", `„=”, kijelölés, Enter → ${r.bar} = ${r.text} (gépelés közben: ${r.typed})`);
  r = await formula([3, 1], "=average", [0, 0], [1, 0]);
  check(r.typed === "=average(A1:A2" && r.bar === "=average(A1:A2)" && r.text === "1,5", `„=average”, kijelölés, Enter → ${r.bar} = ${r.text} (gépelés közben: ${r.typed})`);
  r = await formula([3, 2], "=SUM(", [0, 1], [1, 1]);
  check(r.typed === "=SUM(B1:B2" && r.bar === "=SUM(B1:B2)" && r.text === "7", `„=SUM(”, kijelölés, Enter → ${r.bar} = ${r.text}`);
  // „=”, kijelölés, „-1000”: a műveletben álló tartomány is összeg lesz.
  {
    const target = await cell(5, 0);
    await io.click(target.x, target.y); await sleep(200);
    await type("="); await pick([0, 0], [1, 1]); await type("-1000"); await io.key("Enter"); await sleep(500);
    const at = await cell(5, 0); await io.click(at.x, at.y); await sleep(200);
    const result = {bar: await bar(), text: (await cell(5, 0)).text};
    check(result.bar === "=SUM(A1:B2)-1000" && result.text === "-990", `„=”, kijelölés, „-1000”, Enter → ${result.bar} = ${result.text}`);
  }
  r = await formula([3, 3], "=", [0, 0], [0, 0]);
  check(r.bar === "=A1" && r.text === "1", `egy cella hivatkozás marad → ${r.bar} = ${r.text}`);
  // Nyíllal: A5-ben „=”, 4 × fel → A1, Shift + le → A1:A2, Enter → =SUM(A1:A2).
  const keyed = async (at, start, keys, then = "") => {
    const target = await cell(...at);
    await io.click(target.x, target.y); await sleep(200);
    await type(start);
    for (const [k, mods] of keys) { await io.key(k, mods); await sleep(80); }
    const typed = await bar();
    if (then) await type(then);
    await io.key("Enter"); await sleep(500);
    return {typed, bar: await bar(), text: (await cell(...at)).text};
  };
  const up4 = Array(4).fill(["ArrowUp", []]);
  r = await keyed([4, 0], "=", [...up4, ["ArrowDown", ["shift"]]]);
  check(r.typed === "=A1:A2" && r.bar === "=SUM(A1:A2)" && r.text === "3", `nyíllal: „=”, 4 × fel, Shift + le, Enter → ${r.bar} = ${r.text} (gépelés közben: ${r.typed})`);
  r = await keyed([4, 1], "=", up4, "*2");
  check(r.typed === "=B1" && r.bar === "=B1*2" && r.text === "6", `nyíllal: „=”, 4 × fel, „*2”, Enter → ${r.bar} = ${r.text}`);
  r = await keyed([4, 2], "=max", [["ArrowLeft", []], ["ArrowUp", []], ["ArrowUp", []], ["ArrowUp", []], ["ArrowUp", []], ["ArrowDown", ["shift"]]]);
  check(r.typed === "=max(B1:B2" && r.bar === "=max(B1:B2)" && r.text === "4", `nyíllal: „=max”, balra, 4 × fel, Shift + le, Enter → ${r.bar} = ${r.text} (gépelés közben: ${r.typed})`);
  // Meglévő képlet: dupla kattintás A4-re (=SUM(A1:B2)), húzással A1:A2 kijelölése → a tartomány cserélődik.
  {
    const target = await cell(3, 0);
    await io.click(target.x, target.y); await sleep(200);
    await io.click(target.x, target.y, {count: 2}); await sleep(400);
    const opened = await bar();
    await pick([0, 0], [1, 0]);
    const typed = await bar();
    const editing = await js(`!!document.querySelector(".tn-cell-input")`);
    await io.key("Enter"); await sleep(500);
    const after = {bar: await bar(), text: (await cell(3, 0)).text};
    check(opened === "=SUM(A1:B2)" && typed === "=SUM(A1:A2)" && editing && after.bar === "=SUM(A1:A2)" && after.text === "3",
      `meglévő képlet, húzásos kijelölés: ${opened} → ${typed} (szerkesztésben: ${editing}), Enter → ${after.bar} = ${after.text}`);
  }
  writeFileSync(`${shots}/${id}-kepletek.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
  await io.key("Escape"); await sleep(600);
} finally { await chrome.close(); }
console.log(faults.length ? `\n${faults.length} hiba` : "\nMinden rendben.");
process.exit(faults.length ? 1 : 0);
