// Élő weboldal a vásznon – kockázati próba valódi Chrome-ban (docs/web-elo-ablak-plan.md 1. fázis). Nem mérés:
// működési ellenőrzés és tájékoztató számok. A `web-live` próbalapon fut (`node Tests/Perf/make-data.mjs`), a szerver
// a mérő-adatmappával, tesztmódban (`thinknodes-perf`).
// Használat: node Tests/Perf/web-live-probe.mjs [KÉPEK MAPPÁJA]
import {createServer} from "node:http";
import {mkdirSync, writeFileSync} from "node:fs";
import {join} from "node:path";
import {launch, sleep, input, openEditor, zoomAt, BASE} from "./chrome.mjs";

const shots = process.argv[2] ?? ".build/perf-results/web-live";
mkdirSync(shots, {recursive: true});
const query = probe => `?tnPerf={"renderer":"dom"${probe === undefined ? "" : ',"webProbe":' + JSON.stringify(probe)}}`;
const chrome = await launch();
const {js, send} = chrome;
const io = input(chrome);
const results = [];
const note = (name, ok, detail = "") => { results.push([name, ok]); console.log((ok ? "  rendben  " : "  HIBA     ") + name + (detail ? " – " + detail : "")); };
const shot = async name => { const data = (await send("Page.captureScreenshot", {format: "png"})).result?.data; if (data) writeFileSync(join(shots, name + ".png"), Buffer.from(data, "base64")); };
// A próbaoldalak közvetlen jelentései (`{probe: cím, frames, ticks, clicks, last, path, width}`) cím szerint.
const collect = `window.__pages = {}; window.addEventListener("message", e => { if (e.data?.probe) { window.__pages[e.data.probe] = e.data; (window.__sources ??= new Map()).set(e.source, e.data); } }); 1`;
const pages = () => js("window.__pages");
const frameRect = id => js(`(() => { const b = document.querySelector('.web-live[data-live="${id}"]')?.getBoundingClientRect(); return b ? {x: b.left, y: b.top, w: b.width, h: b.height} : null; })()`);
const layerCount = async label => {
  let layers = null;
  const listener = m => { if (m.method === "LayerTree.layerTreeDidChange") layers = m.params.layers ?? layers; };
  chrome.listeners.push(listener);
  // A rétegfa csak változáskor érkezik: egy egérmozdulat a dobozok fölött új képkockát kér.
  await send("LayerTree.enable"); await io.move(300, 300); await sleep(400); await io.move(340, 320); await sleep(1500); await send("LayerTree.disable");
  chrome.listeners.splice(chrome.listeners.indexOf(listener), 1);
  console.log("  rétegek (" + label + "):", layers?.length, "| rajzoló:", layers?.filter(l => l.drawsContent).length);
  return layers?.length;
};

