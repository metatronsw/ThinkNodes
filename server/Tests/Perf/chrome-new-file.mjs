// Új fájl létrehozása, a vászon helyi menüje és a Tulajdonságok panel valódi Chrome-ban, valódi egérrel és billentyűkkel.
// Tesztmódú szerver kell (`--test`). A próbalap: `test/uj_fajl` (nincs: elkészül; a létrejött fájlok a mappájában maradnak,
// futásonként új almappában). Futtatás: node Tests/Perf/chrome-new-file.mjs [képek mappája]
import {launch, openEditor, input, sleep, BASE} from "./chrome.mjs";
import {writeFileSync} from "node:fs";

const shots = process.argv[2], stamp = Date.now().toString(36);
const chrome = await launch(), io = input(chrome), {js} = chrome;
let failed = 0;
const check = (ok, label, detail) => { console.log((ok ? "✔ " : "✘ ") + label + (ok || detail === undefined ? "" : " – " + JSON.stringify(detail))); if (!ok) failed++; };
const shot = async name => { if (shots) writeFileSync(shots + "/" + name + ".png", Buffer.from((await chrome.send("Page.captureScreenshot", {format: "png"})).result.data, "base64")); };
const center = code => js(`(() => { const e = ${code}; if (!e) return null; const b = e.getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; })()`);
const named = label => `[...document.querySelectorAll("button, input, select")].filter(e => e.getClientRects().length).find(e => (e.getAttribute("aria-label") ?? "") === ${JSON.stringify(label)} || e.textContent.trim() === ${JSON.stringify(label)})`;
async function press(label) { const at = await center(named(label)); if (!at) throw Error("Nincs ilyen gomb: " + label); await io.click(...at); await sleep(500); }
const type = async text => { await chrome.send("Input.insertText", {text}); await sleep(200); };
async function menu(x, y) { await io.mouse("mouseMoved", x, y); await io.mouse("mousePressed", x, y, 2, "right"); await sleep(40); await io.mouse("mouseReleased", x, y, 0, "right"); await sleep(500); }
const labels = scope => js(`[...document.querySelectorAll(${JSON.stringify(scope)})].map(e => e.getAttribute("aria-label") || e.textContent.trim())`);
const boxes = () => js(`document.querySelectorAll(".editor-canvas [data-node]").length`);
const status = () => js(`document.querySelector("dialog[open] .name-dialog-status")?.textContent`);

