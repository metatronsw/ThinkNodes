// A közös szerkesztés rögzített méréskészlete (docs/szinkron-meresek-plan.md): minden fázis után ugyanaz a három futás,
// hogy az eredmények összevethetők legyenek. A próbalapokat futás előtt visszaállítja (test/perf → test/szinkron), a
// terhelést a node-collab-load.mjs adja. A szerver tesztmódban fusson a 8888-on (`run.sh --debug --port:8888 --test`).
// Kimenet: egy Markdown-táblázat a naplóba másoláshoz.
//   node Tests/Perf/sync-measure.mjs [CÍMKE] [--full | --upload-full]
//     --full: a kliens a régi úton (teljes lap fel és le); --upload-full: csak a feltöltés teljes (a 2. fázis állapota)
import {execFile} from "node:child_process";
import {copyFileSync, mkdirSync} from "node:fs";
import {fileURLToPath} from "node:url";

const here = path => fileURLToPath(new URL(path, import.meta.url));
const args = process.argv.slice(2), full = args.includes("--full"), uploadFull = args.includes("--upload-full"), label = args.find(arg => !arg.startsWith("--")) ?? "mérés";
const scenarios = [
  {name: "A: 5 résztvevő, 300 doboz", sheet: "doboz-300", args: ["5", "15"]},
  {name: "B: ugyanaz rossz hálózaton", sheet: "doboz-300", args: ["5", "20", "--lag=80,40", "--stall=4000,2000", "--drop=3000"]},
  {name: "C: 10 résztvevő, 1000 doboz", sheet: "doboz-1000", args: ["10", "15"]},
];
const run = scenario => new Promise(resolve => {
  mkdirSync(here("../../../projects/test/szinkron/"), {recursive: true});
  copyFileSync(here("../../../projects/test/perf/" + scenario.sheet + ".thnode"), here("../../../projects/test/szinkron/" + scenario.sheet + ".thnode"));
  execFile(process.execPath, [here("./node-collab-load.mjs"), "test/szinkron/" + scenario.sheet, ...scenario.args, "--seed=1", "--json", ...(full ? ["--full"] : []), ...(uploadFull ? ["--upload-full"] : [])],
    {maxBuffer: 1 << 24}, (error, stdout, stderr) => {
      const line = stdout.split("\n").find(text => text.startsWith("JSON "));
      resolve(line ? JSON.parse(line.slice(5)) : {error: (stderr || stdout || String(error)).trim().split("\n").at(-1)});
    });
});
const sum = table => Object.values(table ?? {}).reduce((a, b) => a + b, 0);
const kb = value => (value / 1024).toFixed(0);
const both = (result, kind) => (result.sent[kind] ?? 0) + (result.received[kind] ?? 0);
const rows = [
  ["mentett mozdulat", r => r.moves],
  ["összes forgalom / mozdulat (KB)", r => r.moves ? ((sum(r.sent) + sum(r.received)) / 1024 / r.moves).toFixed(1) : "–"],
  ["összes forgalom fel / le (KB)", r => kb(sum(r.sent)) + " / " + kb(sum(r.received))],
  ["teljes lap letöltése (db, KB)", r => (r.count["lap letöltése"] ?? 0) + " db, " + kb(both(r, "lap letöltése"))],
  ["mentés (db, KB fel + le)", r => (r.count["mentés"] ?? 0) + " db, " + kb(both(r, "mentés"))],
  ["különbség a WebSocketen (db, KB)", r => (r.count["WebSocket: különbség"] ?? 0) + " db, " + kb(both(r, "WebSocket: különbség"))],
  ["foglalás a WebSocketen (db, KB)", r => (r.count["WebSocket: foglalás"] ?? 0) + " db, " + kb(both(r, "WebSocket: foglalás"))],
  ["pótlás a naplóból (db, KB)", r => (r.count["pótlás"] ?? 0) + " db, " + kb(both(r, "pótlás"))],
  ["jelenléti kérés (db, KB)", r => (r.count["jelenlét"] ?? 0) + " db, " + kb(both(r, "jelenlét"))],
  ["sorszám-ütközés (412)", r => r.count["sorszám-ütközés (412)"] ?? 0],
  ["elutasított / feladott mentés", r => (r.count["elutasított objektum"] ?? 0) + " / " + (r.count["feladott mentés"] ?? 0)],
  ["kijelölés körútja: átlag / 95% (ms)", r => r.select.count ? r.select.avg + " / " + r.select.p95 : "–"],
  ["mentés körútja: átlag / 95% (ms)", r => r.save.count ? r.save.avg + " / " + r.save.p95 : "–"],
  ["konvergencia", r => r.converged ? "rendben" : "ELTÉRÉS"],
  ["szinkronellenőrzés (a szerver ítélete)", r => r.verified == null ? "–" : r.drifted ? "ELTÉRÉS: " + r.drifted : r.verified + " / " + r.clients + " egyezik"],
];
const results = [];
for (const scenario of scenarios) results.push(await run(scenario));
console.log(`### ${label}\n`);
console.log("| | " + scenarios.map(s => s.name).join(" | ") + " |");
console.log("|---|" + scenarios.map(() => "---").join("|") + "|");
for (const [name, value] of rows) console.log("| " + name + " | " + results.map(r => r.error ? "hiba: " + r.error : value(r)).join(" | ") + " |");
process.exit(results.some(r => r.error || !r.converged) ? 1 : 0);