try {
  // A valódi CSP-vel (a chrome.mjs alapból megkerüli, hogy stílust szúrhasson be).
  await send("Page.setBypassCSP", {enabled: false});

  console.log("== 1. Iframe a világkonténerben");
  await openEditor(chrome, "web-live", query(true), 1000);
  await js(collect);
  await sleep(4000);
  const indexed = await layerCount("élő ablakokkal");
  note("rétegszám", indexed !== undefined, String(indexed));
  // Négy élő doboz van a lapon: egyszerre legfeljebb három fut (a nézet közepéhez legközelebbiek).
  const states = await js("__webProbe.states()"), awake = await js("__webProbe.awake()");
  note("a 3-as korlát: három oldal fut és betöltött, a híd jelentkezett", awake.length === 3 && Object.values(states).length === 3 && Object.values(states).every(s => s.state === "ready"), JSON.stringify(awake));
  await shot("1-nyugalom");
  const marks = "[...document.querySelectorAll('.web-live iframe')].map(f => f.__mark ??= Math.random())";

  for (let zoom of [1, .5, 3]) {
    const at = await js(`__perf.node("w-reszponziv")`);
    // A kicsinyítésnek alsó korlátja van (a teljes tartalom nézete): a tényleges nagyítással számolunk.
    const wanted = zoom;
    await zoomAt(chrome, io, at.x, at.y, wanted);
    await sleep(700);
    zoom = (await js("__perf.view()")).k;
    // Passzívan a kattintás a vászoné: a doboz kijelölődik (és a kijelölt doboz biztosan helyet kap a futók között).
    const node = await js(`__perf.node("w-reszponziv")`);
    await io.click(node.x + 150 * zoom, node.y + 20 * zoom); await sleep(900);
    const selected = await js("__perf.selectedCount()");
    const box = await frameRect("w-reszponziv");
    note(`a csomagoló a dobozon áll (${Math.round(zoom * 100)}%)`, !!box && Math.abs(box.x + box.w / 2 - node.x) < 2 && Math.abs(box.y + box.h / 2 - node.y) < 2 && Math.abs(box.w - 420 * zoom) < 2,
      box ? `${Math.round(box.w)}×${Math.round(box.h)}` : "nincs csomagoló");
    // Kattintás: interaktív (dupla kattintás nem kell); a számláló gomb az oldal bal felső részén (kb. 200, 24 CSS-képpont).
    await io.click(node.x + 150 * zoom, node.y + 20 * zoom); await sleep(400); // egy kattintás: interaktív
    const active = await js("__webProbe.active()");
    await io.click(box.x + 214 * zoom, box.y + 24 * zoom); await sleep(500);
    const page = (await pages()).reszponziv;
    note(`passzív: kijelölés; interaktív: kattintás a gombon (${Math.round(zoom * 100)}%)`, selected === 1 && active === "w-reszponziv" && page?.last === "szamlalo",
      `kijelölve ${selected}, aktív ${active}, kattintott elem: ${page?.last}, oldalszélesség ${page?.width}`);
    if (zoom === 1) {
      await shot("2-interaktiv");
      // Görgetés az oldalon belül: a vászon nagyítása nem változhat.
      const k = (await js("__perf.view()")).k;
      await io.wheel(box.x + 200, box.y + 180, 300); await sleep(600);
      const scrolled = (await pages()).reszponziv?.scroll, k2 = (await js("__perf.view()")).k;
      note("interaktívan a görgő az oldalé", scrolled > 0 && Math.abs(k - k2) < 1e-6, `görgetés ${scrolled}, nagyítás ${k} → ${k2}`);
      // Aloldal: a „Másik” link (kb. 120, 24).
      await io.click(box.x + 120, box.y + 24); await sleep(1500);
      const state = (await js("__webProbe.states()"))["w-reszponziv"], sub = (await pages())["reszponziv-masik"];
      note("navigáció aloldalra az iframe-ben", !!sub && /masik\.html$/.test(state.path ?? ""), `útvonal ${state.path}, betöltések ${state.loads}`);
      await io.click(box.x + 40, box.y + 24); await sleep(1500);
    }
    // Esc az oldalon: kilépés az interaktív állapotból.
    await io.key("Escape"); await sleep(300);
    const left = await js("__webProbe.active()");
    await sleep(600);
    await io.click(node.x + 150 * zoom, node.y + 20 * zoom); await sleep(300); // egy kattintás: interaktív
    const empty = await js("__perf.emptyPoint()");
    await io.click(empty.x, empty.y); await sleep(300);
    note(`kilépés: Esc és kattintás kívül (${Math.round(zoom * 100)}%)`, left === null && await js("__webProbe.active()") === null);
  }
  {
    const at = await js(`__perf.node("w-reszponziv")`);
    await zoomAt(chrome, io, at.x, at.y, 1); await sleep(600);
    // Pásztázás: az élő ablak a világgal együtt mozog.
    await sleep(1200);
    const moving = (await js("__webProbe.awake()"))[0];
    const a = await frameRect(moving), empty = await js("__perf.emptyPoint()");
    await io.drag([[empty.x, empty.y], [empty.x - 120, empty.y - 60]], 12, {button: "right"}); await sleep(700);
    const b = await frameRect(moving);
    note("pásztázás: az élő ablak a világgal mozog", Math.abs(b.x - a.x + 120) < 2 && Math.abs(b.y - a.y + 60) < 2, `${Math.round(b.x - a.x)}, ${Math.round(b.y - a.y)}`);
    // Takarás: a fölötte álló doboz közepén a doboz van felül, és kattintható.
    const over = await js(`__perf.node("folotte")`);
    note("más doboz takarja az élő ablakot", over.hit === true, JSON.stringify(over));
    await shot("3-takaras");
    // Húzás, kijelölés után az iframe-ek ugyanazok az elemek (nincs újratöltés).
    // (A nagyítás közben elaludt ablakok újratöltődtek: az összevetés innen indul.)
    const marked = JSON.stringify(await js(marks));
    await io.drag([[over.x, over.y], [over.x + 60, over.y + 30]], 10); await sleep(500);
    await io.drag([[over.x + 60, over.y + 30], [over.x, over.y]], 10); await sleep(500);
    const loads = Object.values(await js("__webProbe.states()")).map(s => s.loads);
    note("kijelölés és dobozhúzás után nincs újratöltés", JSON.stringify(await js(marks)) === marked, "betöltések: " + loads.join(", "));
  }

  console.log("== 1/b. Élő mód: Enter, húzás, horgonyok, elalvás");
  {
    const empty0 = await js("__perf.emptyPoint()"); await io.click(empty0.x, empty0.y); await sleep(600);
    // Enter az egyedül kijelölt élő dobozon: interaktív; Esc: kilépés.
    const node = await js(`__perf.node("w-reszponziv")`);
    await io.click(node.x + 150, node.y + 20); await sleep(800);
    await io.key("Enter"); await sleep(400);
    const entered = await js("__webProbe.active()");
    await io.key("Escape"); await sleep(400);
    note("Enter: interaktív, Esc: kilépés", entered === "w-reszponziv" && await js("__webProbe.active()") === null, "aktív: " + entered);
    // Húzás közben a csomagoló a dobozzal együtt mozog (képkockánként, nem csak a végén).
    const start = await frameRect("w-reszponziv");
    await io.mouse("mouseMoved", node.x + 150, node.y + 20); await io.mouse("mousePressed", node.x + 150, node.y + 20, 1); await sleep(150);
    for (let i = 1; i <= 10; i++) { await io.mouse("mouseMoved", node.x + 150 + 9 * i, node.y + 20 + 4 * i, 1); await sleep(20); }
    await sleep(200);
    const mid = await frameRect("w-reszponziv"), midNode = await js(`__perf.node("w-reszponziv")`);
    for (let i = 9; i >= 0; i--) { await io.mouse("mouseMoved", node.x + 150 + 9 * i, node.y + 20 + 4 * i, 1); await sleep(20); }
    await sleep(100); await io.mouse("mouseReleased", node.x + 150, node.y + 20, 0); await sleep(700);
    const end = await frameRect("w-reszponziv");
    note("húzás közben a csomagoló követi a dobozt", Math.abs(mid.x - start.x - 90) < 3 && Math.abs(mid.y - start.y - 40) < 3 && Math.abs(mid.x + mid.w / 2 - midNode.x) < 3 && Math.abs(end.x - start.x) < 2,
      `közben ${Math.round(mid.x - start.x)}, ${Math.round(mid.y - start.y)}; utána ${Math.round(end.x - start.x)}`);
    note("húzás után nincs újratöltés", (await js("__webProbe.states()"))["w-reszponziv"].loads <= 3, JSON.stringify((await js("__webProbe.states()"))["w-reszponziv"]));

    // Horgonyos vonal: a vége az oldal elemének téglalapján áll (képernyő-koordinátában ellenőrizve).
    const endOf = async id => js(`(() => { const p = document.querySelector('[data-edge="${id}"] .wire-hit'); if (!p) return null; const at = p.getPointAtLength(p.getTotalLength()), m = p.getScreenCTM(); return {x: m.a * at.x + m.e, y: m.d * at.y + m.f}; })()`);
    const anchors = await js(`__webProbe.anchors("w-reszponziv")`), frame = await frameRect("w-reszponziv");
    const button = anchors?.rects["#szamlalo"], tip = await endOf("e-4");
    const inside = (p, r, slack = 14) => p && r && p.x >= frame.x + r[0] - slack && p.x <= frame.x + r[0] + r[2] + slack && p.y >= frame.y + r[1] - slack && p.y <= frame.y + r[1] + r[3] + slack;
    note("horgonyos vonal a gomb téglalapjához csatlakozik", inside(tip, button), JSON.stringify({tip, button, frame}));
    // Kigörgetett elem (#kartya30): a vonal a doboz alsó szélére vágva; az oldalt görgetve a vonal követi az elemet.
    const edge6 = () => js(`__webProbe.edges().find(e => e.id === "e-6").d`);
    const before6 = await edge6(), card = anchors?.rects["#kartya30"];
    await io.click(node.x + 150, node.y + 20); await sleep(500); // egy kattintás: interaktív
    await io.wheel(frame.x + 200, frame.y + 180, 600); await sleep(800);
    const after6 = await edge6(), moved = (await js(`__webProbe.anchors("w-reszponziv")`))?.rects["#kartya30"];
    await io.wheel(frame.x + 200, frame.y + 180, -600); await sleep(600);
    await io.key("Escape"); await sleep(300);
    note("görgetéskor a horgonyos vonal követi az elemet", !!card && !!moved && card[1] !== moved[1] && before6 !== after6, `elem y: ${card?.[1]} → ${moved?.[1]}`);

    // Új vonal (Ctrl + húzás, a Ctrl a végéig nyomva) élő doboz fölé: az oldalon kiemelt elemhez kötődik, kis elemen (gomb)
    // a közepén. Utána visszavonva.
    const from = await js(`__perf.node("tavoli")`), count = (await js("__webProbe.edges()")).length;
    const target = [frame.x + 214, frame.y + 24];
    await io.down("Control");
    await io.mouse("mouseMoved", from.x, from.y); await io.mouse("mousePressed", from.x, from.y, 1); await sleep(150);
    for (let i = 1; i <= 20; i++) {
      await io.mouse("mouseMoved", from.x + (target[0] - from.x) * i / 20, from.y + (target[1] - from.y) * i / 20, 1); await sleep(20);
    }
    for (let i = 0; i < 6; i++) { await io.mouse("mouseMoved", target[0] + (i % 2), target[1], 1); await sleep(60); }
    const picked = await js("__webProbe.picked()");
    await shot("5-elemvalasztas");
    await io.mouse("mouseReleased", target[0], target[1], 0); await io.up("Control"); await sleep(700);
    const edges = await js("__webProbe.edges()"), made = edges.find(e => e.source === "tavoli" && e.target.node === "w-reszponziv" && e.target.anchor);
    note("új vonal az oldal elemére köthető (kiemeléssel)", picked?.selector === "#szamlalo" && edges.length === count + 1 && made?.target.anchor === "#szamlalo" && Object.values(made?.target.at ?? {}).join() === "0.5,0.5",
      JSON.stringify({picked: picked?.selector, label: picked?.label, made: made?.target}));
    // Takarítás: a próbában létrehozott vonal törlése (a lap maradjon, ahogy volt).
    if (made) await js(`__webProbe.removeEdge(${JSON.stringify(made.id)})`);
    await sleep(900);
    note("az új vonal törölve", (await js("__webProbe.edges()")).length === count, String((await js("__webProbe.edges()")).length));
    await io.key("Escape"); await sleep(300);
    const empty1 = await js("__perf.emptyPoint()"); await io.click(empty1.x, empty1.y); await sleep(500);

    // Elalvás: a látható területről kiesett ablakok 10 mp után elalszanak; visszatérve újra betöltődnek.
    const empty = await js("__perf.emptyPoint()");
    for (let i = 0; i < 3; i++) { await io.drag([[empty.x, empty.y], [empty.x + 700, empty.y + 500]], 8, {button: "right"}); await sleep(300); }
    await sleep(1500);
    const lingering = await js("__webProbe.awake()");
    await sleep(11000);
    const asleep = await js("__webProbe.awake()");
    for (let i = 0; i < 3; i++) { await io.drag([[empty.x + 700, empty.y + 500], [empty.x, empty.y]], 8, {button: "right"}); await sleep(300); }
    await sleep(3500);
    const back = await js("__webProbe.awake()");
    note("elalvás 10 mp után a látható területen kívül, visszatérve ébredés", lingering.length > 0 && asleep.length === 0 && back.length === 3 && Object.values(await js("__webProbe.states()")).every(s => s.state === "ready"),
      `közvetlenül utána ${lingering.length}, 11 mp múlva ${asleep.length}, visszatérve ${back.length}`);
  }

  console.log("== 2. Pillanatkép-sorosítás");
  for (const id of await js("__webProbe.awake()")) {
    const result = await js(`__webProbe.snapshot(${JSON.stringify(id)})`);
    note("pillanatkép: " + id, !result.error && !result.tainted && result.imageKB > 0, JSON.stringify(result));
    await sleep(400);
    await shot("4-pillanatkep-" + id);
  }

  console.log("== 2/b. Előnézet a kliensen, pillanatkép, export");
  {
    // A szerkesztő a betöltés után maga készíti el és tölti fel az elavult előnézeteket (rejtett iframe, sorban).
    let previews = {};
    for (let i = 0; i < 30; i++) {
      previews = await js("__webProbe.previews()");
      if (Object.keys(previews).length >= 4 && Object.values(previews).every(p => p.version)) break;
      await sleep(1500);
    }
    note("a szerkesztő elkészítette és feltöltötte az előnézeteket", Object.keys(previews).length >= 4 && Object.values(previews).every(p => p.version),
      JSON.stringify(Object.fromEntries(Object.entries(previews).map(([id, p]) => [id, p.version]))));
    const stateOf = id => js(`fetch(${JSON.stringify(previews[id]?.source ?? "")} + "&state=1", {cache: "no-store"}).then(r => r.json())`);
    const statikus = await stateOf("w-statikus"), reszponziv = await stateOf("w-reszponziv");
    note("a feltöltött előnézet friss, a horgonyok helye tárolva", statikus.stale === false && reszponziv.stale === false && Array.isArray(statikus.anchors?.['[data-anchor="jel"]']) && Array.isArray(reszponziv.anchors?.["#szamlalo"]),
      JSON.stringify({statikus: statikus.anchors, reszponziv: Object.keys(reszponziv.anchors ?? {})}));
    const image = await js(`fetch(${JSON.stringify(previews["w-statikus"].source)}).then(async r => ({type: r.headers.get("content-type"), size: (await r.blob()).size}))`);
    note("az előnézeti kép a feltöltött kép", /image\/(webp|png)/.test(image.type) && image.size > 5000, JSON.stringify(image));
    // Pillanatkép az élő ablakból: a doboz saját képe lesz; törölve visszaesik az előnézetre.
    const target = await js(`__perf.node("w-reszponziv")`);
    await io.click(target.x + 150, target.y + 20); await sleep(2500);   // a kijelölt doboz biztosan fut
    const shotVersion = await js(`__webProbe.takeSnapshot("w-reszponziv")`);
    await sleep(1500);
    const shotImage = await js(`fetch("/api/web-snapshot/web-live?id=w-reszponziv").then(async r => ({status: r.status, type: r.headers.get("content-type"), size: (await r.blob()).size}))`);
    const shotAnchors = await js(`fetch("/api/web-snapshot/web-live?id=w-reszponziv&anchors=1").then(r => r.json())`);
    const shown = await js(`document.querySelector('[data-node="w-reszponziv"] image.node-site-preview')?.getAttribute("href") ?? ""`);
    note("pillanatkép: mentve, a doboz képe, horgonyokkal", /^s\d+$/.test(shotVersion ?? "") && shotImage.status === 200 && shotImage.size > 2000 && shown.includes("/api/web-snapshot/") && Array.isArray(shotAnchors["#szamlalo"]),
      JSON.stringify({shotVersion, shotImage, shown: shown.slice(0, 60), anchors: Object.keys(shotAnchors)}));
    // Export: önálló SVG, a képek beágyazva, szerverre mutató .web cím nélkül.
    await sleep(2500);
    const exported = await js(`fetch("/export/svg/web-live").then(async r => { const t = await r.text(); return {status: r.status, kb: Math.round(t.length / 1024), embedded: (t.match(/data:image\\/(webp|png)/g) ?? []).length, remote: /href="\\/[^"]*(_tn-preview|web-snapshot)/.test(t)}; })`);
    note("export: a .web képek beágyazva", exported.status === 200 && exported.embedded >= 3 && !exported.remote, JSON.stringify(exported));
    const dropped = await js(`__webProbe.dropSnapshot("w-reszponziv")`);
    await sleep(1500);
    const gone = await js(`fetch("/api/web-snapshot/web-live?id=w-reszponziv").then(r => r.status)`);
    note("pillanatkép törlése: a doboz az előnézetre esik vissza", dropped === null && gone === 404, JSON.stringify({dropped, gone}));
    const stale = await js(`fetch("/api/web-stale/web-live").then(r => r.json())`);
    console.log("  letöltés előtt frissítendő előnézetek:", JSON.stringify(stale.map(item => item.href + " " + item.width + "×" + item.height)));
  }

  console.log("== 3. Rejtett generáló iframe");
  await js(`(() => { window.__hidden = {};
    const make = (name, style) => { const f = document.createElement("iframe"); f.setAttribute("sandbox", "allow-scripts"); f.src = "/web-live/animalt.web/";
      Object.assign(f.style, {position: "fixed", width: "360px", height: "240px", border: "0", pointerEvents: "none", ...style}); document.body.appendChild(f); window.__hidden[name] = f; };
    make("átlátszó, a vászon alatt", {left: "200px", top: "200px", opacity: "0", zIndex: "-1"});
    make("képernyőn kívül", {left: "-5000px", top: "0"});
    make("display: none", {display: "none"});
    make("visibility: hidden", {left: "200px", top: "200px", visibility: "hidden"});
    make("opacity 0.01, a vászon alatt", {left: "200px", top: "200px", opacity: "0.01", zIndex: "-1"});
    make("opacity 0.01, felül", {left: "200px", top: "200px", opacity: "0.01", zIndex: "2147483647"});
    make("látható, a vászon alatt", {left: "200px", top: "200px", zIndex: "-1"}); return 1; })()`);
  await sleep(3000);
  const sample = () => js(`Object.fromEntries(Object.entries(window.__hidden).map(([name, f]) => { const d = window.__sources.get(f.contentWindow); return [name, d ? [d.frames, d.ticks] : null]; }))`);
  const first = await sample(); await sleep(3000); const second = await sample();
  for (const name of Object.keys(first)) {
    const frames = first[name] && second[name] ? Math.round((second[name][0] - first[name][0]) / 3) : null, ticks = first[name] && second[name] ? (second[name][1] - first[name][1]) / 3 : null;
    console.log("  " + name.padEnd(28), frames === null ? "nem töltött be / nem jelentett" : `${frames} képkocka / mp, ${ticks.toFixed(1)} időzítő / mp (várt: ~60 és 4)`);
  }
  note("rejtett iframe: az átlátszó, vászon alatti változat fut", !!first["átlátszó, a vászon alatt"] && second["átlátszó, a vászon alatt"][0] - first["átlátszó, a vászon alatt"][0] > 60);

  console.log("== 4. CSP: beágyazás más originből");
  const foreign = createServer((request, response) => { response.setHeader("Content-Type", "text/html");
    response.end(`<!doctype html><title>idegen</title><iframe sandbox="allow-scripts" src="${BASE}/web-live/statikus.web/"></iframe><script>window.got=0;addEventListener("message",()=>window.got++)</script>`); });
  await new Promise(resolve => foreign.listen(8899, "127.0.0.1", resolve));
  try {
    await chrome.open("http://127.0.0.1:8899/", "document.title === 'idegen'");
    await sleep(2500);
    note("más originből a .web nem ágyazható be", await js("window.got") === 0, "üzenetek: " + await js("window.got"));
    await chrome.open(BASE + "/web-live/statikus.web/", "document.title === 'statikus'");
    note("közvetlen megnyitás működik", await js("document.title") === "statikus");
    await sleep(800); await shot("6-kozvetlen-megnyitas");
    console.log("  webbetű közvetlen megnyitáskor:", await js(`document.fonts.check("16px Proba") && [...document.fonts].some(f => f.family.replace(/"/g, "") === "Proba" && f.status === "loaded")`) ? "betöltve" : "nem töltődött be (tartalék betű)");
  } finally { foreign.close(); }
} finally {
  await chrome.close();
  const failed = results.filter(([, ok]) => !ok);
  console.log("\n" + (results.length - failed.length) + " / " + results.length + " rendben" + (failed.length ? "; hibás: " + failed.map(([name]) => name).join("; ") : ""));
}