try {
  // A próbalap egyszer készül el, a test projektben.
  await openEditor(chrome, "test", "", 1500);
  await js(`(async () => {
    if ((await fetch("/api/browse/test/uj_fajl")).ok) return;
    const csrf = document.querySelector("[data-csrf]").dataset.csrf;
    await fetch("/api/create/test", {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({kind: "folder", name: "Új fájl"})});
  })()`);
  await chrome.open(BASE + "/open?path=test/uj_fajl", `!!document.querySelector(".editor-canvas")`);
  await sleep(3000);
  const before = await boxes();

  await menu(1000, 620);
  const main = await labels(".quick-tools-above button"), opposite = await labels(".quick-tools-opposite button");
  check(opposite.length === 1 && opposite[0] === "Ping" && !main.includes("Ping"), "a Ping külön áll", {main, opposite});
  check(main.includes("Új fájl létrehozása") && !main.some(label => /Új munkalap|Új mappa|mappa fájljai/.test(label)), "a vászonmenü gombjai", main);
  await shot("vaszonmenu");
  await press("Új fájl létrehozása"); await sleep(600);
  check(await js(`document.activeElement?.getAttribute("aria-label") === "Fájlnév kiterjesztés nélkül"`), "a név mezője aktív");
  const formats = await js(`[...${named("Formátum")}.options].map(o => o.value)`);
  check(formats.join() === "txt,md,csv,xml,json,js,mjs,swift,html,css,sh", "formátumok", formats);
  await type("jegyzet.txt");
  check(/Csak nevet/.test(await status()) && await js(`${named("Létrehozás")}.disabled`), "kiterjesztés nem írható be", await status());
  // Új mappa az ablakból: a tallózó belép a mappába.
  await press("Új mappa"); await sleep(400);
  await type("Próba " + stamp); await sleep(900);
  await js(`[...document.querySelectorAll("dialog[open]")].at(-1).querySelector("button[type=submit]").click()`); await sleep(1200);
  const place = await js(`document.querySelector("dialog[open] .file-browser-path").textContent`);
  check(place.includes("/proba_" + stamp), "az új mappába lép", place);
  await js(`${named("Fájlnév kiterjesztés nélkül")}.select()`); await type("jegyzet");
  await js(`(() => { const s = ${named("Formátum")}; s.value = "md"; s.dispatchEvent(new Event("change")); })()`);
  check(await status() === "jegyzet.md", "a teljes fájlnév látszik", await status());
  await shot("uj_fajl");
  await press("Létrehozás"); await sleep(2500);
  check(await js(`!document.querySelector("dialog[open]")`), "létrehozás után az ablak bezárul");
  check(await boxes() === before + 1, "a fájl doboza a vásznon van", [before, await boxes()]);
  check(await js(`!document.querySelector(".canvas-status[data-level=error], .canvas-status.error")`), "nincs hibaüzenet", await js(`document.querySelector(".canvas-status")?.textContent`));
  const id = await js(`[...document.querySelectorAll(".editor-canvas [data-node]")].at(-1).dataset.node`);
  const saved = await js(`fetch("/api/browse/test/uj_fajl/proba_${stamp}").then(r => r.json()).then(l => l.entries.map(e => e.name))`);
  check(saved.includes("jegyzet.md"), "a fájl a választott mappában van", saved);

  // Ugyanaz a név ugyanott foglalt.
  await menu(300, 700); await press("Új fájl létrehozása"); await sleep(500);
  await press("proba_" + stamp); await sleep(500);
  await js(`${named("Fájlnév kiterjesztés nélkül")}.focus()`); await type("jegyzet");
  await js(`(() => { const s = ${named("Formátum")}; s.value = "md"; s.dispatchEvent(new Event("change")); })()`);
  check(/már van/.test(await status()), "foglalt név jelzése", await status());
  await press("Mégse");

  // A doboz Tulajdonságok panelje: helye a menüben, betűszín, címke.
  const at = await center(`document.querySelector('.editor-canvas [data-node="${id}"]')`);
  await menu(...at); await sleep(500);
  const last = await js(`(() => { const rows = new Map(); for (const b of document.querySelectorAll(".quick-tools-above button")) { const r = b.getBoundingClientRect(), y = Math.round(r.y); if (r.width) rows.set(y, [...(rows.get(y) ?? []), [r.x, b.getAttribute("aria-label")]]); }
    return [...rows].sort((a, b) => a[0] - b[0]).map(([, row]) => row.sort((a, b) => a[0] - b[0]).map(item => item[1])); })()`);
  check(last.at(-1)[0] === "Tulajdonságok", "a Tulajdonságok a legalsó sor első gombja", last);
  check(!last.flat().includes("Szövegszín színválasztó") && last.flat().includes("Kiemelés"), "betűszín nincs, kiemelés van", last);
  await shot("dobozmenu");
  await press("Tulajdonságok");
  const ink = await js(`${named("Betűszín (#rrggbb)")}.value`);
  check(/^#[0-9a-f]{6}$/i.test(ink), "a betűszín hexa kódja látszik", ink);
  await shot("tulajdonsagok");
  await io.click(...await center(named("Betűszín (#rrggbb)"))); await js(`${named("Betűszín (#rrggbb)")}.select()`);
  await type("c02"); await io.key("Enter"); await sleep(1200);
  check(await js(`${named("Betűszín (#rrggbb)")}.value`) === "#cc0022", "a beírt szín megmarad");
  const stored = () => js(`fetch("/api/worksheet/test/uj_fajl").then(r => r.json()).then(s => s.nodes.find(n => n.id === "${id}"))`);
  let box = await stored();
  check(box.textCol === "#cc0022", "a szín elmentve", box);
  check(box.file.filename === "jegyzet.md" && box.file.source === "uj_fajl/proba_" + stamp, "a doboz a választott mappa fájljára hivatkozik", box.file);
  await press("Automatikus"); await sleep(1000);
  box = await stored();
  check(box.textCol === 1 || box.textCol === undefined, "vissza az automatikus színre", box.textCol);
  await io.key("Escape"); await sleep(300);
  check(await js(`!document.querySelector(".properties-panel")`), "Esc: a panel bezárul");
} catch (error) { failed++; console.log("✘ " + error.message); await shot("hiba"); }
finally { await chrome.close(); }
console.log(failed ? failed + " hibás" : "chrome-new-file.mjs: rendben");
process.exitCode = failed ? 1 : 0;
