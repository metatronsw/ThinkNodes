// Kijelölt passzív .web doboz fölött a görgő a doboz képét görgeti, a vásznat soha nem nagyítja – akkor sem, ha a görgő
// oldalirányú összetevője a nagyobb (érintős egér), vagy az esemény célja nem a görgető (a nagyítás alatt rejtett
// szeletrács, a doboz fölött futó vonal). Kijelölés nélkül a görgő nagyít.
// Használat: node Tests/Perf/chrome-plain-wheel.mjs [LAP]   (alap: test/webteszt-meres/auto)
import {launch, sleep, input, openEditor} from "./chrome.mjs";

const sheet = process.argv[2] ?? "test/webteszt-meres/auto";
const chrome = await launch();
let failed = 0;
const check = (name, ok, extra) => { if (!ok) failed++; console.log((ok ? "  ✔ " : "  ✘ ") + name + (extra === undefined ? "" : " – " + JSON.stringify(extra))); };
try {
  const io = input(chrome), {js} = chrome;
  await openEditor(chrome, sheet, "", 6000);
  const state = () => js(`(() => { const el = document.querySelector(".web-plain"), r = el.getBoundingClientRect(); return {x: r.left + r.width / 2, y: r.top + r.height / 2, w: Math.round(r.width * 100) / 100, top: Math.round(el.scrollTop), max: el.scrollHeight - el.clientHeight}; })()`);
  const wheel = async (x, y, deltaX, deltaY, count = 6) => { for (let i = 0; i < count; i++) { await io.mouse("mouseWheel", x, y, 0, "none", {deltaX, deltaY}); await sleep(30); } await sleep(400); };
  let before = await state();
  await io.click(before.x, before.y); await sleep(600);
  before = await state();
  await wheel(before.x, before.y, 0, 60);
  let after = await state();
  check("függőleges görgő: a kép görget, a vászon nem nagyít", after.top > before.top && after.w === before.w, {before, after});
  before = after;
  await wheel(before.x, before.y, 40, 25);
  after = await state();
  check("ferde görgő (oldalirány a nagyobb): a vászon nem nagyít", after.w === before.w, {before, after});
  before = after;
  await js(`document.querySelector(".web-plain-host").setAttribute("data-zooming", ""); 1`);
  await wheel(before.x, before.y, 0, 60);
  await js(`document.querySelector(".web-plain-host").removeAttribute("data-zooming"); 1`);
  after = await state();
  check("rejtett szeletrács (más a cél): a kép görget, a vászon nem nagyít", after.top > before.top && after.w === before.w, {before, after});
  before = after;
  await io.mouse("mouseWheel", before.x, before.y, 0, "none", {deltaX: 0, deltaY: -100000}); await sleep(300);
  before = await state();
  await wheel(before.x, before.y, 0, -60);
  after = await state();
  check("a kép tetején: a vászon nem nagyít", before.top === 0 && after.w === before.w, {before, after});
  await js(`window.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true})); 1`); await sleep(400);
  before = await state();
  await wheel(before.x, before.y, 0, 60, 3);
  after = await state();
  check("kijelölés nélkül a görgő nagyít", after.w !== before.w, {before: before.w, after: after.w});
} finally { await chrome.close(); }
console.log(failed ? "HIBA: " + failed + " ellenőrzés" : "Minden rendben");
process.exit(failed ? 1 : 0);
