// Szerveres .web-raszterezés (ServerRaster.swift, docs/szerver-raszter-plan.md) valódi Chrome-ban, tesztmódú szerveren,
// a `test/szerver-raszter/raszter` próbalapon (egy élő .web doboz, kép nélkül). A szerveren a funkció be van kapcsolva, a
// Test projektben engedélyezve (Admin panel).
// 1. automatikus első kép: a kép nélküli élő doboz képe a szervertől jön (POST /api/web-render), a böngésző nem tölt fel;
// 2. pillanatkép (a fényképezőgép gomb megfelelője): szerveres;
// 3. tartalék: a szerverszintű kapcsoló menet közben kikapcsolva → a kép a böngészőben készül (PUT), az üzenetsáv kiírja az okot;
// 4. élőből passzívba (kapcsoló vissza, új betöltés): közben „Rendering…” felirat, utána a passzív kép a szerver szeleteivel;
// 5. visszaállítás: a kapcsoló bekapcsolva, a próbalap alapállapota (TN_RASTER_BASE: az alapállapot JSON-ja).
//   node Tests/Perf/chrome-server-raster.mjs
import {readFileSync, writeFileSync} from "node:fs";
import {launch, sleep, editorURL, BASE} from "./chrome.mjs";

const sheet = "test/szerver-raszter/raszter", id = "g9";
const file = new URL("../../../projects/test/szerver-raszter/raszter.thnode", import.meta.url);
const base = process.env.TN_RASTER_BASE;
const address = editorURL(sheet, "?tnPerf=" + encodeURIComponent(JSON.stringify({webProbe: true})));
const until = async (test, tries = 60, wait = 500) => { for (let i = 0; i < tries; i++) { const value = await test(); if (value) return value; await sleep(wait); } return null; };
const t0 = Date.now(), at = () => ((Date.now() - t0) / 1000).toFixed(1).padStart(5);
const failed = [];
const check = (name, ok, detail) => { console.log(at() + (ok ? "  ✔ " : "  ✘ ") + name + (detail === undefined ? "" : " – " + JSON.stringify(detail))); if (!ok) failed.push(name); };
const node = async () => (await (await fetch(BASE + "/api/worksheet/" + sheet)).json()).nodes.find(n => n.id === id);

if (base) writeFileSync(file, readFileSync(base));
const chrome = await launch();
// A szerkesztő kérései (a modul a globális `fetch`-et hívja): a lap szkriptjei előtt becsomagolva.
await chrome.send("Page.addScriptToEvaluateOnNewDocument", {source: `window.__requests = []; { const original = window.fetch;
  window.fetch = (url, options) => { window.__requests.push([(options?.method ?? "GET").toUpperCase(), String(url)]); return original(url, options); }; }`});
