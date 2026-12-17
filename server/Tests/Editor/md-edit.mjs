// A .md doboz szerkesztési szabályai (Public/md-edit.js) és a formázott nézet összeszövése (Public/md-weave.js).
// Futtatás: node Tests/Editor/md-edit.mjs
import {strict as assert} from "node:assert";
import {backspace, deleteForward, enter, insertionPoint, linePrefix, placeholderAt, remove, step, inFence} from "../../Public/md-edit.js";
import {weave, weaveAt, withPlaceholder} from "../../Public/md-weave.js";

// Próbaforrás: `|` a kurzor; a darabok egyszerű nézetmodellből (a szerver HTML-je helyett).
function model(source) {
  const at = source.indexOf("¦"), text = source.replace("¦", ""), parts = [];
  let ids = 0, pre = false, block = 0;
  const push = (start, end, hidden, tag, inline = []) => { if (end > start) parts.push({start, end, hidden, tag, block, inline}); };
  let start = 0;
  for (const line of text.split("\n")) {
    const end = start + line.length, fence = /^```/.test(line);
    if (fence) { if (!pre) block = ++ids; pre = !pre; push(start, end, true, "pre"); push(end, end + 1, true, "pre"); start = end + 1; continue; }
    if (pre) { push(start, end + 1, false, "pre"); start = end + 1; continue; }
    if (!line.trim() || /^---$/.test(line)) { push(start, end + 1, true, "p"); start = end + 1; continue; }
    block = ++ids;
    if (line[0] === "|" && /\n\|[ :|-]*-[ :|-]*(\n|$)/.test(text)) {
      if (/^[|\s:-]+$/.test(line) && line.includes("-")) { push(start, end + 1, true, "td"); start = end + 1; continue; }
      let from = start;
      for (const found of line.matchAll(/[^|\s][^|]*?(?=\s*\|)/g)) { push(from, start + found.index, true, "td"); block = ++ids; push(start + found.index, from = start + found.index + found[0].length, false, "td"); }
      push(from, end + 1, true, "td"); start = end + 1; continue;
    }
    const prefix = linePrefix(text, start).end, tag = /^#/.test(line) ? "h1" : /^\s*([-*+]|\d+\.)/.test(line) ? "li" : "p";
    push(start, prefix, true, tag);
    let from = prefix;
    for (const found of text.slice(prefix, end).matchAll(/\*\*([^*]+)\*\*/g)) {
      const open = prefix + found.index, id = ++ids + 1000;
      push(from, open, false, tag);
      push(open, open + 2, true, tag, [{id, name: "strong"}]); push(open + 2, open + 2 + found[1].length, false, tag, [{id, name: "strong"}]);
      push(open + 2 + found[1].length, from = open + found[0].length, true, tag, [{id, name: "strong"}]);
    }
    push(from, end, false, tag); push(end, end + 1, true, tag);
    start = end + 1;
  }
  return {text, at, parts};
}
const apply = (text, change) => { const next = text.slice(0, change.from) + change.insert + text.slice(change.to); return next.slice(0, change.caret) + "¦" + next.slice(change.caret); };
let passed = 0;
function expect(name, action, source, wanted) {
  const {text, at, parts} = model(source), change = action(text, parts, at);
  assert.equal(change ? apply(text, change) : null, wanted, name + ": " + JSON.stringify(source));
  passed++;
}
const soft = (text, parts, at) => enter(text, parts, at, true);

// Enter
expect("új bekezdés", enter, "alma¦", "alma\n\n¦");
expect("kettévágás", enter, "alma¦ körte", "alma\n\n¦körte");
expect("két bekezdés között", enter, "alma¦\n\nkörte", "alma\n\n¦\n\nkörte");
expect("üres bekezdésben nincs teendő", enter, "alma\n\n¦", null);
expect("a bekezdés elején", enter, "¦alma", "¦\n\nalma");
expect("címsor után", enter, "# alma¦", "# alma\n\n¦");
expect("listaelem", enter, "- alma¦", "- alma\n- ¦");
expect("számozott", enter, "9. alma¦", "9. alma\n10. ¦");
expect("teendő", enter, "- [x] alma¦", "- [x] alma\n- [ ] ¦");
expect("listaelem kettévágva", enter, "- al¦ma\n- b", "- al\n- ¦ma\n- b");
expect("üres elem: a lista vége", enter, "- alma\n- ¦", "- alma\n\n¦");
expect("üres beágyazott elem: kijjebb", enter, "1. a\n   - b\n   - ¦", "1. a\n   - b\n2. ¦");
expect("idézet", enter, "> alma¦", "> alma\n>\n> ¦");
expect("üres idézet: vége", enter, "> alma\n>\n> ¦", "> alma\n\n¦");
expect("félkövér közepén", enter, "**al¦ma**", "**al**\n\n**¦ma**");
expect("félkövér végén", enter, "a **alma¦**", "a **alma**\n\n¦");
expect("kód", enter, "```\n  a¦\n```", "```\n  a\n  ¦\n```");
expect("kód vége: kilépés", enter, "```\na\n¦\n```", "```\na\n```\n\n¦");
expect("kerítés", enter, "```swift¦", "```swift\n¦\n```");
expect("táblázat születik", enter, "| A | B |¦", "| A | B |\n| --- | --- |\n| ¦ |  |");
expect("táblázat új sora", enter, "| A | B |\n|---|---|\n| a¦ | b |", "| A | B |\n|---|---|\n| a | b |\n| ¦ |  |");
expect("sortörés", soft, "alma¦ körte", "alma  \n¦ körte");
expect("sortörés listában", soft, "- alma¦", "- alma  \n  ¦");

// Backspace
expect("betű", backspace, "almá¦k", "alm¦k");
expect("helyettesítő pár", backspace, "a😀¦", "a¦");
expect("új üres bekezdés", backspace, "alma\n\n¦", "alma¦");
expect("bekezdések összevonása", backspace, "alma\n\n\n¦körte", "alma¦körte");
expect("címsorhoz fűzés", backspace, "# alma\n\n¦körte", "# alma¦körte");
expect("üres bekezdés köztük", backspace, "alma\n\n¦\n\nkörte", "alma¦\n\nkörte");
expect("címsor jele", backspace, "# ¦alma", "¦alma");
expect("listaelem jele", backspace, "- a\n- ¦b", "- a\n\n¦b");
expect("első listaelem jele", backspace, "- ¦b", "¦b");
expect("vízszintes vonal", backspace, "alma\n\n---\n\n¦körte", "alma\n\n\n¦körte");
expect("félkövér után a betű", backspace, "**alma**¦ x", "**alm**¦ x");
expect("félkövér utolsó betűje", backspace, "x **a¦** y", "x ¦ y");
expect("cella elején semmi", backspace, "| a | ¦b |\n|---|---|", null);
expect("kódblokk elején semmi", backspace, "x\n\n```\n¦a\n```", null);

// Delete
expect("következő betű", deleteForward, "al¦ma", "al¦a");
expect("következő bekezdés", deleteForward, "alma¦\n\nkörte", "alma¦körte");
expect("következő listaelem", deleteForward, "- a¦\n- b", "- a¦b");

// Kijelölés törlése
const range = (from, to) => (text, parts) => remove(text, parts, text.indexOf(from), text.indexOf(to) + to.length);
expect("bekezdéseken át", range("ma", "kör"), "alma\n\nkörte", "al¦te");
expect("félkövér szó egészben", range("alma", "alma"), "x **alma** y", "x ¦ y");
expect("félkövér fele", range("x", "al"), "x **alma** y", "¦**ma** y");
expect("minden", range("x", "y"), "# x **alma** y", "¦");
expect("listaelem szövege", range("b", "b"), "- a\n- b\n- c", "- a\n- ¦\n- c");
expect("cellákon át", range("a", "b"), "| a | b |\n|---|---|\n\nz", "| ¦ |  |\n|---|---|\n\nz");

// Kurzor
const move = (source, right) => { const {text, at, parts} = model(source), next = step(text, parts, at, right); passed++; return text.slice(0, next) + "¦" + text.slice(next); };
assert.equal(move("alma¦\n\n# körte", true), "alma\n\n# ¦körte");
assert.equal(move("alma\n\n# ¦körte", false), "alma¦\n\n# körte");
assert.equal(move("x **al¦ma**", true), "x **alm¦a**");
assert.equal(move("a😀¦", false), "a¦😀");

// Szóköz a kiemelés szélén
const space = source => { const {text, at, parts} = model(source), to = insertionPoint(text, parts, at, " "); passed++; return text.slice(0, to) + "¦" + text.slice(to); };
assert.equal(space("**alma¦**"), "**alma**¦");
assert.equal(space("**al¦ma**"), "**al¦ma**");

// Helyőrző
for (const [source, wanted] of [["alma ¦", 5], ["alma¦", null], ["alma\n\n¦", 6], ["- ¦", 2], ["-¦", 1], ["```sw¦", 0], ["```\n¦\n```", null], ["| ¦ |  |", 2], ["", 0], ["al¦ ma", null], ["---¦", 3]]) {
  const text = source.replace("¦", "");
  assert.equal(placeholderAt(text, Math.max(0, source.indexOf("¦"))), wanted, JSON.stringify(source)); passed++;
}
assert.equal(inFence("```\na\n```\nb", 10), false); passed++;

// Összeszövés: a szerver HTML-je a forrással
const view = (source, html) => weave(source, html)?.chunks.join("");
assert.equal(view("# a  b", '<h1 data-sourcepos="1:1-1:6">a<span class="md-sp">  </span>b</h1>\n').replace(/<span class="mk[^>]*>[^<]*<\/span>/g, ""), '<h1>a<span class="md-sp">  </span>b</h1>'); passed++;
assert.ok(view("```\n\n```", '<pre data-sourcepos="1:1-3:3"><code>\n</code></pre>\n').includes("<code>\n<")); passed++;
const here = (source, at, html) => weaveAt(source, html(withPlaceholder(source, at)), at);
const blank = here("a\n\n", 3, () => '<p data-sourcepos="1:1-1:1">a</p>\n<p data-sourcepos="3:1-3:3">⁠</p>\n');
assert.ok(blank.chunks[1].includes('<br class="md-here">')); assert.deepEqual(blank.starts, [0, 3]); passed++;
const tail = here("a ", 2, () => '<p data-sourcepos="1:1-1:5">a ⁠</p>\n');
assert.ok(tail.chunks[0].includes('a<span class="md-sp"> </span>')); passed++;
console.log(passed + " ellenőrzés rendben");
