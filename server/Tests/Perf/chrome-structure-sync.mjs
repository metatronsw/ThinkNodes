// Struktúra-konténer két szerkesztővel (docs/struktura-kontener-meretezes-plan.md 3. pont): a forrás változását csak a
// változtató kliens szinkronizálja; a lapot csak néző kliens nem generál és nem ment, a dobozokat a mentett munkalappal
// kapja meg. Lap: projects/test/struktura/szinkron (tesztmódú szerver, `run.sh --port:8888 --test`).
// 1. „B” megnyitja a lapot (betöltéskor szinkronizál: első generálás).
// 2. Egy másik kliens („A”, a lapon kívülről, API-val) átírja a forrást és lépteti a fájl változatát a lapon.
// 3. B-nek nem szabad mentenie (a konténer ujjlenyomata a régi marad).
// 4. A megnyitja a lapot: ő generál és ment; B a frissítéssel megkapja az új dobozokat, saját mentés nélkül.
// Használat: node Tests/Perf/chrome-structure-sync.mjs
import {launch, sleep, openEditor, isMain} from "./chrome.mjs";

const SHEET = "test/struktura/szinkron";
const ASSET = "file-5e1a7c00-0000-4000-8000-00000000cc01";

const state = chrome => chrome.js(`fetch("/api/worksheet/${SHEET}").then(r => r.json()).then(d => ({revision: d.revision,
  digest: d.nodes.find(n => n.id === "c-json")?.structure?.digest ?? null,
  boxes: d.nodes.filter(n => n.parent === "c-json").map(n => (n.name ?? "") + "=" + (n.text ?? "")).sort()}))`);

export async function run() {
  const a = await launch({width: 1200, height: 800}), b = await launch({width: 1200, height: 800});
  const out = {}, errors = [], saves = {a: 0, b: 0};
  for (const [name, c] of [["a", a], ["b", b]]) {
    await c.send("Runtime.enable"); await c.send("Network.enable");
    c.listeners.push(m => {
      if (m.method === "Runtime.exceptionThrown") errors.push(name + ": " + m.params.exceptionDetails?.exception?.description?.split("\n")[0]);
      if (m.method === "Network.requestWillBeSent" && m.params.request.method === "PUT" && m.params.request.url.includes("/api/worksheet/" + SHEET)) saves[name]++;
    });
  }
  try {
    // A kiinduló forrás (a lap a fájlra mutat; a változat nélkül).
    await openEditor(a, "test/test");
    const put = (text) => a.js(`fetch("/api/attachment/${SHEET}?name=${ASSET}", {method: "PUT",
      headers: {"X-CSRF-Token": document.querySelector("#editor").dataset.csrf, "Content-Type": "text/plain; charset=utf-8"}, body: ${JSON.stringify(text)}}).then(r => r.status)`);
    out.reset = await put('{\n  "név": "első",\n  "szám": 1\n}\n');

    await openEditor(b, SHEET, "", 5000);
    out.afterOpen = await state(b);
    out.savesAfterOpen = {...saves};

    // A (kívülről): új forrás, és a lapon a fájl változata eggyel nő (mint a kódszerkesztő mentése után).
    out.put = await put('{\n  "név": "második",\n  "szám": 2,\n  "új": true\n}\n');
    out.bump = await a.js(`(async () => {
      const csrf = document.querySelector("#editor").dataset.csrf;
      const d = await (await fetch("/api/worksheet/${SHEET}")).json();
      const f = d.nodes.find(n => n.id === "f-json"); f.file.rev = (f.file.rev ?? 0) + 1;
      const r = await fetch("/api/worksheet/${SHEET}", {method: "PUT", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf, "If-Match": '"' + d.revision + '"'}, body: JSON.stringify(d)});
      return r.status;
    })()`);
    const before = {...saves};
    await sleep(4000);
    out.afterRemote = await state(b);
    out.bSavedOnRemote = saves.b - before.b;

    // A megnyitja a lapot: ő szinkronizál.
    const beforeA = {...saves};
    await openEditor(a, SHEET, "", 6000);
    out.afterA = await state(b);
    out.savesOnAOpen = {a: saves.a - beforeA.a, b: saves.b - beforeA.b};
    out.bSees = await b.js(`[...document.querySelectorAll("[data-node]")].map(g => g.dataset.node).length`);
  } finally {
    await a.close(); await b.close();
  }
  out.errors = errors;
  return out;
}

if (isMain(import.meta)) console.log(JSON.stringify(await run(), null, 1));
