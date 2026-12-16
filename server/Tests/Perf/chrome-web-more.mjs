// Élő .web doboz Chrome-ban: használat utáni nagyítás és pásztázás, és a jobb gomb (helyi menü). Mérés: előtte szólni kell.
//   node Tests/Perf/chrome-web-more.mjs zoom|jobb ['tnPerf JSON'] [LAP=test/flexpont/kezelo_felulet]
// Két mutató: `fps`, `leghosszabb` – a szerkesztő képkockái (rAF); `kirakva` – a ténylegesen megjelent képkockák másodpercenként
// a nyomkövetésből (a külön folyamatban rajzolt .web oldal lassúsága a rAF-ben nem látszik); `rés` – a leghosszabb szünet két
// megjelent képkocka között a mozdulat alatt.
import {launch, sleep, openEditor, input} from "./chrome.mjs";
const [mode = "zoom", options = "", sheet = "test/flexpont/kezelo_felulet"] = process.argv.slice(2);
const chrome = await launch({width: 2520, height: 1380});
try {
  const io = input(chrome);
  await openEditor(chrome, sheet, options ? "tnPerf=" + encodeURIComponent(options) : "", 8000);
  const spot = await chrome.js(`(() => { const webs = [...document.querySelectorAll('.web-live[data-live]')], ids = new Set(webs.map(e => e.dataset.live)), b = webs[0].getBoundingClientRect();
    const other = [...document.querySelectorAll('[data-node]')].filter(e => !ids.has(e.dataset.node)).map(e => e.getBoundingClientRect()).find(b => b.width > 25 && b.height > 8 && b.top > 150 && b.left > 250 && b.right < innerWidth - 500);
    return {x: b.left + b.width / 2, y: b.top + b.height / 2, ready: document.querySelectorAll('.web-live.ready').length, ox: other.left + other.width / 2, oy: other.top + other.height / 2, h: innerHeight}; })()`);
  console.log(mode, options || "(alap)", sheet, "betöltve", spot.ready);
  const {x, y, ox, oy} = spot, blank = [400, spot.h - 60];
  await chrome.js("window.__t = []; (function tick(t) { __t.push(t); requestAnimationFrame(tick); })(performance.now()); 1");
  const state = () => chrome.js("(() => { const t = document.querySelector('.canvas-area').__zoom, e = document.querySelector('.web-live[data-live]'); return {k: t.k, x: t.x, y: t.y, active: e.classList.contains('active'), menu: document.querySelectorAll('.context-menu, .quick-tools').length}; })()");
  const section = async (name, run, {moves = false, menu = false, rest = 1500} = {}) => {
    const old = await state(), events = [];
    let done;
    const collect = m => { if (m.method === "Tracing.dataCollected") events.push(...m.params.value); else if (m.method === "Tracing.tracingComplete") done?.(); };
    if (moves) { chrome.listeners.push(collect); await chrome.send("Tracing.start", {traceConfig: {includedCategories: ["viz", "benchmark"]}, transferMode: "ReportEvents"}); }
    const from = await chrome.js("performance.now()");
    await run();
    const moved = await chrome.js("performance.now()");
    let shown = "";
    if (moves) {
      const complete = new Promise(resolve => { done = resolve; });
      await chrome.send("Tracing.end"); await complete;
      chrome.listeners.splice(chrome.listeners.indexOf(collect), 1);
      const at = events.filter(e => e.name === "Display::FrameDisplayed").map(e => e.ts / 1000).sort((a, b) => a - b), gaps = at.slice(1).map((v, i) => v - at[i]);
      shown = at.length > 1 ? "  kirakva " + (1000 * gaps.length / (at.at(-1) - at[0])).toFixed(1) + "/mp  rés " + Math.round(Math.max(...gaps)) + " ms" : "  kirakva: nincs adat";
    }
    await sleep(rest);
    const now = await state();
    const r = await chrome.js(`(() => { const t = __t, g = []; for (let i = 1; i < t.length; i++) if (t[i] > ${from}) g.push(t[i] - t[i - 1]); return {n: g.length, total: g.reduce((a, b) => a + b, 0), max: Math.max(...g), jank: g.reduce((a, b) => a + Math.max(0, b - 17), 0), slow: g.filter(v => v > 50).length}; })()`);
    console.log("  " + name.padEnd(18), "fps", (1000 * r.n / r.total).toFixed(1), " leghosszabb", Math.round(r.max), "ms  akadás", Math.round(r.jank), "ms  50+", r.slow, shown, " idő", Math.round(moved - from), "ms ", "lépték", old.k.toFixed(2), "→", now.k.toFixed(2), now.active ? "interaktív" : "");
    if (moves && old.k === now.k && old.x === now.x && old.y === now.y) console.log("  ✘ a nézet nem mozdult: a szakasz érvénytelen");
    if (menu && !now.menu) console.log("  ✘ a helyi menü nem nyílt meg");
  };
  const pinch = async d => { await io.down("Control"); for (let i = 0; i < 28; i++) { io.wheel(x, y, d); await sleep(30); } await io.up("Control"); };
  const wheel = async d => { for (let i = 0; i < 28; i++) { io.wheel(x, y, d); await sleep(30); } };
  const clicks = async () => { for (let i = 0; i < 8; i++) { await io.click(x, y); await sleep(250); } };
  const pan = () => io.drag([blank, [1000, blank[1] - 300], [460, blank[1] - 20]], 50, {button: "right"});
  const off = () => io.click(...blank);
  const right = (px, py) => async () => { await io.mouse("mouseMoved", px, py); await io.mouse("mousePressed", px, py, 2, "right"); await sleep(60); await io.mouse("mouseReleased", px, py, 0, "right"); };
  await section("nyugalom", async () => sleep(1500));
  if (mode === "zoom") {
    await section("kattintgatás", clicks);
    await section("csippentés be", () => pinch(-5), {moves: true}); await section("csippentés ki", () => pinch(5), {moves: true});
    await section("pásztázás", pan, {moves: true});
    await section("kattintgatás", clicks); await section("megszüntetés", off);
    await section("görgő be", () => wheel(-60), {moves: true}); await section("görgő ki", () => wheel(60), {moves: true});
  } else for (let round = 0; round < 2; round++) {
    await section("vászon jobb", right(...blank), {menu: true}); await section("bezárás", off);
    await section("doboz jobb", right(ox, oy), {menu: true}); await section("bezárás", off);
    await section("élő jobb", right(x, y), {menu: true}); await section("bezárás", off);
    await section("kattintás", () => io.click(x, y)); await section("interaktív jobb", right(x, y), {menu: true}); await section("bezárás", off);
  }
} catch (error) { console.log("HIBA:", error.message); process.exitCode = 1; } finally { await chrome.close(); }
process.exit();
