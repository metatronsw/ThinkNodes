// .web közös kép Chrome-ban (docs/web-kepek-plan.md): a projektmappa `../` képe beágyazódik, a lejárt bérlet átmeneti
// hiányként látszik, az oldal változata követi a közös kép változását, a saját előnézet teljes képpel a tárba kerül.
//   node Tests/Perf/chrome-web-images.mjs      (tesztmódú szerver a 8888-on: thinknodes-debug-test, `web-live` projekt)
// A `kozos-kep.web` oldalt, a `kozos/kep.png` képet és a `js-jelzes` lap `jsjel-kep` dobozát a próba hozza létre (a lapot
// a szerver indítása előtt: `--prepare`).
import {existsSync, mkdirSync, readFileSync, writeFileSync} from "node:fs";
import {deflateSync} from "node:zlib";
import {launch, sleep, editorURL} from "./chrome.mjs";

const project = new URL("../../../projects/test/web-live/", import.meta.url);

// Egyszínű PNG (a szín futásonként más: a kép változása).
function png(width, height, [r, g, b]) {
  const crcTable = Array.from({length: 256}, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
  const crc = bytes => { let c = 0xffffffff; for (const byte of bytes) c = crcTable[(c ^ byte) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type, data) => { const body = Buffer.concat([Buffer.from(type), data]), out = Buffer.alloc(body.length + 8);
    out.writeUInt32BE(data.length, 0); body.copy(out, 4); out.writeUInt32BE(crc(body), body.length + 4); return out; };
  const header = Buffer.alloc(13); header.writeUInt32BE(width, 0); header.writeUInt32BE(height, 4); header[8] = 8; header[9] = 2;
  const rows = Buffer.alloc((width * 3 + 1) * height);
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) rows.set([r, g, b], y * (width * 3 + 1) + 1 + x * 3);
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk("IHDR", header), chunk("IDAT", deflateSync(rows)), chunk("IEND", Buffer.alloc(0))]);
}
const color = () => [Math.floor(Math.random() * 200), Math.floor(Math.random() * 200), 120];

mkdirSync(new URL("kozos-kep.web/", project), {recursive: true});
mkdirSync(new URL("kozos/", project), {recursive: true});
writeFileSync(new URL("kozos-kep.web/index.html", project), `<!doctype html><title>Közös kép</title>
<style>body{margin:0;font:14px sans-serif}img{display:block;width:300px;height:150px}</style>
<p>közös kép a projektmappából</p><img src="../kozos/kep.png" alt="">
`);
writeFileSync(new URL("kozos/kep.png", project), png(60, 30, color()));
const sheet = new URL("js-jelzes.thnode", project);
const board = JSON.parse(readFileSync(sheet, "utf8"));
if (!board.nodes.some(node => node.id === "jsjel-kep")) {
  board.nodes.push({align: "center", fill: 2, fontSz: 16, h: 200, id: "jsjel-kep", link: {kind: "web", target: "web-live/kozos-kep.web"},
    pos: {x: 1140, y: 0}, shape: "rectangle", text: "kozos-kep", textCol: 1, type: "preview", w: 304});
  writeFileSync(sheet, JSON.stringify(board));
  console.log("A js-jelzes lap új dobozt kapott (jsjel-kep): indítsd újra a szervert, majd futtasd újra.");
}
if (process.argv.includes("--prepare") || !existsSync(sheet)) process.exit(0);

const probe = readFileSync(new URL("./web-images.js", import.meta.url), "utf8");
const chrome = await launch();
try {
  await chrome.send("Page.setBypassCSP", {enabled: false});
  await chrome.open(editorURL("test/web-live/js-jelzes")); await sleep(2500);
  const run = step => chrome.js(`window.__webImagesStep = ${JSON.stringify(step)}; ` + probe);
  const capture = await run("capture");
  const first = await run("version");
  writeFileSync(new URL("kozos/kep.png", project), png(60, 30, color()));
  const second = await run("version");
  // A doboz saját előnézete (2 mp csend + tétlenség + képkészítés) a már megváltozott képpel: a szerkesztő a változatot
  // megnyitáskor kéri le, ezért újratöltés.
  await chrome.open(editorURL("test/web-live/js-jelzes")); await sleep(2500);
  let stored = {keys: []};
  for (let i = 0; i < 30 && !stored.keys?.some(key => key.endsWith("|" + stored.page)); i++) { await sleep(1000); stored = await run("stored"); }
  console.log(JSON.stringify({capture, first, second, stored}, null, 2));
  const checks = [
    ["a közös kép bérletes címről töltődik", capture.leased],
    ["a közös kép beágyazva, hiány nélkül", capture.whole?.embedded && capture.whole.missing === 0],
    ["lejárt bérletnél a hiány átmeneti (missing > 0, nincs kép)", capture.stale?.changed && capture.stale.missing > 0 && !capture.stale.embedded],
    ["a közös kép változása új oldalváltozat", first.page && second.page && first.page !== second.page],
    ["a saját előnézet a tárba került az új változattal", stored.keys?.some(key => key.endsWith("|" + stored.page))],
  ];
  for (const [name, ok] of checks) console.log((ok ? "ok    " : "HIBA  ") + name);
  process.exitCode = checks.every(([, ok]) => ok) ? 0 : 1;
} finally { await chrome.close?.(); }
