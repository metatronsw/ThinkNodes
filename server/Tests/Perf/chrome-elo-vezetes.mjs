// Élő vezetés húzás közben (editor.js `perfOptions.liveRoute`): egyetlen doboz húzásakor, megálláskor a
// hozzá kötött Circuit vonalak teljes útja már a végleges (a többi vonal és a kapuk elengedéskor igazodnak). A próba a
// dobozt lassan elhúzza, megáll, és összeveti a doboz vonalainak útját (kapuk nélkül) a megállás alatt és az elengedés
// után. Mér is:
// a leghosszabb képkocka-kihagyás a húzás alatt, és mennyi idő múlva áll be a végleges rajz az elengedés után.
// Végül a dobozt visszahúzza a helyére. `TN_LIVE=0`: a kapcsoló nélkül (összehasonlításhoz).
// Használat: node Tests/Perf/chrome-elo-vezetes.mjs [LAP] [doboz] [dx] [dy]   (alap: test/circuit/oldalkozep f3 0 160)
import {readFileSync} from "node:fs";
import {launch, sleep, input, openEditor} from "./chrome.mjs";

const [sheet = "test/circuit/oldalkozep", nodeId = "f3", dxArg = "0", dyArg = "160"] = process.argv.slice(2);
const live = process.env.TN_LIVE !== "0";
const chrome = await launch();
const {js, send} = chrome;
const watchdog = setTimeout(() => { console.log("IDŐTÚLLÉPÉS"); chrome.close(); process.exit(2); }, 90000);
let errors = [];
chrome.listeners.push(m => {
  if (m.method === "Runtime.exceptionThrown") errors.push(m.params.exceptionDetails?.exception?.description ?? m.params.exceptionDetails?.text);
});
try {
  await send("Runtime.enable");
  await openEditor(chrome, sheet, live ? "" : "?tnPerf=" + encodeURIComponent(JSON.stringify({liveRoute: false})), 5000);
  const io = input(chrome);
  const box = await js(`(() => { const g = document.querySelector('[data-node="${nodeId}"] .node-surface') ?? document.querySelector('[data-node="${nodeId}"]');
    const r = g.getBoundingClientRect(); return {x: r.left + r.width / 2, y: r.top + r.height / 2}; })()`);
  // A lapon: a vonalak rajza (vonalanként a látható vonal útja: a találati sáv, a felirat kivágása és a nyílhegy nélkül)
  // és a képkocka-időközök.
  await js(`window.__live = {
    shapes() { const out = {}; for (const g of document.querySelectorAll('g.wire[data-edge]')) { const p = [...g.querySelectorAll('path')].find(p => !p.hasAttribute('data-editor-only') && !p.closest('clipPath, mask, defs')); out[g.dataset.edge] = p?.getAttribute('d') ?? ''; } return out; },
    frames: [], run: false,
    start() { this.frames = []; this.run = true; let last = performance.now(); const tick = () => { const now = performance.now(); this.frames.push(now - last); last = now; if (this.run) requestAnimationFrame(tick); }; requestAnimationFrame(tick); },
    stop() { this.run = false; const f = this.frames.slice(1).sort((a, b) => b - a); return {max: +(f[0] ?? 0).toFixed(1), over50: f.filter(v => v > 50).length, count: f.length}; }
  }; 1`);
  const dx = Number(dxArg), dy = Number(dyArg), steps = 40;
  const before = await js("__live.shapes()");
  await io.mouse("mouseMoved", box.x, box.y); await sleep(200);
  await js("__live.start(), 1");
  await io.mouse("mousePressed", box.x, box.y, 1);
  for (let i = 1; i <= steps; i++) { await io.mouse("mouseMoved", box.x + dx * i / steps, box.y + dy * i / steps, 1); await sleep(25); }
  const frames = await js("__live.stop()");
  await sleep(1200);
  const held = await js("__live.shapes()");
  const released = performance.now();
  await io.mouse("mouseReleased", box.x + dx, box.y + dy, 0);
  // Az elengedés utáni rajz 20 ms-onként: mikor áll be a végleges.
  const timeline = [];
  for (let k = 0; k < 150; k++) { timeline.push([performance.now() - released, JSON.stringify(await js("__live.shapes()"))]); await sleep(20); }
  const final = JSON.parse(timeline.at(-1)[1]);
  const settled = timeline.find(([, shape]) => shape === timeline.at(-1)[1])[0];
  const ids = Object.keys(final);
  const changedByDrag = ids.filter(id => before[id] !== final[id]);
  // Az út töréspontjai a kapuk (A ív) és az egyenesen fekvő közbülső pontok nélkül.
  const points = d => {
    const tokens = (d ?? "").match(/[MLHVAZ]|-?[\d.]+(?:e-?\d+)?/gi) ?? [], out = [];
    let command = "", k = 0;
    while (k < tokens.length) {
      if (/^[A-Z]$/i.test(tokens[k])) { command = tokens[k++].toUpperCase(); continue; }
      if (command === "A") { k += 5; out.push([+tokens[k], +tokens[k + 1]]); k += 2; }
      else if (command === "H") out.push([+tokens[k++], out.at(-1)[1]]);
      else if (command === "V") out.push([out.at(-1)[0], +tokens[k++]]);
      else { out.push([+tokens[k], +tokens[k + 1]]); k += 2; }
    }
    return out.filter((p, i) => i === 0 || i === out.length - 1 ||
      Math.abs((p[0] - out[i - 1][0]) * (out[i + 1][1] - p[1]) - (p[1] - out[i - 1][1]) * (out[i + 1][0] - p[0])) > 1)
      .map(p => p.map(v => Math.round(v * 2) / 2).join(",")).join(" ");
  };
  // A rövid törzs tagja elengedés után a törzs nélkül (ágként) is rajzolódhat: az út az utolsó pontig azonos, az
  // utolsó szakasz ugyanabban az irányban, csak rövidebb vagy hosszabb.
  const same = (a, b) => {
    const p = points(a).split(" "), q = points(b).split(" ");
    if (p.join() === q.join()) return true;
    const [long, short] = p.length >= q.length ? [p, q] : [q, p];
    if (short.length >= 2 && long.slice(0, short.length).join() === short.join()) return true;
    if (p.length !== q.length || p.length < 2 || p.slice(0, -1).join() !== q.slice(0, -1).join()) return false;
    const [o, u, v] = [p.at(-2), p.at(-1), q.at(-1)].map(item => item.split(",").map(Number));
    return Math.abs((u[0] - o[0]) * (v[1] - o[1]) - (u[1] - o[1]) * (v[0] - o[0])) < 2 * Math.hypot(u[0] - o[0], u[1] - o[1]);
  };
  const stored = JSON.parse(readFileSync(new URL("../../../projects/" + sheet + ".thnode", import.meta.url), "utf8"));
  const own = new Set(stored.edges.filter(edge => edge.source === nodeId || edge.target?.node === nodeId).map(edge => edge.id));
  const ownChanged = changedByDrag.filter(id => own.has(id));
  const heldMatches = ownChanged.filter(id => same(held[id], final[id]));
  console.log(`${live ? "élő vezetéssel" : "élő vezetés nélkül"}: ${sheet} ${nodeId} (${dx}, ${dy})`);
  console.log(`  húzás alatt: leghosszabb képkocka ${frames.max} ms, 50 ms fölött ${frames.over50} / ${frames.count}`);
  console.log(`  a húzástól változott vonalak: ${changedByDrag.length} (${changedByDrag.join(", ")})`);
  console.log(`  ebből a doboz saját vonala: ${ownChanged.length}, már a megállás alatt végleges: ${heldMatches.length}${ownChanged.length - heldMatches.length ? " (eltér: " + ownChanged.filter(id => !same(held[id], final[id])).join(", ") + ")" : ""}`);
  console.log(`  elengedés után a végleges rajz: ${settled < 25 ? "azonnal" : Math.round(settled) + " ms múlva"}`);
  // Vissza a helyére.
  await sleep(500);
  await io.drag([[box.x + dx, box.y + dy], [box.x, box.y]], 30);
  await sleep(2000);
  if (process.env.TN_DEBUG) for (const id of ownChanged.filter(id => !same(held[id], final[id]))) console.log(id, "\n  tartva:", points(held[id]), "\n  végső: ", points(final[id]));
  for (const error of errors.slice(0, 5)) console.log("  JS-hiba: " + error);
} catch (error) {
  console.log("HIBA", error.stack);
} finally {
  clearTimeout(watchdog);
  await chrome.close();
}
