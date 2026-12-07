// Két Chrome ugyanazon a lapon: húzás, a másik felhasználó húzása, visszavonás, újra, és mindkét oldalon a dobozok helye.
// Használat: node Tests/Perf/chrome-undo-peer.mjs [LAP=p1000]   (a mérő-adatmappa p1000-es lapján; a lap a végén visszaáll)
import {launch, sleep, input, openEditor} from "./chrome.mjs";
process.env.TN_MULTI = "1";
const sheet = process.argv[2] ?? "p1000";
const A = await launch(), B = await launch();
let failures = 0;
const check = (label, ok, detail = "") => { console.log((ok ? "  ✓ " : "  ✗ ") + label + (detail ? " — " + detail : "")); if (!ok) failures++; };
try {
  const ia = input(A), ib = input(B);
  await openEditor(A, sheet, "", 3000); await openEditor(B, sheet, "", 3000);
  const pos = (c, id) => c.js(`document.querySelector('g.node[data-node="${id}"]')?.getAttribute("transform") ?? null`);
  const boxes = (await A.js("__perf.nodes('box', 12)")).slice(4, 8);
  const [x, y] = [boxes[1], boxes[2]];
  const bBoxes = await B.js("__perf.nodes('box', 40)");
  const yB = bBoxes.find(n => n.id === y.id);
  const x0 = await pos(A, x.id), y0 = await pos(A, y.id);
  check("kiinduló állapot egyezik", x0 === await pos(B, x.id) && y0 === await pos(B, y.id), x0 + " / " + y0);
  await ia.click(boxes[0].x, boxes[0].y); await sleep(800);
  await ia.drag([[x.x, x.y], [x.x + 120, x.y + 80]], 12); await sleep(2000);
  const x1 = await pos(A, x.id);
  check("A húzása után B-n is az új hely", x1 !== x0 && x1 === await pos(B, x.id), x1);
  if (yB) { await ib.drag([[yB.x, yB.y], [yB.x - 90, yB.y + 60]], 12); await sleep(2000); }
  const y1 = await pos(B, y.id);
  check("B húzása után A-n is az új hely", !yB || (y1 !== y0 && y1 === await pos(A, y.id)), String(y1));
  await ia.down("Control"); await sleep(200); await ia.key("z", ["ctrl"]); await sleep(200); await ia.up("Control"); await sleep(2000);
  check("A visszavonása: A-n az eredeti hely", await pos(A, x.id) === x0, await pos(A, x.id));
  check("A visszavonása: B-n is az eredeti hely", await pos(B, x.id) === x0, await pos(B, x.id));
  check("B húzása megmaradt mindkét oldalon", await pos(A, y.id) === y1 && await pos(B, y.id) === y1);
  await ia.down("Control"); await sleep(200); await ia.key("y", ["ctrl"]); await sleep(200); await ia.up("Control"); await sleep(2000);
  check("A újra: mindkét oldalon az új hely", await pos(A, x.id) === x1 && await pos(B, x.id) === x1, await pos(A, x.id) + " / " + await pos(B, x.id));
  await ia.down("Control"); await sleep(200); await ia.key("z", ["ctrl"]); await sleep(200); await ia.up("Control"); await sleep(1500);
  if (yB) { await ib.down("Control"); await sleep(200); await ib.key("z", ["ctrl"]); await sleep(200); await ib.up("Control"); await sleep(2000); }
  check("mindkét visszavonás után az eredeti állapot", await pos(A, x.id) === x0 && await pos(B, x.id) === x0 && await pos(A, y.id) === y0 && await pos(B, y.id) === y0);
  // Újratöltés után a szerver állapota is ugyanez.
  await openEditor(B, sheet, "", 3000);
  check("újratöltve (szerver) is az eredeti", await pos(B, x.id) === x0 && await pos(B, y.id) === y0);
} catch (e) { console.log("HIBA", e.stack); failures++; } finally { await A.close(); await B.close(); }
console.log(failures ? failures + " hiba" : "Rendben.");
process.exit(failures ? 1 : 0);
