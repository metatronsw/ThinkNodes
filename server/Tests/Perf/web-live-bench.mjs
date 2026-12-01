// Élő weboldalak a vásznon – rövid mérés valódi Chrome-ban (docs/web-elo-ablak-plan.md 6. pont, 12. fázis).
// Változatok: 0, 1 és 3 futó élő ablak (`tnPerf.webLimit`) a `web-live` próbalapon; mutatók: üresjárati CPU a böngésző
// teljes folyamatfáján (8 mp), pásztázás 100%-on (jobb gombos húzások, képkockaidők), kompozitor-rétegek száma.
// Használat: node Tests/Perf/web-live-bench.mjs [LAP]      Időtartam: kb. 2 perc.
// Előfeltétel (PERF.md): release szerver tesztmódban a mérő-adatmappával, a Chrome ablaka elöl, a gépen más nem fut.
import {launch, sleep, input, openEditor, measure, recorded} from "./chrome.mjs";

const sheet = process.argv[2] ?? "web-live";
const rows = [];
for (const limit of [0, 1, 3]) {
  const chrome = await launch();
  const {js, send} = chrome, io = input(chrome);
  try {
    await openEditor(chrome, sheet, `?tnPerf={"renderer":"dom","webProbe":true,"webLimit":${limit}}`, 7000);
    const awake = (await js("__webProbe.awake()")).length;
    const idle = await measure(chrome, 8);
    let layers = null;
    const listener = m => { if (m.method === "LayerTree.layerTreeDidChange") layers = m.params.layers ?? layers; };
    chrome.listeners.push(listener);
    await send("LayerTree.enable"); await io.move(300, 300); await sleep(300); await io.move(330, 320); await sleep(1200); await send("LayerTree.disable");
    const empty = await js("__perf.emptyPoint()");
    const pan = await recorded(chrome, async () => {
      for (let round = 0; round < 3; round++) {
        await io.drag([[empty.x, empty.y], [empty.x - 260, empty.y - 140]], 30, {button: "right"}); await sleep(120);
        await io.drag([[empty.x - 260, empty.y - 140], [empty.x, empty.y]], 30, {button: "right"}); await sleep(120);
      }
    });
    rows.push({limit, awake, idle: idle.total, renderer: idle.per.renderer ?? 0, gpu: idle.per["gpu-process"] ?? 0, layers: layers?.length, pan});
    console.log(`futó élő ablak: ${awake} | üresjárat ${idle.total.toFixed(1)}% (renderer ${(idle.per.renderer ?? 0).toFixed(1)}%, GPU ${(idle.per["gpu-process"] ?? 0).toFixed(1)}%) | rétegek ${layers?.length} | pásztázás ${pan.fps?.toFixed?.(1)} fps, max ${pan.max?.toFixed?.(1)} ms, >50 ms: ${pan.over50}`);
  } finally { await chrome.close(); }
  await sleep(1500);
}
