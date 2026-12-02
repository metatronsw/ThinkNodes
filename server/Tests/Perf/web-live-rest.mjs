// Élő weboldal: nyugalmi megállítás és saját görgetősáv – működési próba valódi Chrome-ban (nem mérés). A `web-live`
// próbalapon fut (`node Tests/Perf/make-data.mjs`), tesztmódú szerverrel.
//  - a nem kijelölt, nem interaktív élő ablak áll (képkocka-visszahívás nem fut); az interaktív és a kijelölt fut;
//  - kijelölt élő dobozon a saját görgetősáv látszik, a hüvelyk húzása görgeti az oldalt, a doboz nem mozdul;
//  - a kijelölt a vászon pásztázása és a doboz húzása alatt áll, vonalhúzás közben fut;
//  - vonalvég SHIFT-tel: sima dobozon szabad hely (`at`), élő webdobozon az oldal eleme (`anchor`); SHIFT nélkül a doboz
//    széle. A próba a létrehozott vonalakat a végén visszavonja.
// Használat: node Tests/Perf/web-live-rest.mjs [KÉPEK MAPPÁJA]
import {mkdirSync, writeFileSync} from "node:fs";
import {join} from "node:path";
import {launch, sleep, input, openEditor} from "./chrome.mjs";

const shots = process.argv[2] ?? ".build/perf-results/web-live-rest";
mkdirSync(shots, {recursive: true});
const chrome = await launch();
const {js, send} = chrome;
const io = input(chrome);
const results = [];
const note = (name, ok, detail = "") => { results.push(ok); console.log((ok ? "  rendben  " : "  HIBA     ") + name + (detail ? " – " + detail : "")); };
const shot = async name => { const data = (await send("Page.captureScreenshot", {format: "png"})).result?.data; if (data) writeFileSync(join(shots, name + ".png"), Buffer.from(data, "base64")); };
const collect = `window.__pages = {}; window.addEventListener("message", e => { if (e.data?.probe) window.__pages[e.data.probe] = e.data; }); 1`;
const frames = async (name, ms = 1500) => { const a = (await js("window.__pages"))[name]?.frames; await sleep(ms); const b = (await js("window.__pages"))[name]?.frames; return a === undefined || b === undefined ? null : Math.round((b - a) * 1000 / ms); };
const rect = selector => js(`(() => { const b = document.querySelector(${JSON.stringify(selector)})?.getBoundingClientRect(); return b ? {x: b.left, y: b.top, w: b.width, h: b.height} : null; })()`);

