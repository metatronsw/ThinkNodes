// Egységes futtató valódi Chrome-ra: a forgatókönyveket sorban futtatja a mérőlapokon,
// futásonként friss böngészővel, és a futások mediánját JSON-ba írja: .build/perf-results/CÍMKE-chrome.json.
// Használat: node Tests/Perf/bench-all.mjs CÍMKE [?query]
//   TN_RUNS=2            futások száma (medián; 2 futásnál a kisebb érték)
//   TN_SHEETS=p300,tabla csak ezek a lapok (alapból: p1000, p1000-glass, LiquidGlass, tabla; a p300 csak kérésre)
//   TN_ONLY=pan,zoom     csak ezek a forgatókönyvek (load, idle, pan, zoom, hitch, drag, table, type, server)
//   TN_PAN_MAX=12        húzások száma körönként az összetett pásztázásban
//   TN_KEEP=1            a meglévő CÍMKE-chrome.json megmarad, csak a most futó lapok és a szerveridők cserélődnek
// Teljes futás alapbeállítással kb. 25 perc (2026-11-29-ig 3 futás, 5 lap, 24 húzás: kb. 60 perc).
// Előfeltétel (PERF.md): release szerver tesztmódban a mérő-adatmappával, a Chrome ablaka elöl, a gépen más nem fut.
// Összevetés: node Tests/Perf/compare.mjs RÉGI ÚJ
import {execFileSync} from "node:child_process";
import {existsSync, mkdirSync, readFileSync, writeFileSync} from "node:fs";
import {release, cpus, totalmem} from "node:os";
import {launch, environment, sleep, BASE} from "./chrome.mjs";
import * as load from "./chrome-load.mjs";
import * as idle from "./chrome-idle.mjs";
import * as pan from "./chrome-pan.mjs";
import * as zoom from "./chrome-zoom.mjs";
import * as hitch from "./chrome-hitch.mjs";
import * as drag from "./chrome-drag.mjs";
import * as table from "./chrome-table.mjs";
import * as type from "./chrome-type.mjs";

const [label = "meres", query = ""] = process.argv.slice(2);
const runs = Number(process.env.TN_RUNS ?? 2), panMax = Number(process.env.TN_PAN_MAX ?? 12);
// A címparaméterek a `?bench=…` után `&`-vel folytatódnak (üresjárat).
const more = query.replace(/^\?/, "&");
// Lapok és a rajtuk futó forgatókönyvek.
const PLAN = {
  p300: ["load", "idle", "pan", "zoom", "hitch", "drag", "table", "type"],
  p1000: ["load", "idle", "pan", "zoom", "hitch", "drag"],
  "p1000-glass": ["load", "idle", "pan", "zoom", "hitch", "drag"],
  LiquidGlass: ["load", "idle", "pan", "zoom", "hitch", "drag"],
  tabla: ["load", "table", "type"],
  // A Test projekt mérőlapjai (tools/demo/make-demo.py, a helyi adatmappában): node Tests/Perf/bench-test.mjs CÍMKE
  "test/perf/doboz-1000": ["load", "idle", "pan", "zoom", "hitch", "drag"],
  "test/perf/doboz-300": ["load", "idle", "pan", "zoom", "hitch", "drag"],
  "test/perf/animalt-300": ["load", "idle", "pan", "zoom", "hitch", "drag"],
};
const SCENARIOS = {
  load: sheet => load.run(sheet, query),
  idle: sheet => idle.run(sheet, 8, "alap,animaciok_ki", more),
  pan: sheet => pan.run(sheet, 2, query, {maxDrags: panMax}),
  zoom: sheet => zoom.run(sheet, query),
  hitch: sheet => hitch.run(sheet, 1, query),
  drag: sheet => drag.run(sheet, query),
  table: sheet => table.run(sheet, query),
  type: sheet => type.run(sheet, query),
};
const sheets = (process.env.TN_SHEETS?.split(",") ?? ["p1000", "p1000-glass", "LiquidGlass", "tabla"]).filter(name => PLAN[name]);
const only = process.env.TN_ONLY?.split(",");
const median = values => { const sorted = values.filter(v => typeof v === "number").sort((a, b) => a - b); return sorted.length ? sorted[Math.floor((sorted.length - 1) / 2)] : null; };
const git = (...args) => { try { return execFileSync("git", args, {encoding: "utf8"}).trim(); } catch { return null; } };

