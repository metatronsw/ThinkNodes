// Élő .web dobozok működési ellenőrzése valódi Chrome-ban (nem mérés) a `web-live` próbalapon
// (docs/web-kep-ujragondolas-plan.md):
//  1. megnyitáskor minden élő doboz betöltődik és látszik; a kép nélküli doboz képe magától elkészül (megosztott kép);
//  2. állapotok: aktív (kijelölt / interaktív), felfüggesztett (betöltve, megállítva, **láthatóan** – nincs újratöltés,
//     a görgetés megmarad), passzív (kép) csak a keretből kiszorulva (`webSuspended`);
//  3. előadás: a vezető görgetése (elemhez kötve), kattintása és az Újraszinkronizálás a követőnél is érvényesül.
// Safari megfelelője: safari-web-states.py. Előfeltétel: szerver tesztmódban a 8888-on, a `web-live` próbaprojekt
// (make-data.mjs) a szerver adatmappájában.
//   node Tests/Perf/web-states-probe.mjs
import {readFileSync} from "node:fs";
import {launch, sleep, input, editorURL} from "./chrome.mjs";

const recorder = readFileSync(new URL("./recorder.js", import.meta.url), "utf8") + "; 1";
const address = options => editorURL("test/web-live/web-live", "?tnPerf=" + encodeURIComponent(JSON.stringify({webProbe: true, ...options})));
const failed = [];
const check = (name, ok, detail = "") => { console.log((ok ? "  ✔ " : "  ✘ ") + name + (detail === "" ? "" : " – " + (typeof detail === "string" ? detail : JSON.stringify(detail)))); if (!ok) failed.push(name); };
// A próba-Chrome alapból kikapcsolja a CSP-t: a .web oldalakhoz vissza kell kapcsolni (különben az élő ablak hibára fut).
// Az oldalak a próbának közvetlenül jeleznek (`{probe: …}`, make-data.mjs): a legutóbbi jelzés oldalanként.
async function open(chrome, options = {}) {
  await chrome.send("Page.setBypassCSP", {enabled: false});
  await chrome.open(address(options));
  await chrome.js(recorder);
  await chrome.js(`window.__pages = {}; addEventListener("message", event => { if (event.data?.probe) __pages[event.data.probe] = event.data; }); 1`);
}
const images = chrome => chrome.js(`JSON.stringify([...document.querySelectorAll('[data-node] image.node-site-preview')].map(e => e.getAttribute('href') ?? ''))`).then(JSON.parse);
const state = chrome => chrome.js(`JSON.stringify({awake: __webProbe.awake(), active: __webProbe.active(), sel: __webProbe.selected(), states: __webProbe.states(),
  drawn: document.querySelectorAll('.web-live.ready:not(.parked)').length})`).then(JSON.parse);
const scrollOf = (chrome, id) => chrome.js(`__webProbe.scroll(${JSON.stringify(id)})?.scroll?.[1] ?? null`);
const page = (chrome, title) => chrome.js(`JSON.stringify(__pages[${JSON.stringify(title)}] ?? null)`).then(JSON.parse);
const press = (chrome, text) => chrome.js(`(() => { const b = [...document.querySelectorAll("button")].find(e => (e.textContent + " " + (e.title ?? "") + " " + (e.getAttribute("aria-label") ?? "")).includes(${JSON.stringify(text)})); if (!b) return false; b.click(); return true; })()`);
const until = async (test, tries = 30, wait = 1000) => { for (let i = 0; i < tries; i++) { if (await test()) return true; await sleep(wait); } return false; };
const main = "w-reszponziv";