try {
  await send("Page.setBypassCSP", {enabled: false});
  await openEditor(chrome, "web-live", `?tnPerf={"renderer":"dom","webProbe":true}`, 1000);
  await js(collect);
  await sleep(4000);
  // 1. Nyugalom: az animált oldal passzívan áll.
  const passive = await frames("animalt");
  note("passzív élő ablak áll", passive !== null && passive <= 2, `${passive} képkocka / mp`);
  const node = await js(`__perf.node("w-animalt")`);
  await io.click(node.x, node.y, {count: 2}); await sleep(600);
  const active = await frames("animalt");
  const activeID = await js("__webProbe.active()");
  note("interaktívan fut", activeID === "w-animalt" && active > 20, `${active} képkocka / mp, aktív: ${activeID}, dobozok: ${await js("document.querySelectorAll('[data-node]').length")}`);
  await io.key("Escape"); await sleep(600);
  // Esc után a doboz kijelölve marad: fut; a kijelölés megszűntével áll.
  const selectedRun = await frames("animalt");
  note("kilépés után kijelölve fut", (await js("__webProbe.selected()")) === "w-animalt" && selectedRun > 20, `${selectedRun} képkocka / mp`);
  const blank = await js("__perf.emptyPoint()");
  await io.click(blank.x, blank.y); await sleep(600);
  const after = await frames("animalt");
  note("kijelölés nélkül újra áll", after !== null && after <= 2, `${after} képkocka / mp`);
  // Csak kijelölve (interaktív állapot nélkül) is fut.
  await io.click(node.x, node.y); await sleep(600);
  const picked = await frames("animalt");
  note("kijelölt, nem interaktív doboz fut", (await js("__webProbe.active()")) === null && picked > 20, `${picked} képkocka / mp`);

  // 1b. A kijelölt (w-animalt) csak a vászon görgetése és a doboz mozgatása alatt áll.
  const held = async (button, points, measure) => {
    const buttons = button === "right" ? 2 : 1;
    await io.mouse("mouseMoved", ...points[0]); await io.mouse("mousePressed", ...points[0], buttons, button); await sleep(120);
    for (const point of points.slice(1)) { await io.mouse("mouseMoved", ...point, buttons, button); await sleep(16); }
    const during = await measure();
    await io.mouse("mouseReleased", ...points.at(-1), 0, button);
    return during;
  };
  const free = await js("__perf.emptyPoint()");
  const panned = await held("right", [[free.x, free.y], [free.x + 10, free.y + 5], [free.x + 30, free.y + 10], [free.x + 40, free.y + 12]], () => frames("animalt", 800));
  await sleep(900);
  const afterPan = await frames("animalt");
  note("pásztázás közben a kijelölt áll, utána fut", panned !== null && panned <= 5 && afterPan > 20 && (await js("__webProbe.selected()")) === "w-animalt", `${panned} → ${afterPan} képkocka / mp`);
  const box = await js(`__perf.node("w-animalt")`);
  const dragged = await held("left", [[box.x, box.y], [box.x + 6, box.y + 4], [box.x + 20, box.y + 10], [box.x + 30, box.y + 14]], () => frames("animalt", 800));
  await sleep(700);
  const afterDrag = await frames("animalt");
  note("doboz húzása közben áll, utána fut", dragged !== null && dragged <= 5 && afterDrag > 20, `${dragged} → ${afterDrag} képkocka / mp`);
  await io.key("z", ["ctrl"]); await sleep(500);

  // 1c. Vonalvégek (SHIFT). Vonalhúzás: Ctrl + húzás a forrásdobozról; a SHIFT a húzás közben kerül le (lenyomáskor a
  // SHIFT mást jelent), és elengedéskor számít.
  const edges = async () => { await sleep(2600); return (await js(`fetch("/api/worksheet/web-live", {cache: "no-store"}).then(r => r.json()).then(d => d.edges)`)) ?? []; };
  const known = new Set((await edges()).map(edge => edge.id));
  const cable = async (from, to, {shift = false, during} = {}) => {
    const a = await js(`__perf.node(${JSON.stringify(from)})`);
    await io.down("Control");
    await io.mouse("mouseMoved", a.x, a.y); await io.mouse("mousePressed", a.x, a.y, 1, "left"); await sleep(120);
    for (let i = 1; i <= 6; i++) { await io.mouse("mouseMoved", a.x + (to.x - a.x) * i / 8, a.y + (to.y - a.y) * i / 8, 1, "left"); await sleep(16); }
    if (shift) await io.down("Shift");
    for (let i = 7; i <= 10; i++) { await io.mouse("mouseMoved", a.x + (to.x - a.x) * Math.min(1, i / 8), a.y + (to.y - a.y) * Math.min(1, i / 8), 1, "left"); await sleep(40); }
    const measured = during ? await during() : null;
    await io.mouse("mouseMoved", to.x, to.y, 1, "left"); await sleep(250);
    await io.mouse("mouseReleased", to.x, to.y, 0, "left");
    if (shift) await io.up("Shift");
    await io.up("Control"); await sleep(300);
    return measured;
  };
  // A kijelölt élő ablak vonalhúzás közben is fut (a forrás a kijelölt doboz maga).
  await io.click(box.x, box.y); await sleep(500);
  const far = await js(`__perf.node("tavoli")`);
  const cabling = await cable("w-animalt", {x: far.x, y: far.y}, {during: () => frames("animalt", 600)});
  note("vonalhúzás közben a kijelölt fut", cabling > 20, `${cabling} képkocka / mp`);
  const kiemelt = await js(`__perf.node("kiemelt")`);
  await cable("folotte", {x: kiemelt.x + kiemelt.w * -0.25, y: kiemelt.y + kiemelt.h * 0.25}, {shift: true});
  await cable("folotte", {x: kiemelt.x, y: kiemelt.y});
  // Élő webdobozon: a bal alsó számlálóra (`#szam`) ejtve az elemhez kötődik; a közepén csak a `body` van – ott szabad hely.
  const live = await js(`__perf.node("w-animalt")`);
  await cable("alatta", {x: live.x - live.w / 2 + 16, y: live.y + live.h / 2 - 18}, {shift: true});
  await cable("folotte", {x: live.x, y: live.y - 40}, {shift: true});
  const created = (await edges()).filter(edge => !known.has(edge.id));
  const toTavoli = created.find(edge => edge.source === "w-animalt" && edge.target.node === "tavoli");
  note("SHIFT nélkül a doboz széle (élő webdobozról is)", !!toTavoli && !toTavoli.target.at && !toTavoli.target.anchor && !toTavoli.srcAt);
  const freeEnds = created.filter(edge => edge.source === "folotte" && edge.target.node === "kiemelt");
  const placed = freeEnds.find(edge => edge.target.at), plain = freeEnds.find(edge => !edge.target.at && !edge.target.anchor);
  note("SHIFT-tel szabad hely a dobozon belül", !!placed && Math.abs(placed.target.at[0] - .25) < .05 && Math.abs(placed.target.at[1] - .75) < .05, JSON.stringify(placed?.target));
  note("ugyanarra a dobozra SHIFT nélkül is köthető (más útvonal)", !!plain);
  const anchored = created.find(edge => edge.source === "alatta" && edge.target.node === "w-animalt");
  note("SHIFT-tel élő webdobozon az oldal eleme", anchored?.target.anchor === "#szam", JSON.stringify(anchored?.target));
  const bodyOnly = created.find(edge => edge.source === "folotte" && edge.target.node === "w-animalt");
  note("élő webdobozon elem nélkül szabad hely", !!bodyOnly?.target.at && !bodyOnly.target.anchor, JSON.stringify(bodyOnly?.target));
  await shot("3-vonalvegek");
  // Visszavonás előtt a fókusz a vásznon legyen (az új vonal panelje a címke mezőjére teszi).
  const blankPoint = await js("__perf.emptyPoint()");
  await io.click(blankPoint.x, blankPoint.y); await sleep(300);
  for (let i = 0; i < created.length; i++) { await io.key("z", ["ctrl"]); await sleep(250) }
  const left = (await edges()).filter(edge => !known.has(edge.id)).length;
  note("a próba vonalai visszavonva", left === 0, `${left} maradt`);
  await sleep(2600);

  // 2. Görgetősáv: a reszponzív oldal hosszú, a kijelölt dobozon látszik a sáv.
  const target = await js(`__perf.node("w-reszponziv")`);
  const empty = await js("__perf.emptyPoint()");
  await io.click(empty.x, empty.y); await sleep(300);
  note("kijelöletlen dobozon nincs sáv", !(await rect('.web-live-bars[data-live-bars="w-reszponziv"] .web-live-sb-y')));
  await io.click(target.x, target.y); await sleep(800);
  const track = await rect('.web-live-bars[data-live-bars="w-reszponziv"] .web-live-sb-y');
  const thumb = await rect('.web-live-bars[data-live-bars="w-reszponziv"] .web-live-sb-y .web-live-sb-thumb');
  note("kijelölt dobozon a sáv a jobb szélen", !!track && !!thumb && Math.abs(track.w - 11) < 1, track ? `sáv ${Math.round(track.w)}×${Math.round(track.h)}, hüvelyk ${Math.round(thumb.h)}` : "nincs");
  await shot("1-sav");
  if (track && thumb) {
    const before = await js(`__perf.node("w-reszponziv")`);
    const grip = {x: thumb.x + thumb.w / 2, y: thumb.y + thumb.h / 2};
    await io.drag([[grip.x, grip.y], [grip.x, grip.y + 60]], 8); await sleep(800);
    const moved = await rect('.web-live-bars[data-live-bars="w-reszponziv"] .web-live-sb-y .web-live-sb-thumb');
    if (!moved) console.log("  (húzás után: kijelölve", await js("__perf.selectedCount()"), "| aktív:", await js("__webProbe.active()"), "| oldal:", JSON.stringify((await js("window.__pages")).reszponziv?.scroll), ")");
    const page = (await js("window.__pages")).reszponziv;
    const still = await js(`__perf.node("w-reszponziv")`);
    note("a hüvelyk húzása görgeti az oldalt", !!moved && moved.y > thumb.y + 40 && page?.scroll > 0, `hüvelyk ${Math.round(thumb.y)} → ${Math.round(moved?.y)}, oldal görgetése ${page?.scroll}`);
    note("a doboz nem mozdult", Math.abs(still.x - before.x) < 1 && Math.abs(still.y - before.y) < 1);
    await shot("2-gorgetve");
    // Kattintás a sáv aljára: az oldal a végére ugrik.
    await io.click(track.x + track.w / 2, track.y + track.h - 3); await sleep(800);
    const end = (await js("window.__pages")).reszponziv?.scroll;
    note("kattintás a sáv aljára: az oldal vége", end > page.scroll, `görgetés ${end}`);
  }
  // 3. Nagyítás: a sáv vastagsága a képernyőn ugyanannyi.
  await js(`__perf.zoom?.(${0.5})`);
} finally { await chrome.close?.(); }
console.log(results.filter(Boolean).length + " / " + results.length + " rendben");
process.exit(results.every(Boolean) ? 0 : 1);
