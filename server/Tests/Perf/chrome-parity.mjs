// A régi („svg”) és az új („dom”) rajzoló viselkedésének összevetése valódi Chrome-ban: ugyanazok a lépések mindkét
// rajzolóval, állapotonként a dobozok helye, a találatok (mi van felül a dobozok és vonalak közepén) és a kép.
// Állapotok: nyugalom, 50 / 200 / 100%-os nagyítás, doboz és vonal kijelölve, téglalappal kijelölt csoport, csoport és
// doboz húzása közben és után, visszavonás, konténer húzása, szöveg helyben szerkesztése, táblázat és szövegfájl megnyitva.
// Nem mérés: eltéréseket keres. Használat: node Tests/Perf/chrome-parity.mjs [LAP ...]   (alapból: tema-*, LiquidGlass, p300, tabla)
//   TN_SHOTS=MAPPA   az eltérő állapotok képernyőképei (LAP-állapot-svg.png / -dom.png) ide mentve
//   TN_LIMIT=3       a képi eltérés jelzési küszöbe százalékban (alap: 3)
import {launch, sleep, input, openEditor, zoomAt, focusNode, isMain} from "./chrome.mjs";
import {readFileSync, readdirSync, writeFileSync, mkdirSync} from "node:fs";

const parity = readFileSync(new URL("./parity.js", import.meta.url), "utf8");
const STILL = `(() => { const s = document.createElement("style"); s.textContent = "*,*::before,*::after{animation:none!important;transition:none!important;caret-color:transparent!important}.canvas-people,.canvas-aurora,.participants{visibility:hidden!important}"; document.head.append(s); })()`;
const LIMIT = Number(process.env.TN_LIMIT ?? 3), SHOTS = process.env.TN_SHOTS;