const A = await launch(), B = await launch(), io = input(A);
try {
  console.log("== 1. Megnyitás: minden betölt, a kép magától elkészül");
  // A próbaoldalak saját szkriptjei (számláló, jelzés a próbának) csak jóváhagyva futnak (tesztmódú szerveren a
  // szerkesztő API-ján át); a jóváhagyás újratölti az oldalakat, ezért utána a lap újra megnyílik.
  await open(A);
  const approved = await A.js(`(async () => { const csrf = document.querySelector("#editor").dataset.csrf, out = [];
    for (const reference of ["web-live/statikus.web", "web-live/animalt.web", "web-live/reszponziv.web"]) out.push((await fetch("/api/web-approve/test/web-live/web-live", {method: "POST",
      headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({reference})})).status);
    return out.join(); })()`);
  check("a próbaoldalak szkriptjei jóváhagyva", approved === "200,200,200", approved);
  await open(A); await io.move(30, 600);
  let now;
  const ready = await until(async () => { now = await state(A); const all = Object.values(now.states); return all.length === 4 && all.every(entry => entry.state === "ready"); });
  check("megnyitás után mind a négy élő doboz betöltve", ready, Object.fromEntries(Object.entries(now.states).map(([id, entry]) => [id, entry.state])));
  check("mind látszik (nincs rejtett, képre cserélt ablak)", now.drawn === 4, now.drawn);
  let shared = [];
  const pictured = await until(async () => { shared = await images(A); return shared.length === 4 && shared.every(href => href.startsWith("/api/web-snapshot/")); }, 40);
  check("minden doboznak van megosztott képe (automatikusan)", pictured, shared.map(href => href.slice(0, 24)));

  console.log("== 2. Állapotok");
  const webs = JSON.parse(await A.js(`JSON.stringify([...new Set([...document.querySelectorAll('[data-node]')].map(e => e.dataset.node))].map(id => __perf.node(id)).filter(n => n && n.type === "preview"))`))
    .sort((a, b) => (b.id === main) - (a.id === main));   // elöl a hosszú, görgethető oldal
  const corner = n => [n.x - n.w / 2 + 14, n.y - n.h / 2 + 14];
  // Kiválasztás: kattintás – a doboz kijelölt és interaktív lesz; ha az első kattintás csak kijelölt, a második teszi azzá.
  const pick = async n => { await io.click(...corner(n)); await sleep(1500); if (!(await A.js("__webProbe.active()"))) { await io.click(...corner(n)); await sleep(800); } };
  const first = webs[0];
  await pick(first);
  check("kattintásra interaktív", await A.js("__webProbe.active()") === first.id);
  await A.js(`__webProbe.scrollTo(${JSON.stringify(first.id)}, 300); 1`);
  let scrolled = 0;
  await until(async () => (scrolled = await scrollOf(A, first.id)) > 100, 20, 250);
  check("a saját sávval (hídon át) görgethető", scrolled > 100, scrolled);
  for (const n of webs.slice(1)) await pick(n);
  await io.key("Escape"); await sleep(1500);
  now = await state(A);
  check("Esc kilép az interaktív módból, és a kijelölés is megszűnik", now.active === null && now.sel === null, now);
  check("kijelölés nélkül is mind betöltve és látható (felfüggesztve)", now.awake.length === 4 && now.drawn === 4, {awake: now.awake.length, drawn: now.drawn});
  check("egyik ablak sem töltődött újra", Object.values(now.states).every(entry => entry.loads === 1), Object.fromEntries(Object.entries(now.states).map(([id, entry]) => [id, entry.loads])));
  check("a felfüggesztett ablak görgetése megmaradt", Math.abs(await scrollOf(A, first.id) - scrolled) < 2, await scrollOf(A, first.id));
  await pick(first); await sleep(500);
  const before = await scrollOf(A, first.id);
  await io.wheel(first.x + 40, first.y + 40, 120); await sleep(700);
  check("aktívan a görgő az oldalt görgeti", (await scrollOf(A, first.id)) > before + 30, [before, await scrollOf(A, first.id)]);
  await A.js(`__webProbe.scrollTo(${JSON.stringify(first.id)}, 0); 1`); await sleep(500);
  await io.key("Escape"); await sleep(500);

  console.log("== 3. Memóriakeret: a kiszoruló doboz képet mutat");
  await open(A, {webSuspended: 2}); await io.move(30, 600);
  await until(async () => { now = await state(A); return now.awake.length === 2 && now.awake.every(id => now.states[id]?.state === "ready"); }, 20);
  check("a keretbe két ablak fér, a többi nem töltődik be", now.awake.length === 2 && Object.keys(now.states).length === 2, {awake: now.awake, loaded: Object.keys(now.states)});
  shared = await images(A);
  check("a passzív dobozok a megosztott képet mutatják", shared.length === 4 && shared.every(href => href.startsWith("/api/web-snapshot/")), shared.map(href => href.slice(0, 24)));

  console.log("== 4. Előadás: görgetés, kattintás, újraszinkronizálás");
  await open(A); await open(B); await io.move(30, 600);
  await until(async () => Object.values((await state(B)).states).filter(entry => entry.state === "ready").length === 4 && Object.values((await state(A)).states).filter(entry => entry.state === "ready").length === 4);
  check("előadás indul", await press(A, "Előadás") && (await sleep(400), await press(A, "Felkérés")));
  await sleep(1200);
  await pick(first);
  await io.wheel(first.x, first.y, 300); await sleep(2500);
  const led = await scrollOf(A, first.id);
  check("a vezető oldala görget", led > 100, led);
  check("a követő ablaka a vezetővel görget", Math.abs(await scrollOf(B, first.id) - led) < 3, [led, await scrollOf(B, first.id)]);
  // Kattintás a számláló gombon (a ragadós menüben; a helye a figyelt horgonyból: `#szamlalo`).
  const spot = JSON.parse(await A.js(`JSON.stringify(__webProbe.anchors(${JSON.stringify(first.id)}))`));
  const rect = spot?.rects?.["#szamlalo"], ratio = spot ? first.w / spot.viewport[0] : 0;
  const clicksBefore = (await page(B, "reszponziv"))?.clicks ?? 0;
  if (rect) await io.click(first.x - first.w / 2 + (rect[0] + rect[2] / 2) * ratio, first.y - first.h / 2 + (rect[1] + rect[3] / 2) * ratio);
  await sleep(2000);
  const own = await page(A, "reszponziv"), followed = await page(B, "reszponziv");
  check("a vezető kattintása a saját oldalán megtörtént", !!rect && own?.last === "szamlalo", {rect, last: own?.last});
  check("a kattintás a követő oldalán is lejátszódott", followed?.last === "szamlalo" && followed.clicks > clicksBefore, followed && {last: followed.last, clicks: followed.clicks});
  // A követő oldala elállítva (helyi görgetés); az Újraszinkronizálás újratölti, és a vezető helyére állítja.
  await B.js(`__webProbe.scrollTo(${JSON.stringify(first.id)}, 0); 1`); await sleep(800);
  const loadsBefore = (await state(B)).states[first.id]?.loads ?? 0;
  check("újraszinkronizálás gomb az előadónál", await press(A, "újraszinkronizálása"));
  let after = 0;
  const back = await until(async () => { after = await scrollOf(B, first.id); return ((await state(B)).states[first.id]?.loads ?? 0) > loadsBefore && Math.abs(after - led) < 3; }, 15, 500);
  check("a követő újratöltött, és a vezető helyére állt", back, {loadsBefore, loads: (await state(B)).states[first.id]?.loads, scroll: after, led});
  await io.key("Escape"); await sleep(300);
  await press(A, "Befejezés"); await sleep(800);
  await A.js(`__webProbe.scrollTo(${JSON.stringify(first.id)}, 0); 1`); await sleep(800);
} catch (error) { console.log("HIBA:", error.message); failed.push("kivétel"); } finally { await A.close(); await B.close(); }
console.log("\n" + (failed.length ? "HIBA: " + failed.join("; ") : "Rendben."));
process.exit(failed.length ? 1 : 0);
