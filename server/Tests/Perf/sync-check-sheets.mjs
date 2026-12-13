// Szinkronellenőrzés a valódi lapokon (docs/szinkron-modositasok-plan.md, 8. fázis): a két kódoló (Swift a szerveren,
// JS a kliensen) ugyanazt a lapkódot adja-e. A helyi adatmappa minden lapját megnyitja egy virtuális résztvevő
// (böngésző nélkül), elküldi a letöltött lap kódját, és a szerver ítéletét kéri. Nem módosít semmit.
// Használat: node Tests/Perf/sync-check-sheets.mjs [MAPPA=test]     (a projects alatti projekt vagy mappa)
//   Futó tesztmódú szerver kell (TN_BASE, alapból http://localhost:8888).
import {readdirSync} from "node:fs";
import {VirtualClient} from "./virtual-client.mjs";

const base = process.env.TN_BASE ?? "http://localhost:8888";
const root = new URL("../../../projects/", import.meta.url), start = process.argv[2] ?? "test";
const sheets = [];
(function walk(folder) {
  for (const entry of readdirSync(new URL(folder + "/", root), {withFileTypes: true})) {
    if (entry.name.startsWith(".")) continue;
    if (entry.isDirectory() && !entry.name.endsWith(".web")) walk(folder + "/" + entry.name);
    else if (entry.isFile() && entry.name.endsWith(".thnode")) sheets.push(folder + "/" + entry.name.slice(0, -".thnode".length));
  }
})(start);
sheets.sort();
const tally = {synced: 0, drift: 0, unknown: 0, skipped: 0};
let objects = 0;
for (const sheet of sheets) {
  const client = new VirtualClient(base, sheet);
  try {
    await client.open();
    const verdict = await client.verify();
    tally[verdict]++;
    objects += client.baseline.nodes.length + client.baseline.edges.length;
    if (verdict !== "synced") console.log(`${verdict === "drift" ? "✗ ELTÉR" : "? nincs ítélet"}  ${sheet}  (${client.baseline.nodes.length} doboz, ${client.baseline.edges.length} vonal)` +
      (client.lastHealed ? "  " + JSON.stringify(client.lastHealed) : ""));
  } catch (error) {
    tally.skipped++;
    console.log("– kihagyva  " + sheet + ": " + error.message);
  } finally { await client.close(); }
}
console.log(`${sheets.length} lap (${objects} doboz és vonal): ${tally.synced} egyezik, ${tally.drift} eltér, ${tally.unknown} ítélet nélkül, ${tally.skipped} kihagyva`);
process.exit(tally.drift ? 1 : 0);
