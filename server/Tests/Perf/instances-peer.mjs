// Második felhasználó (valódi Chrome) a példány-próbákhoz: a szabványos bemeneten soronként JSON-parancsot vár, a
// kimenetre soronként JSON-választ ír. A safari-instances.py indítja.
// Parancsok: {cmd: "boxes"} | {cmd: "click", id} | {cmd: "empty"} | {cmd: "write", id, text} | {cmd: "errors"} | {cmd: "quit"}
import {launch, sleep, input, openEditor} from "./chrome.mjs";
import {createInterface} from "node:readline";
process.env.TN_MULTI = "1";
const C = await launch({width: 1500, height: 950});
const io = input(C);
const errors = [];
C.listeners.push(m => {
  if (m.method === "Runtime.exceptionThrown") errors.push(m.params.exceptionDetails?.exception?.description ?? m.params.exceptionDetails?.text);
  if (m.method === "Runtime.consoleAPICalled" && m.params.type === "error") errors.push(m.params.args.map(a => a.value ?? a.description).join(" "));
});
await C.send("Runtime.enable");
await openEditor(C, process.argv[2] ?? "test/peldany", "", 2500);
const boxes = () => C.js(`[...document.querySelectorAll('g[data-node]')].map(g => { const r = (g.querySelector('.node-surface') ?? g).getBoundingClientRect();
  return {id: g.dataset.node, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2), w: Math.round(r.width), h: Math.round(r.height),
    name: g.querySelector('.node-name')?.textContent ?? null, comment: g.querySelector('.node-comment-text')?.textContent ?? null,
    text: g.querySelector('.node-text')?.textContent ?? null}; })`);
const empty = async () => { const p = await C.js("__perf.emptyPoint()"); if (p) { await io.click(p.x, p.y); await sleep(500); } };
const run = {
  boxes,
  errors: async () => errors,
  empty: async () => { await empty(); return true; },
  click: async ({id}) => { const b = (await boxes()).find(b => b.id === id); await io.click(b.x, b.y); await sleep(1200); return true; },
  write: async ({id, text}) => {
    const b = (await boxes()).find(b => b.id === id);
    await io.down("Alt"); await io.click(b.x, b.y, {count: 2}); await io.up("Alt"); await sleep(800);
    await io.key("a", ["ctrl"]); await sleep(100);
    await C.send("Input.insertText", {text}); await sleep(300);
    await io.key("Enter"); await sleep(400); await empty(); await sleep(1200);
    return true;
  },
};
console.log(JSON.stringify({ready: true}));
for await (const line of createInterface({input: process.stdin})) {
  let message; try { message = JSON.parse(line); } catch { continue; }
  if (message.cmd === "quit") break;
  try { console.log(JSON.stringify({result: await run[message.cmd](message)})); }
  catch (e) { console.log(JSON.stringify({error: String(e)})); }
}
await C.close();
process.exit(0);
