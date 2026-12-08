// Táblázat (Chrome, valódi egér): a doboz magától zsugorodik a kisebb táblához (betűméret 20 → 12 a gyors eszközökből),
// és a táblázatszerkesztőben a jobb kattintás nem hoz böngészőmenüt, utána az egér mozgása nem pásztáz.
// Futtatás: node Tests/Perf/chrome-table-auto.mjs [lap] [doboz]   (alap: test/szerkesztes/tabla-meret, t-budget)
import {launch, openEditor, input, focusNode, sleep} from "./chrome.mjs";
const sheet = process.argv[2] ?? "test/szerkesztes/tabla-meret", id = process.argv[3] ?? "t-budget";
const chrome = await launch();
try {
  await openEditor(chrome, sheet);
  const io = input(chrome);
  const box = () => chrome.js(`(() => { const s = document.querySelector('[data-node="${id}"] .node-surface').getBoundingClientRect(), k = __perf.view().k;
    const t = document.querySelector('.html-part .node-note table.tn-table'); return {box: [+(s.width / k).toFixed(1), +(s.height / k).toFixed(1)], table: t && [t.offsetWidth, t.offsetHeight]}; })()`);
  let at = await focusNode(chrome, io, id, 1);
  await io.click(at.x, at.y); await sleep(800);
  console.log("kezdet", JSON.stringify(await box()));
  // Betűméret a gyors eszközökből.
  await io.mouse("mouseMoved", at.x, at.y); await io.mouse("mousePressed", at.x, at.y, 2, "right"); await io.mouse("mouseReleased", at.x, at.y, 0, "right"); await sleep(700);
  const button = await chrome.js(`(() => { const e = [...document.querySelectorAll('button')].find(b => b.getAttribute('aria-label') === 'Betűméret'); if (!e) return null; const r = e.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; })()`);
  await io.click(...button); await sleep(400);
  const field = await chrome.js(`(() => { const e = document.querySelector('input[aria-label="Betűméret"]'); e.focus(); e.select(); const r = e.getBoundingClientRect(); return {value: e.value, step: e.step, min: e.min}; })()`);
  console.log("mező", JSON.stringify(field));
  await io.key("1"); await io.key("2"); await io.key("Enter"); await sleep(1200);
  console.log("betű 12", JSON.stringify(await box()));
  await io.click(at.x + 400, at.y + 300); await sleep(400);
  // Szerkesztés, jobb kattintás a cellán, majd gomb nélküli mozgás.
  at = await chrome.js(`__perf.node(${JSON.stringify(id)})`);
  await io.click(at.x, at.y); await sleep(300);
  await io.click(at.x, at.y, {count: 2}); await sleep(1000);
  const editing = await chrome.js(`!!document.querySelector('.tn-table-editor')`);
  await chrome.js(`window.__menu = null; addEventListener('contextmenu', e => { window.__menu = 'event'; setTimeout(() => { window.__menu = e.defaultPrevented; }); }, {once: true, capture: true}); 1`);
  const before = await chrome.js(`__perf.view()`);
  await io.mouse("mouseMoved", at.x, at.y); await io.mouse("mousePressed", at.x, at.y, 2, "right"); await sleep(80); await io.mouse("mouseReleased", at.x, at.y, 0, "right"); await sleep(400);
  for (let i = 1; i <= 10; i++) { await io.mouse("mouseMoved", at.x + i * 20, at.y + i * 10); await sleep(16); }
  await sleep(600);
  const after = await chrome.js(`__perf.view()`);
  console.log("szerkesztés", JSON.stringify({editing, browserMenuBlocked: await chrome.js("window.__menu"), moved: [Math.round(after.x - before.x), Math.round(after.y - before.y)]}));
  await io.key("Escape"); await sleep(500);
} finally { await chrome.close(); }
