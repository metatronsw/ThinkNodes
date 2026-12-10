// Érvényesítés élő adaton valódi Chrome-ban (CDP), 2026-12-10. Működési ellenőrzés, nem mérés.
// Lap: `test/json-schema/ervenyesites` (`aru.json` `"$schema": "aru.schema.json"` kulccsal, mellette a sémafájl és egy
// üres struktúra-konténer – ahogy az MCP `add_structure` hagyja). Ellenőrzi: a konténer megnyitáskor magától
// legenerálódik, a sémának nem megfelelő dobozok jelölést (`schema-invalid`) és buboréksúgót kapnak.
// Használat: node Tests/Perf/chrome-schema-validate.mjs   (szerver a 8888-on; TN_SHOTS=mappa: kép is készül)
import {launch, sleep, openEditor, isMain} from "./chrome.mjs";

const SHEET = "test/json-schema/ervenyesites";

export async function run({log = console.log} = {}) {
  const chrome = await launch({width: 1400, height: 900});
  const checks = {};
  try {
    await openEditor(chrome, SHEET, "", 5000);
    const state = () => chrome.js(`JSON.stringify({boxes: document.querySelectorAll("[data-node]").length,
      marked: [...document.querySelectorAll("[data-node].schema-invalid")].map(g => ({id: g.dataset.node,
        label: (g.getAttribute("aria-label") ?? "").slice(0, 30), title: g.querySelector(":scope > title")?.textContent ?? "",
        stroke: getComputedStyle(g.querySelector(".node-surface") ?? g).strokeDasharray}))})`).then(JSON.parse);
    let seen = await state();
    for (let i = 0; i < 6 && !seen.marked.length; i++) { await sleep(1000); seen = await state(); }
    checks.generated = seen.boxes > 3;
    checks.marked = seen.marked.length;
    const reason = name => seen.marked.find(item => item.label.includes(name))?.title ?? "";
    checks.missingOnContainer = /hiányzik: id/.test(seen.marked.find(item => item.id === "c-data")?.title ?? "");
    checks.name = /legalább 2 karakter/.test(reason("name"));
    checks.price = /legalább 0/.test(reason("price"));
    checks.kind = /csak ezek egyike/.test(reason("kind"));
    checks.box = /hiányzik: h/.test(reason("box"));
    checks.dashed = seen.marked.every(item => item.stroke && item.stroke !== "none");
    checks.schemaNamed = seen.marked.every(item => item.title.includes("aru.schema.json"));
    if (process.env.TN_SHOTS) {
      const {writeFileSync, mkdirSync} = await import("node:fs");
      mkdirSync(process.env.TN_SHOTS, {recursive: true});
      const shot = await chrome.send("Page.captureScreenshot", {format: "png"});
      writeFileSync(process.env.TN_SHOTS + "/schema-validate.png", Buffer.from(shot.result.data, "base64"));
    }
    log(JSON.stringify({checks, marked: seen.marked.map(item => item.label + ": " + item.title.slice(0, 90))}, null, 1));
  } finally { await chrome.close(); }
  return checks;
}

if (isMain(import.meta)) run().then(checks => process.exit(Object.values(checks).every(Boolean) ? 0 : 1));
