// Mennyi időt tölt a böngésző a Vue saját kódjában (vendor/vue.js) a szerkesztő különböző mozdulataiban?
// Valódi Chrome (CDP), JS-mintavételező profil 100 µs-onként. Mintánként a legbelső script-URL-hez rendelve:
// vue.js (a Vue saját kódja + az általa hívott natív DOM-műveletek), editor.js stb. (a mi kódunk, a render-függvények is),
// (program) = böngésző saját munkája (stílus, elrendezés, festés), (garbage collector).
// Inkluzív "Vue a veremben" = minden minta, ahol a vue.js valahol a hívási láncban van (a Vue által hívott render-függvényeinkkel együtt).
// Használat: node Tests/Perf/chrome-vue.mjs [LAP]   (alapból test/perf/doboz-1000; DETAIL=1: a Vue alatt futó és a Vue-t hívó saját függvények)
import {launch, sleep, input, openEditor} from "./chrome.mjs";

const sheet = process.argv[2] ?? "test/perf/doboz-1000";
const chrome = await launch();
const {send, js} = chrome;

function analyse(profile) {
  const byId = new Map(profile.nodes.map(n => [n.id, n])), parent = new Map();
  for (const n of profile.nodes) for (const c of n.children ?? []) parent.set(c, n.id);
  const file = n => n.callFrame.url.replace(/^.*\//, "").replace(/\?.*/, "");
  const self = new Map(); let busy = 0, inVue = 0;
  profile.samples.forEach((id, i) => {
    const dt = (profile.timeDeltas[i + 1] ?? profile.timeDeltas[i] ?? 100) / 1000;
    const leaf = byId.get(id), fn = leaf.callFrame.functionName;
    if (fn === "(idle)") return;
    busy += dt;
    let key;
    if (fn === "(program)" || fn === "(garbage collector)" || fn === "(root)") key = fn;
    else { for (let k = id; k; k = parent.get(k)) { const f = file(byId.get(k)); if (f) { key = f; break; } } key ??= "(natív, URL nélkül)"; }
    self.set(key, (self.get(key) ?? 0) + dt);
    for (let k = id; k; k = parent.get(k)) if (file(byId.get(k)) === "vue.js") { inVue += dt; break; }
  });
  // A mi kódunk legbelső nevesített függvényei, amelyek a Vue alatt futnak (inkluzív), és a Vue-t hívó függvényeink.
  const under = new Map(), callers = new Map();
  profile.samples.forEach((id, i) => {
    const dt = (profile.timeDeltas[i + 1] ?? 100) / 1000; const chain = [];
    for (let k = id; k; k = parent.get(k)) chain.push(byId.get(k));
    const v = chain.findIndex(n => file(n) === "vue.js"); if (v < 0) return;
    const seen = new Set();
    for (const n of chain.slice(0, v)) if (file(n) && file(n) !== "vue.js") { const key = (n.callFrame.functionName || "?") + " " + file(n) + ":" + (n.callFrame.lineNumber + 1); if (!seen.has(key)) { seen.add(key); under.set(key, (under.get(key) ?? 0) + dt); } }
    const top = chain.slice(v).find(n => file(n) && file(n) !== "vue.js" && !/^(set|get)$/.test(n.callFrame.functionName));
    // a Vue-t elsőként hívó (a lánc külső vége felé) saját függvény
    let outer = null; for (let j = chain.length - 1; j > v; j--) { const n = chain[j]; if (file(n) && file(n) !== "vue.js") { outer = n; } }
    const lastVueOuter = chain.slice(v).filter(n => file(n) === "vue.js").length;
    const caller = chain.slice(v).find((n, j, arr) => file(n) !== "vue.js" && file(n) && j > 0 && file(arr[j - 1]) === "vue.js");
    if (caller) { const key = (caller.callFrame.functionName || "?") + " " + file(caller) + ":" + (caller.callFrame.lineNumber + 1); callers.set(key, (callers.get(key) ?? 0) + dt); }
  });
  return {busy, inVue, self, under, callers};
}

function report(title, a, count = 1) {
  const per = v => (v / count).toFixed(1).padStart(7) + " ms";
  const pct = v => (100 * v / a.busy).toFixed(1).padStart(5) + "%";
  console.log(`\n== ${title}${count > 1 ? ` (átlag ${count} műveletre)` : ""} – főszál elfoglalt: ${per(a.busy)}`);
  for (const [k, v] of [...a.self].sort((x, y) => y[1] - x[1]).slice(0, 9)) console.log(`   ${per(v)} ${pct(v)}  ${k}`);
  if (process.env.DETAIL) { console.log("   -- a Vue alatt futó saját függvények (inkluzív):"); for (const [k, v] of [...a.under].sort((x, y) => y[1] - x[1]).slice(0, 8)) console.log(`     ${per(v)}  ${k}`);
    console.log("   -- a Vue-t közvetlenül hívó saját függvények:"); for (const [k, v] of [...a.callers].sort((x, y) => y[1] - x[1]).slice(0, 6)) console.log(`     ${per(v)}  ${k}`); }
  if (renders) console.log(`   újrarajzolás / művelet: doboz ${((renders.node ?? 0) / count).toFixed(0)}, vonal ${((renders.edge ?? 0) / count).toFixed(0)}`);
  console.log(`   Vue saját ideje: ${per(a.self.get("vue.js") ?? 0)} (${pct(a.self.get("vue.js") ?? 0)}) · Vue a veremben (render-függvényekkel): ${per(a.inVue)} (${pct(a.inVue)})`);
}

let renders = null;
async function profiled(run) {
  try { await js("__perf.start(), 1"); } catch {}
  await send("Profiler.enable");
  await send("Profiler.setSamplingInterval", {interval: 100});
  await send("Profiler.start");
  await run();
  const profile = (await send("Profiler.stop")).result.profile;
  try { const c = (await js("__perf.stop()")).counters; renders = c; } catch { renders = null; }
  return profile;
}

try {
  const io = input(chrome);
  // 1. Betöltés (meleg gyorsítótár): először egyszer megnyitjuk, majd profillal újratöltjük.
  await openEditor(chrome, sheet, "", 3000);
  const load = await profiled(async () => {
    await send("Page.reload");
    await sleep(500);
    for (let i = 0; i < 60; i++) { try { if (await js("document.querySelectorAll('[data-node]').length > 500")) break; } catch {} await sleep(250); }
    await sleep(2500);
  });
  report("Betöltés (újratöltés, 1000 doboz)", analyse(load));

  await openEditor(chrome, sheet, "", 3000);
  const boxes = await js("__perf.nodes('box', 12)");
  await io.click(boxes[0].x, boxes[0].y); await sleep(1000);   // hideg kattintás kimarad

  // 2. Kijelölő kattintások
  const clicks = boxes.slice(1, 7);
  report("Kijelölő kattintás", analyse(await profiled(async () => { for (const b of clicks) { await io.click(b.x, b.y); await sleep(500); } })), clicks.length);
  await io.key("Escape"); await sleep(800);

  // 3. Doboz húzása (12 lépés) és visszavonás
  const drags = boxes.slice(7, 10);
  report("Doboz húzása + elengedés", analyse(await profiled(async () => { for (const b of drags) { await io.drag([[b.x, b.y], [b.x + 120, b.y + 80]], 12); await sleep(700); } })), drags.length);
  report("Visszavonás (Ctrl+Z)", analyse(await profiled(async () => { for (let i = 0; i < drags.length; i++) { await io.key("z", ["ctrl"]); await sleep(700); } })), drags.length);

  // 4. Nagyítás görgővel (ki, majd vissza) és pásztázás üres pontról
  const c = await js("__perf.emptyPoint()") ?? {x: 800, y: 500};
  report("Görgős nagyítás (16 lépés ki-be)", analyse(await profiled(async () => {
    for (let i = 0; i < 8; i++) { await io.wheel(c.x, c.y, 120); await sleep(40); }
    await sleep(600);
    for (let i = 0; i < 8; i++) { await io.wheel(c.x, c.y, -120); await sleep(40); }
    await sleep(900);
  })));
  report("Pásztázás (húzás üres ponttól)", analyse(await profiled(async () => {
    await io.drag([[c.x, c.y], [c.x - 300, c.y - 150], [c.x, c.y]], 20); await sleep(900);
  })));
} catch (error) { console.log("HIBA:", error.stack); }
finally { await chrome.close(); }
