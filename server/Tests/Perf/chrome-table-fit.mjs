// „Tartalom a dobozhoz” táblázat arányzára (Chrome, valódi egér): t-quarters vízszintes, majd átlós húzása, végül a
// t-budget kapcsolójának be- és kikapcsolása, végül a t-quarters kikapcsolása (a doboz a táblázat saját mérete lesz). Kiírja a doboz méretét és a kitöltést (a táblázat kirajzolt mérete / a doboz).
// Futtatás: node Tests/Perf/chrome-table-fit.mjs [lap]   (alap: test/szerkesztes/tabla-meret)
import {launch, openEditor, input, focusNode, sleep} from "./chrome.mjs";
const sheet = process.argv[2] ?? "test/szerkesztes/tabla-meret";
const chrome = await launch();
try {
  await openEditor(chrome, sheet);
  const io = input(chrome);
  const state = (id, label) => chrome.js(`(() => {
    const g = document.querySelector('[data-node="${id}"]'), s = (g.querySelector('.node-surface') ?? g).getBoundingClientRect(), k = __perf.view().k;
    const fit = g.querySelector('.tn-table'), f = fit?.getBoundingClientRect();
    return {label: ${JSON.stringify(label)}, id: ${JSON.stringify(id)}, box: [+(s.width / k).toFixed(1), +(s.height / k).toFixed(1)], ratio: +(s.width / s.height).toFixed(3),
      fill: f ? [+(f.width / s.width).toFixed(3), +(f.height / s.height).toFixed(3)] : null};
  })()`);
  const corner = async id => { const n = await chrome.js(`__perf.node(${JSON.stringify(id)})`); return [n.x + n.w / 2 - 2, n.top + n.h - 2]; };
  const resize = async (id, dx, dy) => {
    const c = await corner(id); await io.move(c[0] - 6, c[1] - 6); await sleep(300); await io.move(...c); await sleep(300);
    await io.drag([c, [c[0] + dx, c[1] + dy]], 12); await sleep(800);
  };
  let at = await focusNode(chrome, io, "t-quarters", .8);
  await io.click(at.x, at.y); await sleep(800);
  console.log(JSON.stringify(await state("t-quarters", "kezdet")));
  await resize("t-quarters", 250, 0);
  console.log(JSON.stringify(await state("t-quarters", "jobbra húzva")));
  await resize("t-quarters", -100, 120);
  console.log(JSON.stringify(await state("t-quarters", "balra-le húzva")));
  await resize("t-quarters", -200, -200);
  console.log(JSON.stringify(await state("t-quarters", "összehúzva")));
  // t-budget: a kapcsoló bekapcsolása a gyors eszközökből.
  const toggle = async id => {
    const at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
    await io.click(at.x, at.y); await sleep(600);
    await io.mouse("mouseMoved", at.x, at.y); await io.mouse("mousePressed", at.x, at.y, 2, "right"); await io.mouse("mouseReleased", at.x, at.y, 0, "right"); await sleep(800);
    const b = await chrome.js(`(() => { const e = document.querySelector('[aria-label^="Tartalom a dobozhoz"]'); if (!e) return null; const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; })()`);
    if (b) { await io.click(...b); await sleep(1000); }
    await io.key("Escape"); await sleep(400);
  };
  await toggle("t-budget");
  console.log(JSON.stringify(await state("t-budget", "bekapcsolva")));
  // Kikapcsoláskor a doboz a táblázat saját méretére áll (a táblázat nem ugrik össze egy nagy dobozban).
  await toggle("t-budget");
  console.log(JSON.stringify(await state("t-budget", "kikapcsolva")));
  await toggle("t-quarters");
  console.log(JSON.stringify(await state("t-quarters", "kikapcsolva")));
} finally { await chrome.close(); }
