// Gépelés valódi Chrome-ban (CDP, valódi billentyűesemények), 100%-os nagyításon: egy doboz szövegében (Alt + dupla
// kattintás) és egy szövegfájl-dobozban (dupla kattintás). Mutató: a billentyű lenyomásától a következő kirajzolt
// képkockáig eltelt idő, és a képkockaidők gépelés közben. A beírt szöveg a végén visszavonva (Ctrl+Z; a fájlé még
// szerkesztés közben, a saját visszavonásával); a `.restored`
// sor mutatja, hogy a doboz szövege a visszavonás után valóban a gépelés előtti lett-e.
// Használat: node Tests/Perf/chrome-type.mjs [LAP] [?query]
import {launch, sleep, input, openEditor, focusNode, recorded, metrics, isMain} from "./chrome.mjs";

const TEXT = "a gyors barna roka atugorja a lusta kutyat ";

export async function run(sheet = "p300", query = "") {
  const chrome = await launch();
  const {js} = chrome;
  try {
    const io = input(chrome);
    await openEditor(chrome, sheet, query);
    const out = {};
    const type = () => recorded(chrome, async () => { for (const ch of TEXT) { await io.key(ch); await sleep(60); } }, {latency: ["keydown"]});
    // Hány karakter került a mezőbe (a beírt szöveg megvan-e benne).
    // (A mező teljes szövegében: az `editable()` hosszú szövegnél csak az elejét és a végét adja.)
    const typed = async () => await js(`(el => !!el && String(el.value ?? el.textContent ?? "").includes(${JSON.stringify(TEXT.trim())}))(document.activeElement)`) ? TEXT.length : 0;
    const textOf = id => js(`__perf.nodeText(${JSON.stringify(id)})`);
    // Kilépés a szerkesztésből: Esc, majd kattintás üres vászonpontra (a fókusz elhagyja a mezőt), végül visszavonás.
    const leave = async () => {
      await io.key("Escape"); await sleep(300);
      const empty = await js("__perf.emptyPoint()");
      if (empty) { await io.click(empty.x, empty.y); await sleep(500); }
      await io.key("z", ["ctrl"]); await sleep(600);
    };
    // Doboz szövege: a teljes nézet közepéhez legközelebbi dobozra közelítve.
    const area = await js("__perf.area()"), all = await js("__perf.nodes('box', 400)");
    const middle = all.reduce((best, n) => !best || Math.hypot(n.x - area.cx, n.y - area.cy) < Math.hypot(best.x - area.cx, best.y - area.cy) ? n : best, null);
    const box = middle && await focusNode(chrome, io, middle.id, 1);
    if (box) {
      const before = await textOf(middle.id);
      await io.down("Alt"); await io.click(box.x, box.y, {count: 2}); await io.up("Alt");
      await sleep(800);
      const field = await js("__perf.editable()");
      if (field) {
        Object.assign(out, metrics("type.box", await type(), {latency: true}));
        out["type.box.typed"] = await typed();
        await leave();
        out["type.box.restored"] = await textOf(middle.id) === before;
      } else out["type.box.skipped"] = "a szövegmező nem nyílt meg";
    } else out["type.box.skipped"] = "nincs látható doboz";
    // Szövegfájl: vissza a teljes nézetre (H), ráközelítés, dupla kattintás.
    await io.key("h"); await sleep(1500);
    // `TN_FILE_KIND=code`: kódfájl-doboz (alap: szövegfájl, `text`).
    const id = await js(`__perf.firstNode(${JSON.stringify(process.env.TN_FILE_KIND ?? "text")})`);
    const file = id && await focusNode(chrome, io, id, 1);
    if (file) {
      const before = await textOf(id);
      await io.click(file.x, file.y, {count: 2});
      await sleep(1200);
      const field = await js("__perf.editable()");
      if (field) {
        Object.assign(out, metrics("type.file", await type(), {latency: true}));
        out["type.file.typed"] = await typed();
        // A fájl szövegének saját visszavonása van (szerkesztés közben; a vászon Ctrl+Z-je csak a doboz szövegét vonja
        // vissza): addig, amíg a beírt szöveg el nem tűnik.
        for (let i = 0; i < 2 * TEXT.length && await typed(); i++) { await io.key("z", ["ctrl"]); await sleep(40); }
        await leave();
        await sleep(600);
        out["type.file.restored"] = await textOf(id) === before;
      } else out["type.file.skipped"] = "a szövegfájl szerkesztője nem nyílt meg";
    } else out["type.file.skipped"] = "nincs szövegfájl-doboz";
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, query] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, query))) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