// A mérés környezete egy külön, rövid életű böngészőből.
const probe = await launch();
let env;
try { await probe.open(BASE + "/login", "document.readyState === 'complete'"); env = await environment(probe); } finally { await probe.close(); }
const result = {label, browser: "chrome", date: new Date().toISOString(), query, runs, panMax,
  commit: git("rev-parse", "--short", "HEAD"), branch: git("rev-parse", "--abbrev-ref", "HEAD"), dirty: !!git("status", "--porcelain"),
  environment: {...env, os: "macOS " + release(), cpu: cpus()[0]?.model, cores: cpus().length, memoryGB: Math.round(totalmem() / 2 ** 30)},
  sheets: {}, raw: {}, skipped: {}, settings: {}, errors: []};
const out = new URL("../../.build/perf-results/", import.meta.url);
mkdirSync(out, {recursive: true});
const file = new URL(label + "-chrome.json", out);
// TN_KEEP=1: a korábbi futás lapjai megmaradnak (pl. a megszakított mérés kész lapjai); a most futók felülíródnak.
if (process.env.TN_KEEP === "1" && existsSync(file)) {
  const before = JSON.parse(readFileSync(file, "utf8"));
  for (const key of ["sheets", "raw", "skipped", "settings", "server"]) if (before[key]) result[key] = before[key];
  for (const sheet of Object.keys(result.sheets)) result.settings[sheet] ??= {runs: before.runs, panMax: before.panMax, date: before.date};
}
const save = () => writeFileSync(file, JSON.stringify(result, null, 1));

const started = Date.now();
for (const sheet of sheets) {
  const raw = result.raw[sheet] = {};
  delete result.sheets[sheet]; delete result.skipped[sheet];
  // Laponként a futások száma és a pásztázás hossza (TN_KEEP mellett a lapok beállítása eltérhet).
  result.settings[sheet] = {runs, panMax, date: result.date};
  for (const name of PLAN[sheet]) {
    if (only && !only.includes(name)) continue;
    for (let run = 1; run <= runs; run++) {
      const from = Date.now();
      let values;
      try { values = await SCENARIOS[name](sheet); }
      catch (error) { result.errors.push({sheet, scenario: name, run, error: String(error.message).slice(0, 300)}); values = {}; }
      for (const [key, value] of Object.entries(values)) (raw[key] ??= []).push(value);
      console.log(`${sheet} · ${name} · ${run}/${runs} · ${((Date.now() - from) / 1000).toFixed(0)} mp` + (Object.keys(values).length ? "" : " · HIBA"));
      await sleep(1500);
    }
    // Lapos mutatók mediánja; a kihagyott lépések (`….skipped`) oka külön.
    result.sheets[sheet] ??= {};
    for (const [key, values] of Object.entries(raw)) {
      if (key.endsWith(".skipped")) (result.skipped[sheet] ??= {})[key.slice(0, -8)] = values[0];
      else result.sheets[sheet][key] = median(values);
    }
    save();
  }
}

// Szerveridők (curl, 3 kérés mediánja, ms): SVG-export, előnézet, a lap oldala (statikus előnézettel) és a szerkesztő oldala.
if (!only || only.includes("server")) {
  const time = url => {
    const times = [];
    let bytes = 0;
    for (let i = 0; i < 3; i++) {
      const [seconds, size, status] = execFileSync("curl", ["-s", "-L", "-o", "/dev/null", "-w", "%{time_total} %{size_download} %{http_code}", BASE + url], {encoding: "utf8"}).trim().split(" ");
      if (status !== "200") return {error: "HTTP " + status};
      times.push(Math.round(Number(seconds) * 1000)); bytes = Number(size);
    }
    return {ms: median(times), kB: Math.round(bytes / 1024)};
  };
  result.server = {};
  for (const sheet of ["p1000", "p1000-glass"]) {
    const at = sheet + "/" + sheet;
    // Az előnézet első kérése (újrarajzolás) külön: utána a gyorsítótárból jön.
    for (const [name, url] of [["export", "/export/svg/" + at], ["preview", "/api/preview/" + at + "?drawing=1"], ["page", "/" + sheet + "/?map"], ["editor", "/" + sheet + "/"]]) {
      const r = time(url);
      result.server[sheet + "." + name + ".ms"] = r.ms ?? null;
      result.server[sheet + "." + name + ".kB"] = r.kB ?? null;
      if (r.error) result.errors.push({server: url, error: r.error});
    }
  }
}
result.minutes = +((Date.now() - started) / 60000).toFixed(1);
save();
console.log("Kész:", label + "-chrome.json,", result.minutes, "perc" + (result.errors.length ? ", hibák: " + result.errors.length : ""));
