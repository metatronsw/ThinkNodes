// A .md külön ablakának színezett forrásszerkesztője valódi Chrome-ban (CDP), 2026-12-07. Működési ellenőrzés, nem mérés.
// Lap: `test/md-ablak/szerkeszto`, doboz `nagy-md` (`nagy.md`, ~2000 sor). Ellenőrzi: a forrás színezve, soronként
// (`span.code-line`) jelenik meg; gépelés, Enter, Ctrl+S mentés (a fájl a lemezen is változik), visszavonás (Ctrl+Z)
// és újramentés (a fájl visszaáll). A leütésenkénti idő (az első leütés nélkül) tájékoztató: a bevitel feldolgozása az oldalon belül.
// Használat: node Tests/Perf/chrome-md-window.mjs   (szerver a 8888-on)
import {readFileSync} from "node:fs";
import {launch, sleep, input, editorURL, isMain} from "./chrome.mjs";

const FILE = new URL("../../../projects/test/md-ablak/nagy.md", import.meta.url).pathname;
const EDITOR = ".md-window-source.source-editor";

export async function run({log = console.log} = {}) {
  const original = readFileSync(FILE, "utf8");
  const chrome = await launch({width: 1400, height: 900});
  const io = input(chrome), checks = {};
  const state = () => chrome.js(`(() => { const el = document.querySelector(${JSON.stringify(EDITOR)}); if (!el) return null;
    return {editable: el.contentEditable, lines: el.querySelectorAll(":scope > .code-line").length, coloured: el.querySelectorAll("[class^='hl-']").length,
      first: el.value.split("\\n")[0], length: el.value.length, status: document.querySelector(".text-editor-status")?.textContent ?? "",
      firstLine: el.querySelector(".code-line")?.innerHTML ?? ""}; })()`);
  try {
    await chrome.open(editorURL("test/md-ablak/szerkeszto", "md=nagy-md"));
    await sleep(3000);
    const start = await state();
    checks.loaded = !!start && start.editable !== "false" && start.length > 0;
    checks.lineCount = start?.lines === original.replace(/\n$/, "").split("\n").length + 1 || start?.lines === original.split("\n").length;
    checks.coloured = (start?.coloured ?? 0) > 500;
    // A kurzor az első sor végére (a címsor után), majd gépelés.
    // A leütés ideje az oldalon belül: a `beforeinput`-tól a szerkesztő `input` eseményéig (a kurzor visszatételével együtt).
    await chrome.js(`(() => { const el = document.querySelector(${JSON.stringify(EDITOR)}); window.__keys = [];
      el.addEventListener("beforeinput", () => { window.__k0 = performance.now(); }, true);
      el.addEventListener("input", () => { window.__keys.push(performance.now() - window.__k0); });
      el.focus(); el.setSelectionRange(el.value.indexOf("\\n")); return 1; })()`);
    const typed = " próba";
    for (const letter of typed) { await chrome.send("Input.insertText", {text: letter}); await sleep(40); }
    // Enter szöveggel (a `\r` hozza a sortörés bevitelét, mint a valódi billentyű).
    await chrome.send("Input.dispatchKeyEvent", {type: "keyDown", key: "Enter", code: "Enter", windowsVirtualKeyCode: 13, text: "\r"});
    await chrome.send("Input.dispatchKeyEvent", {type: "keyUp", key: "Enter", code: "Enter", windowsVirtualKeyCode: 13});
    await sleep(400);
    const keys = await chrome.js("window.__keys");
    const perKey = keys.slice(1).reduce((sum, value) => sum + value, 0) / Math.max(1, keys.length - 1);
    const after = await state();
    checks.typed = after.first === "# Nagy Markdown próba" + typed;
    checks.headingColoured = /hl-/.test(after.firstLine);
    checks.enterAddsLine = after.lines === start.lines + 1;
    checks.perKeyMs = Math.round(perKey);
    // Mentés Ctrl+S-sel: a fájl a lemezen is az új szöveg.
    await io.key("s", ["ctrl"]);
    await sleep(1500);
    const saved = readFileSync(FILE, "utf8");
    checks.saved = saved.startsWith("# Nagy Markdown próba" + typed + "\n\n");
    // Visszavonás a kiinduló szövegig, újramentés: a fájl visszaáll.
    for (let i = 0; i < 6; i++) { await io.key("z", ["ctrl"]); await sleep(80); }
    await sleep(300);
    const undone = await state();
    checks.undo = undone.first === "# Nagy Markdown próba" && undone.lines === start.lines;
    await io.key("s", ["ctrl"]);
    await sleep(1500);
    checks.restored = readFileSync(FILE, "utf8") === original;
    checks.status = (await state()).status;
  } finally { await chrome.close(); }
  const ok = checks.loaded && checks.lineCount && checks.coloured && checks.typed && checks.headingColoured && checks.enterAddsLine
    && checks.saved && checks.undo && checks.restored;
  for (const [key, value] of Object.entries(checks)) log(key.padEnd(18), JSON.stringify(value));
  log("\nEredmény: " + (ok ? "MEGFELELT" : "NEM FELELT MEG"));
  return {checks, ok};
}

if (isMain(import.meta)) {
  const {ok} = await run();
  process.exit(ok ? 0 : 1);
}