// Egy lap bejárása egy rajzolóval: állapotonként {state, shot}, és a tények (kijelölések, szerkesztő helye, cellák).
async function probe(chrome, sheet, renderer) {
  const {js, send} = chrome, io = input(chrome), states = {}, facts = {};
  await openEditor(chrome, sheet, '?tnPerf={"renderer":"' + renderer + '"}');
  await js(parity + "; 1"); await js(STILL); await sleep(500);
  const area = await js("__perf.area()");
  const clip = await js(`(() => { const r = document.querySelector(".canvas-area").getBoundingClientRect(); return {x: r.left, y: r.top, width: r.width - 420, height: r.height - 64, scale: 1}; })()`);
  const snap = async name => { await sleep(350); states[name] = {state: await js("__parity.state()"), shot: (await send("Page.captureScreenshot", {format: "png", clip})).result.data}; return states[name].state; };
  const empty = async () => { const p = await js("__perf.emptyPoint()"); if (p) { await io.click(p.x, p.y); await sleep(300); } return p; };
  const undo = async () => { await io.key("z", ["ctrl"]); await sleep(700); };
  const escape = async () => { await io.key("Escape"); await sleep(400); };
  await snap("nyugalom");
  for (const zoom of [0.5, 2, 1]) {
    await zoomAt(chrome, io, area.cx, area.cy, zoom); await sleep(900);
    await snap("nagyítás " + zoom * 100 + "%");
    facts["találati méret " + zoom * 100 + "%"] = await js("(() => { const h = __parity.hitsize(); return [h.band, h.handle]; })()");
  }
  facts["távoli dobozok"] = renderer === "dom" ? await js("__parity.cull()") : null;
  const now = states["nagyítás 100%"].state;
  const pick = (type, state = now) => Object.entries(state.nodes).find(([id, n]) => n[4] === id && (!type || n[5] === type));
  // Kijelölés: doboz, majd vonal.
  const box = pick("box") ?? pick();
  if (box) {
    const [id, n] = box;
    await io.click(n[0] + n[2] / 2, n[1] + n[3] / 2); await snap("doboz kijelölve");
    facts["doboz kijelölve"] = await js("__parity.selected()");
    facts["kijelölés rajza"] = await js("__parity.decorations()");
    // Doboz húzása: közben, után, visszavonva.
    const x = n[0] + n[2] / 2, y = n[1] + Math.min(n[3] / 2, 14);
    await io.mouse("mouseMoved", x, y); await io.mouse("mousePressed", x, y, 1); await sleep(120);
    for (let i = 1; i <= 16; i++) { await io.mouse("mouseMoved", x + 7.5 * i, y + 5 * i, 1); await sleep(16); }
    await snap("doboz húzása közben");
    await io.mouse("mouseReleased", x + 120, y + 80, 0); await sleep(700);
    await snap("doboz húzása után");
    await undo(); await snap("doboz húzása visszavonva");
    await empty();
  }
  const edge = Object.entries(now.edges).find(([id, e]) => e[2] === id);
  if (edge) {
    await io.click(edge[1][0], edge[1][1]); await snap("vonal kijelölve");
    facts["vonal kijelölve"] = await js("__parity.selected()");
    await empty();
  }
  // Téglalapos kijelölés (Alt + húzás), a csoport húzása közben / után / visszavonva.
  const from = await js("__perf.emptyPoint()");
  if (from) {
    // A látható terület legtávolabbi sarkáig: a téglalap a lehető legtöbb dobozt érje.
    const end = [[area.left + 30, area.top + 90], [area.right - 450, area.top + 90], [area.left + 30, area.bottom - 90], [area.right - 450, area.bottom - 90]]
      .sort((p, q) => Math.hypot(q[0] - from.x, q[1] - from.y) - Math.hypot(p[0] - from.x, p[1] - from.y))[0];
    await io.down("Alt"); await io.drag([[from.x, from.y], end], 20); await io.up("Alt");
    await snap("csoport kijelölve");
    facts["csoport"] = await js("__parity.selected()");
    const grab = await js("__perf.selectedPoint()");
    if (grab) {
      await io.mouse("mouseMoved", grab.x, grab.y); await io.mouse("mousePressed", grab.x, grab.y, 1); await sleep(120);
      for (let i = 1; i <= 16; i++) { await io.mouse("mouseMoved", grab.x + 7.5 * i, grab.y + 5 * i, 1); await sleep(16); }
      await snap("csoport húzása közben");
      await io.mouse("mouseReleased", grab.x + 120, grab.y + 80, 0); await sleep(700);
      await snap("csoport húzása után");
      await undo(); await snap("csoport húzása visszavonva");
    }
    await empty();
  }
  // Konténer húzása a tartalmával.
  const container = await js("__perf.container()");
  if (container) {
    const {x, y} = container;
    await io.mouse("mouseMoved", x, y); await io.mouse("mousePressed", x, y, 1); await sleep(120);
    for (let i = 1; i <= 16; i++) { await io.mouse("mouseMoved", x + 6.25 * i, y + 3.75 * i, 1); await sleep(16); }
    await snap("konténer húzása közben");
    await io.mouse("mouseReleased", x + 100, y + 60, 0); await sleep(700);
    await snap("konténer húzása után");
    await undo(); await snap("konténer húzása visszavonva");
    await empty();
  }
  // Szöveg helyben szerkesztése (Alt + dupla kattintás): a szerkesztő mező helye és mérete.
  const text = pick("box", await js("__parity.state()"));
  if (text) {
    const [, n] = text;
    await io.down("Alt"); await io.click(n[0] + n[2] / 2, n[1] + n[3] / 2, {count: 2}); await io.up("Alt"); await sleep(700);
    const e = await js("__perf.editable()");
    facts["szövegszerkesztő"] = e ? [e.tag, e.x, e.y, e.length] : null;
    await snap("szöveg szerkesztése");
    await escape(); await empty();
  }
  // A doboz nevének szerkesztése (Shift + dupla kattintás): a szerkesztő mező helye.
  const named = pick("box", await js("__parity.state()"));
  if (named) {
    const [, n] = named;
    await io.down("Shift"); await io.click(n[0] + n[2] / 2, n[1] + n[3] / 2, {count: 2}); await io.up("Shift"); await sleep(700);
    const e = await js("__perf.editable()");
    facts["névszerkesztő"] = e ? [e.tag, e.x, e.y] : null;
    await snap("név szerkesztése");
    await escape(); await empty();
  }
  // Táblázat és szövegfájl: a kiinduló nézetből ráközelítve (100%), megnyitás dupla kattintással – a cellák, illetve a
  // szerkesztő mező helye.
  const rest = states["nyugalom"].state;
  for (const [label, test] of [["táblázat", t => t === "table" || t === "csv"], ["szövegfájl", t => t === "text" || t === "file" || t === "code" || t === "markdown"]]) {
    const found = Object.entries(rest.nodes).find(([id, n]) => n[4] === id && test(String(n[5])));
    if (!found) continue;
    await zoomAt(chrome, io, area.cx, area.cy, rest.view.k); await sleep(900);
    const at = await focusNode(chrome, io, found[0], 1);
    if (!at?.hit) { await zoomAt(chrome, io, area.cx, area.cy, 1); continue; }
    await io.click(at.x, at.y, {count: 2}); await sleep(900);
    if (label === "táblázat") facts["táblázat cellái"] = await js("__perf.table.cells(12)");
    else { const e = await js("__perf.editable()"); facts["fájlszerkesztő"] = e ? [e.tag, e.x, e.y, e.length] : null; }
    await snap(label + " szerkesztve");
    await escape(); await escape(); await empty();
  }
  await snap("a végén");
  return {states, facts};
}

