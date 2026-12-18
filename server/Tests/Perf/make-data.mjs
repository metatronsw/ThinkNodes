// Mérő-adatkönyvtár a szerkesztő teljesítményméréséhez.
// Használat: node Tests/Perf/make-data.mjs [CÉLMAPPA]   (alapból: .build/perf-data)
// Projektek: p300 és p1000 (dobozok + vonalak + fájldobozok), p1000-glass (a p1000 tartalma Liquid Glass témával),
// tabla (egy nagy és egy közepes táblázat). A LiquidGlass lap kézzel kerül a mappába.
import {copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, statSync, writeFileSync} from "node:fs";
import {join, dirname} from "node:path";
import {deflateSync, crc32} from "node:zlib";
import {fileURLToPath} from "node:url";

const root = process.argv[2] ?? join(dirname(fileURLToPath(import.meta.url)), "../../.build/perf-data");
let seed = 12345;
const random = () => (seed = (seed * 1664525 + 1013904223) >>> 0) / 2 ** 32;
const id = (prefix, i) => prefix + String(i).padStart(5, "0");
const words = "terv mérés doboz vonal hálózat szerver adat forrás cél jegyzet ötlet vázlat modul réteg kapcsolat állapot".split(" ");
const sentence = n => Array.from({length: n}, () => words[Math.floor(random() * words.length)]).join(" ");

function tableDocument(rows, cols) {
  const cells = {};
  const name = c => { let s = ""; for (let n = c + 1; n > 0; n = Math.floor((n - 1) / 26)) s = String.fromCharCode(65 + (n - 1) % 26) + s; return s; };
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    const key = name(c) + (r + 1);
    if (r === 0) cells[key] = {v: "Oszlop " + name(c)};
    else if (c === 0) cells[key] = {v: sentence(3)};
    else if (c === cols - 1) cells[key] = {f: "SUM(" + name(1) + (r + 1) + ":" + name(cols - 2) + (r + 1) + ")", v: 0};
    else if (c % 4 === 3) cells[key] = {v: sentence(6)};
    else cells[key] = {v: Math.round(random() * 100000) / 100};
  }
  return {format: "thinknodes-table", version: 2, id: "tbl-perf" + rows, styles: [{}],
    sheets: [{id: "sh-perf" + rows, name: "Munka1", size: {rows, cols}, grid: true, cells}]};
}

// Egyszerű színátmenetes PNG (zajjal, hogy ne legyen triviálisan tömöríthető/gyorsan dekódolható).
function png(width, height, hue) {
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const at = y * (width * 4 + 1) + 1 + x * 4, noise = random() * 40;
    raw[at] = (x / width * 255 + hue * 40 + noise) & 255; raw[at + 1] = (y / height * 255 + noise) & 255; raw[at + 2] = (hue * 70 + noise) & 255; raw[at + 3] = 255;
  }
  const chunk = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]), out = Buffer.alloc(body.length + 8);
    out.writeUInt32BE(data.length, 0); body.copy(out, 4); out.writeUInt32BE(crc32(body) >>> 0, body.length + 4);
    return out;
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0); header.writeUInt32BE(height, 4); header[8] = 8; header[9] = 6;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", header), chunk("IDAT", deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}

function csv(rows, cols) {
  return Array.from({length: rows}, (_, r) => Array.from({length: cols}, (_, c) => r === 0 ? "Fejléc " + (c + 1) : c % 3 ? Math.round(random() * 1000) : sentence(2)).join(",")).join("\n");
}

