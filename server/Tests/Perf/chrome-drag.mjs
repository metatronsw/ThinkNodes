// Mozgatás és bekötés valódi Chrome-ban (CDP, valódi egér- és billentyűesemények), 100%-os nagyításon: egy doboz húzása,
// téglalapos kijelölés (Alt + húzás), a kijelölt csoport húzása, Alt / Ctrl lenyomása (késés), vonalvég áthúzása másik
// dobozra, új vonal húzása dobozból dobozba (Ctrl + húzás), konténer húzása a tartalmával. A módosítások visszavonva (Ctrl+Z);
// a vonalvég áthúzásánál és az új vonalnál a `.restored` sor mutatja, hogy a visszavonás valóban visszaállította-e.
// Használat: node Tests/Perf/chrome-drag.mjs [LAP] [?query]
import {launch, sleep, input, openEditor, focusNode, recorded, metrics, isMain} from "./chrome.mjs";

export async function run(sheet = "p300", query = "") {
  const chrome = await launch();
  const {js} = chrome;
  try {
    const io = input(chrome);
    await openEditor(chrome, sheet, query);
    const out = {};
    // Egyirányú húzás, utána visszavonás (2026-12-08): az oda-vissza út lebegőpontos eltérést hagyott, a konténerbe ejtés a
    // szülőt is megváltoztatta, így a mérőlap (p1000) futásról futásra elcsúszott. A visszavonás pontosan visszaállít;
    // ha a húzás nem változtatott, a visszavonási verem üres, a Ctrl+Z nem tesz semmit.
    const there = (a, dx, dy) => [[a.x, a.y], [a.x + dx / 2, a.y + dy / 2], [a.x + dx, a.y + dy]];
    const undo = async () => { await io.key("z", ["ctrl"]); await sleep(500); };
    // A teljes nézetből a látható terület közepéhez legközelebbi dobozra közelítünk (100%).
    const area = await js("__perf.area()");
    const all = await js("__perf.nodes('box', 400)");
    if (!all.length) return {"drag.skipped": "nincs látható doboz"};
    const middle = all.reduce((best, n) => Math.hypot(n.x - area.cx, n.y - area.cy) < Math.hypot(best.x - area.cx, best.y - area.cy) ? n : best);
    await focusNode(chrome, io, middle.id, 1);
    out["drag.zoom"] = +(await js("__perf.view()")).k.toFixed(3);
    // A lista vége (a rétegsorrend teteje): az eleje rögzített konténer tartalma lehet, amely nem mozdítható.
    const boxes = (await js("__perf.nodes('box', 90)")).slice(-12);
    const box = boxes[0];
    if (box) {
      // Ellenőrzés: a doboz a húzás közben tényleg elmozdult (az út oda-vissza tart; különben a mutatók semmit sem mérnek).
      await js(`(() => { const g = document.querySelector('[data-node="' + CSS.escape(${JSON.stringify(box.id)}) + '"]'), start = g.getBoundingClientRect();
        window.__moved = 0; const tick = () => { const r = g.getBoundingClientRect(); __moved = Math.max(__moved, Math.hypot(r.left - start.left, r.top - start.top)); if (!window.__movedStop) requestAnimationFrame(tick); };
        window.__movedStop = false; requestAnimationFrame(tick); return 1; })()`);
      Object.assign(out, metrics("drag.box", await recorded(chrome, () => io.drag(there(box, 220, 140), 30), {latency: ["pointerdown", "pointerup"]}), {ends: true}));
      out["drag.box.moved"] = await js("window.__movedStop = true, __moved >= 2");
      await sleep(600); await undo();
    } else out["drag.box.skipped"] = "nincs látható doboz 100%-on";
    // Kijelölés megszüntetése, majd téglalapos kijelölés üres pontból.
    let empty = await js("__perf.emptyPoint()");
    if (empty) { await io.click(empty.x, empty.y); await sleep(300); }
    if (empty) {
      const end = [Math.min(area.right - 460, empty.x + 700), Math.min(area.bottom - 90, empty.y + 480)];
      await io.down("Alt");
      const r = await recorded(chrome, () => io.drag([[empty.x, empty.y], end, [empty.x + 200, empty.y + 150], end], 30));
      await io.up("Alt");
      Object.assign(out, metrics("drag.rectangle", r));
      out["drag.rectangle.selected"] = await js("__perf.selectedCount()");
      await sleep(500);
      const grip = await js("__perf.selectedPoint()");
      if (grip && out["drag.rectangle.selected"] > 1) {
        Object.assign(out, metrics("drag.group", await recorded(chrome, () => io.drag(there(grip, 200, 120), 30), {latency: ["pointerdown", "pointerup"]}), {ends: true}));
        await sleep(600); await undo();
      } else out["drag.group.skipped"] = "nincs kijelölt csoport";
      empty = await js("__perf.emptyPoint()");
      if (empty) { await io.click(empty.x, empty.y); await sleep(300); }
    } else out["drag.rectangle.skipped"] = "nincs üres vászonpont";
    // Alt és Ctrl lenyomása: a lenyomástól a következő kirajzolt képkockáig (a vászon osztálya változik).
    for (const name of ["Alt", "Control"]) {
      const r = await recorded(chrome, async () => { for (let i = 0; i < 4; i++) { await io.down(name); await sleep(280); await io.up(name); await sleep(280); } }, {latency: ["keydown"]});
      Object.assign(out, metrics("key." + name.toLowerCase(), r, {latency: true}));
    }
    // Vonalvég áthúzása egy másik dobozra, majd visszavonás.
    const ends = await js("__perf.edgeEnds(6)"), targets = await js("__perf.nodes('box', 12)");
    const end = ends[0], target = end && targets.map(t => ({...t, d: Math.hypot(t.x - end.x, t.y - end.y)})).filter(t => t.d > 180).sort((a, b) => a.d - b.d)[0];
    if (end && target) {
      const shape = () => js(`__perf.wireShape(${JSON.stringify(end.id)})`), before = await shape();
      Object.assign(out, metrics("drag.rewire", await recorded(chrome, () => io.drag([[end.x, end.y], [(end.x + target.x) / 2, (end.y + target.y) / 2 + 40], [target.x, target.y]], 30), {latency: ["pointerdown", "pointerup"]}), {ends: true}));
      await sleep(500);
      out["drag.rewire.changed"] = await shape() !== before;
      await undo(); await sleep(300);
      out["drag.rewire.restored"] = await shape() === before;
    } else out["drag.rewire.skipped"] = "nincs fogható vonalvég";
    // Új vonal: Ctrl + húzás dobozból dobozba, majd visszavonás.
    const [from, to] = [targets[0], targets.find(t => t !== targets[0] && Math.hypot(t.x - targets[0].x, t.y - targets[0].y) > 200)];
    if (from && to) {
      const edgesBefore = (await js("__perf.counts()")).edges;
      await io.down("Control");
      const r = await recorded(chrome, () => io.drag([[from.x, from.y], [(from.x + to.x) / 2, (from.y + to.y) / 2 + 60], [to.x, to.y]], 30), {latency: ["pointerdown", "pointerup"]});
      await io.up("Control");
      Object.assign(out, metrics("drag.wire", r, {ends: true}));
      await sleep(500);
      out["drag.wire.created"] = (await js("__perf.counts()")).edges - edgesBefore;
      await undo(); await sleep(300);
      out["drag.wire.restored"] = (await js("__perf.counts()")).edges === edgesBefore;
    } else out["drag.wire.skipped"] = "nincs két látható doboz";
    // Konténer a tartalmával: vissza a teljes nézetre (H), ráközelítés, húzás a felső margójánál fogva.
    await io.key("Escape"); await io.key("h"); await sleep(1500);
    const far = await js("__perf.container()");
    if (far) {
      await focusNode(chrome, io, far.id, 1);
      const grip = await js(`__perf.container(${JSON.stringify(far.id)})`);
      if (grip?.hit) {
        Object.assign(out, metrics("drag.container", await recorded(chrome, () => io.drag(there(grip, 200, 120), 30), {latency: ["pointerdown", "pointerup"]}), {ends: true}));
        await sleep(600); await undo();
      }
      else out["drag.container.skipped"] = "a konténer nem fogható";
    } else out["drag.container.skipped"] = "nincs látható konténer";
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, query] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, query))) console.log(k.padEnd(28), v); } catch (error) { console.log("HIBA:", error.message); }
}
