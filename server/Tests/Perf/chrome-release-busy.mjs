// Közös fájl lomtárba tétele és .web átnevezése, miközben a másik lapon valaki kijelölve tartja az érintett dobozt –
// két valódi Chrome-mal (CDP). A próbamappa (`test/ketszerkeszto`) minden futáskor újraíródik: két lap (`a`, `b`)
// ugyanarra a jegyzetfájlra és .web oldalra mutat. A „B” böngésző a `b` lapon kijelöli a dobozt, az „A” az `a` lapról
// lomtárba teszi a fájlt („üres doboz lesz”), illetve átnevezi a .web oldalt (ugyanazokkal a kérésekkel, mint a szerkesztő).
// Elvárás: a kijelölt doboz kimarad, és a válasz megnevezi a lapot (a szerkesztő ezt jelzi).
// Használat: node Tests/Perf/chrome-release-busy.mjs
import {mkdirSync, rmSync, writeFileSync, readFileSync} from "node:fs";
import {join} from "node:path";
import {launch, sleep, input, openEditor, focusNode, isMain} from "./chrome.mjs";

const FOLDER = new URL("../../../projects/test/ketszerkeszto/", import.meta.url).pathname;
const ASSET = "file-5e1a7c00-0000-4000-8000-00000000ab01";

function fixture() {
  rmSync(FOLDER, {recursive: true, force: true});
  mkdirSync(join(FOLDER, "oldal.web"), {recursive: true});
  writeFileSync(join(FOLDER, "oldal.web", "index.html"), "<!doctype html><title>Oldal</title><h1>Közös oldal</h1>");
  writeFileSync(join(FOLDER, "kozos.md"), "# Közös jegyzet\n\nKét lap mutat rá.\n");
  writeFileSync(join(FOLDER, ".settings.json"), JSON.stringify({title: "Két szerkesztő", mediaFiles: {[ASSET]: "kozos.md"}}, null, 1));
  const sheet = (title, prefix) => ({schemaVersion: 3, revision: 1, title, edges: [], nodes: [
    {id: prefix + "f", type: "text", file: {asset: ASSET, filename: "kozos.md"}, pos: {x: -260, y: 0}, w: 320, h: 200, shape: "rounded", fill: 2, textCol: 1, fontSz: 13, align: "center", text: ""},
    {id: prefix + "w", type: "box", link: {kind: "web", target: "ketszerkeszto/oldal.web"}, pos: {x: 260, y: 0}, w: 320, h: 200, shape: "rectangle", fill: 8, textCol: 1, fontSz: 16, align: "center", text: "Oldal"},
  ]});
  writeFileSync(join(FOLDER, "a.thnode"), JSON.stringify(sheet("A lap", "a"), null, 2));
  writeFileSync(join(FOLDER, "b.thnode"), JSON.stringify(sheet("B lap", "b"), null, 2));
}

const post = (chrome, url, body) => chrome.js(`fetch(${JSON.stringify(url)}, {method: "POST", headers: {"Content-Type": "application/json",
  "X-CSRF-Token": document.querySelector("[data-csrf]").dataset.csrf}, body: ${JSON.stringify(JSON.stringify(body))}})
  .then(async r => ({status: r.status, body: await r.text()}))`);

export async function run() {
  fixture();
  const a = await launch(), b = await launch({width: 1400, height: 900});
  const out = {};
  try {
    await openEditor(b, "test/ketszerkeszto/b");
    await openEditor(a, "test/ketszerkeszto/a");
    const io = input(b);
    const select = async id => {
      const at = await focusNode(b, io, id, .6);
      await io.click(at.x, at.y - at.h / 2 + 6); await sleep(900);
      return b.js(`!!document.querySelector('[data-node="${id}"].own-selected')`);
    };
    // 1. Lomtárba tétel („üres doboz lesz”), miközben B kijelölve tartja a saját fájldobozát.
    out["release.selected"] = await select("bf");
    const release = await post(a, "/api/release/test/ketszerkeszto/a", {id: "af", mode: "unlink"});
    out["release.status"] = release.status;
    out["release.response"] = release.body;
    await sleep(800);
    const bAfter = JSON.parse(readFileSync(join(FOLDER, "b.thnode"), "utf8"));
    out["release.bKept"] = bAfter.nodes.find(n => n.id === "bf")?.type === "text";
    // 2. .web átnevezése, miközben B kijelölve tartja a saját .web dobozát.
    await b.js("document.activeElement?.blur?.(), 1");
    await input(b).key("Escape"); await sleep(400);
    out["rename.selected"] = await select("bw");
    const rename = await post(a, "/api/web-rename/test/ketszerkeszto/a", {reference: "ketszerkeszto/oldal.web", name: "uj-oldal"});
    out["rename.status"] = rename.status;
    out["rename.response"] = rename.body;
    await sleep(800);
    const bRenamed = JSON.parse(readFileSync(join(FOLDER, "b.thnode"), "utf8"));
    out["rename.bTarget"] = bRenamed.nodes.find(n => n.id === "bw")?.link?.target;
    out["rename.bVisibleProblem"] = await b.js("document.querySelector('.problem, [role=alert]')?.textContent ?? ''");
    return out;
  } finally {
    await b.close();
    await a.close();
  }
}

if (isMain(import.meta)) {
  try { for (const [k, v] of Object.entries(await run())) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