function project(name, boxes, {files = 0, tables = [], images = 0, containers = 0, junctions = 0, appearance = {theme: 1, palette: 1}} = {}) {
  const folder = join(root, name);
  mkdirSync(folder, {recursive: true});
  const nodes = [], edges = [], media = {};
  const columns = Math.ceil(Math.sqrt(boxes * 1.6));
  const shapes = ["rounded", "rectangle", "ellipse", "rounded", "rounded", "diamond"];
  for (let i = 0; i < boxes; i++) {
    const column = i % columns, row = Math.floor(i / columns);
    const text = i % 7 === 0 ? "# " + sentence(2) + "\n\n" + sentence(8) : i % 3 === 0 ? sentence(6) : sentence(2);
    nodes.push({id: id("n", i), type: "box", text, shape: shapes[i % shapes.length], fill: 2 + i % 6, textCol: 1, fontSz: 16, align: "center",
      pos: {x: column * 260 + (random() - .5) * 60, y: row * 170 + (random() - .5) * 50}, w: 150 + Math.round(random() * 80), h: 70 + Math.round(random() * 50),
      ...(i % 11 === 0 ? {elevated: true} : {}), ...(i % 13 === 0 ? {backgroundMode: "translucent"} : {}), ...(i % 29 === 0 ? {backgroundMode: "canvas"} : {})});
  }
  const types = ["straight", "sCurve", "arc"];
  for (let i = 0; i < boxes; i++) {
    const right = i + 1, below = i + columns;
    if ((i + 1) % columns && right < boxes && i % 3 !== 2)
      edges.push({id: id("e", edges.length), source: id("n", i), target: {node: id("n", right)}, type: types[i % 3], ...(i % 5 === 0 ? {label: sentence(1)} : {}), ...(i % 17 === 0 ? {animated: true} : {})});
    if (below < boxes && i % 2 === 0)
      edges.push({id: id("e", edges.length), source: id("n", i), target: {node: id("n", below)}, type: types[(i + 1) % 3], ...(i % 9 === 0 ? {appearance: "dashed"} : {}),
        ...(i % 4 === 0 ? {startArrow: true} : {}), ...(i % 10 === 0 ? {endArrow: false} : {})});
  }
  // Csomópontok: a rács négy doboza közé, mindegyikhez nyíllal kötve.
  for (let j = 0; j < junctions; j++) {
    const base = Math.floor(random() * (boxes - columns - 2)), corner = nodes[base];
    if ((base + 1) % columns === 0) continue;
    const junction = id("j", j);
    nodes.push({id: junction, type: "junction", text: j % 3 ? "" : "J" + j, fill: 5, textCol: 1, pos: {x: corner.pos.x + 130, y: corner.pos.y + 85}, w: 14, h: 14});
    for (const member of [base, base + 1, base + columns, base + columns + 1])
      edges.push({id: id("e", edges.length), source: id("n", member), target: {node: junction}, type: "straight", endArrow: member % 2 === 0});
  }
  // Konténerek a rács alatt: mindegyikben négy gyerekdoboz, köztük vonalakkal.
  const rowsUsed = Math.ceil(boxes / columns);
  for (let k = 0; k < containers; k++) {
    const x = (k % 8) * 520, y = (rowsUsed + 1) * 170 + Math.floor(k / 8) * 400, container = id("c", k);
    nodes.push({id: container, type: "box", container: true, text: "Konténer " + k, shape: "rounded", fill: 3, textCol: 1, fontSz: 16, align: "center", vAlign: "top",
      pos: {x, y}, w: 460, h: 340, ...(k % 3 === 0 ? {locked: true} : {})});
    for (let m = 0; m < 4; m++) {
      nodes.push({id: container + "m" + m, type: "box", parent: container, text: sentence(2), shape: "rounded", fill: 4 + m, textCol: 1, fontSz: 14, align: "center",
        pos: {x: x - 105 + (m % 2) * 210, y: y - 50 + Math.floor(m / 2) * 120}, w: 170, h: 80});
      if (m) edges.push({id: id("e", edges.length), source: container + "m" + (m - 1), target: {node: container + "m" + m}, type: "sCurve"});
    }
  }
  const addFile = (type, filename, content, x, y, w, h) => {
    const asset = "file-" + id("a", Object.keys(media).length);
    media[asset] = filename;
    writeFileSync(join(folder, filename), content);
    nodes.push({id: id("f", nodes.length), type, text: "", fill: 2, textCol: 1, fontSz: 13, align: "center", shape: "rounded",
      file: {asset, filename, showFilename: true}, pos: {x, y}, w, h});
  };
  for (let i = 0; i < files; i++) {
    const x = -500 - (i % 3) * 380, y = Math.floor(i / 3) * 300;
    if (i % 2) addFile("csv", `adat-${i}.csv`, csv(60, 8), x, y, 340, 240);
    else addFile("text", `jegyzet-${i}.md`, Array.from({length: 40}, () => sentence(12)).join("\n\n"), x, y, 340, 240);
  }
  for (let i = 0; i < images; i++) {
    // A képek a mappában UUID-nevű fájlként állnak (canvasAssetType), a megjelenő név külön mező.
    const asset = "00000000-0000-4000-8000-" + String(i).padStart(12, "0") + ".png", filename = "kep-" + i;
    writeFileSync(join(folder, asset), png(640, 420, i));
    nodes.push({id: id("f", nodes.length), type: "image", text: i % 2 ? "Kép " + i : "", fill: 2, textCol: 1, fontSz: 13, align: "center", shape: "rounded",
      file: {asset, filename, showFilename: true}, pos: {x: -520 - (i % 4) * 360, y: 1000 + Math.floor(i / 4) * 280}, w: 320, h: 210, ...(i % 3 === 0 ? {frame: true} : {})});
  }
  tables.forEach(([rows, cols, w, h], i) =>
    addFile("table", `tabla-${i}-${rows}x${cols}.table`, JSON.stringify(tableDocument(rows, cols)), -500 - i * 900, -700, w, h));
  writeFileSync(join(folder, name + ".thnode"), JSON.stringify({schemaVersion: 3, revision: 1, title: name, creator: "Tester1",
    appearance, nodes, edges}, null, 1));
  writeFileSync(join(folder, ".settings.json"), JSON.stringify({guestReadable: false, owner: "Tester1", mediaFiles: media}, null, 1));
  console.log(name, "dobozok:", nodes.length, "vonalak:", edges.length);
}