// Két állapot helyei és találatai: az eltérések szövege (üres, ha egyezik).
function places(a, b, moving = false, slack = 1.5) {
  const out = [], ids = Object.keys(a.nodes).filter(id => b.nodes[id]), only = [...Object.keys(a.nodes).filter(id => !b.nodes[id]), ...Object.keys(b.nodes).filter(id => !a.nodes[id])];
  const off = ids.filter(id => [0, 1, 2, 3].some(k => Math.abs(a.nodes[id][k] - b.nodes[id][k]) > slack));
  const hits = ids.filter(id => a.nodes[id][4] !== b.nodes[id][4]);
  // Húzás közben az új rajzolónál a mozgó vonal találati sávja a mozdulat végéig a régi helyén marad (docs/PERF.md): ott
  // a vonalak közepe nem vethető össze.
  const edges = moving ? [] : Object.keys(a.edges).filter(id => b.edges[id]);
  const edgeOff = edges.filter(id => Math.abs(a.edges[id][0] - b.edges[id][0]) > 3 || Math.abs(a.edges[id][1] - b.edges[id][1]) > 3);
  const edgeHits = edges.filter(id => a.edges[id][2] !== b.edges[id][2]);
  if (only.length) out.push("csak az egyiknél látható doboz: " + only.length + " (" + only.slice(0, 4).join(", ") + ")");
  if (off.length) out.push("eltérő dobozhely: " + off.length + " (" + off.slice(0, 3).map(id => id + " svg " + a.nodes[id].slice(0, 4) + " ↔ dom " + b.nodes[id].slice(0, 4)).join("; ") + ")");
  if (hits.length) out.push("eltérő találat a doboz közepén: " + hits.length + " (" + hits.slice(0, 4).map(id => id + " svg→" + a.nodes[id][4] + " dom→" + b.nodes[id][4]).join(", ") + ")");
  if (edgeOff.length) out.push("eltérő vonalközép: " + edgeOff.length + " (" + edgeOff.slice(0, 3).map(id => id + " svg " + a.edges[id].slice(0, 2) + " ↔ dom " + b.edges[id].slice(0, 2)).join("; ") + ")");
  if (edgeHits.length) out.push("eltérő találat a vonal közepén: " + edgeHits.length + " (" + edgeHits.slice(0, 4).map(id => id + " svg→" + a.edges[id][2] + " dom→" + b.edges[id][2]).join(", ") + ")");
  return out;
}
// Tények összevetése: számoknál 2 képpont tűrés.
const same = (a, b) => a === b || (typeof a === "number" && typeof b === "number" ? Math.abs(a - b) <= 2 :
  a && b && typeof a === "object" && typeof b === "object" ? Object.keys(a).length === Object.keys(b).length && Object.keys(a).every(k => same(a[k], b[k])) : false);

