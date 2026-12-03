// Élő .web dobozok működési ellenőrzése valódi Chrome-ban (nem mérés) a `web-live` próbalapon:
//  1. saját előnézet: a kép a böngészőben készül és ott marad (IndexedDB), a szerverre nem megy feltöltés;
//  2. három állapot: aktív (kijelölt), felfüggesztett (a memóriában, rejtve – a próbában legfeljebb három: `webSuspended`),
//     passzív (kép a látott állapotról);
//  3. előadás-követés: a vezető .web dobozának görgetése a követőnél is beáll (a doboza felébred).
// Safari megfelelője: safari-web-states.py. Előfeltétel: szerver tesztmódban a 8888-on.
//   node Tests/Perf/web-states-probe.mjs
import {readFileSync} from "node:fs";
import {launch, sleep, input, editorURL} from "./chrome.mjs";

const recorder = readFileSync(new URL("./recorder.js", import.meta.url), "utf8") + "; 1";
const address = editorURL("web-live/web-live", "?tnPerf=" + encodeURIComponent(JSON.stringify({webProbe: true, webSuspended: 3})));
const failed = [];
const check = (name, ok, detail = "") => { console.log((ok ? "  ✔ " : "  ✘ ") + name + (detail === "" ? "" : " – " + (typeof detail === "string" ? detail : JSON.stringify(detail)))); if (!ok) failed.push(name); };
// A próba-Chrome alapból kikapcsolja a CSP-t: a .web képekhez vissza kell kapcsolni (különben külső betűk töltődnek).
async function open(chrome) { await chrome.send("Page.setBypassCSP", {enabled: false}); await chrome.open(address); await chrome.js(recorder); }
const images = chrome => chrome.js(`JSON.stringify([...document.querySelectorAll('[data-node] image.node-site-preview')].map(e => e.getAttribute('href') ?? ''))`).then(JSON.parse);
const state = chrome => chrome.js(`JSON.stringify({awake: __webProbe.awake(), active: __webProbe.active(), sel: __webProbe.selected()})`).then(JSON.parse);
const scrollOf = (chrome, id) => chrome.js(`__webProbe.scroll(${JSON.stringify(id)})?.scroll?.[1] ?? null`);
const press = (chrome, text) => chrome.js(`(() => { const b = [...document.querySelectorAll("button")].find(e => (e.textContent + " " + (e.title ?? "") + " " + (e.getAttribute("aria-label") ?? "")).includes(${JSON.stringify(text)})); b?.click(); return !!b; })()`);

