// Két Chrome: doboz törlése, visszavonása (a vonalaival), újra, majd újra visszavonva; mindkét oldalon és újratöltve.
// Használat: node Tests/Perf/chrome-undo-delete.mjs   (p1000; a lap a végén visszaáll)
import {launch, sleep, input, openEditor} from "./chrome.mjs";
process.env.TN_MULTI = "1";
const A = await launch(), B = await launch();
let failures = 0;
const check = (label, ok, detail = "") => { console.log((ok ? "  ✓ " : "  ✗ ") + label + (detail ? " — " + detail : "")); if (!ok) failures++; };
try {
  const ia = input(A);
  await openEditor(A, "p1000", "", 3000); await openEditor(B, "p1000", "", 3000);
  const state = (c, id) => c.js(`(() => { const g = document.querySelector('g.node[data-node="${id}"]'); return g ? g.getAttribute("transform") + " | vonal: " + document.querySelectorAll('[data-edge].wire').length : "nincs | vonal: " + document.querySelectorAll('[data-edge].wire').length; })()`);
  const z = (await A.js("__perf.nodes('box', 12)"))[6];
  const s0 = await state(A, z.id);
  check("kiinduló állapot egyezik", s0 === await state(B, z.id), s0);
  await ia.click(z.x, z.y); await sleep(600);
  for (const type of ["rawKeyDown", "keyUp"]) await A.send("Input.dispatchKeyEvent", {type, key: "Delete", code: "Delete", windowsVirtualKeyCode: 46}); await sleep(2000);
  const sa = await state(A, z.id), sb = await state(B, z.id);
  check("törlés után mindkét oldalon hiányzik", sa.startsWith("nincs") && sa === sb, sa + " / " + sb);
  await ia.down("Control"); await sleep(200); await ia.key("z", ["ctrl"]); await sleep(200); await ia.up("Control"); await sleep(2000);
  check("visszavonás után mindkét oldalon a régi állapot (vonalakkal)", await state(A, z.id) === s0 && await state(B, z.id) === s0, await state(A, z.id) + " / " + await state(B, z.id));
  await ia.down("Control"); await sleep(200); await ia.key("y", ["ctrl"]); await sleep(200); await ia.up("Control"); await sleep(2000);
  check("újra: mindkét oldalon törölve", (await state(A, z.id)).startsWith("nincs") && await state(B, z.id) === await state(A, z.id));
  await ia.down("Control"); await sleep(200); await ia.key("z", ["ctrl"]); await sleep(200); await ia.up("Control"); await sleep(2000);
  await openEditor(B, "p1000", "", 3000);
  check("visszaállítva, újratöltve is", await state(A, z.id) === s0 && await state(B, z.id) === s0);
} catch (e) { console.log("HIBA", e.stack); failures++; } finally { await A.close(); await B.close(); }
console.log(failures ? failures + " hiba" : "Rendben.");
