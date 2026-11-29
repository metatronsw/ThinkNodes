// Gépelés valódi Chrome-ban (CDP, valódi billentyűesemények), 100%-os nagyításon: egy doboz szövegében (Alt + dupla
// kattintás) és egy szövegfájl-dobozban (dupla kattintás). Mutató: a billentyű lenyomásától a következő kirajzolt
// képkockáig eltelt idő, és a képkockaidők gépelés közben. A beírt szöveg a végén visszavonva (Ctrl+Z).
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
    const typed = async () => ((await js("__perf.editable()"))?.text ?? "").includes(TEXT.trim()) ? TEXT.length : 0;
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
      await io.down("Alt"); await io.click(box.x, box.y, {count: 2}); await io.up("Alt");
      await sleep(800);
      const field = await js("__perf.editable()");
      if (field) {
        Object.assign(out, metrics("type.box", await type(), {latency: true}));
        out["type.box.typed"] = await typed();
        await leave();
      } else out["type.box.skipped"] = "a szövegmező nem nyílt meg";
    } else out["type.box.skipped"] = "nincs látható doboz";
    // Szövegfájl: vissza a teljes nézetre (H), ráközelítés, dupla kattintás.
    await io.key("h"); await sleep(1500);
    const id = await js("__perf.firstNode('text')");
    const file = id && await focusNode(chrome, io, id, 1);
    if (file) {
      await io.click(file.x, file.y, {count: 2});
      await sleep(1200);
      const field = await js("__perf.editable()");
      if (field) {
        Object.assign(out, metrics("type.file", await type(), {latency: true}));
        out["type.file.typed"] = await typed();
        await leave();
      } else out["type.file.skipped"] = "a szövegfájl szerkesztője nem nyílt meg";
    } else out["type.file.skipped"] = "nincs szövegfájl-doboz";
    return out;
  } finally { await chrome.close(); }
}

if (isMain(import.meta)) {
  const [sheet, query] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, query))) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
