// Élő weboldal: nyugalmi megállítás és saját görgetősáv – működési próba valódi Chrome-ban (nem mérés). A `web-live`
// próbalapon fut (`node Tests/Perf/make-data.mjs`), tesztmódú szerverrel.
//  - a nem kijelölt, nem interaktív élő ablak áll (képkocka-visszahívás nem fut); az interaktív és a kijelölt fut;
//  - egy kattintás interaktívvá teszi (felirat nélkül); az interaktív doboz a keretéről húzható és méretezhető;
//  - a görgő kijelölt élő dobozon az oldalt görgeti, kijelöletlenen nagyít;
//  - élő dobozon a saját görgetősáv kijelöletlenül is látszik (húzva kijelöl és görget); a hüvelyk húzása görgeti az
//    oldalt, a doboz nem mozdul;
//  - a kijelölt a vászon pásztázása és a doboz húzása alatt áll, vonalhúzás közben fut;
//  - vonalvég Ctrl-lal (a húzás végéig nyomva): sima dobozon szabad hely (`at`), élő webdobozon az oldal eleme
//    (`anchor`, kis elemen a közepe), másik vonal fölött csomópont; Ctrl nélkül (közben felengedve) a doboz széle; a Ctrl
//    váltása húzás közben azonnal látszik. A próba a létrehozott vonalakat a végén visszavonja.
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
  // Az oldal a jelentését 250 ms-os `setInterval`-ból küldi: megállítva az időzítő is vár (a jelentés is szünetel).
  const tickAt = async () => (await js("window.__pages")).animalt?.ticks ?? null;
  const ticks0 = await tickAt();
  const passive = await frames("animalt");
  const ticks1 = await tickAt();
  // Ha az oldal a megállítás előtt még nem jelentett, nincs is jelentése: ez is álló időzítő (a doboz élő ablaka kész).
  const silent = passive === null && ticks1 === null && (await js("__webProbe.states()"))["w-animalt"]?.state === "ready";
  note("passzív élő ablak áll (képkocka és időzítő)", silent || (passive !== null && passive <= 2 && ticks1 !== null && ticks1 - ticks0 <= 1),
    silent ? "kész, de nem jelentett" : `${passive} képkocka / mp, időzítő ${ticks0} → ${ticks1}`);
  const node = await js(`__perf.node("w-animalt")`);
  await io.click(node.x, node.y); await sleep(600);
  const active = await frames("animalt");
  const activeID = await js("__webProbe.active()");
  note("egy kattintásra interaktív, felirat nélkül", activeID === "w-animalt" && !(await js("!!document.querySelector('.web-live-hint')")), `aktív: ${activeID}`);
  note("interaktívan fut", activeID === "w-animalt" && active > 20, `${active} képkocka / mp, aktív: ${activeID}, dobozok: ${await js("document.querySelectorAll('[data-node]').length")}`);
  await io.key("Escape"); await sleep(600);
  // Esc után a doboz kijelölve marad: fut; a kijelölés megszűntével áll.
  const selectedRun = await frames("animalt");
  note("kilépés után kijelölve fut", (await js("__webProbe.selected()")) === "w-animalt" && selectedRun > 20, `${selectedRun} képkocka / mp`);
  const blank = await js("__perf.emptyPoint()");
  await io.click(blank.x, blank.y); await sleep(600);
  const after = await frames("animalt");
  note("kijelölés nélkül újra áll", after !== null && after <= 2, `${after} képkocka / mp`);
  // Csak kijelölve (interaktív állapot nélkül) is fut: kattintás (interaktív), majd Esc.
  await io.click(node.x, node.y); await sleep(400);
  await io.key("Escape"); await sleep(400);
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

  // 1d. Az interaktív doboz kerete a vászoné: a felső széléről húzva mozdul (az oldal kilép az interaktív állapotból, a
  // doboz kijelölve marad), a bal alsó sarkáról méretezhető.
  const frameRect = () => rect('.web-live[data-live="w-animalt"]');
  const placeOf = () => js(`__perf.node("w-animalt")`);
  await io.click(box.x, box.y); await sleep(500);
  const r0 = await frameRect(), p0 = await placeOf();
  await io.drag([[r0.x + r0.w / 2, r0.y + 2], [r0.x + r0.w / 2 + 40, r0.y + 32]], 8); await sleep(500);
  const p1 = await placeOf(), after1 = await js("__webProbe.active()"), chosen1 = await js("__webProbe.selected()");
  note("interaktív doboz a keretéről húzható", after1 === null && chosen1 === "w-animalt" &&
    p1.x - p0.x > 20 && p1.y - p0.y > 15, `elmozdulás ${Math.round(p1.x - p0.x)}, ${Math.round(p1.y - p0.y)}; aktív: ${after1}, kijelölt: ${chosen1}`);
  await io.key("z", ["ctrl"]); await sleep(500);
  await io.click(box.x, box.y); await sleep(500);
  const r1 = await frameRect();
  await io.drag([[r1.x + 3, r1.y + r1.h - 3], [r1.x - 37, r1.y + r1.h + 37]], 8); await sleep(500);
  const r2 = await frameRect();
  note("interaktív doboz a sarkáról méretezhető", r2.w - r1.w > 20 && r2.h - r1.h > 20, `${Math.round(r1.w)}×${Math.round(r1.h)} → ${Math.round(r2.w)}×${Math.round(r2.h)}`);
  await io.key("Escape"); await io.key("z", ["ctrl"]); await sleep(500);

  // 1c. Vonalvégek (Ctrl): a Ctrl elengedéskori állapota számít.
  const edges = async () => { await sleep(2600); return (await js(`fetch("/api/worksheet/web-live", {cache: "no-store"}).then(r => r.json()).then(d => d.edges)`)) ?? []; };
  const known = new Set((await edges()).map(edge => edge.id));
  // Vonalhúzás: Ctrl + húzás a forrásdobozról; a Ctrl a húzás közben felenged (a doboz széle). `holdCtrl`: a Ctrl a végéig
  // nyomva (kötés a dobozon belül: szabad hely vagy az oldal eleme; vonal fölött csomópont).
  const cable = async (from, to, {holdCtrl = false, during} = {}) => {
    const a = typeof from === "string" ? await js(`__perf.node(${JSON.stringify(from)})`) : from;
    await io.down("Control");
    await io.mouse("mouseMoved", a.x, a.y); await io.mouse("mousePressed", a.x, a.y, 1, "left"); await sleep(120);
    for (let i = 1; i <= 6; i++) { await io.mouse("mouseMoved", a.x + (to.x - a.x) * i / 8, a.y + (to.y - a.y) * i / 8, 1, "left"); await sleep(16); }
    if (!holdCtrl) await io.up("Control");
    for (let i = 7; i <= 10; i++) { await io.mouse("mouseMoved", a.x + (to.x - a.x) * Math.min(1, i / 8), a.y + (to.y - a.y) * Math.min(1, i / 8), 1, "left"); await sleep(40); }
    const measured = during ? await during() : null;
    await io.mouse("mouseMoved", to.x, to.y, 1, "left"); await sleep(250);
    await io.mouse("mouseReleased", to.x, to.y, 0, "left");
    if (holdCtrl) await io.up("Control");
    await sleep(300);
    return measured;
  };
  // A kijelölt élő ablak vonalhúzás közben is fut (a forrás a kijelölt doboz maga).
  await io.click(box.x, box.y); await sleep(400);
  await io.key("Escape"); await sleep(300);
  const far = await js(`__perf.node("tavoli")`);
  const cabling = await cable("w-animalt", {x: far.x, y: far.y}, {during: () => frames("animalt", 600)});
  note("vonalhúzás közben a kijelölt fut", cabling > 20, `${cabling} képkocka / mp`);
  const kiemelt = await js(`__perf.node("kiemelt")`);
  await cable("folotte", {x: kiemelt.x + kiemelt.w * -0.25, y: kiemelt.y + kiemelt.h * 0.25}, {holdCtrl: true});
  await cable("folotte", {x: kiemelt.x, y: kiemelt.y});
  // Élő webdobozon: a bal alsó számlálóra (`#szam`) ejtve az elemhez kötődik; a közepén csak a `body` van – ott szabad hely.
  const live = await js(`__perf.node("w-animalt")`);
  await cable("alatta", {x: live.x - live.w / 2 + 16, y: live.y + live.h / 2 - 18}, {holdCtrl: true});
  await cable("folotte", {x: live.x, y: live.y - 40}, {holdCtrl: true});
  // Nagy elemen (a reszponzív oldal egy kártyája, ≥ 80×40 képpont) az elem mellett a helye is (% az elemen belül); az előnézet
  // vonala is oda mutat. A kis számláló (`#szam`) fent csak elemhez kötődött.
  const resp = await js(`__perf.node("w-reszponziv")`);
  const cardPoint = {x: resp.x - resp.w / 2 + resp.w * .17, y: resp.y - resp.h / 2 + resp.h * .33};
  const cardPreview = await cable("tavoli", cardPoint, {holdCtrl: true, during: async () => { await sleep(400); return js("(t => t && {...t, at: t.at && [...t.at]})(__webProbe.cable()?.target) ?? null"); }});
  // A Ctrl váltása húzás közben, álló egérrel: Ctrl-lal a vég a mutatónál (a dobozon belül), felengedve azonnal a doboz
  // szélére ugrik, újra lenyomva vissza a mutatóhoz.
  {
    const a = await js(`__perf.node("alatta")`), to = {x: kiemelt.x + kiemelt.w * .3, y: kiemelt.y - kiemelt.h * .2};
    const target = () => js("(t => t && {...t, at: t.at && [...t.at]})(__webProbe.cable()?.target) ?? null");
    await io.down("Control");
    await io.mouse("mouseMoved", a.x, a.y); await io.mouse("mousePressed", a.x, a.y, 1, "left"); await sleep(120);
    for (let i = 1; i <= 8; i++) { await io.mouse("mouseMoved", a.x + (to.x - a.x) * i / 8, a.y + (to.y - a.y) * i / 8, 1, "left"); await sleep(20); }
    await sleep(200); const held = await target();
    await io.up("Control"); await sleep(200); const released = await target();
    await io.down("Control"); await sleep(200); const again = await target();
    await io.up("Control"); await sleep(100);
    await io.key("Escape"); await io.mouse("mouseReleased", to.x, to.y, 0, "left"); await sleep(300);
    note("Ctrl váltása húzás közben azonnal látszik (hely ↔ szél)", held?.node === "kiemelt" && !!held.at && released?.node === "kiemelt" && !released.at && again?.node === "kiemelt" && !!again.at,
      JSON.stringify({held, released, again}));
  }
  const created = (await edges()).filter(edge => !known.has(edge.id));
  const blankPointFor = await js("__perf.emptyPoint()");
  const toTavoli = created.find(edge => edge.source === "w-animalt" && edge.target.node === "tavoli");
  note("Ctrl nélkül (felengedve) a doboz széle (élő webdobozról is)", !!toTavoli && !toTavoli.target.at && !toTavoli.target.anchor && !toTavoli.srcAt);
  const freeEnds = created.filter(edge => edge.source === "folotte" && edge.target.node === "kiemelt");
  const placed = freeEnds.find(edge => edge.target.at), plain = freeEnds.find(edge => !edge.target.at && !edge.target.anchor);
  note("Ctrl-lal szabad hely a dobozon belül", !!placed && Math.abs(placed.target.at[0] - .25) < .05 && Math.abs(placed.target.at[1] - .75) < .05, JSON.stringify(placed?.target));
  note("ugyanarra a dobozra Ctrl nélkül a szélére is köthető (más útvonal)", !!plain);
  const anchored = created.find(edge => edge.source === "alatta" && edge.target.node === "w-animalt");
  note("Ctrl-lal élő webdobozon az oldal eleme (kis elemen a közepe)", anchored?.target.anchor === "#szam" && anchored.target.at?.join() === "0.5,0.5", JSON.stringify(anchored?.target));
  const onCard = created.find(edge => edge.source === "tavoli" && edge.target.node === "w-reszponziv");
  const inside = at => Array.isArray(at) && at.every(value => value > .05 && value < .95);
  note("Ctrl-lal nagy elemen az elem és benne a hely (%)", /^#kartya\d+$/.test(onCard?.target.anchor ?? "") && inside(onCard.target.at), JSON.stringify(onCard?.target));
  note("nagy elemen az előnézet is a helyre mutat", /^#kartya\d+$/.test(cardPreview?.anchor ?? "") && inside(cardPreview.at), JSON.stringify(cardPreview));
  const bodyOnly = created.find(edge => edge.source === "folotte" && edge.target.node === "w-animalt");
  note("élő webdobozon elem nélkül szabad hely", !!bodyOnly?.target.at && !bodyOnly.target.anchor, JSON.stringify(bodyOnly?.target));
  await shot("3-vonalvegek");
  // Ctrl-lal másik vonal fölé ejtve: a vonalon csomópont lesz, az új vonal abba fut (egy visszavonással eltűnik).
  const onWire = await js(`(() => { for (const hit of document.querySelectorAll("[data-edge] .wire-hit")) {
    const total = hit.getTotalLength(), m = hit.getScreenCTM();
    for (const f of [.5, .4, .6, .3, .7]) { const p = hit.getPointAtLength(total * f), q = new DOMPoint(p.x, p.y).matrixTransform(m);
      if (q.x > 20 && q.y > 60 && q.x < innerWidth - 20 && q.y < innerHeight - 60 && document.elementsFromPoint(q.x, q.y).find(e => e.classList.contains("wire-hit") || e.closest("[data-node]")) === hit)
        return {id: hit.closest("[data-edge]").dataset.edge, x: q.x, y: q.y}; } } return null; })()`);
  if (onWire) {
    const sheet = async () => { await sleep(2600); return js(`fetch("/api/worksheet/web-live", {cache: "no-store"}).then(r => r.json())`); };
    const before = await sheet();
    // A forrás olyan doboz, amely nem vége a kettévágott vonalnak (különben kettős útvonal lenne).
    const ends = (await sheet()).edges.find(edge => edge.id === onWire.id);
    const fromID = ["tavoli", "kiemelt", "folotte", "alatta"].find(id => id !== ends.source && id !== ends.target?.node);
    const fromBox = await js(`__perf.node(${JSON.stringify(fromID)})`);
    const seen = await cable({x: fromBox.x, y: fromBox.y + fromBox.h / 2 - 6}, {x: onWire.x, y: onWire.y}, {holdCtrl: true, during: () => js("__webProbe.cable()?.target.junction ?? null")});
    const after = await sheet();
    const joints = after.nodes.filter(node => node.type === "junction" && !before.nodes.some(old => old.id === node.id));
    const joint = joints[0]?.id, split = after.edges.find(edge => edge.id === onWire.id);
    const into = after.edges.filter(edge => edge.target?.node === joint || edge.source === joint);
    note("Ctrl-lal vonal fölött a csomópont helye látszik", !!seen, JSON.stringify(seen));
    note("Ctrl-lal vonalra ejtve csomópont, az új vonal abba fut", joints.length === 1 && split?.target?.node === joint && into.length === 3 && after.edges.length === before.edges.length + 2,
      `csomópont: ${joint}, vonalak ${before.edges.length} → ${after.edges.length}`);
    await io.click(blankPointFor.x, blankPointFor.y); await sleep(300);
    await io.key("z", ["ctrl"]); await sleep(300);
    const undone = await sheet();
    note("a csomópontos kötés visszavonva", undone.nodes.length === before.nodes.length && undone.edges.length === before.edges.length, `${undone.nodes.length} doboz, ${undone.edges.length} vonal`);
  } else note("Ctrl-lal vonalra ejtve csomópont, az új vonal abba fut", false, "nincs szabad vonalszakasz a képernyőn");
  // Visszavonás előtt a fókusz a vásznon legyen (az új vonal panelje a címke mezőjére teszi).
  const blankPoint = blankPointFor;
  await io.click(blankPoint.x, blankPoint.y); await sleep(300);
  for (let i = 0; i < created.length; i++) { await io.key("z", ["ctrl"]); await sleep(250) }
  const left = (await edges()).filter(edge => !known.has(edge.id)).length;
  note("a próba vonalai visszavonva", left === 0, `${left} maradt`);
  await sleep(2600);

  // 2. Görgetősáv: a reszponzív oldal hosszú, a kijelölt dobozon látszik a sáv.
  const target = await js(`__perf.node("w-reszponziv")`);
  const empty = await js("__perf.emptyPoint()");
  await io.click(empty.x, empty.y); await sleep(300);
  // Kijelöletlen dobozon is látszik a sáv; megfogva rögtön görget, és a doboz kijelölődik (interaktív állapot nélkül).
  const loose = await rect('.web-live-bars[data-live-bars="w-reszponziv"] .web-live-sb-y .web-live-sb-thumb');
  note("kijelöletlen dobozon is látszik a sáv", !!loose && (await js("__webProbe.selected()")) === null, loose ? `hüvelyk ${Math.round(loose.h)}` : "nincs");
  // Kijelöletlenül a sáv a doboz rétegében áll: a rajta átfutó vonal (itt az e-6) takarja – a hüvelyk szabad pontját fogjuk meg.
  const grab = loose && await js(`(() => { const x = ${loose.x + loose.w / 2}; for (let y = ${loose.y + 3}; y < ${loose.y + loose.h - 3}; y += 4)
    if (document.elementFromPoint(x, y)?.closest?.(".web-live-sb")) return {x, y}; return null; })()`);
  if (grab) {
    const before = (await js("window.__pages")).reszponziv?.scroll ?? 0;
    await io.drag([[grab.x, grab.y], [grab.x, grab.y + 40]], 8); await sleep(800);
    const after = (await js("window.__pages")).reszponziv?.scroll ?? 0;
    note("kijelöletlen sáv húzása görget és kijelöl", after > before && (await js("__webProbe.selected()")) === "w-reszponziv" && (await js("__webProbe.active()")) === null,
      `görgetés ${before} → ${after}`);
    await io.click(empty.x, empty.y); await sleep(300);
  }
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
  // 2b. Görgő: kijelölt (nem interaktív) élő dobozon az oldalt görgeti, nagyítás nélkül; kijelöletlen dobozon nagyít.
  await io.click(target.x, target.y); await sleep(400); await io.key("Escape"); await sleep(400);
  const scrollOf = async () => (await js("window.__pages")).reszponziv?.scroll;
  const k0 = (await js("__perf.view()")).k, s0 = await scrollOf();
  await io.wheel(target.x, target.y, -300); await sleep(800);
  const k1 = (await js("__perf.view()")).k, s1 = await scrollOf();
  note("kijelölt élő dobozon a görgő az oldalt görgeti", (await js("__webProbe.active()")) === null && k1 === k0 && s1 < s0, `görgetés ${s0} → ${s1}, nagyítás ${k0} → ${k1}`);
  const blankWheel = await js("__perf.emptyPoint()");
  await io.click(blankWheel.x, blankWheel.y); await sleep(400);
  await io.wheel(target.x, target.y, 120); await sleep(800);
  const k2 = (await js("__perf.view()")).k, s2 = await scrollOf();
  note("kijelöletlen dobozon a görgő nagyít", k2 !== k1 && s2 === s1, `nagyítás ${k1} → ${k2}, görgetés ${s1} → ${s2}`);

  // 3. Nagyítás: a sáv vastagsága a képernyőn ugyanannyi.
  await js(`__perf.zoom?.(${0.5})`);
} finally { await chrome.close?.(); }
console.log(results.filter(Boolean).length + " / " + results.length + " rendben");
process.exit(results.every(Boolean) ? 0 : 1);
