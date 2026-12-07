// JSON Schema séma-nézete a struktúra-konténerben valódi Chrome-ban (CDP), 2026-12-07. Működési ellenőrzés, nem mérés.
// Lap: `test/json-schema/sema` (`ember.schema.json`, bekötött konténer `structure.kind: "schema"`). A konténer kijelölése
// után ellenőrzi (a konténer a forrásból magától épül fel) a dobozokat (név, típus, szabálysor), a kötelező / elhagyható
// kitöltést, az enum-konténert és a `$ref` nyilat, valamint a „Séma-nézet” kapcsolót.
// Használat: node Tests/Perf/chrome-schema.mjs   (szerver a 8888-on)
import {launch, sleep, input, openEditor, focusNode, isMain} from "./chrome.mjs";

const SHEET = "test/json-schema/sema";

export async function run({log = console.log} = {}) {
  const chrome = await launch({width: 1400, height: 900});
  const io = input(chrome), checks = {};
  const buttonAt = pattern => chrome.js(`(() => { const re = new RegExp(${JSON.stringify(pattern)});
    const b = [...document.querySelectorAll("button, [role=button]")].find(el => re.test((el.getAttribute("aria-label") ?? "") + " " + (el.title ?? "") + " " + el.textContent) && el.getBoundingClientRect().width > 0);
    if (!b) return null; const r = b.getBoundingClientRect(); return {x: r.left + r.width / 2, y: r.top + r.height / 2, pressed: b.getAttribute("aria-pressed")}; })()`);
  const boxes = () => chrome.js(`JSON.stringify([...document.querySelectorAll("[data-node]")].map(g => ({id: g.dataset.node,
    text: g.textContent.replace(/\\s+/g, " ").trim().slice(0, 80)})))`).then(JSON.parse);
  try {
    await openEditor(chrome, SHEET, "", 3500);
    const at = await focusNode(chrome, io, "c-schema", 1);
    checks.container = !!at;
    if (at) {
      await io.click(at.x - at.w / 2 + 4, at.y - at.h / 2 + 4);
      await sleep(800);
      const regenerate = await buttonAt("Újragenerálás a forrásból");
      checks.regenerateButton = !!regenerate;
      if (regenerate) { await io.click(regenerate.x, regenerate.y); await sleep(1500); }
      const toggle = await buttonAt("Séma-nézet");
      checks.schemaToggle = toggle?.pressed;
    }
    const list = await boxes();
    const text = list.map(item => item.text).join(" | ");
    checks.boxes = list.length;
    // A doboz szövege (típus, szabálysor) és a neve: a felirat sorrendje a rajzolásé, ezért mindkét sorrendet elfogadja.
    const has = (name, value) => list.some(item => item.text.includes(name) && item.text.includes(value));
    checks.types = has("name", "string") && has("age", "integer") && has("age", "0..150") && has("email", "string?") && has("tags", "[string]?");
    checks.enum = /"admin"/.test(text) && /"guest"/.test(text);
    checks.refEdge = await chrome.js(`[...document.querySelectorAll("[data-edge]")].length`);
    if (process.env.TN_SHOTS) {
      const {writeFileSync, mkdirSync} = await import("node:fs");
      mkdirSync(process.env.TN_SHOTS, {recursive: true});
      writeFileSync(process.env.TN_SHOTS + "/schema.png", Buffer.from((await chrome.send("Page.captureScreenshot", {format: "png"})).result.data, "base64"));
    }
    log("dobozok: " + text.slice(0, 600));
  } finally { await chrome.close(); }
  const ok = checks.container && checks.types && checks.enum && checks.refEdge >= 2;
  for (const [key, value] of Object.entries(checks)) log(key.padEnd(18), JSON.stringify(value));
  log("\nEredmény: " + (ok ? "MEGFELELT" : "NEM FELELT MEG"));
  return {checks, ok};
}

if (isMain(import.meta)) {
  const {ok} = await run();
  process.exit(ok ? 0 : 1);
}
