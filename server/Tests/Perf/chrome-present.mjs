// Előadás folyamatos követése valódi Chrome-ban, két böngészővel (CDP): az előadó „Kötelező követés” módban indítja az
// előadást, majd üres vászonpontból oda-vissza pásztáz (jobb gombbal, mint a vásznon); a követő nézete közben a keretet követi (editor.js applyFollow).
// Mérés a követőn: képkockaidők és a folyamatfa CPU-ja a pásztázás alatt, és hogy a nézete valóban elmozdult-e.
// A lapot egyik böngésző sem módosítja; a végén az előadás leáll.
// Használat: node Tests/Perf/chrome-present.mjs [LAP=test/perf/doboz-1000] [körök=3]
import {launch, sleep, input, openEditor, recorded, metrics, measure, isMain} from "./chrome.mjs";

// A gomb (felirat, cím vagy aria-label alapján) közepe a képernyőn.
const buttonAt = (chrome, pattern) => chrome.js(`(() => {
  const re = new RegExp(${JSON.stringify(pattern)});
  const b = [...document.querySelectorAll("button, [role=button]")].find(el => re.test((el.getAttribute("aria-label") ?? "") + " " + (el.title ?? "") + " " + el.textContent) && el.getBoundingClientRect().width > 0);
  if (!b) return null; const r = b.getBoundingClientRect(); return {x: r.left + r.width / 2, y: r.top + r.height / 2};
})()`);

export async function run(sheet = "test/perf/doboz-1000", rounds = 3) {
  const presenter = await launch(), follower = await launch({width: 1400, height: 900});
  try {
    await openEditor(presenter, sheet);
    await openEditor(follower, sheet);
    const io = input(presenter), out = {};
    const start = await buttonAt(presenter, "^Előadás|Előadás indítása|Prezentáció");
    if (!start) return {"present.skipped": "nincs Előadás gomb"};
    await io.click(start.x, start.y); await sleep(600);
    const forced = await buttonAt(presenter, "Kötelező követés");
    if (!forced) return {"present.skipped": "nincs „Kötelező követés” választás"};
    await io.click(forced.x, forced.y); await sleep(2500);
    const before = await follower.js("__perf.view()");
    const empty = await presenter.js("__perf.emptyPoint()");
    if (!empty) return {"present.skipped": "nincs üres vászonpont az előadónál"};
    // Pásztázás oda-vissza (körönként 2 × 40 lépés, 16 ms-onként), közben a követő rögzít.
    // A követő nézete pásztázás közben, 100 ms-onként mintavételezve (az út oda-vissza tart: a végén a kiinduló nézet).
    let moved = 0, sampling = true;
    const sampler = (async () => {
      while (sampling) {
        const now = await follower.js("__perf.view()");
        moved = Math.max(moved, Math.hypot(now.x - before.x, now.y - before.y));
        await sleep(100);
      }
    })();
    const panning = async () => {
      for (let r = 0; r < rounds; r++) {
        await io.drag([[empty.x, empty.y], [empty.x + 360, empty.y + 200], [empty.x, empty.y]], 40, {button: "right"});
        await sleep(200);
      }
    };
    Object.assign(out, metrics("present.follow", await recorded(follower, panning)));
    sampling = false; await sampler;
    out["present.follow.moved"] = Math.round(moved);
    // CPU a követőn, miközben az előadó tovább pásztáz.
    const cpu = measure(follower, 4);
    await io.drag([[empty.x, empty.y], [empty.x + 300, empty.y - 150], [empty.x, empty.y]], 60, {button: "right"});
    out["present.follow.cpu"] = +(await cpu).total.toFixed(1);
    const stop = await buttonAt(presenter, "Befejezés|Előadás vége|Leállítás");
    if (stop) { await io.click(stop.x, stop.y); await sleep(800); }
    out["present.stopped"] = !!stop;
    return out;
  } finally {
    await follower.close();
    await presenter.close();
  }
}

if (isMain(import.meta)) {
  const [sheet, rounds = "3"] = process.argv.slice(2);
  try { for (const [k, v] of Object.entries(await run(sheet, Number(rounds)))) console.log(k.padEnd(26), v); } catch (error) { console.log("HIBA:", error.message); }
}