const requests = async () => (await chrome.js("window.__requests")).filter(([method, url]) => /web-render|web-snapshot/.test(url) && method !== "GET");
const clearRequests = () => chrome.js("window.__requests.length = 0");
const switchSite = on => chrome.js(`fetch("/admin/raster", {method: "POST", body: new URLSearchParams({csrf: document.querySelector("[data-csrf]").dataset.csrf${on ? ', enabled: "on"' : ""}})}).then(r => r.status)`);
async function open() {
  await chrome.open(address);
  return until(() => chrome.js(`window.__webProbe?.states()?.[${JSON.stringify(id)}]?.state === "ready"`), 80);
}
try {
  check("élő doboz betöltve", !!await open());
  check("a szerkesztő szerveres módban", (await chrome.js("__webProbe.serverRaster()")).on === true);

  // 1. Automatikus első kép.
  const first = await until(async () => (await node())?.webSnapshot, 80);
  const auto = await requests();
  check("automatikus első kép elkészült", !!first, first);
  // Az első képet a szerver magától is elkészítheti (autoWebPictures), mielőtt a szerkesztő kérné: a lényeg, hogy a
  // böngésző nem töltött fel képet.
  check("szerveres kép, böngészős feltöltés nélkül", !auto.some(([m]) => m === "PUT"), auto);

  // 2. Pillanatkép.
  await clearRequests();
  let began = Date.now();
  const shot = await chrome.js(`__webProbe.takeSnapshot(${JSON.stringify(id)})`);
  const shotMs = Date.now() - began, shotRequests = await requests();
  check("pillanatkép: új változat", !!shot && shot !== first, {shot, ms: shotMs});
  check("pillanatkép: szerveres, feltöltés nélkül", shotRequests.length === 1 && shotRequests[0][0] === "POST", shotRequests);
  const stored = await fetch(BASE + "/api/web-snapshot/" + sheet + "?id=" + id + "&v=" + shot);
  check("pillanatkép: a kép lekérhető (webp)", stored.ok && (stored.headers.get("content-type") ?? "").includes("webp"), stored.headers.get("content-type"));

  // 3. Tartalék: a kapcsoló menet közben ki.
  check("kapcsoló kikapcsolva (Admin)", [200, 303].includes(await switchSite(false)));
  await clearRequests();
  began = Date.now();
  const fallback = await chrome.js(`__webProbe.takeSnapshot(${JSON.stringify(id)})`);
  const fallbackMs = Date.now() - began, fallbackRequests = await requests(), notice = await chrome.js("__webProbe.notice()");
  check("tartalék: a kép elkészült a böngészőben", !!fallback && fallback !== shot && fallbackRequests.some(([m, u]) => m === "PUT" && u.includes("/api/web-snapshot/")), {fallbackRequests, ms: fallbackMs});
  check("tartalék: az üzenetsáv kiírja az okot", /ki van kapcsolva/.test(notice) && /böngésző készíti/.test(notice), notice);
  check("tartalék: a munkamenetben nem próbálja újra", (await chrome.js("__webProbe.serverRaster()")).off === true);

  // 4. Élőből passzívba, a kapcsoló újra be, új betöltés.
  check("kapcsoló visszakapcsolva", [200, 303].includes(await switchSite(true)));
  check("újratöltve, élő", !!await open());
  await clearRequests();
  began = Date.now();
  await chrome.js(`window.__plain = __webProbe.makePlain(${JSON.stringify(id)}); 1`);
  const label = await until(() => chrome.js(`__webProbe.rendering(${JSON.stringify(id)}) && document.querySelector('[data-live="${id}"] .web-rendering')?.textContent`), 40, 100);
  check("„Rendering…” felirat a dobozon", label === "Rendering…", label);
  const plain = await chrome.js("window.__plain");
  const plainMs = Date.now() - began, plainRequests = await requests(), info = await chrome.js(`__webProbe.plain(${JSON.stringify(id)})`);
  check("passzív kép: a doboz átváltott", plain?.view === "plain" && !!plain.version, {plain, ms: plainMs});
  // Több szerveres kérés is lehet: a tartalék-lépés böngészős pillanatképét a szerkesztő magától szerveresre cseréli.
  check("passzív kép: szerveres, feltöltés nélkül", plainRequests.length >= 1 && plainRequests.every(([m]) => m === "POST"), plainRequests);
  check("passzív kép: méret, szeletek, elemhelyek", info?.info?.width > 0 && info.info.height > 0 && info.info.anchors > 0, info?.info);
  // A lap mentése a váltás után rövid késleltetéssel megy (automatikus mentés): legfeljebb 6 mp-ig várunk rá.
  let saved = await node();
  for (let i = 0; i < 30 && saved?.webPlain !== plain?.version; i++) { await sleep(200); saved = await node(); }
  check("passzív kép: a lapon mentve", saved?.webView === "plain" && saved?.webPlain === plain?.version, {view: saved?.webView, plain: saved?.webPlain});
  const tile = await fetch(BASE + "/api/web-snapshot/" + sheet + "?id=" + id + "&kind=plain&v=" + plain?.version);
  check("passzív kép: a fő kép lekérhető", tile.ok, tile.status);
  const shown = await until(() => chrome.js(`(() => { const img = document.querySelector(".web-plain-grid img"); return !!img && img.complete && img.naturalWidth > 0 && img.getAttribute("src").includes(${JSON.stringify(plain?.version ?? "?")}); })()`), 20);
  check("passzív kép a dobozban látszik (első szelet betöltve)", !!shown);
  check("felirat eltűnt", !await chrome.js(`__webProbe.rendering(${JSON.stringify(id)})`));
  console.log(at() + "  idők: pillanatkép " + shotMs + " ms (szerver), tartalék " + fallbackMs + " ms (böngésző), passzív kép " + plainMs + " ms (szerver)");
} finally {
  await switchSite(true).catch(() => {});
  await chrome.close();
  if (base) writeFileSync(file, readFileSync(base));
}
console.log(failed.length ? "HIBA: " + failed.length + " ellenőrzés" : "Minden ellenőrzés rendben.");
process.exit(failed.length ? 1 : 0);
