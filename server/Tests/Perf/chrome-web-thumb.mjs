// Az élő .web doboz automatikus megosztott képe Chrome-ban: működési ellenőrzés, nem mérés (safari-web-thumb.py párja).
// Új (kép nélküli) doboznak és átméretezés után magától készül kép; használat és nagyítás után nem; használatban lévő oldal
// mellett is elkészül. A lap a `test/flexpont/kep-nelkul` másolata (`uj-kep-chrome`), minden futás elején újraírva.
//   node Tests/Perf/chrome-web-thumb.mjs [KÉPEK MAPPÁJA]      (tesztmódú szerver a 8888-on)
import {readFileSync, writeFileSync} from "node:fs";
import {join} from "node:path";
import {launch, sleep, openEditor, input, BASE} from "./chrome.mjs";

const folder = new URL("../../../projects/test/flexpont/", import.meta.url), shots = process.argv[2];
const sheet = JSON.parse(readFileSync(new URL("kep-nelkul.thnode", folder), "utf8"));
for (const node of sheet.nodes) delete node.webSnapshot;
writeFileSync(new URL("uj-kep-chrome.thnode", folder), JSON.stringify(sheet, null, 2));
let failed = 0;
const check = (name, ok, detail) => { console.log((ok ? "  ✔ " : "  ✘ ") + name + (ok ? "" : " – " + JSON.stringify(detail))); if (!ok) failed++; };
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const chrome = await launch({width: 1800, height: 1100});
try {
  const io = input(chrome);
  const hrefs = () => chrome.js("Object.fromEntries([...document.querySelectorAll('[data-node] image.node-site-preview')].map(e => [e.closest('[data-node]').dataset.node, e.getAttribute('href') || '']).sort())");
  const versions = async () => Object.fromEntries(Object.entries(await hrefs()).map(([id, href]) => [id, href.match(/\/api\/web-snapshot\/.*[?&]v=([^&]+)/)?.[1] ?? null]));
  const until = async (ok, seconds) => { let v = await versions(); for (let i = 0; i < seconds && !ok(v); i++) { await sleep(1000); v = await versions(); } return v; };
  const box = () => chrome.js("(() => { const e = document.querySelector('.web-live[data-live]'), b = e.getBoundingClientRect(); return {id: e.dataset.live, x: b.left, y: b.top, w: b.width, h: b.height}; })()");
  await openEditor(chrome, "test/flexpont/uj-kep-chrome");
  const full = v => Object.keys(v).length === 2 && Object.values(v).every(Boolean);
  const first = await until(full, 60);
  check("mindkét új doboznak magától készült képe", full(first), first);
  let b = await box();
  await io.click(b.x + b.w / 2, b.y + b.h / 2);
  for (const delta of [-120, -120, -120, ...Array(14).fill(120)]) { await io.wheel(b.x + b.w / 2, b.y + b.h / 2, delta); await sleep(30); }
  await sleep(16000);
  check("használat és nagyítás után nem készül új kép", same(await versions(), first), [first, await versions()]);
  b = await box();
  await io.drag([[b.x + b.w - 2, b.y + b.h - 2], [b.x + b.w - 40, b.y + b.h - 36]], 12);
  await sleep(800);
  const after = await box();
  check("a doboz átméretezve", after.w < b.w - 15 || after.h < b.h - 15, [b, after]);
  const second = await until(v => v[b.id] !== first[b.id], 45);
  check("átméretezés után új kép készült, csak ahhoz", second[b.id] && Object.keys(first).every(id => (second[id] !== first[id]) === (id === b.id)), [first, second]);
  if (shots) {
    const href = (await hrefs())[b.id];
    const data = await chrome.js(`fetch(${JSON.stringify(href)}).then(r => r.blob()).then(b => new Promise(ok => { const f = new FileReader(); f.onload = () => ok(f.result); f.readAsDataURL(b); }))`);
    writeFileSync(join(shots, "web-kep-chrome.webp"), Buffer.from(data.split(",")[1], "base64"));
  }
} finally { await chrome.close(); }
console.log(failed ? "HIBA: " + failed : "rendben");
process.exit(failed ? 1 : 0);
