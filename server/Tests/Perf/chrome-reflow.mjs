// Újratördelődik-e a konténer szövege a konténer húzása közben? (A szöveg körbefutja a benne ülő dobozokat: editor.js
// flowObstacles.) A konténer szövegsorai a mozdulat előtt, közben és után, mindkét rajzolóval, valódi Chrome-ban.
// Használat: node Tests/Perf/chrome-reflow.mjs [LAP] [konténer-azonosító]      (alapból: LiquidGlass cont)
// Elvárás: húzás közben egyetlen tördelés, amely egyezik a kezdetivel. Safarira ugyanez a perf.py Safari osztályával írandó meg.
import {launch, sleep, input, openEditor, focusNode} from "./chrome.mjs";
const [sheet = "LiquidGlass", container = "cont"] = process.argv.slice(2);
for (const query of ["", '?tnPerf={"renderer":"dom"}']) {
  const chrome = await launch();
  try {
    const io = input(chrome), {js} = chrome;
    await openEditor(chrome, sheet, query, 3000);
    await focusNode(chrome, io, container, 1);
    const grip = await js(`__perf.container(${JSON.stringify(container)})`);
    const lines = () => js(`[...document.querySelectorAll('g[data-node="' + ${JSON.stringify(container)} + '"] text tspan, g[data-node="' + ${JSON.stringify(container)} + '"] text')].map(t => t.childElementCount ? "" : t.textContent.trim()).filter(Boolean).join(" | ").slice(0, 400)`);
    const before = await lines();
    await io.mouse("mouseMoved", grip.x, grip.y); await io.mouse("mousePressed", grip.x, grip.y, 1); await sleep(150);
    const during = new Set();
    for (let i = 1; i <= 24; i++) { await io.mouse("mouseMoved", grip.x + 9 * i, grip.y + 6 * i, 1); await sleep(30); during.add(await lines()); }
    await io.mouse("mouseReleased", grip.x + 216, grip.y + 144, 0); await sleep(500);
    const after = await lines();
    await io.key("z", ["ctrl"]); await sleep(400);
    console.log((query ? "ÚJ (dom)" : "RÉGI (svg)").padEnd(11), "| különböző tördelés húzás közben:", during.size, "| húzás közben egyezik a kezdetivel:", during.has(before) && during.size === 1, "| utána egyezik:", after === before);
    if (during.size > 1) console.log("   előtte:", before.slice(0, 150), "\n   közben:", [...during].at(-1).slice(0, 150));
  } finally { await chrome.close(); }
}
