// Élő .web ablak közös állapota (2026-12-07, a doboz `webPage` / `webScroll` mezője), valódi Chrome-ban (CDP), tesztmódú
// szerveren, a `web-live` próbalapon:
// 1. az élő doboz kijelölése, görgetés az oldalon, elengedés (Esc) → a lap a görgetéssel mentődik;
// 2. második böngészőben megnyitva az ablak a mentett helyen áll;
// 3. görgetés után a lap elhagyása kijelölt dobozzal (keepalive /api/web-view) → szintén mentődik;
// 4. a végén a görgetés visszaáll 0-ra (a próbalap változatlan marad).
//   node Tests/Perf/chrome-web-view.mjs [DOBOZ=w-reszponziv]
import {readFileSync} from "node:fs";
import {launch, sleep, input, editorURL, isMain, BASE} from "./chrome.mjs";

const sheet = "test/web-live/web-live";
const recorder = readFileSync(new URL("./recorder.js", import.meta.url), "utf8") + "; 1";
const address = editorURL(sheet, "?tnPerf=" + encodeURIComponent(JSON.stringify({webProbe: true})));
const until = async (test, tries = 30, wait = 500) => { for (let i = 0; i < tries; i++) { const value = await test(); if (value) return value; await sleep(wait); } return null; };
async function open(chrome) {
  await chrome.send("Page.setBypassCSP", {enabled: false});
  await chrome.open(address);
  await chrome.js(recorder);
  await until(() => chrome.js(`(() => { const s = __webProbe.states(); return Object.keys(s).length > 0 && Object.values(s).every(e => e.state === "ready"); })()`), 40);
}
const scrollOf = (chrome, id) => chrome.js(`__webProbe.scroll(${JSON.stringify(id)})?.scroll?.[1] ?? null`);
const saved = async id => {
  const node = (await (await fetch(BASE + "/api/worksheet/" + sheet)).json()).nodes.find(n => n.id === id);
  return {page: node?.webPage ?? null, scroll: node?.webScroll ?? null};
};

export async function run(id = "w-reszponziv") {
  const failed = [], out = {};
  const check = (name, ok, detail) => { console.log((ok ? "  ✔ " : "  ✘ ") + name + (detail === undefined ? "" : " – " + JSON.stringify(detail))); if (!ok) failed.push(name); };
  const A = await launch();
  let B;
  try {
    await open(A);
    const io = input(A);
    const n = await A.js(`__perf.node(${JSON.stringify(id)})`);
    const pick = async (chrome, io) => { await io.click(n.x - n.w / 2 + 14, n.y - n.h / 2 + 14); await sleep(1500);
      if (!(await chrome.js("__webProbe.active()"))) { await io.click(n.x - n.w / 2 + 14, n.y - n.h / 2 + 14); await sleep(800); } };
    out.start = await saved(id);
    await pick(A, io);
    check("kijelölve, interaktív", await A.js("__webProbe.active()") === id);
    await A.js(`__webProbe.scrollTo(${JSON.stringify(id)}, 420); 1`);
    const scrolled = await until(async () => { const y = await scrollOf(A, id); return y > 100 ? y : null; }, 20, 250);
    await io.key("Escape"); await sleep(2500);
    out.saved1 = await saved(id);
    check("elengedéskor mentve a görgetés", Math.abs((out.saved1.scroll?.y ?? 0) - scrolled) < 3, {scrolled, saved: out.saved1});

    B = await launch({width: 1400, height: 900});
    await open(B);
    const opened = await until(async () => { const y = await scrollOf(B, id); return y > 100 ? y : null; }, 20, 250);
    check("másik böngészőben a mentett helyen nyílik", Math.abs((opened ?? 0) - scrolled) < 3, {opened});
    await B.close(); B = null;

    await pick(A, io);
    await A.js(`__webProbe.scrollTo(${JSON.stringify(id)}, 180); 1`);
    await until(async () => { const y = await scrollOf(A, id); return Math.abs(y - 180) < 3 ? y : null; }, 20, 250);
    await sleep(500);
    await A.send("Page.navigate", {url: "about:blank"}); await sleep(2000);
    out.saved2 = await saved(id);
    check("a lap elhagyásakor (keepalive) mentve", Math.abs((out.saved2.scroll?.y ?? 0) - 180) < 3, out.saved2);

    // Visszaállítás: görgetés 0-ra, elengedés.
    await open(A);
    await pick(A, io);
    await A.js(`__webProbe.scrollTo(${JSON.stringify(id)}, 0); 1`); await sleep(800);
    await io.key("Escape"); await sleep(2500);
    out.end = await saved(id);
    check("visszaállítva (nincs mentett görgetés)", !out.end.scroll, out.end);
    return {failed, out};
  } finally {
    if (B) await B.close();
    await A.close();
  }
}

if (isMain(import.meta)) {
  const result = await run(process.argv[2]);
  console.log(result.failed.length ? "HIBA: " + result.failed.join(", ") : "Minden rendben");
}
