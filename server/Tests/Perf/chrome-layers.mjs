// Kompozitor-rétegek száma valódi Chrome-ban (CDP LayerTree): nyugalomban, egy doboz kijelölése és téglalapos kijelölés után,
// a legnagyobb rétegekkel. A rétegrobbanás (dobozonként külön réteg) az újrarétegezést sokszorosára drágítja (docs/PERF.md).
// Használat: node Tests/Perf/chrome-layers.mjs [LAP] [?query]
import {launch, sleep, input, openEditor, focusNode} from "./chrome.mjs";
const [sheet = "p300", query = ""] = process.argv.slice(2);
const chrome = await launch();
const {js, send} = chrome;
try {
  const io = input(chrome);
  let layers = null;
  chrome.listeners.push(m => { if (m.method === "LayerTree.layerTreeDidChange") layers = m.params.layers ?? layers; });
  await openEditor(chrome, sheet, query);
  const area = await js("__perf.area()"), all = await js("__perf.nodes('box', 400)");
  const middle = all.reduce((best, n) => Math.hypot(n.x - area.cx, n.y - area.cy) < Math.hypot(best.x - area.cx, best.y - area.cy) ? n : best);
  await focusNode(chrome, io, middle.id, 1);
  await send("LayerTree.enable");
  const report = async label => { await sleep(900); const big = (layers ?? []).filter(l => l.drawsContent); console.log(label.padEnd(26), "rétegek:", layers?.length, "| rajzoló:", big.length, "| összes terület (Mpx):", (big.reduce((s, l) => s + l.width * l.height, 0) / 1e6).toFixed(1),
    "| animációk:", await js(`JSON.stringify(Object.entries(document.getAnimations().reduce((by, a) => (by[a.animationName ?? "steady"] = (by[a.animationName ?? "steady"] ?? 0) + 1, by), {})))`)); };
  await report("nyugalom");
  const box = (await js("__perf.nodes('box', 12)"))[0];
  await io.click(box.x, box.y); await report("egy doboz kijelölve");
  let empty = await js("__perf.emptyPoint()"); await io.click(empty.x, empty.y); await report("kijelölés nélkül");
  empty = await js("__perf.emptyPoint()");
  const end = [Math.min(area.right - 460, empty.x + 700), Math.min(area.bottom - 90, empty.y + 480)];
  await io.down("Alt"); await io.drag([[empty.x, empty.y], end], 20); await io.up("Alt");
  await report("téglalappal kijelölve (" + await js("__perf.selectedCount()") + ")");
  await send("DOM.enable"); await send("DOM.getDocument", {depth: 0});
  for (const l of [...layers].filter(l => l.drawsContent).sort((a, b) => b.width * b.height - a.width * a.height).slice(0, 4)) {
    let what = "?";
    if (l.backendNodeId) { const d = (await send("DOM.describeNode", {backendNodeId: l.backendNodeId})).result?.node; what = d ? d.nodeName + " " + JSON.stringify((d.attributes ?? []).slice(0, 8)) : "?"; }
    console.log("  réteg", Math.round(l.width) + "×" + Math.round(l.height), "@", Math.round(l.offsetX) + "," + Math.round(l.offsetY), what.slice(0, 230));
  }
  console.log("  kijelölt vonalak:", await js(`document.querySelectorAll(".wire-own").length`), "| halo:", await js(`document.querySelectorAll(".wire-own-halo").length`));
} finally { await chrome.close(); }