const A = await launch(), B = await launch(), io = input(A);
try {
  console.log("== 1. Saját előnézet");
  const requests = [];
  A.listeners.push(m => { if (m.method === "Network.requestWillBeSent" && m.params.request.method === "PUT") requests.push(m.params.request.url); });
  await A.send("Network.enable");
  await open(A); await sleep(1500); await io.move(30, 600);
  let own = [];
  for (let i = 0; i < 24 && !(own.length && own.every(href => href.startsWith("blob:"))); i++) { await sleep(1500); own = await images(A); }
  check("minden .web doboz saját képet mutat", own.length === 5 && own.every(href => href.startsWith("blob:")), own.map(href => href.slice(0, 5)));
  check("nincs feltöltés a szerverre", requests.length === 0, requests);
  await open(A); await sleep(1500);
  own = await images(A);
  check("újratöltés után a kép azonnal megvan a böngésző tárából", own.every(href => href.startsWith("blob:")), own.map(href => href.slice(0, 5)));

  console.log("== 2. Három állapot");
  const webs = JSON.parse(await A.js(`JSON.stringify([...new Set([...document.querySelectorAll('[data-node]')].map(e => e.dataset.node))].map(id => __perf.node(id)).filter(n => n && n.type === "preview"))`))
    .sort((a, b) => (b.id.length > 20) - (a.id.length > 20));   // elöl a hosszú, görgethető oldal (v1)
  const corner = n => [n.x - n.w / 2 + 14, n.y - n.h / 2 + 14];
  // Kiválasztás: kattintás – a doboz kijelölt és interaktív lesz (az Esc és a mellékattintás a kijelölést is feloldja,
  // 2026-12-03); ha az első kattintás csak kijelölt, a második interaktívvá teszi.
  const pick = async n => { await io.click(...corner(n)); await sleep(2500); if (!(await A.js("__webProbe.active()"))) { await io.click(...corner(n)); await sleep(800); } };
  const first = webs[0];
  await pick(first);
  check("a kijelölt doboz ablaka betöltve", (await state(A)).awake.join() === first.id);
  // Görgő csak interaktívan görget: jobb klikk az oldalon (a doboz kijelölt marad, nem interaktív, a menü nyitva) után a
  // görgő a vásznat nagyítja, az oldal áll.
  const inside = [first.x, first.y];
  await io.mouse("mouseMoved", ...inside); await io.mouse("mousePressed", ...inside, 2, "right"); await sleep(60);
  await io.mouse("mouseReleased", ...inside, 0, "right"); await sleep(700);
  const k0 = await A.js("__perf.view().k"), selectedNow = await A.js("__webProbe.selected()"), activeNow = await A.js("__webProbe.active()");
  for (let i = 0; i < 3; i++) { await io.wheel(inside[0] + 40, inside[1] + 40, 200); await sleep(150); }
  await sleep(800);
  check("kijelölt, nem aktív dobozon a görgő nem görget, a vászon nagyít", selectedNow === first.id && !activeNow && (await scrollOf(A, first.id)) < 2 && (await A.js("__perf.view().k")) !== k0,
    {selectedNow, activeNow, scroll: await scrollOf(A, first.id)});
  for (let i = 0; i < 3; i++) { await io.wheel(inside[0] + 40, inside[1] + 40, -200); await sleep(150); }   // vissza az eredeti nézetbe
  await sleep(800);
  await pick(first);
  // Görgetett állapot a saját sáv útján (híd `scroll`), a felfüggesztés próbájához.
  await A.js(`__webProbe.scrollTo(${JSON.stringify(first.id)}, 600); 1`);
  let scrolled = 0;
  for (let t = 0; t < 20 && scrolled < 100; t++) { await sleep(250); scrolled = await scrollOf(A, first.id); }
  check("a saját sávval (hídon át) görgethető", scrolled > 100, scrolled);
  for (const n of webs.slice(1, 4)) await pick(n);
  let now = await state(A);
  check("a kijelölt + három felfüggesztett van betöltve", now.awake.length === 4 && now.awake.includes(first.id), now.awake);
  check("a felfüggesztett ablak görgetése megmaradt", Math.abs(await scrollOf(A, first.id) - scrolled) < 2);
  await sleep(2500);
  const hidden = JSON.parse(await A.js("JSON.stringify(__webProbe.hidden())")), drawn = await A.js("document.querySelectorAll('.web-live:not(.parked)').length");
  check("a felfüggesztettek képre véve, rejtve vannak (csak a kijelölt rajzolódik)", hidden.length === 3 && drawn === 1, {hidden: hidden.length, drawn});
  await pick(webs[4]); await sleep(3000);
  now = await state(A);
  check("a legrégebben használt ablak kiszorult", !now.awake.includes(first.id) && now.awake.length === 4, now.awake);
  const local = JSON.parse(await A.js(`JSON.stringify(__webProbe.localView(${JSON.stringify(first.id)}))`));
  check("kép készült a kiszorult ablak látott állapotáról", !!local && Math.abs(local.scroll[1] - scrolled) < 2, local?.scroll);
  await pick(first); await sleep(1500);
  check("újra kijelölve a görgetés visszaáll", Math.abs(await scrollOf(A, first.id) - scrolled) < 2, await scrollOf(A, first.id));
  check("kattintásra interaktív", await A.js("__webProbe.active()") === first.id);
  // Aktívan a görgő az oldalé; üres vászonra kattintva az aktív állapot azonnal megszűnik, a következő görgő már a vásznat
  // nagyítja, az oldal áll.
  const before = await scrollOf(A, first.id);
  await io.wheel(first.x + 40, first.y + 40, 200); await sleep(700);
  const activeScroll = await scrollOf(A, first.id);
  check("aktívan a görgő az oldalt görgeti", activeScroll > before + 50, [before, activeScroll]);
  const blank = await A.js("__perf.emptyPoint()"), k1 = await A.js("__perf.view().k");
  await io.click(blank.x, blank.y);
  await io.wheel(first.x + 40, first.y + 40, 200); await sleep(700);
  check("üres vászonra kattintás után azonnal: nem aktív, a görgő nem görget, a vászon nagyít",
    await A.js("__webProbe.active()") === null && Math.abs(await scrollOf(A, first.id) - activeScroll) < 2 && (await A.js("__perf.view().k")) !== k1,
    {active: await A.js("__webProbe.active()"), scroll: await scrollOf(A, first.id)});
  await io.wheel(first.x + 40, first.y + 40, -200); await sleep(800);   // vissza az eredeti nézetbe
  await pick(first);
  await io.key("Escape"); await sleep(500);
  check("Esc kilép az interaktív módból, és a kijelölés is megszűnik", await A.js("__webProbe.active()") === null && await A.js("__webProbe.selected()") === null);
  const empty = await A.js("__perf.emptyPoint()");
  await io.click(empty.x, empty.y); await sleep(4000);
  now = await state(A);
  check("kijelölés nélkül három felfüggesztett marad", now.sel === null && now.awake.length === 3, now);

  console.log("== 3. Előadás-követés");
  await open(B); await sleep(3000);
  check("előadás indul", await press(A, "Előadás") && (await sleep(400), await press(A, "Felkérés")));
  await sleep(1200);
  await io.click(first.x, first.y); await sleep(2500);
  await io.wheel(first.x, first.y, 400); await sleep(2500);
  const led = await scrollOf(A, first.id), follower = await state(B);
  check("a követőnél a vezető doboza felébred", follower.awake.includes(first.id), follower.awake);
  check("a követő ablaka a vezetővel görget", Math.abs(await scrollOf(B, first.id) - led) < 3, [led, await scrollOf(B, first.id)]);
  await io.key("Escape"); await sleep(300);
  await press(A, "Befejezés"); await sleep(800);
  // A görgetett doboz vissza a tetejére (a görgetés a lapba mentődik).
  await pick(first); await io.wheel(corner(first)[0] + 40, corner(first)[1] + 60, -5000); await sleep(1200);
  await io.click(empty.x, empty.y); await sleep(1500);
} catch (error) { console.log("HIBA:", error.message); failed.push("kivétel"); } finally { await A.close(); await B.close(); }
console.log("\n" + (failed.length ? "HIBA: " + failed.join("; ") : "Rendben."));
process.exit(failed.length ? 1 : 0);
