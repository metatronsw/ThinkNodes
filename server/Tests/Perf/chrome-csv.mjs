// Nagy CSV olvasó nézete (2026-12-07, docs/csv-lathato-sorok-plan.md) valódi Chrome-ban: csak a látható sorok vannak a
// DOM-ban, görgetéskor a megfelelő sorok jönnek, a görgetősáv a teljes táblázatot mutatja, és a közös görgetési egység
// (táblázatnézet-sor: 24 px + 8 px) a látott sorra mutat. Nem hiteles mérés (a számok tájékoztatók).
// Használat: node Tests/Perf/chrome-csv.mjs [LAP=test/csv-nagy] [DOBOZ=nagy-csv]
import {launch, sleep, input, openEditor, focusNode, recorded, isMain} from "./chrome.mjs";

export async function run(sheet = "test/csv-nagy", id = "nagy-csv") {
  const chrome = await launch(), out = {}, errors = [];
  await chrome.send("Runtime.enable");
  chrome.listeners.push(m => { if (m.method === "Runtime.exceptionThrown") errors.push(m.params.exceptionDetails?.exception?.description?.split("\n")[0]); });
  try {
    const io = input(chrome);
    const t0 = Date.now();
    await openEditor(chrome, sheet);
    out.openMs = Date.now() - t0;
    const box = await focusNode(chrome, io, id, 1);
    await io.click(box.x, box.y); await sleep(1500);
    const state = () => chrome.js(`(() => {
      const note = document.querySelector('[data-node="${id}"] .node-note, [data-node-part="${id}"] .node-note'), table = note?.querySelector('table.node-csv');
      if (!note || !table) return null;
      const rows = [...table.tBodies[0].rows].filter(r => !r.classList.contains('csv-spacer'));
      const frame = note.getBoundingClientRect();
      const seen = rows.find(r => r.getBoundingClientRect().bottom > frame.top + 30);
      return {virtual: table.hasAttribute('data-virtual'), elements: note.querySelectorAll('*').length, rows: rows.length, cells: rows[0]?.cells.length,
        firstCol: rows[0]?.querySelector('[data-col]')?.dataset.col, left: note.scrollLeft,
        firstRow: +rows[0]?.dataset.row, lastRow: +rows.at(-1)?.dataset.row, seenRow: +seen?.dataset.row,
        top: note.scrollTop, range: note.scrollHeight - note.clientHeight, pitch: table.__csvPitch};
    })()`);
    out.start = await state();
    const view = await chrome.js(`__perf.table.scroller(${JSON.stringify(id)})`);
    await io.move(view.x, view.y);
    const frames = await recorded(chrome, async () => { for (let i = 0; i < 60; i++) { await io.wheel(view.x, view.y, 120); await sleep(16); } });
    await sleep(400);
    out.scrolled = await state();
    out.frames = {fps: frames.fps, worst: frames.worst ?? frames.max, long: frames.long};
    // Ugrás a végére (mint a sáv lehúzása), majd a közepére.
    await chrome.js(`(() => { const n = document.querySelector('[data-node="${id}"] .node-note, [data-node-part="${id}"] .node-note'); n.scrollTop = n.scrollHeight; return 1; })()`);
    await sleep(500);
    out.end = await state();
    await chrome.js(`(() => { const n = document.querySelector('[data-node="${id}"] .node-note, [data-node-part="${id}"] .node-note'); n.scrollTop = n.scrollHeight / 2; return 1; })()`);
    await sleep(500);
    out.middle = await state();
    await chrome.js(`(() => { const n = document.querySelector('[data-node="${id}"] .node-note, [data-node-part="${id}"] .node-note'); n.scrollLeft = 1500; return 1; })()`);
    await sleep(500);
    out.right = await state();
    // Vissza a tetejére (a próbalap mentett görgetése ne változzon).
    await chrome.js(`(() => { const n = document.querySelector('[data-node="${id}"] .node-note, [data-node-part="${id}"] .node-note'); n.scrollTop = 0; n.scrollLeft = 0; return 1; })()`);
    await sleep(700);
    // A közös egység: a mentett görgetés (elengedés után) a látott sorra mutat.
    await io.key("Escape"); await sleep(1200);
    const saved = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
    out.errors = errors;
    return out;
  } finally {
    await chrome.close();
  }
}

if (isMain(import.meta)) {
  const [sheet, id] = process.argv.slice(2);
  console.log(JSON.stringify(await run(sheet, id), null, 1));
}
