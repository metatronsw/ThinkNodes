// Élő .web doboz takarása Chrome-ban (editor.js suspendLive, settleLive, panScrolled): működési ellenőrzés, nem mérés.
// Nagyítás közben mindkét oldalt színes keret takarja, utána visszajön; pásztázáskor (`webPan: "peer"`, Safari alapja) akkor, ha valamelyiken más dolgozik.
//   node Tests/Perf/chrome-web-cover.mjs      (tesztmódú szerver a 8888-on, `test/flexpont`)
import {spawn} from "node:child_process";
import {fileURLToPath} from "node:url";
import {launch, sleep, openEditor, input} from "./chrome.mjs";
const sheet = "test/flexpont/kezelo_felulet";
let failed = 0;
const check = (name, ok, detail) => { console.log((ok ? "  ✔ " : "  ✘ ") + name + (ok ? "" : " – " + JSON.stringify(detail))); if (!ok) failed++; };
const chrome = await launch({width: 1800, height: 1100});
let other;
try {
  const io = input(chrome);
  await openEditor(chrome, sheet, "tnPerf=" + encodeURIComponent('{"webProbe":true,"webPan":"peer"}'), 8000);
  const state = () => chrome.js("[...document.querySelectorAll('.web-live[data-live]')].map(e => { const b = e.getBoundingClientRect(); return {cover: e.hasAttribute('data-zooming'), frame: getComputedStyle(e.querySelector('iframe')).visibility, color: getComputedStyle(e).backgroundColor, x: b.left + b.width / 2, y: b.top + b.height / 2}; })");
  const loads = () => chrome.js("JSON.stringify(Object.values(__webProbe.states()).map(one => one.loads))");
  const live = all => all.length === 2 && all.every(w => !w.cover && w.frame === "visible");
  const settled = async () => { let s; for (let i = 0; i < 30 && !live(s = await state()); i++) await sleep(200); return s; };
  // A mozdulat közbeni állapot: a lenyomva tartott jobb gombbal.
  const pan = async () => { await io.mouse("mouseMoved", 400, 900); await io.mouse("mousePressed", 400, 900, 2, "right"); await sleep(80);
    const pressed = await state(); for (let i = 1; i <= 20; i++) { await io.mouse("mouseMoved", 400 + 8 * i, 900 - 4 * i, 2, "right"); await sleep(16); }
    const moving = await state(); await io.mouse("mouseReleased", 560, 820, 0, "right"); return {pressed, moving}; };
  let s = await settled(); const first = await loads();
  check("nyugalomban mindkettő élő", live(s), s);
  for (const [name, d] of [["nagyítás", -60], ["kicsinyítés", 60]]) {
    for (let i = 0; i < 12; i++) { io.wheel(s[0].x, s[0].y, d); await sleep(30); }
    const during = await state();
    check(name + " közben keret az oldal színével", during.every(w => w.cover && w.frame === "hidden" && w.color !== "rgb(255, 255, 255)"), during);
    check(name + " után élő", live(await settled()), await state());
  }
  let p = await pan();
  check("egyedül pásztázva nincs keret", live(p.moving), p.moving);
  await settled();
  other = spawn(process.execPath, [fileURLToPath(new URL("./remote-web-use.mjs", import.meta.url)), sheet, "25"], {stdio: ["ignore", "pipe", "inherit"], env: {...process.env, TN_MULTI: "1"}});
  await new Promise(resolve => other.stdout.on("data", data => String(data).includes("kattintgat") && resolve()));
  await sleep(2500);
  p = await pan();
  check("más dolgozik: a jobb gomb lenyomása nem takar", live(p.pressed), p.pressed);
  check("más dolgozik: pásztázva minden élő oldal takart", p.moving.every(w => w.cover), p.moving);
  check("pásztázás után élő", live(await settled()), await state());
  check("az oldalak egyszer töltődtek be", await loads() === first, [first, await loads()]);
} catch (error) { check("a próba lefutott", false, error.message); } finally { if (other && other.exitCode === null) await new Promise(resolve => other.on("exit", resolve)); await chrome.close(); }
console.log(failed ? "HIBA: " + failed : "rendben");
process.exit(failed ? 1 : 0);