export async function run(sheets, {log = () => {}} = {}) {
  const chrome = await launch(), problems = [];
  try {
    if (SHOTS) mkdirSync(SHOTS, {recursive: true});
    for (const sheet of sheets) {
      log("== " + sheet);
      let svg, dom;
      try { svg = await probe(chrome, sheet, "svg"); dom = await probe(chrome, sheet, "dom"); }
      catch (error) { log("   ✗ megszakadt: " + error.message.slice(0, 300)); problems.push([sheet, "megszakadt"]); continue; }
      // Képi összevetés állapotonként egy üres lapon (canvas).
      await chrome.open("about:blank", "true");
      const names = Object.keys(svg.states).filter(name => dom.states[name]);
      const diffs = {};
      for (const name of names) diffs[name] = await chrome.js(`(async () => { const load = data => new Promise((resolve, reject) => { const image = new Image(); image.onload = () => resolve(image); image.onerror = reject; image.src = "data:image/png;base64," + data; });
        const [a, b] = await Promise.all([load(${JSON.stringify(svg.states[name].shot)}), load(${JSON.stringify(dom.states[name].shot)})]);
        const pixels = image => { const c = document.createElement("canvas"); c.width = a.width; c.height = a.height; const x = c.getContext("2d"); x.drawImage(image, 0, 0); return x.getImageData(0, 0, c.width, c.height).data; };
        const p = pixels(a), q = pixels(b); let differing = 0; const cells = new Map(), cw = a.width / 16, ch = a.height / 9;
        for (let i = 0; i < p.length; i += 4) if (Math.max(Math.abs(p[i] - q[i]), Math.abs(p[i + 1] - q[i + 1]), Math.abs(p[i + 2] - q[i + 2])) > 24) { differing++; const n = i / 4, key = Math.floor((n % a.width) / cw) + "," + Math.floor(Math.floor(n / a.width) / ch); cells.set(key, (cells.get(key) ?? 0) + 1); }
        return {differing: +(100 * differing / (p.length / 4)).toFixed(2), cells: [...cells.entries()].sort((x, y) => y[1] - x[1]).slice(0, 3).map(([key, count]) => key + ":" + Math.round(100 * count / (cw * ch)) + "%").join(" ")}; })()`);
      for (const name of [...new Set([...Object.keys(svg.states), ...Object.keys(dom.states)])]) {
        if (!svg.states[name] || !dom.states[name]) { log("   ✗ " + name + ": csak az egyik rajzolónál jött létre (" + (svg.states[name] ? "svg" : "dom") + ")"); problems.push([sheet, name]); continue; }
        const found = places(svg.states[name].state, dom.states[name].state, name.endsWith("közben")), d = diffs[name];
        if (d.differing > LIMIT) found.push("képi eltérés " + d.differing + "% (cellák: " + d.cells + ")");
        if (found.length) { problems.push([sheet, name]); log("   ✗ " + name + ": " + found.join("; "));
          if (SHOTS) for (const [key, r] of [["svg", svg], ["dom", dom]]) writeFileSync(SHOTS + "/" + sheet + "-" + name.replace(/[ %/]+/g, "_") + "-" + key + ".png", Buffer.from(r.states[name].shot, "base64")); }
        else log("   ✓ " + name + ": " + Object.keys(svg.states[name].state.nodes).length + " doboz, " + Object.keys(svg.states[name].state.edges).length + " vonal, kép " + d.differing + "%");
      }
      for (const name of [...new Set([...Object.keys(svg.facts), ...Object.keys(dom.facts)])]) {
        if (name === "távoli dobozok") { const c = dom.facts[name]; if (c?.hiddenVisible) { problems.push([sheet, name]); log("   ✗ látható területen elrejtett doboz: " + c.hiddenVisible); } else log("   ✓ távoli dobozok elrejtve: " + c?.hidden + " / " + c?.layers); continue; }
        if (same(svg.facts[name], dom.facts[name])) log("   ✓ " + name + ": " + JSON.stringify(dom.facts[name]).slice(0, 110));
        else { problems.push([sheet, name]); log("   ✗ " + name + ": svg " + JSON.stringify(svg.facts[name]).slice(0, 500) + " ↔ dom " + JSON.stringify(dom.facts[name]).slice(0, 500)); }
      }
    }
    log("\nÖsszesen: " + sheets.length + " lap, " + problems.length + " eltérés" + (problems.length ? ": " + problems.map(([s, n]) => s + " / " + n).join("; ") : ""));
    return problems;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  let sheets = process.argv.slice(2);
  if (!sheets.length) {
    const data = new URL("../../.build/perf-data/", import.meta.url);
    sheets = [...readdirSync(data).filter(name => name.startsWith("tema-")).sort(), "LiquidGlass", "p300", "tabla"];
  }
  try { await run(sheets, {log: console.log}); } catch (error) { console.log("HIBA:", error.message); }
}
