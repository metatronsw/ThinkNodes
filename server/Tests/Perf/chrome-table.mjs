// Táblázat valódi Chrome-ban (CDP, valódi görgő- és egéresemények), 100%-os nagyításon: görgetés megjelenítve, belépés a
// szerkesztőbe (dupla kattintás), görgetés szerkesztve, cellák kijelölése (késés), tartomány húzása.
// Használat: node Tests/Perf/chrome-table.mjs [LAP] [?query]
import {launch, sleep, input, openEditor, focusNode, recorded, metrics, isMain} from "./chrome.mjs";

export async function run(sheet = "tabla", query = "") {
  const chrome = await launch();
  const {js} = chrome;
  try {
    const io = input(chrome);
    await openEditor(chrome, sheet, query);
    // `TN_TABLE_KIND=csv`: CSV-doboz (alap: táblázat).
    const id = await js(`__perf.firstNode(${JSON.stringify(process.env.TN_TABLE_KIND ?? "table")})`);
    if (!id) return {"table.skipped": "nincs táblázat a lapon"};
    const box = await focusNode(chrome, io, id, 1);
    const out = {"table.zoom": +(await js("__perf.view()")).k.toFixed(3)};
    // Görgetés le, majd vissza (valódi görgőesemények, 16 ms-onként). A doboz görgetési helyzete a lapba mentődik, ezért a
    // mérés mindig a tetejéről indul, és oda is tér vissza (a következő futás ugyanonnan kezd).
    const wheel = async (at, steps, delta) => { for (let i = 0; i < steps; i++) { await io.wheel(at.x, at.y, delta); await sleep(16); } };
    const toTop = async (at, read) => { for (let i = 0; i < 12 && (await js(read)).top > 1; i++) await wheel(at, 40, -400); await sleep(300); };
    const thereAndBack = async at => { await wheel(at, 45, 60); await sleep(120); await wheel(at, 45, -60); };
    // Megjelenítve: a kijelölt doboz tartalma görgethető (kijelölés nélkül a görgő a vásznat nagyítja).
    await io.click(box.x, box.y); await sleep(500);
    const viewer = `__perf.table.scroller(${JSON.stringify(id)})`;
    const view = await js(viewer);
    if (view) {
      await io.move(view.x, view.y);
      await toTop(view, viewer);
      let reached = 0;
      const r = await recorded(chrome, async () => { await wheel(view, 45, 60); reached = (await js(viewer)).top; await sleep(120); await wheel(view, 45, -60); });
      Object.assign(out, metrics("table.view", r));
      out["table.view.scrolled"] = Math.round(reached);
      await toTop(view, viewer);
    } else out["table.view.skipped"] = "nincs görgethető rész";
    // Szerkesztés: dupla kattintás a dobozon (ha elsőre nem nyílik meg, még egyszer).
    let edit = null;
    for (let i = 0; i < 2 && !edit; i++) {
      await io.click(box.x, box.y, {count: 2});
      await sleep(1500);
      edit = await js("__perf.table.editing()");
    }
    if (!edit) { out["table.edit.skipped"] = "a szerkesztő nem nyílt meg"; return out; }
    await io.move(edit.x, edit.y);
    await toTop(edit, "__perf.table.editing()");
    let reached = 0;
    const r = await recorded(chrome, async () => { await wheel(edit, 45, 60); reached = (await js("__perf.table.editing()")).top; await sleep(120); await wheel(edit, 45, -60); });
    Object.assign(out, metrics("table.edit", r));
    out["table.edit.scrolled"] = Math.round(reached);
    await toTop(edit, "__perf.table.editing()");
    const cells = await js("__perf.table.cells(12)");
    if (cells.length) {
      const r = await recorded(chrome, async () => { for (const c of cells) { await io.click(c.x, c.y, {hold: 30}); await sleep(150); } }, {latency: ["pointerdown"]});
      Object.assign(out, metrics("table.cell", r, {latency: true}));
    } else out["table.cell.skipped"] = "nincs kattintható cella";
    const corners = await js("__perf.table.corners()");
    if (corners) {
      const [a, b] = corners.map(c => [c.x, c.y]);
      Object.assign(out, metrics("table.range", await recorded(chrome, () => io.drag([a, b, a, b], 25))));
    } else out["table.range.skipped"] = "nincs cella";
    // Kilépés a szerkesztőből és a kijelölés megszüntetése (a doboz ne maradjon foglalt).
    await io.key("Escape"); await sleep(600);
    const empty = await js("__perf.emptyPoint()");
    if (empty) { await io.click(empty.x, empty.y); await sleep(400); }
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, query] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, query))) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
