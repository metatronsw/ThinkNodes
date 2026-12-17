// A .md doboz szerkesztésének próbája valódi Chrome-ban: a safari-md-gepeles.py párja, ugyanazokkal a feladatokkal (md-gepeles.json)
// és lapon belüli ellenőrzővel (md-gepeles.js). Tesztmódú szerver kell.
// Futtatás: node Tests/Perf/chrome-md-gepeles.mjs [képek mappája] [doboz-szűrő]
import {launch, openEditor, input, zoomAt, sleep} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";
import {execFileSync} from "node:child_process";

const here = name => new URL(name, import.meta.url), shots = process.argv[2] || "", only = new RegExp(process.argv[3] ?? ".");
execFileSync("python3", [here("./make-dobozszoveg.py").pathname], {stdio: "ignore"});
if (shots) mkdirSync(shots, {recursive: true});
const tasks = JSON.parse(readFileSync(here("./md-gepeles.json"), "utf8")).filter(task => only.test(task.box));
const disk = box => readFileSync(here("../../../projects/test/dobozszoveg/" + box + ".md"), "utf8");
const chrome = await launch(), io = input(chrome), {js, send} = chrome, call = (name, ...args) => js(`__md.${name}(${args.map(a => JSON.stringify(a)).join(",")})`);
let failed = 0;
const tell = (ok, text, faults = []) => { failed += !ok; console.log((ok ? "✔ " : "✘ ") + text + faults.map(f => "\n    " + f).join("")); };
const picture = async name => { if (shots) writeFileSync(`${shots}/${name}.png`, Buffer.from((await send("Page.captureScreenshot", {format: "png"})).result.data, "base64")); };
async function run(step) {
  if ("type" in step) for (const letter of step.type) { await io.key(letter); await sleep(55); }
  else if (step.wait) await sleep(step.wait);
  else if (step.undo) for (let i = 0; i < step.undo; i++) { await io.key("z", ["meta"]); await sleep(120); }
  else if (step.redo) for (let i = 0; i < step.redo; i++) { await io.key("z", ["meta", "shift"]); await sleep(120); }
  else for (let i = 0; i < (step.times ?? 1); i++) { await io.key(step.key); await sleep(55); }
}
try {
  await openEditor(chrome, "test/dobozszoveg/gepeles", "", 2500);
  await js(readFileSync(here("./box-probe.js"), "utf8") + readFileSync(here("./md-gepeles.js"), "utf8") + "; 1");
  for (const box of new Set(tasks.map(task => task.box))) {
    await zoomAt(chrome, io, 800, 500, 1);
    for (let turn = 0; turn < 12; turn++) {
      const seen = await js(`__perf.node(${JSON.stringify(box)})`), part = v => Math.max(-380, Math.min(380, v)), dx = part(800 - seen.x), dy = part(500 - seen.y);
      if (Math.abs(dx) < 3 && Math.abs(dy) < 3) break;
      await io.drag([[800 - dx / 2, 500 - dy / 2], [800 + dx / 2, 500 + dy / 2]], 6, {button: "right"}); await sleep(250);
    }
    const full = (await js(`__box.rect(${JSON.stringify(box)})`)).full, original = disk(box), outside = () => io.click(full.l - 60, full.t - 60);
    await io.click(full.x, full.y); await sleep(700);
    await io.click(full.x, full.y, {count: 2}); await sleep(800);
    for (const [n, task] of tasks.filter(task => task.box === box).entries()) {
      if (task.click) { const at = await call("place", box, ...task.click); if (at) await io.click(at.x, at.y); await sleep(600); }
      if (task.end) { await send("Input.dispatchKeyEvent", {type: "rawKeyDown", key: "ArrowDown", code: "ArrowDown", windowsVirtualKeyCode: 40, modifiers: 4, commands: ["moveToEndOfDocument"]}); await send("Input.dispatchKeyEvent", {type: "keyUp", key: "ArrowDown", code: "ArrowDown"}); await sleep(200); }
      const before = await call("state"); await call("watch");
      for (const step of task.steps) await run(step);
      await sleep(500);
      const faults = await call("stop"), now = await call("state"), html = now.html.replace(/ class="[^"]*"/g, ""), say = JSON.stringify;
      if ("source" in task && now.source !== task.source) faults.push(`forrás: ${say(now.source)}, várt: ${say(task.source)}`);
      if ("ends" in task && !now.source.endsWith(task.ends)) faults.push(`forrás vége: ${say(now.source.slice(-task.ends.length - 20))}, várt: ${say(task.ends)}`);
      if ("shown" in task && now.shown.replace(/^\n+|\n+$/g, "") !== task.shown) faults.push("látszik: " + say(now.shown));
      if ("shownHas" in task && !now.shown.includes(task.shownHas)) faults.push("látszik: " + say(now.shown));
      if ("has" in task && !html.includes(task.has)) faults.push("hiányzik: " + task.has);
      if ("lacks" in task && html.includes(task.lacks)) faults.push("megmaradt: " + task.lacks);
      if (task.differs && now.source === before.source) faults.push("nem változott");
      if ("caretMoved" in task && !((now.caret?.x ?? 0) - (before.caret?.x ?? 0) >= task.caretMoved)) faults.push(`a kurzor nem mozdult: ${say(before.caret)} → ${say(now.caret)}`);
      if ("lines" in task && now.height < 18 * task.lines) faults.push(`nem tördelt: ${now.height} px`);
      if (now.spell) faults.push("helyesírás-ellenőrző");
      tell(!faults.length, `${box} – ${task.name}`, faults); if (faults.length && process.env.TN_LOG) console.log((await js("__mdlog")).join("\n")); await picture(`${box}-${n + 1}`);
    }
    const edited = (await call("state")).source;
    await outside(); await sleep(1200);
    tell(disk(box) === edited, box + " – mentés"); await picture(box + "-vege");
    await io.key("z", ["meta"]); await sleep(1500); tell(disk(box) === original, box + " – visszavonás a szerkesztés után"); await picture(box + "-vissza");
    await io.key("z", ["meta", "shift"]); await sleep(1500); tell(disk(box) === edited, box + " – újra a szerkesztés után");
    await outside(); await sleep(400);
  }
} finally { await chrome.close(); }
console.log("hibás: " + failed);
process.exit(failed ? 1 : 0);