mkdirSync(root, {recursive: true});
writeFileSync(join(root, ".settings.json"), JSON.stringify({requireLogin: false, users: []}, null, 1));
project("p300", 300, {files: 6, tables: [[200, 12, 760, 520], [60, 8, 520, 360]], images: 8, containers: 8, junctions: 20});
// A p1000-glass ugyanabból a véletlen-állapotból készül, mint a p1000: a tartalom azonos, csak a téma más (4 = Liquid Glass).
const large = {files: 6, tables: [[200, 12, 760, 520], [60, 8, 520, 360]], images: 16, containers: 24, junctions: 60};
const before = seed;
project("p1000", 1000, large);
const after = seed;
seed = before;
project("p1000-glass", 1000, {...large, appearance: {theme: 4, palette: 1}});
seed = after;
project("tabla", 12, {tables: [[1000, 30, 900, 600], [300, 12, 760, 520], [300, 12, 760, 520], [60, 8, 520, 360]]});
// Élő weboldalak próbalapja (docs/web-elo-ablak-plan.md): három .web oldal (statikus képpel, betűvel és vászonnal;
// animált; reszponzív, gombokkal és aloldallal) egy-egy dobozban, köztük átfedő doboz és vonalak.
function webLive() {
  const name = "web-live", folder = join(root, name);
  const page = (web, file, html) => { mkdirSync(dirname(join(folder, web + ".web", file)), {recursive: true}); writeFileSync(join(folder, web + ".web", file), html); };
  // Az oldalak a próbaszkriptnek közvetlenül jeleznek (`{probe: …}`): a szülő a homokozóba nem lát bele.
  const report = `<script>let frames=0,ticks=0,clicks=0,last="";const tell=()=>parent.postMessage({probe:document.title,frames,ticks,clicks,last,path:location.pathname,scroll:scrollY,width:innerWidth},"*");
(function loop(){frames++;requestAnimationFrame(loop)})();setInterval(()=>{ticks++;tell()},250);addEventListener("click",e=>{clicks++;last=e.target.id||e.target.tagName;tell()});</script>`;
  // Webbetű: egy jól felismerhető rendszerbetű másolata (macOS); ha nincs, az oldal a tartalék betűvel jelenik meg.
  const font = "/System/Library/Fonts/Supplemental/Chalkduster.ttf";
  mkdirSync(join(folder, "statikus.web"), {recursive: true});
  if (existsSync(font)) copyFileSync(font, join(folder, "statikus.web", "betu.ttf"));
  writeFileSync(join(folder, "statikus.web", "kep.png"), png(320, 180, 2));
  writeFileSync(join(folder, "statikus.web", "hatter.png"), png(64, 64, 4));
  page("statikus", "stilus.css", `@font-face{font-family:Proba;src:url(betu.ttf) format("truetype")}
body{margin:0;font:16px/1.4 Proba,Georgia,serif;background:#f4efe6 url(hatter.png);color:#243}
h1{margin:12px 16px 4px;font-size:26px;color:#a33}h1::before{content:"★ ";color:#e90}
.sor{display:flex;gap:12px;padding:8px 16px;align-items:center}img{border-radius:12px;box-shadow:0 4px 12px #0006;width:160px}
canvas{border:2px solid #243}.jel{display:inline-block;padding:4px 10px;border-radius:14px;background:linear-gradient(90deg,#4168e9,#0a8);color:#fff}`);
  page("statikus", "index.html", `<!doctype html><html lang="hu"><meta charset="utf-8"><title>statikus</title><link rel="stylesheet" href="stilus.css">
<h1 id="cim">Statikus próbaoldal</h1><div class="sor"><img id="kep" src="kep.png" alt="kép"><canvas id="rajz" width="140" height="90"></canvas></div>
<div class="sor"><span class="jel" data-anchor="jel">Színátmenet</span><button id="gomb">Gomb</button><input value="mező" size="8"></div>
<p style="padding:0 16px">Árvíztűrő tükörfúrógép – ÁRVÍZTŰRŐ TÜKÖRFÚRÓGÉP 0123456789</p>
<script>const c=document.getElementById("rajz").getContext("2d");c.fillStyle="#fd6";c.fillRect(0,0,140,90);c.fillStyle="#a33";c.beginPath();c.arc(70,45,30,0,7);c.fill();c.fillStyle="#243";c.font="14px sans-serif";c.fillText("canvas",46,84);</script>${report}`);
  page("animalt", "index.html", `<!doctype html><html lang="hu"><meta charset="utf-8"><title>animalt</title>
<style>body{margin:0;background:#102030;color:#fff;font:15px system-ui;overflow:hidden}.kor{position:absolute;width:60px;height:60px;border-radius:50%;background:#f63;animation:megy 2s linear infinite alternate}
.kor+.kor{top:90px;background:#3cf;animation-duration:3.1s}@keyframes megy{to{transform:translateX(240px)}}p{position:absolute;bottom:0;margin:8px}</style>
<div class="kor"></div><div class="kor"></div><p id="szam">0</p><script>const p=document.getElementById("szam");(function f(t){p.textContent=Math.round(t);requestAnimationFrame(f)})(0)</script>${report}`);
  const responsive = (title, body) => `<!doctype html><html lang="hu"><meta charset="utf-8"><title>${title}</title>
<style>body{margin:0;font:15px system-ui;background:#fff}nav{display:flex;gap:8px;padding:8px;background:#243;position:sticky;top:0}nav a,button{padding:6px 12px;border-radius:6px;border:0;background:#4168e9;color:#fff;text-decoration:none;font:inherit;cursor:pointer}
main{display:grid;grid-template-columns:repeat(auto-fill,minmax(110px,1fr));gap:8px;padding:8px}main div{height:70px;border-radius:8px;background:#dce9ff;display:grid;place-items:center}
@media (max-width:260px){nav{flex-direction:column}main div{background:#ffe2c4}}#ki{padding:8px;font-weight:700}</style>
<nav><a id="fooldal" href="index.html">Főoldal</a><a id="masik" href="masik.html">Másik</a><button id="szamlalo">Kattintás: 0</button></nav><div id="ki">${body}</div>
<main>${Array.from({length: 40}, (_, i) => `<div id="kartya${i}">${i + 1}</div>`).join("")}</main>
<script>let n=0;document.getElementById("szamlalo").onclick=e=>{e.target.textContent="Kattintás: "+(++n)}</script>${report}`;
  page("reszponziv", "index.html", responsive("reszponziv", "Főoldal"));
  page("reszponziv", "masik.html", responsive("reszponziv-masik", "Másik oldal"));
  const box = (id, text, x, y, w = 170, h = 80, more = {}) => ({id, type: "box", text, shape: "rounded", fill: 3, textCol: 1, fontSz: 16, align: "center", pos: {x, y}, w, h, ...more});
  const web = (id, target, x, y, w, h) => ({id, type: "preview", text: target, shape: "rectangle", fill: 2, textCol: 1, fontSz: 16, align: "center", pos: {x, y}, w, h, link: {kind: "web", target: target + ".web"}, webView: "live"});
  const nodes = [
    box("alatta", "Az élő doboz alatt", -330, -60, 200, 90),
    web("w-statikus", "statikus", -200, 0, 400, 300),
    web("w-animalt", "animalt", 260, 0, 360, 240),
    web("w-reszponziv", "reszponziv", 40, 330, 420, 280),
    web("w-negyedik", "animalt", 760, 0, 300, 200),
    box("folotte", "Az élő doboz fölött", -40, 110, 200, 80, {fill: 5}),
    box("kiemelt", "Kiemelt", 400, 110, 150, 70, {fill: 6, elevated: true}),
    box("tavoli", "Távoli doboz", 700, 380, 160, 70),
  ];
  const edges = [
    {id: "e-1", source: "tavoli", target: {node: "w-reszponziv"}, type: "straight"},
    {id: "e-2", source: "alatta", target: {node: "w-animalt"}, type: "sCurve"},
    {id: "e-3", source: "kiemelt", target: {node: "w-statikus"}, type: "arc", label: "takaró vonal"},
    // Horgonyos vonalak: az oldal egy-egy elemére kötve (azonosító, data-anchor, kigörgetett elem).
    {id: "e-4", source: "folotte", target: {node: "w-reszponziv", anchor: "#szamlalo"}, type: "straight"},
    {id: "e-5", source: "tavoli", target: {node: "w-statikus", anchor: '[data-anchor="jel"]'}, type: "straight"},
    {id: "e-6", source: "kiemelt", target: {node: "w-reszponziv", anchor: "#kartya30"}, type: "straight"},
  ];
  writeFileSync(join(folder, name + ".thnode"), JSON.stringify({schemaVersion: 3, revision: 1, title: name, creator: "Tester1", appearance: {theme: 1, palette: 1}, nodes, edges}, null, 1));
  writeFileSync(join(folder, ".settings.json"), JSON.stringify({guestReadable: false, owner: "Tester1", mediaFiles: {}}, null, 1));
  console.log(name, "dobozok:", nodes.length, "vonalak:", edges.length);
}
webLive();
// Témánkénti próbalapok a képi összevetéshez (chrome-visual.mjs): a kézzel bemásolt LiquidGlass lap tartalma minden
// témával (`tema-<azonosító>`); csak ha a LiquidGlass lap megvan a mappában.
const source = join(root, "LiquidGlass"), themes = join(dirname(fileURLToPath(import.meta.url)), "../../Public/themes");
if (existsSync(join(source, "LiquidGlass.thnode"))) {
  for (const file of readdirSync(themes).filter(name => name.endsWith(".json"))) {
    const theme = JSON.parse(readFileSync(join(themes, file), "utf8")), name = "tema-" + theme.id, folder = join(root, name);
    mkdirSync(folder, {recursive: true});
    for (const item of readdirSync(source)) {
      if (item.startsWith(".") && item !== ".settings.json") continue;   // előnézetek, csevegés, verziók nem kellenek
      if (item === "LiquidGlass.thnode") {
        const sheet = JSON.parse(readFileSync(join(source, item), "utf8"));
        writeFileSync(join(folder, name + ".thnode"), JSON.stringify({...sheet, title: name, appearance: {theme: theme.id, palette: theme.palettes?.[0]?.id ?? 1}}, null, 1));
      } else if (statSync(join(source, item)).isFile()) copyFileSync(join(source, item), join(folder, item));
    }
    console.log(name, "(" + theme.name + ")");
  }
}
console.log("Kész:", root);
