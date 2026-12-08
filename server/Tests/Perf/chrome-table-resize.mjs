// A táblázatdoboz átméretezése valódi egérrel (Chrome): összehúzás, majd visszahúzás a táblázat méreténél nagyobbra.
// Kiírja a doboz méretét és azt, hogy a tartalom görgethető-e (vízszintes / függőleges sáv).
// Futtatás: node Tests/Perf/chrome-table-resize.mjs [lap] [doboz]   (alap: test/szerkesztes/tabla-meret, t-budget)
import {launch, openEditor, input, focusNode, sleep} from "./chrome.mjs";
const sheet = process.argv[2] ?? "test/szerkesztes/tabla-meret", id = process.argv[3] ?? "t-budget";
const chrome = await launch();
try {
  await openEditor(chrome, sheet);
  const io = input(chrome);
  let at = await focusNode(chrome, io, id, 1);
  await io.click(at.x, at.y); await sleep(800);
  const state = label => chrome.js(`(() => {
    const g = document.querySelector('[data-node="${id}"]'), s = g.querySelector('.node-surface').getBoundingClientRect();
    const note = document.querySelector('.html-part [data-node-file="${id}"] .node-note, .html-part .node-file .node-note');
    const notes = [...document.querySelectorAll('.html-part .node-note')].map(n => ({cw: n.clientWidth, sw: n.scrollWidth, ch: n.clientHeight, sh: n.scrollHeight, ow: n.offsetWidth, oh: n.offsetHeight,
      table: n.querySelector('table') && [n.querySelector('table').offsetWidth, n.querySelector('table').offsetHeight]}));
    return {label: ${JSON.stringify(label)}, fits: [...document.querySelectorAll(".node-grid .node-note")].map(n => n.hasAttribute("data-fits")), box: [Math.round(s.width * 100) / 100, Math.round(s.height * 100) / 100], notes};
  })()`);
  const corner = async () => { const n = await chrome.js(`__perf.node(${JSON.stringify(id)})`); return [n.x + n.w / 2 - 2, n.top + n.h - 2]; };
  console.log(JSON.stringify(await state("kezdet")));
  let c = await corner(); await io.move(c[0] - 6, c[1] - 6); await sleep(300); await io.move(...c); await sleep(300);
  await io.drag([c, [c[0] - 180, c[1] - 60]], 12); await sleep(800);
  console.log(JSON.stringify(await state("összehúzva")));
  c = await corner(); await io.move(c[0] - 6, c[1] - 6); await sleep(300); await io.move(...c); await sleep(300);
  await io.drag([c, [c[0] + 400, c[1] + 200]], 16); await sleep(800);
  console.log(JSON.stringify(await state("visszahúzva")));
  await io.key("z", ["meta"]); await sleep(300); await io.key("z", ["meta"]); await sleep(600);
  console.log(JSON.stringify(await state("visszavonva")));
} finally { await chrome.close(); }
